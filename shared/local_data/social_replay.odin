package local_data

import "core:mem"
import "core:slice"
import "../chess"
import "../match_contract"

@(private)
Social_Replay :: struct {
	state: Social_State,
	start: Social_Baseline,
	effects: ^[dynamic]Social_Effect,
	latest_ply: [ROSTER_SIZE]int,
}

@(private)
Bargain_Trace :: struct {
	offer: Social_Offer,
	spared_friends, substitute_friends: bit_set[0..<ROSTER_SIZE; u16],
}

social_effects :: proc(match: ^Match, game: ^chess.Game, allocator: mem.Allocator = context.temp_allocator) -> []Social_Effect {
	if match == nil || game == nil do return nil
	start, enabled := match.social_start.?
	if !enabled || len(match.social_decisions) == 0 do return nil
	effects := make([dynamic]Social_Effect, 0, 0, context.temp_allocator)
	replay_social(match, game, start, &effects, false)
	if allocator == context.temp_allocator do return effects[:]
	owned, allocation_error := slice.clone(effects[:], allocator)
	return owned if allocation_error == nil else nil
}

@(private)
valid_social_history :: proc(match: ^Match, game: ^chess.Game) -> bool {
	start, enabled := match.social_start.?
	if !enabled do return len(match.social_decisions) == 0
	if start.version != SOCIAL_POLICY_VERSION do return false
	for trust, observer in start.trust {
		if trust > 100 || start.allegiance[observer][observer] != 0 do return false
		for affinity in start.allegiance[observer] {
			if affinity > 100 do return false
		}
	}
	if len(match.social_decisions) == 0 do return true
	_, valid := replay_social(match, game, start, nil, true)
	return valid
}

@(private)
replay_social :: proc(match: ^Match, game: ^chess.Game, start: Social_Baseline,
                       effects: ^[dynamic]Social_Effect, validate: bool) -> (Social_Replay, bool) {
	replay := Social_Replay{start = start, effects = effects}
	for observer in 0..<ROSTER_SIZE {
		replay.state.trust[observer] = int(start.trust[observer])
		for subject in 0..<ROSTER_SIZE {
			replay.state.allegiance[observer][subject] = int(start.allegiance[observer][subject])
		}
	}
	origins := match_contract.starting_piece_origins()
	decision_index := 0
	at_risk: Maybe(Bargain_Trace)
	for receipt, index in game.moves {
		human_mover := receipt.piece.side == match.human_side
		if trace, pending := at_risk.?; pending {
			if !human_mover && receipt.captured.kind != .Empty &&
			   roster_slot(origins[receipt.captured_at]) == trace.offer.substitute.? {
				apply_bargain_capture(&replay, trace, index + 1)
			}
			at_risk = nil
		}
		if decision_index < len(match.social_decisions) && match.social_decisions[decision_index].offer.ply == index {
			decision := match.social_decisions[decision_index]
			if validate && (!human_mover ||
			   !valid_social_decision(&game.positions[index], index, &origins, &replay.state, decision, receipt.move)) {
				return {}, false
			}
			switch decision.kind {
			case .Bargain: at_risk = apply_bargain(&replay, decision.offer, index + 1)
			case .Override:
				emit_social_effect(&replay, .Override_Committed, decision.offer.id, index + 1, decision.offer.speaker,
					SOCIAL_WEIGHTS.override_trust)
			}
			decision_index += 1
		}
		apply_capture_mood(&replay.state, &origins, receipt, human_mover)
		match_contract.update_piece_origins(&origins, receipt)
	}
	if !validate do apply_override_recovery(&replay, match, game)
	return replay, decision_index == len(match.social_decisions)
}

