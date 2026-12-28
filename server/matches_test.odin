package server

import "core:testing"
import "core:os"
import "core:strings"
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
match_reconnects_after_reopening_database :: proc(test: ^testing.T) {
	folder, folder_error := os.make_directory_temp("", "wizards-reconnect-*", context.temp_allocator)
	if !testing.expect(test, folder_error == nil) do return
	defer os.remove_all(folder)
	filename, path_error := os.join_path({folder, "match.sqlite"}, context.temp_allocator)
	if !testing.expect(test, path_error == nil) do return
	path := strings.clone_to_cstring(filename, context.temp_allocator)

	saved_id: string
	original_session: string
	{
		repository, opened := open_repository(path)
		if !testing.expect(test, opened) do return
		defer sqlite.close(repository.database)

		white := handle_command(repository, {action = "fixture_sign_in", username = "fixture_white"}).session
		original_session = handle_command(repository, {action = "fixture_sign_in", username = "fixture_black"}).session
		saved_id = handle_command(repository, {action = "create", session = white}).match.id
		joined := handle_command(repository, {action = "join", session = original_session, match_id = saved_id})
		committed := handle_command(repository, {
			action = "move", session = white, match_id = saved_id, revision = joined.match.revision, move = "e2e4",
		})
		if !testing.expect_value(test, committed.match.revision, 3) do return
	}

	repository, reopened := open_repository(path)
	if !testing.expect(test, reopened) do return
	defer sqlite.close(repository.database)
	restored_session := handle_command(repository, {action = "fixture_sign_in", username = "fixture_black"}).session
	if !testing.expect(test, restored_session != "" && restored_session != original_session) do return
	reconnected := handle_command(repository, {action = "join", session = restored_session, match_id = saved_id})
	testing.expect_value(test, reconnected.match.white, "fixture_white")
	testing.expect_value(test, reconnected.match.black, "fixture_black")
	testing.expect_value(test, reconnected.match.revision, 3)
	if testing.expect_value(test, len(reconnected.match.moves), 1) {
		testing.expect_value(test, reconnected.match.moves[0], "e2e4")
	}
	continued := handle_command(repository, {
		action = "move", session = restored_session, match_id = saved_id, revision = reconnected.match.revision, move = "e7e5",
	})
	if testing.expect_value(test, len(continued.match.moves), 2) {
		testing.expect_value(test, continued.match.moves[1], "e7e5")
	}
	testing.expect_value(test, continued.match.revision, 4)
}

@(test)
legacy_schema_is_rejected :: proc(test: ^testing.T) {
	repository, ok := open_repository(":memory:")
	if !testing.expect(test, ok) do return
	defer sqlite.close(repository.database)
	testing.expect_value(test, sqlite.exec(repository.database, "PRAGMA application_id = 0", nil, nil, nil), sqlite.OK)
	testing.expect(test, !is_development_database(repository.database))
}
