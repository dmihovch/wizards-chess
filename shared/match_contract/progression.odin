package match_contract

import "../chess"

Effect_Stage :: enum u8 {
	Bargain_Committed, Substitute_Captured, Override_Committed, Override_Recovery,
}

Commander_Recipient :: struct {
	player_id: Player_ID,
	piece_id: Roster_Piece_ID,
}

Peer_Recipient :: struct {
	observer_id, subject_id: Roster_Piece_ID,
}

Progression_Recipient :: union { Commander_Recipient, Peer_Recipient }

Progression_Effect_Key :: struct {
	match_id: Match_ID,
	cause_id: Event_ID,
	offer_id: Offer_ID,
	policy_version: Policy_Version,
	stage: Effect_Stage,
	recipient: Progression_Recipient,
}

Progression_Effect :: struct {
	key: Progression_Effect_Key,
	side: chess.Side,
	reason: string,
}

Assessment_Kind :: enum u8 {
	Unknown, Ordinary_Trade, Good_Move, Blunder, Sound_Sacrifice, Avoidable_Loss, Forced_Defense,
}

Assessment_Confidence :: enum u8 { Unassessed, Inconclusive, Sufficient }

Assessment_Evidence :: struct {
	match_id: Match_ID,
	cause_id: Event_ID,
	ply: Ply,
	kind: Assessment_Kind,
	confidence: Assessment_Confidence,
	mover_id: Match_Piece_ID,
	affected_id: Maybe(Match_Piece_ID),
	engine_version: string,
	profile_version: Policy_Version,
}

settles_lifetime :: proc(setup: Match_Setup, side: chess.Side) -> bool {
	return setup.seats[side].memory == .Remember
}
