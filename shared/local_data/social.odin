package local_data

import "../chess"
import "../match_contract"

SOCIAL_POLICY_VERSION :: match_contract.Policy_Version(1)
FRIEND_AFFINITY :: 65
SOCIAL_MATCH_CAP :: 5

@(private)
SOCIAL_WEIGHTS :: struct {
	within_group, across_groups, affinity_variation: int,
	cautious_trust, cautious_mood, mood_limit: int,
	spared_trust, substitute_trust, taken_trust, friend_trust: int,
	substitute_debt, speaker_gratitude, friend_betrayal: int,
	override_trust, recovery_trust: int,
	capture_mood, ambitious_capture_mood, ally_loss_mood: int,
}{
	within_group = 66, across_groups = 48, affinity_variation = 3,
	cautious_trust = 44, cautious_mood = -3, mood_limit = 10,
	spared_trust = 2, substitute_trust = -2, taken_trust = -2, friend_trust = 1,
	substitute_debt = -3, speaker_gratitude = 2, friend_betrayal = -1,
	override_trust = -3, recovery_trust = 1,
	capture_mood = 1, ambitious_capture_mood = 2, ally_loss_mood = -2,
}

Social_Baseline :: struct {
	version: match_contract.Policy_Version,
	trust: [ROSTER_SIZE]u8,
	allegiance: [ROSTER_SIZE][ROSTER_SIZE]u8,
}

Social_State :: struct {
	trust, mood: [ROSTER_SIZE]int,
	allegiance: [ROSTER_SIZE][ROSTER_SIZE]int,
}

Social_Offer :: struct {
	ply: int,
	candidate: chess.Move,
	speaker: int,
	substitute: Maybe(int),
	id: u64,
}

// The accepted move is the committed UCI move at offer.ply, which precedes the move.
Social_Decision :: struct {
	offer: Social_Offer,
	kind: match_contract.Decision_Kind,
}

Social_Effect :: struct {
	stage: match_contract.Effect_Stage,
	cause_ply, roster_index: int,
	peer_subject: Maybe(int),
	weight, before, after, delta: int,
	offer_id: u64,
	policy_version: match_contract.Policy_Version,
}

enable_match_social :: proc(match: ^Match, profile: ^Profile) {
	assert(len(match.moves) == 0 && match.social_start == nil)
	baseline := Social_Baseline{version = SOCIAL_POLICY_VERSION}
	for observer in 0..<ROSTER_SIZE {
		baseline.trust[observer] = u8(piece_trust(profile.roster[observer]))
		for subject in 0..<ROSTER_SIZE {
			baseline.allegiance[observer][subject] = u8(peer_allegiance(profile, observer, subject))
		}
	}
	match.social_start = baseline
}

peer_allegiance :: proc(profile: ^Profile, observer, subject: int) -> int {
	value, changed := profile.allegiance[observer][subject].?
	if changed do return int(value)
	if observer == subject do return 0
	base := SOCIAL_WEIGHTS.within_group if affinity_group(observer) == affinity_group(subject) else SOCIAL_WEIGHTS.across_groups
	variation := SOCIAL_WEIGHTS.affinity_variation
	return base + (3 * observer + 2 * subject) % (2 * variation + 1) - variation
}

@(private)
affinity_group :: proc(index: int) -> int {
	if index >= 8 do return 0
	if index == 1 || index == 2 || index == 5 || index == 6 do return 1
	return 2
}

working_social :: proc(profile: ^Profile, match: ^Match, game: ^chess.Game) -> Social_State {
	if match != nil && game != nil {
		if baseline, enabled := match.social_start.?; enabled {
			replay, _ := replay_social(match, game, baseline, nil, false)
			return replay.state
		}
	}
	state: Social_State
	for observer in 0..<ROSTER_SIZE {
		state.trust[observer] = piece_trust(profile.roster[observer])
		for subject in 0..<ROSTER_SIZE {
			state.allegiance[observer][subject] = peer_allegiance(profile, observer, subject)
		}
	}
	return state
}

social_offer :: proc(profile: ^Profile, match: ^Match, game: ^chess.Game, candidate: chess.Move) -> Maybe(Social_Offer) {
	if match == nil || game == nil || match.social_start == nil || game.outcome != .Playing ||
	   game.position.turn != match.human_side {
		return nil
	}
	state := working_social(profile, match, game)
	origins := match_contract.piece_origins(game.moves[:])
	return derive_social_offer(&game.position, len(game.moves), &origins, &state, candidate)
}

