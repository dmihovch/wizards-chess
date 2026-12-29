package chess

import "core:testing"

@(test)
engine_plays_legal_moves_at_each_depth :: proc(test: ^testing.T) {
	for depth in 1..=ENGINE_MAX_DEPTH {
		game := new_game()
		for _ in 0..<8 {
			move, found := engine_move(&game.position, depth)
			if !testing.expect(test, found && play(&game, move)) do break
		}
		destroy_game(&game)
	}
}

@(test)
engine_takes_checkmate_when_available :: proc(test: ^testing.T) {
	game := new_game()
	defer destroy_game(&game)
	play_codes(test, &game, {"f2f3", "e7e5", "g2g4"})
	move, found := engine_move(&game.position, 2)
	if !testing.expect(test, found && play(&game, move)) do return
	testing.expect_value(test, game.outcome, Outcome.Black_Mates)
	_, found = engine_move(&game.position, 2)
	testing.expect(test, !found)
}
