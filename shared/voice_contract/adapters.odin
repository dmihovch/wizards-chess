package voice_contract

import "../chess"

Inference_Location :: enum u8 { Unspecified, Local, Cloud }
Provider_Status :: enum u8 { Pending, Event, Complete, Cancelled, Unavailable, Invalid_Output, Timed_Out, Budget_Exceeded }

Provider_Handle :: distinct u64

Provider_Capabilities :: struct {
	location: Inference_Location,
	locales, device_ids: []string,
	audio_codecs: []Audio_Codec,
	streaming: bool,
	max_input_bytes, max_output_bytes: int,
	max_concurrent_requests: int,
}

Provider_Request :: struct {
	id: string,
	generation: u32,
	deadline_millis: u64,
}

// Each handle is scoped to the adapter that opened it. Callers close every started request.
Provider_Adapter :: struct($Request, $Event: typeid) {
	capabilities: Provider_Capabilities,
	initialize: proc() -> (Provider_Handle, Provider_Status),
	start: proc(provider: Provider_Handle, request: Request) -> (Provider_Handle, Provider_Status),
	read: proc(provider, operation: Provider_Handle) -> (Event, Provider_Status),
	cancel: proc(provider, operation: Provider_Handle),
	close: proc(provider, operation: Provider_Handle),
	cleanup: proc(provider: Provider_Handle),
}

Dialogue_Request :: struct {
	request: Provider_Request,
	authorization: Line_Authorization,
	locale: string,
	allowed_facts, allowed_piece_ids: []string,
	context_bytes: int,
}

Dialogue_Draft :: struct {
	request: Provider_Request,
	sequence: u32,
	text, delivery_tag: string,
	final: bool,
}

Speech_Request :: struct {
	request: Provider_Request,
	profile_id, locale, delivery_tag: string,
	source: union {
		Caption_Segment,
		Recording_Cue_Reference,
	},
}

Speech_Output :: struct {
	descriptor: Audio_Stream_Descriptor,
	chunk: Audio_Chunk,
}

Recognition_Request :: struct {
	request: Provider_Request,
	session: Microphone_Session,
	locale: string,
	codec: Audio_Codec,
	audio: []u8,
}

Recording_Cue_Reference :: struct {
	pack_id: string,
	pack_version: u32,
	cue_id: string,
}

Voice_Profile :: struct {
	id, locale: string,
	version: u32,
	approved_delivery_tags: []string,
	rights_reference: string,
}

Recording_Pack :: struct {
	id, profile_id, rights_reference: string,
	version: u32,
	cues: []Recording_Cue,
}

Recording_Cue :: struct {
	id, caption: string,
	delivery_tags: []string,
	clips: []Recording_Clip,
}

Recording_Clip :: struct {
	asset_id: string,
	trim_start_millis, trim_end_millis: u32,
	gain_db: f32,
	gap_after_millis, crossfade_to_next_millis: u32,
}

Analysis_Role :: enum u8 { Self_Preservation, Post_Game, Engine_Opponent }

Analysis_Request :: struct {
	request: Provider_Request,
	initial_position: chess.Position,
	history: []chess.Move,
	candidate: Maybe(chess.Move),
	role: Analysis_Role,
	search_nodes: u64,
}

Evaluation_Unit :: enum u8 { Centipawns, Mate_Distance }
Evaluation_Bound :: enum u8 { Exact, Lower, Upper }

Evaluation :: struct {
	unit: Evaluation_Unit,
	bound: Evaluation_Bound,
	score: i32,
	perspective: chess.Side,
}

Analysis_Result :: struct {
	request: Provider_Request,
	best_move: chess.Move,
	best_score: Maybe(Evaluation),
	candidate_score: Maybe(Evaluation),
	principal_variation: []chess.Move,
	engine_version, profile_version: string,
}

Dialogue_Adapter :: Provider_Adapter(Dialogue_Request, Dialogue_Draft)
Speech_Adapter :: Provider_Adapter(Speech_Request, Speech_Output)
Recognition_Adapter :: Provider_Adapter(Recognition_Request, Transcript)
Analysis_Adapter :: Provider_Adapter(Analysis_Request, Analysis_Result)
