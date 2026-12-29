package local_data

import "../chess"
import "../match_contract"

Difficulty :: enum u8 { Easy, Medium, Hard }
RULES_VERSION :: match_contract.Policy_Version(1)
ENGINE_PRESET_VERSION :: match_contract.Policy_Version(1)
Piece_Voice :: enum u8 { Auto, Low, High }

Match :: struct {
	human_side: chess.Side,
	difficulty: Difficulty,
	rules_version, engine_preset_version, opponent_policy_version: match_contract.Policy_Version,
	opponent_seed: u64,
	moves: [dynamic]chess.Move,
	// Orders are strictly increasing by ply. The final order can await its move commit.
	orders: [dynamic]match_contract.Opponent_Order,
	draw: chess.Outcome,
	progression: Maybe(Progression_Setup),
	settlement: Maybe(Settlement),
	social_start: Maybe(Social_Baseline),
	social_decisions: [dynamic]Social_Decision,
	// Derived only from settled remembered games. The archive stores decisions and the move log.
	social_summary: ^Social_Summary,
}

new_match :: proc(side: chess.Side, difficulty: Difficulty, seed: u64,
                  memory: match_contract.Memory_Policy = .Unselected) -> Match {
	match := Match{
		human_side = side,
		difficulty = difficulty,
		rules_version = RULES_VERSION,
		engine_preset_version = ENGINE_PRESET_VERSION,
		opponent_policy_version = match_contract.OPPONENT_POLICY_VERSION,
		opponent_seed = seed,
	}
	if memory != .Unselected {
		match.progression = Progression_Setup{memory, match_contract.PERSONAL_RATING_VERSION, ROSTER_POLICY_VERSION,
			preset_rating_anchor(difficulty)}
	}
	return match
}

pending_order :: proc(match: ^Match) -> ^match_contract.Opponent_Order {
	if len(match.orders) == 0 do return nil
	order := &match.orders[len(match.orders) - 1]
	return order if order.ply == len(match.moves) else nil
}

Profile :: struct {
	id: u64,
	// The last entry is the active match. Earlier entries retain the local history.
	matches: [dynamic]Match,
	rating: Maybe(i32),
	roster: [ROSTER_SIZE]Piece_Progress,
	piece_names: [ROSTER_SIZE]string,
	piece_voices: [ROSTER_SIZE]Piece_Voice,
	allegiance: [ROSTER_SIZE][ROSTER_SIZE]Maybe(u8),
}

Error :: enum {
	None,
	Not_Found,
	Already_Exists,
	Invalid_Data,
	Unsupported_Version,
	Too_Large,
	IO,
}

destroy_profile :: proc(profile: ^Profile) {
	for &match in profile.matches {
		delete(match.moves)
		delete(match.orders)
		delete(match.social_decisions)
		free(match.social_summary)
	}
	delete(profile.matches)
	for name in profile.piece_names do delete(name)
	profile^ = {}
}

restore_match :: proc(match: ^Match) -> (chess.Game, bool) {
	if (match.human_side != .White && match.human_side != .Black) ||
	   (match.difficulty != .Easy && match.difficulty != .Medium && match.difficulty != .Hard) ||
	   match.rules_version != RULES_VERSION || match.engine_preset_version != ENGINE_PRESET_VERSION ||
	   match.opponent_policy_version != match_contract.OPPONENT_POLICY_VERSION {
		return {}, false
	}
	game := chess.new_game()
	order_index := 0

	for ply in 0..=len(match.moves) {
		if order_index < len(match.orders) && match.orders[order_index].ply == ply {
			order := match.orders[order_index]
			if game.outcome != .Playing || game.position.turn == match.human_side ||
			   !match_contract.is_valid_opponent_order(&game.position, order) ||
			   (ply < len(match.moves) && match.moves[ply] != order.chosen) ||
			   (ply == len(match.moves) && match.draw != .Playing) {
				break
			}
			order_index += 1
		}
		if ply == len(match.moves) {
			if order_index == len(match.orders) &&
			   (match.draw == .Playing || chess.claim_draw(&game, match.draw)) &&
			   valid_social_history(match, &game) {
				return game, true
			}
			break
		}
		if !chess.play(&game, match.moves[ply]) do break
	}
	chess.destroy_game(&game)
	return {}, false
}