social_decision :: proc(match: ^Match, game: ^chess.Game, offer: Social_Offer,
                        kind: match_contract.Decision_Kind, chosen: chess.Move) -> Maybe(Social_Decision) {
	if match == nil || game == nil do return nil
	baseline, enabled := match.social_start.?
	if !enabled || offer.ply != len(game.moves) || game.outcome != .Playing || game.position.turn != match.human_side {
		return nil
	}
	replay, _ := replay_social(match, game, baseline, nil, false)
	origins := match_contract.piece_origins(game.moves[:])
	decision := Social_Decision{offer, kind}
	if !valid_social_decision(&game.position, offer.ply, &origins, &replay.state, decision, chosen) do return nil
	return decision
}

@(private)
derive_social_offer :: proc(position: ^chess.Position, ply: int, origins: ^[64]chess.Square,
                            state: ^Social_State, candidate: chess.Move) -> Maybe(Social_Offer) {
	next, legal := chess.preview_position(position, candidate)
	if !legal || !can_capture_at(&next, candidate.to) do return nil
	speaker := roster_slot(origins[candidate.from])
	is_guarded := chess.is_attacked(&next, candidate.to, position.turn)
	is_cautious := speaker % 3 == 1 || state.trust[speaker] <= SOCIAL_WEIGHTS.cautious_trust ||
		state.mood[speaker] <= SOCIAL_WEIGHTS.cautious_mood
	if is_guarded && !is_cautious do return nil

	offer := Social_Offer{ply = ply, candidate = candidate, speaker = speaker,
		id = 1 + u64(ply) * (64 * 64 * 8) + (u64(candidate.from) * 64 + u64(candidate.to)) * 8 + u64(candidate.promotion)}
	least_allegiance := 101
	cursor: chess.Move_Cursor
	for alternate, found := chess.next_legal_move(position, &cursor); found;
	    alternate, found = chess.next_legal_move(position, &cursor) {
		if alternate.from == candidate.from do continue
		substitute := roster_slot(origins[alternate.from])
		allegiance := state.allegiance[speaker][substitute]
		if allegiance < least_allegiance && exposes_substitute(position, candidate.from, alternate) {
			offer.substitute = substitute
			least_allegiance = allegiance
		}
	}
	return offer
}

@(private)
valid_social_decision :: proc(position: ^chess.Position, ply: int, origins: ^[64]chess.Square,
                              state: ^Social_State, decision: Social_Decision, chosen: chess.Move) -> bool {
	offer, valid := derive_social_offer(position, ply, origins, state, decision.offer.candidate).?
	if !valid || offer != decision.offer do return false
	switch decision.kind {
	case .Override: return chosen == offer.candidate
	case .Bargain:
		substitute, available := offer.substitute.?
		return available && chess.is_valid_square(chosen.from) && roster_slot(origins[chosen.from]) == substitute &&
			exposes_substitute(position, offer.candidate.from, chosen)
	}
	return false
}

@(private)
exposes_substitute :: proc(position: ^chess.Position, speaker_square: chess.Square, move: chess.Move) -> bool {
	if move.from == speaker_square do return false
	next, legal := chess.preview_position(position, move)
	return legal && next.board[speaker_square] == position.board[speaker_square] &&
		can_capture_at(&next, move.to) && !can_capture_at(&next, speaker_square)
}

@(private)
can_capture_at :: proc(position: ^chess.Position, target: chess.Square) -> bool {
	victim := position.board[target]
	if victim.kind == .Empty || victim.side == position.turn do return false
	for piece, index in position.board {
		if piece.kind == .Empty || piece.side != position.turn do continue
		from := chess.Square(index)
		promotion := chess.Kind.Queen if piece.kind == .Pawn &&
			chess.rank_of(target) == chess.home_rank(chess.opponent(piece.side)) else .Empty
		if chess.is_legal(position, {from, target, promotion}) do return true
		if piece.kind == .Pawn && position.en_passant != chess.NO_SQUARE {
			candidate := chess.Move{from, position.en_passant, .Empty}
			if chess.capture_square(position, candidate) == target && chess.is_legal(position, candidate) do return true
		}
	}
	return false
}
