package client

import "core:c"
import "core:dynlib"
import "core:mem"
import "core:os"
import "core:strings"
import "core:sync"
import "core:thread"
import "core:time"
import "../shared/voice_contract"

CAPTURE_RATE :: 16_000
CAPTURE_SECONDS :: 5
CAPTURE_SAMPLES :: CAPTURE_RATE * CAPTURE_SECONDS
MIN_CAPTURE_SAMPLES :: CAPTURE_RATE / 5
SDL_AUDIO_SUBSYSTEM :: 0x10
SDL_FORMAT_S16 :: 0x8010

Capture_Callback :: #type proc "c" (user_data: rawptr, samples: [^]byte, byte_count: c.int)

Capture_Spec :: struct {
	frequency: c.int,
	format: u16,
	channels, silence: u8,
	samples, padding: u16,
	size: u32,
	callback: Capture_Callback,
	user_data: rawptr,
}

Capture_Library :: struct {
	__handle: dynlib.Library,
	InitSubSystem: proc "c" (flags: u32) -> c.int,
	QuitSubSystem: proc "c" (flags: u32),
	OpenAudioDevice: proc "c" (name: cstring, capture: c.int, desired, obtained: ^Capture_Spec, allowed_changes: c.int) -> u32,
	PauseAudioDevice: proc "c" (device: u32, pause: c.int),
	CloseAudioDevice: proc "c" (device: u32),
}

Recognizer_Library :: struct {
	__handle: dynlib.Library,
	args: proc "c" () -> rawptr,
	init: proc "c" (configuration: rawptr) -> rawptr,
	free: proc "c" (decoder: rawptr) -> c.int,
	set_jsgf_string: proc "c" (decoder: rawptr, name, grammar: cstring) -> c.int,
	set_search: proc "c" (decoder: rawptr, name: cstring) -> c.int,
	start_utt: proc "c" (decoder: rawptr) -> c.int,
	process_raw: proc "c" (decoder: rawptr, samples: [^]i16, count: uint, no_search, full: c.int) -> c.int,
	end_utt: proc "c" (decoder: rawptr) -> c.int,
	get_hyp: proc "c" (decoder: rawptr, best_score: ^i32) -> cstring,
}

Recognizer_Configuration_Library :: struct {
	__handle: dynlib.Library,
	parse_r: proc "c" (configuration, definitions: rawptr, argc: c.int, argv: [^]cstring, strict: i32) -> rawptr,
	free_r: proc "c" (configuration: rawptr) -> c.int,
}

Capture_Buffer :: struct {
	count: int,
	samples: [CAPTURE_SAMPLES]i16,
}

Recognition_Renderer :: #type proc(job: ^Recognition_Job)
Recognition_Job :: struct {
	worker: ^thread.Thread,
	recognize: Recognition_Renderer,
	library: ^Recognizer_Library,
	configuration: ^Recognizer_Configuration_Library,
	model_directory: string,
	pcm: ^Capture_Buffer,
	deadline: time.Tick,
	transcript: [voice_contract.MAX_SPOKEN_ORDER_BYTES + 1]byte,
	generation: u32,
	cancelled: bool,
}

Voice_Capture :: struct {
	library: Capture_Library,
	recognizer: Recognizer_Library,
	configuration: Recognizer_Configuration_Library,
	model_directory: string,
	recognize: Recognition_Renderer,
	audio_initialized: bool,
	device: u32,
	buffer: ^Capture_Buffer,
	started: time.Tick,
	job: ^Recognition_Job,
}

initialize_voice_capture :: proc(capture: ^Voice_Capture) {
	// The playtest recognizes a fixed command grammar with the legacy PocketSphinx ABI.
	when ODIN_OS != .Linux && ODIN_OS != .Windows do return

	model_parent := os.get_env("WIZARDS_SPEECH_MODEL", context.temp_allocator)
	when ODIN_OS == .Linux {
		if model_parent == "" do model_parent = "/usr/share/pocketsphinx/model/en-us"
	}
	if model_parent == "" do return
	if !os.is_directory(strings.concatenate({model_parent, "/en-us"}, context.temp_allocator)) ||
	   !os.is_file(strings.concatenate({model_parent, "/cmudict-en-us.dict"}, context.temp_allocator)) {
		return
	}
	capture.model_directory = strings.clone(model_parent)
	capture_library :: "SDL2.dll" when ODIN_OS == .Windows else "libSDL2-2.0.so.0"
	recognizer_library :: "pocketsphinx.dll" when ODIN_OS == .Windows else "libpocketsphinx.so.3"
	configuration_library :: "sphinxbase.dll" when ODIN_OS == .Windows else "libsphinxbase.so.3"
	found_capture, _ := dynlib.initialize_symbols(&capture.library, capture_library, "SDL_")
	found_recognizer, _ := dynlib.initialize_symbols(&capture.recognizer, recognizer_library, "ps_")
	found_configuration, _ := dynlib.initialize_symbols(&capture.configuration, configuration_library, "cmd_ln_")
	if found_capture == 5 && found_recognizer == 9 && found_configuration == 2 {
		capture.recognize = recognize_pocketsphinx
		return
	}
	destroy_voice_capture(capture)
}

destroy_voice_capture :: proc(capture: ^Voice_Capture) {
	discard_voice_capture(capture)
	if capture.job != nil {
		thread.destroy(capture.job.worker)
		free(capture.job)
	}
	if capture.audio_initialized do capture.library.QuitSubSystem(SDL_AUDIO_SUBSYSTEM)
	if capture.library.__handle != nil do dynlib.unload_library(capture.library.__handle)
	if capture.recognizer.__handle != nil do dynlib.unload_library(capture.recognizer.__handle)
	if capture.configuration.__handle != nil do dynlib.unload_library(capture.configuration.__handle)
	delete(capture.model_directory)
	capture^ = {}
}

