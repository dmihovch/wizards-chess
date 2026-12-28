package server

import "../shared/chess"
import "../shared/protocol"

restore_game :: proc(match: protocol.Match) -> (chess.Game, bool) {
	game := chess.new_game()
	for code in match.moves {
		move, parsed := chess.parse_uci(code)
		if !parsed || !chess.play(&game, move) {
			chess.destroy_game(&game)
			return {}, false
		}
	}
	if match.draw != "" && !chess.claim_draw(&game, draw_reason(match.draw)) {
		chess.destroy_game(&game)
		return {}, false
	}
	return game, true
}

draw_reason :: proc(reason: string) -> chess.Outcome {
	switch reason {
	case "threefold": return .Threefold_Repetition
	case "fifty_move": return .Fifty_Move_Rule
	case: return .Playing
	}
}

valid_username :: proc(username: string) -> bool {
	if len(username) < 3 || len(username) > 24 do return false
	for character in username {
		if !(('a' <= character && character <= 'z') ||
		     ('0' <= character && character <= '9') || character == '_') {
							return false
						}
	}
	return true
}

handle_command :: proc(repository: Repository, command: protocol.Command) -> protocol.Response {
	if command.action == "fixture_sign_in" {
		if !valid_username(command.username) do return {error = "Use 3 to 24 lowercase letters, digits, or underscores."}
		token := fixture_session(repository, command.username)
		if token == "" do return {error = "Could not create a test session."}
		return {session = token}
	}
	username := session_user(repository, command.session)
	if username == "" do return {error = "Sign in again."}
	if command.action == "create" {
		match, ok := create_match(repository, username)
		if !ok do return {error = "Could not create a match."}
		return {match = match}
	}
	match, found := load_match(repository, command.match_id)
	if !found do return {error = "Match unavailable."}
	if command.action == "join" && match.black == "" && username != match.white {
		if !claim_seat(repository, match, username) do return {error = "The seat changed. Join again."}
		match.black = username
		match.revision += 1
		return {match = match}
	}
	if username != match.white && username != match.black do return {error = "Match unavailable."}
	if command.action == "get" || command.action == "join" do return {match = match}
	if command.action != "move" && command.action != "draw" do return {error = "Unknown command."}
	if command.revision != match.revision do return {error = "The match changed.", match = match}
	if match.black == "" do return {error = "Wait for the other player.", match = match}

	game, restored := restore_game(match)
	if !restored do return {error = "Could not restore this match."}
	defer chess.destroy_game(&game)
	mover := match.white if game.position.turn == .White else match.black
	if mover != username do return {error = "It is the other player's turn.", match = match}
	if command.action == "draw" {
		if !chess.claim_draw(&game, draw_reason(command.draw)) do return {error = "That draw is unavailable.", match = match}
		match.draw = command.draw
	} else {
		move, parsed := chess.parse_uci(command.move)
		if !parsed || !chess.play(&game, move) do return {error = "That move is illegal.", match = match}
		moves := make([]string, len(match.moves) + 1, context.temp_allocator)
		copy(moves, match.moves)
		moves[len(moves) - 1] = command.move
		match.moves = moves
	}
	if !save_match(repository, match) do return {error = "Could not save the move. Refresh the match."}
	match.revision += 1
	return {match = match}
}
