package local_data

import "../chess"

Difficulty :: enum u8 { Easy, Medium, Hard }

Match :: struct {
	human_side: chess.Side,
	difficulty: Difficulty,
	moves: [dynamic]chess.Move,
	draw: chess.Outcome,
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
	for &match in profile.matches do delete(match.moves)
	delete(profile.matches)
	profile^ = {}
}

restore_match :: proc(match: ^Match) -> (chess.Game, bool) {
	if (match.human_side != .White && match.human_side != .Black) ||
	   (match.difficulty != .Easy && match.difficulty != .Medium && match.difficulty != .Hard) {
		return {}, false
	}
	game := chess.new_game()

	for move in match.moves {
		if !chess.play(&game, move) {
			chess.destroy_game(&game)
			return {}, false
		}
	}
	if match.draw != .Playing && !chess.claim_draw(&game, match.draw) {
		chess.destroy_game(&game)
		return {}, false
	}
	return game, true
}
