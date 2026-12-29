package client

import "core:strings"
import "core:sync"
import "core:thread"
import "core:time"
import "vendor:raylib"
import "../shared/chess"
import "../shared/voice_contract"

VOICE_ACTOR :: "human"
VOICE_OPPONENT :: "engine"
VOICE_MATCH :: "local-match"
VOICE_SESSION :: "local-mic"
VOICE_TRANSCRIPT :: "local-final"
VOICE_DRAFT :: "local-order"

Voice_Profile_Choice :: enum { Local, Cloud, Hybrid }
Voice_Playback_Choice :: enum { Live, Recorded_Cues, Captions }
Voice_Tone :: enum u8 { Natural, Low, High }
Voice_Input_State :: enum {
	Idle, No_Target, Unavailable, Capture_Error, Listening, Recognizing, No_Command, Illegal_Command, Order_Ready,
}

Voice_Line_Key :: struct {
	revision: Match_Revision,
	line: int,
	private: bool,
}

Voice_Playtest :: struct {
	speech: Speech_Playback,
	profile: Voice_Profile_Choice,
	playback: Voice_Playback_Choice,
	muted, mic_muted, mic_cloud, hybrid_speech_cloud, hybrid_dialogue_local, available_recordings: bool,
	capture_sound_muted: bool,
	speech_generation: u64,
	active_line: Voice_Line_Key,
	effect_revision: Match_Revision,
	attempted: bool,
	private_caption: [MAX_SPEECH_TEXT + 1]byte,
	private_tone: Voice_Tone,
	private_revision: Match_Revision,
	private_expires: time.Tick,
	capture: Voice_Capture,
	input_revision: Match_Revision,
	input_scope, chosen_scope: voice_contract.Capture_Scope,
	input_generation: u32,
	input_target: chess.Square,
	input_state: Voice_Input_State,
	draft: Maybe(voice_contract.Spoken_Move_Draft),
	draft_revision: Match_Revision,
	fixture: [voice_contract.MAX_SPOKEN_ORDER_BYTES + 1]byte,
	fixture_active, fixture_selected: bool,
	heard: [voice_contract.MAX_SPOKEN_ORDER_BYTES + 1]byte,
}

initialize_voice :: proc(voice: ^Voice_Playtest) {
	initialize_speech(&voice.speech)
	initialize_voice_capture(&voice.capture)
	voice.chosen_scope = .Conversation
	voice.input_target = chess.NO_SQUARE
	voice.available_recordings = voice_has_recordings()
	if voice.speech.render == nil && voice.available_recordings do voice.playback = .Recorded_Cues
}

destroy_voice :: proc(voice: ^Voice_Playtest) {
	destroy_speech(&voice.speech)
	destroy_voice_capture(&voice.capture)
}

reset_voice_match :: proc(voice: ^Voice_Playtest) {
	cancel_voice_line(voice)
	cancel_voice_input(voice)
	voice.private_caption = {}
	voice.effect_revision = {}
	voice.fixture = {}
	voice.fixture_active, voice.fixture_selected = false, false
}

cancel_voice_line :: proc(voice: ^Voice_Playtest) {
	stop_speech(&voice.speech)
	voice.speech_generation += 1
	voice.active_line = {}
	voice.attempted = false
}

voice_presents_exchange :: proc(app: ^App) -> bool {
	voice := &app.voice
	return !voice.muted && voice.speech.device_ready && voice.playback != .Captions &&
	       ((voice.playback == .Recorded_Cues && voice.available_recordings) ||
	        (local_voice_enabled(voice) && voice.speech.render != nil))
}

voice_is_editing :: proc(app: ^App) -> bool {
	return app.view == .Voice && app.voice.fixture_active
}

has_voice_order :: proc(app: ^App) -> bool {
	return app.voice.draft != nil && app.voice.draft_revision == match_revision(app) &&
		app.voice.input_target == human_voice_target(app)
}

voice_listening_text :: proc(app: ^App) -> string {
	if app.voice.capture.device != 0 {
		return "Mic on - match" if app.voice.input_scope == .Match else "Mic on - conversation"
	}
	if app.voice.input_state == .Recognizing do return "Mic off - recognising"
	return ""
}

