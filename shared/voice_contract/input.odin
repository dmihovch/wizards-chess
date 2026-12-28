package voice_contract

import "../chess"

Piece_Binding :: struct {
	match_id, piece_id, owner_player_id: string,
}

Conversation_Request :: struct {
	version: u16,
	match_id, request_id, piece_id: string,
	input: union {
		Quick_Action,
		Typed_Reply,
		Final_Transcript_Reference,
	},
}

Quick_Action :: enum u8 { Unspecified, Encourage, Ask_Concern, Consider_Bargain, Insist }
Typed_Reply :: struct { text: string }
Final_Transcript_Reference :: struct { mic_session_id, transcript_id: string, generation: u32 }

Capture_Scope :: enum u8 { Unspecified, Conversation, Match }
Transcript_Stage :: enum u8 { Unspecified, Partial, Final }

Microphone_Session :: struct {
	id: string,
	binding: Piece_Binding,
	generation: u32,
	scope: Capture_Scope,
	active: bool,
}

Transcript :: struct {
	version: u16,
	source: Final_Transcript_Reference,
	stage: Transcript_Stage,
	board_revision: u64,
	text: string,
}

Move_Context :: struct {
	seats: Match_Seats,
	revision: u64,
	game: ^chess.Game,
}

Spoken_Move_Draft :: struct {
	version: u16,
	id, match_id, owner_player_id: string,
	revision: u64,
	source: Final_Transcript_Reference,
	move: chess.Move,
}

Spoken_Order_Confirmation :: struct {
	version: u16,
	draft_id, match_id: string,
	revision: u64,
	move: chess.Move,
}

can_start_conversation :: proc(
	seats: Match_Seats,
	binding: Piece_Binding,
	request: Conversation_Request,
	actor_player_id: string,
	max_text_bytes: int,
) -> bool {
	if request.version != VERSION || request.request_id == "" || request.match_id != binding.match_id ||
	   request.piece_id != binding.piece_id || !can_address_piece(seats, binding, actor_player_id) {
		return false
	}

	// Final transcript submissions use the evidence-aware path below.
	switch input in request.input {
	case Quick_Action:
		return input >= .Encourage && input <= .Insist
	case Typed_Reply:
		return valid_text(input.text, max_text_bytes)
	case Final_Transcript_Reference:
		return false
	case nil:
		return false
	}
	return false
}

can_submit_spoken_conversation :: proc(
	seats: Match_Seats,
	session: Microphone_Session,
	request: Conversation_Request,
	transcript: Transcript,
	actor_player_id: string,
	max_text_bytes: int,
) -> bool {
	evidence, has_evidence := request.input.(Final_Transcript_Reference)
	return request.version == VERSION && request.request_id != "" && request.match_id == session.binding.match_id &&
	       request.piece_id == session.binding.piece_id && has_evidence && evidence == transcript.source &&
	       can_address_piece(seats, session.binding, actor_player_id) &&
	       has_final_transcript(session, transcript, max_text_bytes)
}

draft_spoken_move :: proc(
	match: Move_Context,
	session: Microphone_Session,
	transcript: Transcript,
	actor_player_id, draft_id: string,
	move: chess.Move,
	max_text_bytes: int,
) -> (Spoken_Move_Draft, bool) {
	if draft_id == "" || transcript.board_revision != match.revision ||
	   !can_address_piece(match.seats, session.binding, actor_player_id) ||
	   !has_final_transcript(session, transcript, max_text_bytes) ||
	   !can_order_move(match, actor_player_id, move) {
		return {}, false
	}
	return {
		version = VERSION,
		id = draft_id,
		match_id = match.seats.match_id,
		owner_player_id = actor_player_id,
		revision = match.revision,
		source = transcript.source,
		move = move,
	}, true
}

// A successful check permits the caller to submit through the normal move command.
can_confirm_spoken_move :: proc(
	match: Move_Context,
	actor_player_id: string,
	draft: Spoken_Move_Draft,
	confirmation: Spoken_Order_Confirmation,
) -> bool {
	return draft.version == VERSION && confirmation.version == VERSION &&
	       draft.id != "" && draft.id == confirmation.draft_id &&
	       draft.match_id == match.seats.match_id && confirmation.match_id == draft.match_id &&
	       draft.owner_player_id == actor_player_id &&
	       draft.revision == match.revision && confirmation.revision == draft.revision &&
	       draft.move == confirmation.move &&
	       can_order_move(match, actor_player_id, confirmation.move)
}

@(private)
can_address_piece :: proc(seats: Match_Seats, binding: Piece_Binding, actor_player_id: string) -> bool {
	_, actor_seated := player_side(seats, actor_player_id)
	return actor_seated && seats.match_id != "" && binding.match_id == seats.match_id && binding.piece_id != "" &&
	       binding.owner_player_id == actor_player_id
}

@(private)
has_final_transcript :: proc(session: Microphone_Session, transcript: Transcript, max_text_bytes: int) -> bool {
	return transcript.version == VERSION && transcript.stage == .Final &&
	       mic_session_matches(session, transcript.source) && valid_text(transcript.text, max_text_bytes)
}

@(private)
mic_session_matches :: proc(session: Microphone_Session, source: Final_Transcript_Reference) -> bool {
	return session.active && (session.scope == .Conversation || session.scope == .Match) &&
	       session.id != "" && source.mic_session_id == session.id &&
	       source.generation > 0 && source.generation == session.generation && source.transcript_id != ""
}

@(private)
can_order_move :: proc(match: Move_Context, actor_player_id: string, move: chess.Move) -> bool {
	side, seated := player_side(match.seats, actor_player_id)
	return match.game != nil && seated && match.game.outcome == .Playing &&
	       side == match.game.position.turn && chess.is_legal(&match.game.position, move)
}
