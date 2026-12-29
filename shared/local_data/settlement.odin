package local_data

import "../chess"
import "../match_contract"

ROSTER_POLICY_VERSION :: match_contract.Policy_Version(1)
MATE_ASSESSMENT_VERSION :: match_contract.Policy_Version(1)

Progression_Setup :: struct {
	memory: match_contract.Memory_Policy,
	rating_version, roster_version: match_contract.Policy_Version,
	anchor: i32,
}

Settlement :: struct {
	outcome: chess.Outcome,
	rating: match_contract.Personal_Rating_Receipt,
	assessment_pending: bool,
	tactic: Maybe(Tactical_Receipt),
}

// The mate proof only needs a candidate fallback from the adapter. Legality and safety are verified separately.
Assessment_Search :: #type proc(position: ^chess.Position, depth: int) -> (chess.Move, bool)
ASSESSMENT_DEPTH :: 2

Tactical_Receipt :: struct {
	ply, roster_index: int,
	kind: match_contract.Assessment_Kind,
	proof_version: match_contract.Policy_Version,
	alternative: Maybe(chess.Move),
}

Assessment_Request :: struct {
	position: chess.Position,
	played: chess.Move,
	ply, roster_index: int,
}

preset_rating_anchor :: proc(difficulty: Difficulty) -> i32 {
	anchors := [Difficulty]i32{.Easy = 650, .Medium = 1200, .Hard = 1500}
	return anchors[difficulty] * match_contract.RATING_SCALE
}

profile_rating :: proc(profile: ^Profile) -> i32 {
	rating, rated := profile.rating.?
	return rating if rated else match_contract.INITIAL_RATING
}

prepare_settlement :: proc(profile: ^Profile, match: ^Match, game: ^chess.Game) -> Maybe(Settlement) {
	setup, eligible := match.progression.?
	if !eligible || match.settlement != nil || game.outcome == .Playing do return nil
	result := Settlement{outcome = game.outcome}
	result.rating = match_contract.personal_rating_receipt(profile_rating(profile), setup.anchor, game.outcome, match.human_side)
	if setup.memory == .Remember && is_mate(game.outcome) {
		ply := len(game.moves)
		if game.moves[ply - 1].piece.side == match.human_side {
			result.tactic = Tactical_Receipt{ply, tactical_roster_index(game, ply), .Good_Move, MATE_ASSESSMENT_VERSION, nil}
		} else {
			result.assessment_pending = ply >= 2
		}
	}
	return result
}

mate_assessment_request :: proc(game: ^chess.Game) -> Assessment_Request {
	// A pending assessment refers to the human move immediately before the recorded checkmate.
	ply := len(game.moves) - 1
	return {game.positions[ply - 1], game.moves[ply - 1].move, ply, tactical_roster_index(game, ply)}
}

assess_mate_loss :: proc(request: Assessment_Request, search: Assessment_Search) -> Maybe(Tactical_Receipt) {
	evaluate := search
	if evaluate == nil do evaluate = chess.engine_move
	search_position := request.position
	alternative, found := evaluate(&search_position, ASSESSMENT_DEPTH)
	position := request.position
	if !found || alternative == request.played || !chess.avoids_mate_in_one(&position, alternative) do return nil
	return Tactical_Receipt{request.ply, request.roster_index, .Blunder, MATE_ASSESSMENT_VERSION, alternative}
}

@(private)
tactical_roster_index :: proc(game: ^chess.Game, ply: int) -> int {
	origins := match_contract.piece_origins(game.moves[:ply - 1])
	return roster_slot(origins[game.moves[ply - 1].move.from])
}

@(private)
is_mate :: proc(outcome: chess.Outcome) -> bool {
	return outcome == .White_Mates || outcome == .Black_Mates
}

@(private)
validate_settlement :: proc(profile_id: u64, rating_before: i32, match: ^Match, game: ^chess.Game) -> bool {
	setup, eligible := match.progression.?
	result, settled := match.settlement.?
	if !eligible do return !settled
	if profile_id == 0 || (setup.memory != .Remember && setup.memory != .Obliviate) ||
	   setup.rating_version != match_contract.PERSONAL_RATING_VERSION || setup.roster_version != ROSTER_POLICY_VERSION ||
	   setup.anchor != preset_rating_anchor(match.difficulty) {
		return false
	}

	if game.outcome == .Playing do return !settled
	if !settled || result.outcome != game.outcome ||
	   result.rating != match_contract.personal_rating_receipt(rating_before, setup.anchor, game.outcome, match.human_side) {
		return false
	}
	tactic, assessed := result.tactic.?
	ply := len(game.moves)
	if result.assessment_pending {
		return !assessed && setup.memory == .Remember && is_mate(game.outcome) &&
			ply >= 2 && game.moves[ply - 1].piece.side != match.human_side
	}
	if !assessed {
		return setup.memory != .Remember || !is_mate(game.outcome) || game.moves[ply - 1].piece.side != match.human_side
	}
	if setup.memory != .Remember || tactic.proof_version != MATE_ASSESSMENT_VERSION || !is_mate(game.outcome) ||
	   tactic.ply <= 0 || tactic.ply > ply || tactic.roster_index != tactical_roster_index(game, tactic.ply) {
		return false
	}
	#partial switch tactic.kind {
	case .Good_Move:
		return tactic.ply == ply && game.moves[ply - 1].piece.side == match.human_side && tactic.alternative == nil
	case .Blunder:
		alternative, found := tactic.alternative.?
		return found && ply >= 2 && tactic.ply == ply - 1 && game.moves[ply - 1].piece.side != match.human_side &&
			alternative != game.moves[ply - 2].move && chess.avoids_mate_in_one(&game.positions[ply - 2], alternative)
	case: return false
	}
}