speak_human_line :: proc(app: ^App, caption: string, tone: Voice_Tone = .Natural) {
	if caption == "" || len(caption) > MAX_SPEECH_TEXT do return
	app.voice.private_caption = {}
	copy(app.voice.private_caption[:], caption)
	app.voice.private_tone = tone
	app.voice.private_revision = match_revision(app)
	app.voice.private_expires = time.tick_add(time.tick_now(), 5 * time.Second)
	if app.voice.active_line.private do cancel_voice_line(&app.voice)
}

update_voice :: proc(app: ^App) {
	voice := &app.voice
	update_voice_input(app)
	if voice.draft != nil && (!has_voice_order(app) || human_voice_target(app) != voice.input_target) {
		voice.draft = nil
		voice.input_state = .Idle
		voice.heard = {}
	}

	revision := match_revision(app)
	if revision.generation == voice.effect_revision.generation && revision.ply > voice.effect_revision.ply &&
	   !voice.capture_sound_muted && voice.capture.device == 0 && raylib.IsSoundValid(voice.speech.capture_sound) &&
	   app.game.moves[revision.ply - 1].captured.kind != .Empty {
		raylib.PlaySound(voice.speech.capture_sound)
	}
	voice.effect_revision = revision
	key: Voice_Line_Key
	caption: string
	line := opponent_line_index(&app.opponent_exchange)
	if (app.view == .Play || app.view == .Voice) && voice_presents_exchange(app) && voice.capture.device == 0 {
		if line >= 0 && line < app.opponent_exchange.count {
			key = {revision = revision, line = line + 1}
			caption = string(cstring(&app.opponent_exchange.lines[line][0]))
		} else if voice.private_caption[0] != 0 && voice.private_revision == revision &&
		          time.tick_diff(time.tick_now(), voice.private_expires) > 0 {
			key = {revision = revision, line = 1, private = true}
			caption = string(cstring(&voice.private_caption[0]))
		}
	}
	if key != voice.active_line {
		cancel_voice_line(voice)
		voice.active_line = key
	}
	poll_speech(&voice.speech, voice.speech_generation)
	if caption == "" || voice.attempted || voice.speech.job != nil do return
	voice.attempted = true
	if !key.private && voice.playback == .Recorded_Cues && play_recorded_cue(&voice.speech, approve_recording_cue(caption)) {
		return
	}
	if local_voice_enabled(voice) {
		tone := voice.private_tone if key.private else .Natural
		start_speech(&voice.speech, caption, voice.speech_generation, tone)
	}
}

@(private)
local_voice_enabled :: proc(voice: ^Voice_Playtest) -> bool {
	return voice.profile == .Local || (voice.profile == .Hybrid && !voice.hybrid_speech_cloud)
}

@(private)
voice_has_recordings :: proc() -> bool {
	return raylib.FileExists("assets/voice/at-once.wav") || raylib.FileExists("assets/voice/right-you-are.wav") ||
	       raylib.FileExists("assets/voice/dry-assent.wav") ||
	       raylib.FileExists("assets/voice/refusal.wav") || raylib.FileExists("assets/voice/ally-response.wav") ||
	       raylib.FileExists("assets/voice/plea-in-check.wav") || raylib.FileExists("assets/voice/plea.wav")
}

@(private)
cancel_voice_input :: proc(voice: ^Voice_Playtest) {
	discard_voice_capture(&voice.capture)
	voice.input_scope = .Unspecified
	voice.input_generation += 1
	voice.input_target = chess.NO_SQUARE
	voice.input_state = .Idle
	voice.draft = nil
	voice.heard = {}
}

@(private)
start_mic_session :: proc(app: ^App) {
	voice := &app.voice
	if voice.mic_cloud || voice.capture.recognize == nil || voice.mic_muted {
		voice.input_state = .Unavailable
		return
	}
	if voice.capture.job != nil || voice.capture.device != 0 do return
	if !bind_voice_input(app, voice.chosen_scope, human_voice_target(app)) do return
	cancel_voice_line(voice)
	if start_voice_capture(&voice.capture) {
		voice.input_state = .Listening
	} else {
		voice.input_scope = .Unspecified
		voice.input_state = .Capture_Error
	}
}

