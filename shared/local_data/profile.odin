package local_data

import "../chess"
import "../match_contract"

Difficulty :: enum u8 { Easy, Medium, Hard }
RULES_VERSION :: match_contract.Policy_Version(1)
ENGINE_PRESET_VERSION :: match_contract.Policy_Version(1)

Match :: struct {
	human_side: chess.Side,
	difficulty: Difficulty,
	rules_version, engine_preset_version, opponent_policy_version: match_contract.Policy_Version,
	opponent_seed: u64,
	moves: [dynamic]chess.Move,
	// Orders are strictly increasing by ply. The final order can await its move commit.
	orders: [dynamic]match_contract.Opponent_Order,
	draw: chess.Outcome,
}

new_match :: proc(side: chess.Side, difficulty: Difficulty, seed: u64) -> Match {
	return {
		human_side = side,
		difficulty = difficulty,
		rules_version = RULES_VERSION,
		engine_preset_version = ENGINE_PRESET_VERSION,
		opponent_policy_version = match_contract.OPPONENT_POLICY_VERSION,
		opponent_seed = seed,
	}
}

pending_order :: proc(match: ^Match) -> ^match_contract.Opponent_Order {
	if len(match.orders) == 0 do return nil
	order := &match.orders[len(match.orders) - 1]
	return order if order.ply == len(match.moves) else nil
}

Profile :: struct {
	// The last entry is the active match. Earlier entries retain the local history.
	matches: [dynamic]Match,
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
	}
	delete(profile.matches)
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
			   (match.draw == .Playing || chess.claim_draw(&game, match.draw)) {
				return game, true
			}
			break
		}
		if !chess.play(&game, match.moves[ply]) do break
	}
	chess.destroy_game(&game)
	return {}, false
}
