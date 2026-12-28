package match_contract

import "../chess"

VERSION :: u16(1)

Player_ID :: distinct string
Match_ID :: distinct string
Roster_Piece_ID :: distinct string
Match_Piece_ID :: distinct string
Event_ID :: distinct string
Offer_ID :: distinct string
Rating_Pool_ID :: distinct string

Revision :: distinct u64
Ply :: distinct u64
Policy_Version :: distinct u32

Memory_Policy :: enum u8 { Unselected, Remember, Obliviate }
Participant_Kind :: enum u8 { Human, Engine }

Seat :: struct {
	player_id: Player_ID,
	participant: Participant_Kind,
	memory: Memory_Policy,
}

Roster_Piece :: struct {
	id: Roster_Piece_ID,
	owner_id: Player_ID,
	original_role: chess.Kind,
	original_file: u8,
}

Piece_Binding :: struct {
	id: Match_Piece_ID,
	roster_piece_id: Roster_Piece_ID,
	side: chess.Side,
	initial_square: chess.Square,
	profile_version: Policy_Version,
}

Time_Control :: struct {
	initial_ms: u64,
	increment_ms: u64,
}

Clock_Snapshot :: struct {
	remaining_ms: [chess.Side]u64,
	running: Maybe(chess.Side),
	server_sample_unix_ms: i64,
}

Rating_Policy :: struct {
	pool_id: Rating_Pool_ID,
	version: Policy_Version,
}

Match_Setup :: struct {
	id: Match_ID,
	seats: [chess.Side]Seat,
	rules_version: Policy_Version,
	rating: Maybe(Rating_Policy),
	time_control: Maybe(Time_Control),
}

Event_Header :: struct {
	match_id: Match_ID,
	event_id: Event_ID,
	version: u16,
	revision: Revision,
	ply: Ply,
}

Capture :: struct {
	piece_id: Match_Piece_ID,
	square: chess.Square,
}

Rook_Move :: struct {
	piece_id: Match_Piece_ID,
	from, to: chess.Square,
}

Decision_Kind :: enum u8 { Bargain, Override }

Committed_Decision :: struct {
	offer_id: Offer_ID,
	kind: Decision_Kind,
	candidate_revision: Revision,
	speaker_id: Match_Piece_ID,
	substitute_id: Maybe(Match_Piece_ID),
}

Move_Committed :: struct {
	header: Event_Header,
	uci: string,
	move: chess.Move,
	san: Maybe(string),
	side: chess.Side,
	mover_id: Match_Piece_ID,
	capture: Maybe(Capture),
	rook_move: Maybe(Rook_Move),
	decision: Maybe(Committed_Decision),
}

Final_Result :: enum u8 { Unset, White_Win, Black_Win, Draw, No_Result }

Finish_Reason :: enum u8 {
	Unset,
	Checkmate, Stalemate, Insufficient_Material, Dead_Position,
	Threefold_Repetition, Fivefold_Repetition, Fifty_Move_Rule, Seventy_Five_Move_Rule,
	Agreement, Resignation, Flag_Fall, Canceled,
}

Match_Finished :: struct {
	header: Event_Header,
	setup: Match_Setup,
	result: Final_Result,
	reason: Finish_Reason,
	finalization_order: Maybe(u64),
}

Rating_Settlement_Key :: struct {
	pool_id: Rating_Pool_ID,
	match_id: Match_ID,
}

Rating_Input :: struct {
	key: Rating_Settlement_Key,
	players: [chess.Side]Player_ID,
	result: Final_Result,
	policy_version, rules_version: Policy_Version,
	finalization_order: u64,
}

rating_input :: proc(finished: Match_Finished) -> (Rating_Input, bool) {
	rating, has_rating := finished.setup.rating.?
	order, has_order := finished.finalization_order.?
	white, black := finished.setup.seats[.White], finished.setup.seats[.Black]
	if !has_rating || !has_order || order == 0 || rating.pool_id == "" || rating.version == 0 ||
	   finished.setup.rules_version == 0 || finished.setup.id == "" ||
	   finished.setup.id != finished.header.match_id || finished.header.version != VERSION ||
	   finished.header.event_id == "" || finished.header.revision == 0 ||
	   !is_rateable_result(finished.result, finished.reason) ||
	   white.player_id == "" || black.player_id == "" || white.player_id == black.player_id {
		return {}, false
	}
	return {
		key = {rating.pool_id, finished.setup.id},
		players = {.White = white.player_id, .Black = black.player_id},
		result = finished.result,
		policy_version = rating.version,
		rules_version = finished.setup.rules_version,
		finalization_order = order,
	}, true
}

is_rateable_result :: proc(result: Final_Result, reason: Finish_Reason) -> bool {
	win := result == .White_Win || result == .Black_Win
	switch reason {
	case .Checkmate, .Resignation:
		return win
	case .Stalemate, .Insufficient_Material, .Dead_Position, .Threefold_Repetition,
	     .Fivefold_Repetition, .Fifty_Move_Rule, .Seventy_Five_Move_Rule, .Agreement:
		return result == .Draw
	case .Flag_Fall:
		return win || result == .Draw
	case .Unset, .Canceled:
		return false
	}
	return false
}

Replay_Disposition :: enum u8 { Apply, Ignore, Refresh }

Move_Cursor :: struct {
	match_id: Match_ID,
	revision: Revision,
	ply: Ply,
	event_id: Event_ID,
}

classify_replayed_move :: proc(cursor: Move_Cursor, header: Event_Header) -> Replay_Disposition {
	if header.match_id == "" || header.match_id != cursor.match_id do return .Ignore
	if header.version != VERSION || header.event_id == "" do return .Refresh
	if header.event_id == cursor.event_id || header.revision <= cursor.revision || header.ply <= cursor.ply {
		return .Ignore
	}
	// Non-move writes can skip revisions in a move-only feed.
	return .Apply if header.ply - cursor.ply == 1 else .Refresh
}
