package server

import "core:testing"
import "sqlite"
import "../shared/protocol"

@(test)
authoritative_match_commands :: proc(test: ^testing.T) {
	repository, ok := open_repository(":memory:")
	if !testing.expect(test, ok) do return
	defer sqlite.close(repository.database)

	white := handle_command(repository, {action = "fixture_sign_in", username = "fixture_white"}).session
	black := handle_command(repository, {action = "fixture_sign_in", username = "fixture_black"}).session
	other := handle_command(repository, {action = "fixture_sign_in", username = "fixture_other"}).session
	testing.expect(test, white != "" && black != "" && other != "")
	match := handle_command(repository, {action = "create", session = white}).match
	testing.expect(test, match.id != "")
	join := handle_command(repository, {action = "join", session = black, match_id = match.id})
	testing.expect_value(test, join.match.black, "fixture_black")
	testing.expect_value(test, join.match.revision, 2)
	block := handle_command(repository, {action = "join", session = other, match_id = match.id})
	testing.expect(test, block.error != "")

	command := protocol.Command{action = "move", session = white, match_id = match.id, revision = 2, move = "e2e5"}
	testing.expect_value(test, handle_command(repository, command).error, "That move is illegal.")
	command.move = "e2e4"
	moved := handle_command(repository, command)
	testing.expect_value(test, moved.match.revision, 3)
	testing.expect_value(test, handle_command(repository, command).error, "The match changed.")
	command.revision = 3
	testing.expect_value(test, handle_command(repository, command).error, "It is the other player's turn.")
	saved := handle_command(repository, {action = "get", session = black, match_id = match.id})
	if testing.expect_value(test, len(saved.match.moves), 1) {
		testing.expect_value(test, saved.match.moves[0], "e2e4")
	}
}

@(test)
legacy_schema_is_rejected :: proc(test: ^testing.T) {
	repository, ok := open_repository(":memory:")
	if !testing.expect(test, ok) do return
	defer sqlite.close(repository.database)
	testing.expect_value(test, sqlite.exec(repository.database, "PRAGMA application_id = 0", nil, nil, nil), sqlite.OK)
	testing.expect(test, !is_development_database(repository.database))
}
