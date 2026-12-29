package client

import "core:c"
import "core:dynlib"
import "core:math"
import "core:os"
import "core:strings"
import "core:sync"
import "core:thread"
import "core:time"
import "vendor:raylib"

MAX_SPEECH_TEXT :: 127
MAX_SPEECH_RATE :: 48_000
MAX_SPEECH_SECONDS :: 5
MAX_SPEECH_SAMPLES :: MAX_SPEECH_RATE * MAX_SPEECH_SECONDS
ESPEAK_SYNCHRONOUS :: 2
ESPEAK_DONT_EXIT :: 0x8000
ESPEAK_UTF8 :: 1
ESPEAK_CHARACTER :: 1
ESPEAK_RATE :: 1
ESPEAK_PITCH :: 3

Speech_Renderer :: #type proc(job: ^Speech_Job)
Speech_Callback :: #type proc "c" (samples: [^]i16, count: c.int, events: rawptr) -> c.int

Espeak_Library :: struct {
	__handle: dynlib.Library,
	Initialize: proc "c" (mode, buffer_millis: c.int, data_parent: cstring, flags: c.int) -> c.int,
	SetSynthCallback: proc "c" (callback: Speech_Callback),
	SetVoiceByName: proc "c" (voice: cstring) -> c.int,
	SetParameter: proc "c" (parameter, value, relative: c.int) -> c.int,
	Synth: proc "c" (text: rawptr, size: uint, position: c.uint, position_type: c.int, end_position, flags: c.uint,
	                identifier: ^c.uint, user_data: rawptr) -> c.int,
	Terminate: proc "c" () -> c.int,
}

Speech_Job :: struct {
	worker: ^thread.Thread,
	render: Speech_Renderer,
	library: ^Espeak_Library,
	line_generation: u64,
	sample_rate: c.int,
	pitch, rate: c.int,
	text: [MAX_SPEECH_TEXT + 1]byte,
	// The audio buffer is owned by the worker until it completes.
	samples: [MAX_SPEECH_SAMPLES]i16,
	count: int,
	deadline: time.Tick,
	cancelled: bool,
}

Speech_Playback :: struct {
	library: Espeak_Library,
	render: Speech_Renderer,
	sample_rate: c.int,
	device_ready: bool,
	sound, capture_sound: raylib.Sound,
	job: ^Speech_Job,
}

initialize_speech :: proc(playback: ^Speech_Playback) {
	raylib.InitAudioDevice()
	playback.device_ready = raylib.IsAudioDeviceReady()
	if !playback.device_ready do return
	playback.capture_sound = load_capture_tap()
	initialize_local_synthesis(playback)
}

@(private)
initialize_local_synthesis :: proc(playback: ^Speech_Playback) {
	library_name :: "libespeak-ng.dll" when ODIN_OS == .Windows else
	                "libespeak-ng.dylib" when ODIN_OS == .Darwin else "libespeak-ng.so.1"
	found, _ := dynlib.initialize_symbols(&playback.library, library_name, "espeak_")
	if found == 6 {
		sample_rate := playback.library.Initialize(ESPEAK_SYNCHRONOUS, 40, nil, ESPEAK_DONT_EXIT)
		if sample_rate > 0 && sample_rate <= MAX_SPEECH_RATE && playback.library.SetVoiceByName("en") == 0 {
			playback.library.SetSynthCallback(collect_speech_samples)
			playback.sample_rate = sample_rate
			playback.render = render_espeak_speech
			return
		}
		if sample_rate > 0 do playback.library.Terminate()
	}
	if playback.library.__handle != nil do dynlib.unload_library(playback.library.__handle)
	playback.library = {}
}

destroy_speech :: proc(playback: ^Speech_Playback) {
	stop_speech(playback)
	if playback.job != nil {
		if playback.job.worker != nil do thread.destroy(playback.job.worker)
		free(playback.job)
	}
	if playback.library.__handle != nil {
		playback.library.Terminate()
		dynlib.unload_library(playback.library.__handle)
	}
	if raylib.IsSoundValid(playback.capture_sound) do raylib.UnloadSound(playback.capture_sound)
	if playback.device_ready do raylib.CloseAudioDevice()
	playback^ = {}
}

