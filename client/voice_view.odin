package client

import "vendor:raylib"
import "../shared/chess"
import "../shared/voice_contract"

draw_voice_panel :: proc(app: ^App, left, top, width: f32) {
	voice := &app.voice
	profiles := [Voice_Profile_Choice]cstring{.Local = "Local", .Cloud = "Cloud", .Hybrid = "Hybrid"}
	for label, profile in profiles {
		bounds := raylib.Rectangle{left + 92 * f32(profile), top, 84, 28}
		if button(bounds, label) && voice.profile != profile {
			cancel_voice_line(voice)
			voice.profile = profile
		}
		if voice.profile == profile do raylib.DrawRectangleRec({bounds.x, bounds.y + bounds.height - 3, bounds.width, 3}, raylib.BLUE)
	}
	if voice.profile == .Hybrid {
		if button({left + 282, top, 125, 28}, "Local dialogue" if voice.hybrid_dialogue_local else "Cloud dialogue") {
			voice.hybrid_dialogue_local = !voice.hybrid_dialogue_local
		}
		if button({left + 415, top, 127, 28}, "Cloud synthesis" if voice.hybrid_speech_cloud else "Local synthesis") {
			cancel_voice_line(voice)
			voice.hybrid_speech_cloud = !voice.hybrid_speech_cloud
		}
	}

	dialogue: cstring = "Dialogue - authored local captions"
	if voice.profile == .Cloud || (voice.profile == .Hybrid && !voice.hybrid_dialogue_local) {
		dialogue = "Dialogue - hosted service unavailable, using authored captions"
	}
	draw_ui_text(dialogue, i32(left), i32(top + 37), UI_TEXT_SIZE, raylib.DARKGRAY)
	synthesis: cstring = "Speech - eSpeak NG, British English (CPU)"
	if !voice.speech.device_ready {
		synthesis = "Speech - playback device unavailable, captions available"
	} else if !local_voice_enabled(voice) {
		synthesis = "Speech - hosted service unavailable, captions available"
	} else if voice.speech.render == nil {
		synthesis = "Speech - install eSpeak NG and its voice data to use local synthesis"
	}
	draw_ui_text(synthesis, i32(left), i32(top + 59), UI_TEXT_SIZE, raylib.DARKGRAY)
	playback_labels := [Voice_Playback_Choice]cstring{.Live = "Live speech", .Recorded_Cues = "Recorded cues", .Captions = "Captions only"}
	if button({left, top + 85, 127, 28}, playback_labels[voice.playback]) {
		cancel_voice_line(voice)
		voice.playback = Voice_Playback_Choice((int(voice.playback) + 1) % len(playback_labels))
	}
	if button({left + 135, top + 85, 127, 28}, "Unmute speech" if voice.muted else "Mute speech") {
		cancel_voice_line(voice)
		voice.muted = !voice.muted
	}
	if button({left + 270, top + 85, 139, 28}, "Captures off" if voice.capture_sound_muted else "Captures on") {
		voice.capture_sound_muted = !voice.capture_sound_muted
		if voice.capture_sound_muted && raylib.IsSoundValid(voice.speech.capture_sound) do raylib.StopSound(voice.speech.capture_sound)
	}
	if voice.playback == .Recorded_Cues {
		cue_status: cstring = "Local WAV cues active" if voice.available_recordings else "No local WAV cues found"
		draw_ui_text(cue_status, i32(left + 425), i32(top + 91), UI_TEXT_SIZE, raylib.DARKGRAY)
	}

	target := human_voice_target(app)
	target_label: cstring = "Select or inspect a friendly piece in Play"
	if chess.is_valid_square(target) {
		square := chess.square_name(target)
		target_label = raylib.TextFormat("Microphone target - %s", string(square[:]))
	}
	draw_ui_text(target_label, i32(left), i32(top + 128), UI_TEXT_SIZE, raylib.BLACK)
	recognition: cstring = "Input - PocketSphinx, local English chess commands"
	if voice.mic_cloud {
		recognition = "Input - hosted recognizer unavailable"
	} else if voice.capture.recognize == nil {
		when ODIN_OS == .Linux {
			recognition = "Input - install SDL2, PocketSphinx and its English model"
		} else when ODIN_OS == .Windows {
			recognition = "Input - install the SDL2 and legacy PocketSphinx DLLs and set WIZARDS_SPEECH_MODEL"
		} else {
			recognition = "Input - native capture is available on Linux and Windows in this playtest"
		}
	}
	draw_ui_text(recognition, i32(left), i32(top + 152), UI_TEXT_SIZE, raylib.DARKGRAY)

	if button({left, top + 177, 128, 28}, "Scope: Match" if voice.chosen_scope == .Match else "Scope: Piece") {
		cancel_voice_input(voice)
		voice.chosen_scope = .Conversation if voice.chosen_scope == .Match else .Match
	}
	if button({left + 136, top + 177, 113, 28}, "Input: Cloud" if voice.mic_cloud else "Input: Local") {
		cancel_voice_input(voice)
		voice.mic_cloud = !voice.mic_cloud
	}
	if button({left + 257, top + 177, 105, 28}, "Unmute mic" if voice.mic_muted else "Mute mic") {
		cancel_voice_input(voice)
		voice.mic_muted = !voice.mic_muted
	}
	if voice.capture.device != 0 {
		if button({left + 370, top + 177, 100, 28}, "Finish order") do finish_mic_session(voice)
		if button({left + 478, top + 177, 73, 28}, "Stop") do cancel_voice_input(voice)
	} else if voice.input_state == .Recognizing {
		if button({left + 370, top + 177, 100, 28}, "Stop") do cancel_voice_input(voice)
	} else if !voice.mic_muted && !voice.mic_cloud && voice.capture.recognize != nil {
		if button({left + 370, top + 177, 100, 28}, "Start mic") do start_mic_session(app)
	}

	draw_ui_text("Say 'move echo two to echo four'. A recording ends after five seconds.",
		i32(left), i32(top + 216), UI_TEXT_SIZE, raylib.DARKGRAY)
	field_width := min(width - 145, 376)
	text_field({left, top + 241, field_width, 28}, voice.fixture[:], &voice.fixture_active, &voice.fixture_selected)
	if button({left + field_width + 8, top + 241, 128, 28}, "Test transcript") &&
	   voice.capture.device == 0 && voice.capture.job == nil {
		if bind_voice_input(app, voice.chosen_scope, target) {
			accept_voice_transcript(app, string(cstring(&voice.fixture[0])), voice.input_generation)
		}
	}
	draw_ui_text(voice_input_message(voice), i32(left), i32(top + 281), UI_TEXT_SIZE, raylib.DARKGRAY)
	if voice.heard[0] != 0 {
		raylib.BeginScissorMode(i32(left), i32(top + 300), i32(width), 22)
		draw_ui_text(raylib.TextFormat("Heard %s", cstring(&voice.heard[0])), i32(left), i32(top + 305), UI_TEXT_SIZE, raylib.BLACK)
		raylib.EndScissorMode()
	}
	draw_voice_confirmation(app, left, top + 334)
	if !app.captions_hidden {
		exchange := &app.opponent_exchange
		line := opponent_line_index(exchange)
		if line < exchange.count {
			raylib.BeginScissorMode(i32(left), i32(top + 370), i32(width), 24)
			draw_ui_text(cstring(&exchange.lines[line][0]), i32(left), i32(top + 374), UI_TEXT_SIZE, raylib.BLACK)
			raylib.EndScissorMode()
		}
	}
}

