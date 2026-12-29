package main

import "core:fmt"
import "core:math/rand"
import "../../shared/chess"
import "../../shared/match_contract"

OPENING_COUNT :: 12
OPENING_PLIES :: 4
MAX_PLIES :: 600
OPENING_SEED_STRIDE :: 4099
SIDE_SEED_STRIDE :: 8191

Trial :: struct {
	stronger_wins, weaker_wins, draws, unfinished: int,
	orders, refusals, replacements: int,
}

main :: proc() {
	policies := [2]bool{false, true}
	for policy_enabled in policies {
		for lower_depth in 1..<(chess.ENGINE_MAX_DEPTH) {
			trial: Trial
			for opening_seed in 1..=OPENING_COUNT {
				opening := sample_opening(u64(opening_seed))
				for stronger_side in chess.Side {
					play_trial(&trial, opening, opening_seed, lower_depth, stronger_side, policy_enabled)
				}
			}
			fmt.printf("Policy %s, depth %d versus %d: %d stronger wins, %d weaker wins, %d draws, %d unfinished; %d refusals and %d replacements in %d orders\n",
				"v1" if policy_enabled else "disabled", lower_depth + 1, lower_depth, trial.stronger_wins,
				trial.weaker_wins, trial.draws, trial.unfinished, trial.refusals, trial.replacements, trial.orders)
		}
	}
}

sample_opening :: proc(seed: u64) -> [OPENING_PLIES]chess.Move {
	random_state := rand.create_u64(seed)
	random := rand.default_random_generator(&random_state)
	game := chess.new_game()
	defer chess.destroy_game(&game)
	opening: [OPENING_PLIES]chess.Move
	for &entry in opening {
		legal: [dynamic]chess.Move
		cursor: chess.Move_Cursor
		for move, found := chess.next_legal_move(&game.position, &cursor); found; move, found = chess.next_legal_move(&game.position, &cursor) {
			append(&legal, move)
		}
		entry = legal[rand.int_max(len(legal), random)]
		delete(legal)
		assert(chess.play(&game, entry))
	}
	return opening
}

play_trial :: proc(trial: ^Trial, opening: [OPENING_PLIES]chess.Move, opening_seed, lower_depth: int,
                   stronger_side: chess.Side, policy_enabled: bool) {
	game := chess.new_game()
	defer chess.destroy_game(&game)
	for move in opening do assert(chess.play(&game, move))
	for _ in len(opening)..<MAX_PLIES {
		if game.outcome != .Playing do break
		turn := game.position.turn
		depth := lower_depth + int(turn == stronger_side)
		move, found := chess.engine_move(&game.position, depth)
		assert(found)
		if policy_enabled {
			seed := OPENING_SEED_STRIDE * u64(opening_seed) + SIDE_SEED_STRIDE * u64(turn)
			order := match_contract.resolve_opponent_order(&game.position, move, seed, len(game.moves))
			trial.orders += 1
			trial.refusals += int(order.response == .Refuse)
			trial.replacements += int(order.chosen != move)
			move = order.chosen
		}
		assert(chess.play(&game, move))
	}
	#partial switch game.outcome {
	case .Playing:
		trial.unfinished += 1
	case .White_Mates, .Black_Mates:
		winner := chess.Side.White if game.outcome == .White_Mates else .Black
		if winner == stronger_side {
			trial.stronger_wins += 1
		} else {
			trial.weaker_wins += 1
		}
	case:
		trial.draws += 1
	}
}