stop_speech :: proc(playback: ^Speech_Playback) {
	if playback.job != nil do sync.atomic_store(&playback.job.cancelled, true)
	if raylib.IsSoundValid(playback.sound) {
		raylib.StopSound(playback.sound)
		raylib.UnloadSound(playback.sound)
		playback.sound = {}
	}
}

poll_speech :: proc(playback: ^Speech_Playback, generation: u64) {
	job := playback.job
	if job == nil || !thread.is_done(job.worker) do return
	thread.destroy(job.worker)
	if !job.cancelled && job.line_generation == generation && job.count > 0 &&
	   time.tick_diff(time.tick_now(), job.deadline) >= 0 {
		play_speech_wave(playback, c.uint(job.sample_rate), c.uint(job.count), raw_data(job.samples[:job.count]))
	}
	free(job)
	playback.job = nil
}

start_speech :: proc(playback: ^Speech_Playback, caption: string, generation: u64, tone: Voice_Tone) -> bool {
	if playback.render == nil || playback.job != nil || len(caption) > MAX_SPEECH_TEXT do return false
	label, text := split_voice_caption(caption)
	if text == "" do return false
	job, allocation_error := new(Speech_Job)
	if allocation_error != nil do return false
	job.render = playback.render
	job.library = &playback.library
	job.line_generation = generation
	job.sample_rate = playback.sample_rate
	job.deadline = time.tick_add(time.tick_now(), time.Second)
	job.pitch = 44
	job.rate = 220
	if !strings.has_prefix(label, "Commander") {
		character: int
		for letter in label do character += int(letter)
		job.pitch = c.int(44 + 4 * (character % 5))
		job.rate = c.int(205 + 7 * (character % 4))
	}
	switch tone {
	case .Natural:
	case .Low: job.pitch = 38
	case .High: job.pitch = 63
	}
	copy(job.text[:], text)
	job.worker = thread.create_and_start_with_poly_data(job, run_voice_synthesis)
	if job.worker == nil {
		free(job)
		return false
	}
	playback.job = job
	return true
}

@(private)
run_voice_synthesis :: proc(job: ^Speech_Job) {
	job.render(job)
}

// The synchronous eSpeak callback runs on the caller, with one job per playback instance.
@(private, thread_local)
espeak_job: ^Speech_Job

@(private)
render_espeak_speech :: proc(job: ^Speech_Job) {
	library := job.library
	if library.SetParameter(ESPEAK_PITCH, job.pitch, 0) != 0 ||
	   library.SetParameter(ESPEAK_RATE, job.rate, 0) != 0 {
		return
	}
	espeak_job = job
	defer espeak_job = nil
	error := library.Synth(&job.text[0], size_of(job.text), 0, ESPEAK_CHARACTER, 0, ESPEAK_UTF8, nil, nil)
	if error != 0 do job.count = 0
}

@(private)
load_capture_tap :: proc() -> raylib.Sound {
	// Short damped noise gives the wooden pieces an impact without a musical pitch.
	rate :: 22_050
	samples: [rate / 20]i16
	noise: u32 = 314_159
	previous: f32
	for &sample, index in samples {
		noise = noise * 1664525 + 1013904223
		input := f32(noise >> 16) / 32768 - 1
		previous += 0.4 * (input - previous)
		fraction := f32(index) / f32(len(samples))
		sample = i16(18_000 * previous * math.exp(-8 * fraction))
	}
	wave := raylib.Wave{frameCount = len(samples), sampleRate = rate, sampleSize = 16, channels = 1, data = raw_data(samples[:])}
	sound := raylib.LoadSoundFromWave(wave)
	if raylib.IsSoundValid(sound) do raylib.SetSoundVolume(sound, 0.55)
	return sound
}

@(private)
collect_speech_samples :: proc "c" (samples: [^]i16, count: c.int, _: rawptr) -> c.int {
	// eSpeak owns the sample pointer for the duration of this callback.
	job := espeak_job
	if job == nil || sync.atomic_load(&job.cancelled) || time.tick_diff(job.deadline, time.tick_now()) >= 0 do return 1
	if samples == nil || count <= 0 do return 0
	limit := min(len(job.samples), int(job.sample_rate) * MAX_SPEECH_SECONDS)
	if int(count) > limit - job.count {
		job.count = 0
		return 1
	}
	job.count += copy(job.samples[job.count:], samples[:int(count)])
	return 0
}