draw_voice_stop :: proc(app: ^App, left, top: f32) {
	if voice_listening_text(app) != "" && button({left, top, 90, 27}, "Stop mic") {
		cancel_voice_input(&app.voice)
	}
}

draw_voice_confirmation :: proc(app: ^App, left, top: f32) {
	if !has_voice_order(app) do return
	draft := app.voice.draft.?
	display: [5]byte
	move_text := chess.write_uci(draft.move, &display)
	draw_ui_text(raylib.TextFormat("Spoken order %s", move_text), i32(left), i32(top + 6), UI_TEXT_SIZE, raylib.BLACK)
	if button({left + 221, top, 115, 28}, "Review order") {
		move, permitted := confirmed_voice_order(app)
		cancel_voice_input(&app.voice)
		if permitted {
			app.view = .Play
			stage_human_move(app, move)
		}
	}
	if button({left + 344, top, 80, 28}, "Discard") do cancel_voice_input(&app.voice)
}

@(private)
voice_input_message :: proc(voice: ^Voice_Playtest) -> cstring {
	switch voice.input_state {
	case .Idle: return "Enter sample text to test an order without a microphone."
	case .No_Target: return "Select or inspect a living friendly piece before entering an order."
	case .Unavailable: return "The selected microphone setup is unavailable."
	case .Capture_Error: return "Could not open the microphone. Check the device and permissions."
	case .Listening: return "Microphone on"
	case .Recognizing: return "Microphone off - recognising your order"
	case .No_Command: return "No complete order for this scope. Try the sample phrase."
	case .Illegal_Command: return "That order is unavailable on the current board."
	case .Order_Ready: return "Review the draft on the board before confirming the move."
	}
	return ""
}