@(private)
bind_voice_input :: proc(app: ^App, scope: voice_contract.Capture_Scope, target: chess.Square) -> bool {
	voice := &app.voice
	if !chess.is_valid_square(target) || current_match(app) == nil ||
	   app.game.outcome != .Playing || app.game.position.board[target].kind == .Empty ||
	   app.game.position.board[target].side != app_side(app) {
		voice.input_state = .No_Target
		return false
	}
	cancel_voice_input(voice)
	if voice.input_generation == 0 do voice.input_generation = 1
	voice.input_revision = match_revision(app)
	voice.input_scope = scope
	voice.input_target = target
	return true
}

@(private)
finish_mic_session :: proc(voice: ^Voice_Playtest) {
	if finish_voice_capture(&voice.capture, voice.input_generation) {
		voice.input_state = .Recognizing
	} else {
		voice.input_scope = .Unspecified
		voice.input_state = .No_Command
	}
}

@(private)
update_voice_input :: proc(app: ^App) {
	voice := &app.voice
	capture := &voice.capture
	if voice.input_scope != .Unspecified {
		supported_view := app.view == .Voice || (app.view == .Play && voice.input_scope == .Match)
		if !supported_view || match_revision(app) != voice.input_revision || human_voice_target(app) != voice.input_target {
			cancel_voice_input(voice)
		}
	}
	if capture.device != 0 && (sync.atomic_load(&capture.buffer.count) >= CAPTURE_SAMPLES ||
	   time.tick_diff(capture.started, time.tick_now()) >= CAPTURE_SECONDS * time.Second) {
		finish_mic_session(voice)
	}
	job := capture.job
	if job == nil || !thread.is_done(job.worker) do return
	thread.destroy(job.worker)
	capture.job = nil
	defer free(job)
	if job.cancelled || job.generation != voice.input_generation do return
	text := string(cstring(&job.transcript[0]))
	accept_voice_transcript(app, text, job.generation)
}

@(private)
voice_move_context :: proc(app: ^App) -> voice_contract.Move_Context {
	white := VOICE_ACTOR if app_side(app) == .White else VOICE_OPPONENT
	black := VOICE_ACTOR if app_side(app) == .Black else VOICE_OPPONENT
	revision := match_revision(app)
	return {{VOICE_MATCH, white, black}, u64(revision.ply) + u64(revision.draw_claimed), &app.game}
}

@(private)
accept_voice_transcript :: proc(app: ^App, text: string, generation: u32) {
	voice := &app.voice
	if generation != voice.input_generation || voice.input_scope == .Unspecified ||
	   voice.input_revision != match_revision(app) {
		return
	}
	scope := voice.input_scope
	voice.input_scope = .Unspecified
	if text == "" || len(text) > voice_contract.MAX_SPOKEN_ORDER_BYTES {
		voice.input_state = .No_Command
		return
	}
	voice.heard = {}
	copy(voice.heard[:], text)
	move, parsed := voice_contract.parse_spoken_order(text, voice.input_target)
	if !parsed || (scope == .Conversation && move.from != voice.input_target) {
		voice.input_state = .No_Command
		return
	}
	match := voice_move_context(app)
	piece := chess.square_name(voice.input_target)
	session := voice_contract.Microphone_Session{
		id = VOICE_SESSION, binding = {VOICE_MATCH, string(piece[:]), VOICE_ACTOR},
		generation = generation, scope = scope, active = true,
	}
	reference := voice_contract.Final_Transcript_Reference{VOICE_SESSION, VOICE_TRANSCRIPT, generation}
	transcript := voice_contract.Transcript{voice_contract.VERSION, reference, .Final, match.revision, text}
	draft, valid := voice_contract.draft_spoken_move(match, session, transcript, VOICE_ACTOR, VOICE_DRAFT,
		move, voice_contract.MAX_SPOKEN_ORDER_BYTES)
	if valid {
		voice.draft = draft
		voice.draft_revision = voice.input_revision
		voice.input_state = .Order_Ready
	} else {
		voice.input_state = .Illegal_Command
	}
}

@(private)
confirmed_voice_order :: proc(app: ^App) -> (chess.Move, bool) {
	if !has_voice_order(app) do return {}, false
	draft := app.voice.draft.?
	confirmation := voice_contract.Spoken_Order_Confirmation{draft.version, draft.id, draft.match_id, draft.revision, draft.move}
	return draft.move, voice_contract.can_confirm_spoken_move(voice_move_context(app), VOICE_ACTOR, draft, confirmation)
}