start_voice_capture :: proc(capture: ^Voice_Capture) -> bool {
	if capture.recognize == nil || capture.device != 0 || capture.job != nil do return false
	if !capture.audio_initialized {
		if capture.library.InitSubSystem(SDL_AUDIO_SUBSYSTEM) != 0 do return false
		capture.audio_initialized = true
	}
	buffer, allocation_error := new(Capture_Buffer)
	if allocation_error != nil do return false
	spec := Capture_Spec{
		frequency = CAPTURE_RATE, format = SDL_FORMAT_S16, channels = 1, samples = 512,
		callback = collect_microphone_samples, user_data = buffer,
	}
	device := capture.library.OpenAudioDevice(nil, 1, &spec, nil, 0)
	if device == 0 {
		release_capture_buffer(buffer)
		return false
	}
	capture.started = time.tick_now()
	capture.device = device
	capture.buffer = buffer
	capture.library.PauseAudioDevice(device, 0)
	return true
}

@(private)
collect_microphone_samples :: proc "c" (user_data: rawptr, samples: [^]byte, byte_count: c.int) {
	if user_data == nil || samples == nil || byte_count <= 0 do return
	// SDL invokes one callback at a time for this device and owns the input samples.
	buffer := cast(^Capture_Buffer)user_data
	begin := sync.atomic_load(&buffer.count)
	length := min(int(byte_count) / size_of(i16), len(buffer.samples) - begin)
	if length <= 0 do return
	mem.copy_non_overlapping(&buffer.samples[begin], samples, length * size_of(i16))
	sync.atomic_store(&buffer.count, begin + length)
}

discard_voice_capture :: proc(capture: ^Voice_Capture) {
	if capture.device != 0 {
		capture.library.CloseAudioDevice(capture.device)
		capture.device = 0
	}
	if capture.buffer != nil {
		release_capture_buffer(capture.buffer)
		capture.buffer = nil
	}
	if capture.job != nil do sync.atomic_store(&capture.job.cancelled, true)
}

finish_voice_capture :: proc(capture: ^Voice_Capture, generation: u32) -> bool {
	if capture.device == 0 || capture.job != nil do return false
	capture.library.CloseAudioDevice(capture.device)
	capture.device = 0
	buffer := capture.buffer
	capture.buffer = nil
	if buffer.count < MIN_CAPTURE_SAMPLES {
		release_capture_buffer(buffer)
		return false
	}
	job, allocation_error := new(Recognition_Job)
	if allocation_error != nil {
		release_capture_buffer(buffer)
		return false
	}
	job^ = {recognize = capture.recognize, library = &capture.recognizer, configuration = &capture.configuration,
		model_directory = capture.model_directory, pcm = buffer, generation = generation,
		deadline = time.tick_add(time.tick_now(), 4 * time.Second)}
	job.worker = thread.create_and_start_with_poly_data(job, run_recognition)
	if job.worker == nil {
		free(job)
		release_capture_buffer(buffer)
		return false
	}
	capture.job = job
	return true
}

@(private)
run_recognition :: proc(job: ^Recognition_Job) {
	defer {
		release_capture_buffer(job.pcm)
		job.pcm = nil
	}
	job.recognize(job)
}

@(private)
release_capture_buffer :: proc(buffer: ^Capture_Buffer) {
	mem.zero_slice(buffer.samples[:])
	free(buffer)
}

@(private)
recognize_pocketsphinx :: proc(job: ^Recognition_Job) {
	if recognition_expired(job) do return
	acoustic := strings.concatenate({job.model_directory, "/en-us"}, context.temp_allocator)
	dictionary := strings.concatenate({job.model_directory, "/cmudict-en-us.dict"}, context.temp_allocator)
	log_sink :: "NUL" when ODIN_OS == .Windows else "/dev/null"
	input := [?]cstring{
		"wizards-voice", "-hmm", strings.clone_to_cstring(acoustic, context.temp_allocator),
		"-dict", strings.clone_to_cstring(dictionary, context.temp_allocator), "-samprate", "16000",
		"-logfn", log_sink, "-maxhmmpf", "1000", "-maxwpf", "64",
	}
	configuration := job.configuration.parse_r(nil, job.library.args(), c.int(len(input)), raw_data(input[:]), 1)
	if configuration == nil do return
	defer job.configuration.free_r(configuration)
	decoder := job.library.init(configuration)
	if decoder == nil do return
	defer job.library.free(decoder)
	if recognition_expired(job) || job.library.set_jsgf_string(decoder, "orders", voice_contract.SPOKEN_ORDER_GRAMMAR) < 0 ||
	   job.library.set_search(decoder, "orders") < 0 || job.library.start_utt(decoder) < 0 {
		return
	}
	for start := 0; start < job.pcm.count; start += CAPTURE_RATE / 10 {
		if recognition_expired(job) do return
		end := min(job.pcm.count, start + CAPTURE_RATE / 10)
		if job.library.process_raw(decoder, &job.pcm.samples[start], uint(end - start), 0, 0) < 0 do return
	}
	if job.library.end_utt(decoder) < 0 || recognition_expired(job) do return

	result := job.library.get_hyp(decoder, nil)
	if result != nil {
		// Limit the copy to a single bounded final command, including its terminator.
		bytes := cast([^]byte)result
		for index in 0..<len(job.transcript) {
			if bytes[index] == 0 do return
			job.transcript[index] = bytes[index]
		}
		job.transcript = {}
	}
}

@(private)
recognition_expired :: proc(job: ^Recognition_Job) -> bool {
	return sync.atomic_load(&job.cancelled) || time.tick_diff(job.deadline, time.tick_now()) >= 0
}