@(private)
apply_bargain :: proc(replay: ^Social_Replay, offer: Social_Offer, ply: int) -> Bargain_Trace {
	speaker := offer.speaker
	substitute := offer.substitute.?
	trace := Bargain_Trace{offer = offer}
	for observer in 0..<ROSTER_SIZE {
		if observer == speaker || observer == substitute do continue
		if replay.state.allegiance[observer][speaker] >= FRIEND_AFFINITY do trace.spared_friends += {observer}
		if replay.state.allegiance[observer][substitute] >= FRIEND_AFFINITY do trace.substitute_friends += {observer}
	}
	emit_social_effect(replay, .Bargain_Committed, offer.id, ply, speaker, SOCIAL_WEIGHTS.spared_trust)
	emit_social_effect(replay, .Bargain_Committed, offer.id, ply, substitute, SOCIAL_WEIGHTS.substitute_trust)
	emit_social_effect(replay, .Bargain_Committed, offer.id, ply, substitute, SOCIAL_WEIGHTS.substitute_debt, speaker)
	emit_social_effect(replay, .Bargain_Committed, offer.id, ply, speaker, SOCIAL_WEIGHTS.speaker_gratitude, substitute)
	for observer in 0..<ROSTER_SIZE {
		delta := int(observer in trace.spared_friends) - int(observer in trace.substitute_friends)
		if delta != 0 do emit_social_effect(replay, .Bargain_Committed, offer.id, ply, observer, delta * SOCIAL_WEIGHTS.friend_trust)
		if observer in trace.substitute_friends {
			emit_social_effect(replay, .Bargain_Committed, offer.id, ply, observer, SOCIAL_WEIGHTS.friend_betrayal, speaker)
		}
	}
	return trace
}

@(private)
apply_bargain_capture :: proc(replay: ^Social_Replay, trace: Bargain_Trace, ply: int) {
	offer := trace.offer
	emit_social_effect(replay, .Substitute_Captured, offer.id, ply, offer.substitute.?, SOCIAL_WEIGHTS.taken_trust)
	for observer in 0..<ROSTER_SIZE {
		if observer in trace.substitute_friends {
			emit_social_effect(replay, .Substitute_Captured, offer.id, ply, observer, -SOCIAL_WEIGHTS.friend_trust)
			emit_social_effect(replay, .Substitute_Captured, offer.id, ply, observer, SOCIAL_WEIGHTS.friend_betrayal, offer.speaker)
		}
	}
}

@(private)
emit_social_effect :: proc(replay: ^Social_Replay, stage: match_contract.Effect_Stage, offer_id: u64,
                            ply, roster_index, weight: int, peer_subject: Maybe(int) = nil) {
	score := &replay.state.trust[roster_index]
	start := int(replay.start.trust[roster_index])
	if subject, directed := peer_subject.?; directed {
		score = &replay.state.allegiance[roster_index][subject]
		start = int(replay.start.allegiance[roster_index][subject])
	} else {
		update_mood(&replay.state, roster_index, weight)
	}
	before := score^
	score^ = clamp(before + weight, max(0, start - SOCIAL_MATCH_CAP), min(100, start + SOCIAL_MATCH_CAP))
	replay.latest_ply[roster_index] = ply
	if replay.effects != nil {
		append(replay.effects, Social_Effect{stage, ply, roster_index, peer_subject, weight, before, score^,
			score^ - before, offer_id, replay.start.version})
	}
}

@(private)
apply_capture_mood :: proc(state: ^Social_State, origins: ^[64]chess.Square,
                           receipt: chess.Receipt, human_mover: bool) {
	if receipt.captured.kind == .Empty do return
	if human_mover {
		index := roster_slot(origins[receipt.move.from])
		update_mood(state, index, SOCIAL_WEIGHTS.ambitious_capture_mood if index % 3 == 2 else SOCIAL_WEIGHTS.capture_mood)
		return
	}
	captured := roster_slot(origins[receipt.captured_at])
	for observer in 0..<ROSTER_SIZE {
		if state.allegiance[observer][captured] >= FRIEND_AFFINITY do update_mood(state, observer, SOCIAL_WEIGHTS.ally_loss_mood)
	}
}

@(private)
update_mood :: proc(state: ^Social_State, index, change: int) {
	state.mood[index] = clamp(state.mood[index] + change, -SOCIAL_WEIGHTS.mood_limit, SOCIAL_WEIGHTS.mood_limit)
}