approve_recording_cue :: proc(caption: string) -> string {
	_, line := split_voice_caption(caption)
	switch line {
	case "At once, Commander.": return "assets/voice/at-once.wav"
	case "Right you are. Steady now.": return "assets/voice/right-you-are.wav"
	case "Well then. Kindly mind my place.": return "assets/voice/dry-assent.wav"
	case "Beg pardon, Commander. I'm staying here.": return "assets/voice/refusal.wav"
	case "We can settle this after the battle.": return "assets/voice/ally-response.wav"
	case "Mind the king. I'll make what cover I can.": return "assets/voice/plea-in-check.wav"
	case "Keep an eye on me, would you? Here goes.": return "assets/voice/plea.wav"
	}
	return ""
}

@(private)
split_voice_caption :: proc(caption: string) -> (string, string) {
	separator := strings.index(caption, ": ")
	if separator < 0 do return "", caption
	return caption[:separator], caption[separator + len(": "):]
}

play_recorded_cue :: proc(playback: ^Speech_Playback, path: string) -> bool {
	if path == "" do return false
	flags := os.File_Flags{.Read}
	when ODIN_OS != .Windows {
		flags += {.Non_Blocking}
	}
	file, open_error := os.open(path, flags)
	if open_error != nil do return false
	defer os.close(file)
	info, stat_error := os.fstat(file, context.temp_allocator)
	if stat_error != nil || info.type != .Regular || info.size < 44 || info.size > MAX_SPEECH_SAMPLES * 2 + 4096 {
		return false
	}
	document, allocation_error := make([]byte, int(info.size), context.temp_allocator)
	if allocation_error != nil do return false
	count, read_error := os.read_full(file, document)
	if read_error != nil || count != len(document) do return false
	samples, rate := read_speech_wave(document)
	if len(samples) == 0 do return false
	return play_speech_wave(playback, rate, c.uint(len(samples) / 2), raw_data(samples))
}

@(private)
play_speech_wave :: proc(playback: ^Speech_Playback, sample_rate, frames: c.uint, samples: rawptr) -> bool {
	if !playback.device_ready do return false
	wave := raylib.Wave{frameCount = frames, sampleRate = sample_rate, sampleSize = 16, channels = 1, data = samples}
	playback.sound = raylib.LoadSoundFromWave(wave)
	if !raylib.IsSoundValid(playback.sound) do return false
	raylib.PlaySound(playback.sound)
	return true
}

@(private)
read_speech_wave :: proc(document: []byte) -> ([]byte, c.uint) {
	if len(document) < 44 || string(document[:4]) != "RIFF" || string(document[8:12]) != "WAVE" ||
	   riff_number(document[4:8]) != len(document) - 8 {
		return nil, 0
	}
	sample_rate: int
	samples: []byte
	for index := 12; index + 8 <= len(document); {
		size := riff_number(document[index + 4:index + 8])
		start := index + 8
		if size > len(document) - start do return nil, 0
		chunk := document[start:start + size]
		switch string(document[index:index + 4]) {
		case "fmt ":
			if size < 16 || sample_rate != 0 || riff_number(chunk[:2]) != 1 ||
			   riff_number(chunk[2:4]) != 1 || riff_number(chunk[12:14]) != 2 || riff_number(chunk[14:16]) != 16 {
				return nil, 0
			}
			sample_rate = riff_number(chunk[4:8])
		case "data":
			if samples != nil do return nil, 0
			samples = chunk
		}
		index = start + size + size % 2
	}
	if sample_rate < 8000 || sample_rate > MAX_SPEECH_RATE || len(samples) % 2 != 0 ||
	   len(samples) > sample_rate * MAX_SPEECH_SECONDS * 2 {
		return nil, 0
	}
	return samples, c.uint(sample_rate)
}

@(private)
riff_number :: proc(little_endian: []byte) -> int {
	value: int
	for digit, index in little_endian do value |= int(digit) << uint(8 * index)
	return value
}
