package client

import "core:os"
import "core:strings"
import "core:testing"
import "core:thread"
import "../shared/chess"
import "../shared/local_data"

@(test)
reopens_exported_game_and_preserves_destination_backup :: proc(test: ^testing.T) {
	folder, folder_error := os.make_directory_temp("", "wizards-transfer-test-*", context.temp_allocator)
	if !testing.expect(test, folder_error == nil) do return
	defer os.remove_all(folder)
	source, _ := os.join_path({folder, "source.json"}, context.temp_allocator)
	archive, _ := os.join_path({folder, "transfer.json"}, context.temp_allocator)
	destination, _ := os.join_path({folder, "destination.json"}, context.temp_allocator)
	app := App{profile_path = source, game = chess.new_game(), next_difficulty = .Hard}
	defer {
		delete(app.status)
		chess.destroy_game(&app.game)
		local_data.destroy_profile(&app.profile)
	}
	start_match(&app)
	white, parsed_white := chess.parse_uci("e2e4")
	black, parsed_black := chess.parse_uci("c7c5")
	if !testing.expect(test, parsed_white && parsed_black) do return
	commit_move(&app, .White, white)
	commit_move(&app, .Black, black)
	if !testing.expect_value(test, len(app.game.moves), 2) do return
	if !testing.expect_value(test, local_data.export_profile(archive, &app.profile), local_data.Error.None) do return

	app.profile_path = destination
	app.next_difficulty = .Easy
	start_match(&app)
	commit_move(&app, .White, white)
	import_local_data(&app, archive)
	if !testing.expect_value(test, len(app.game.moves), 2) do return
	testing.expect_value(test, app.game.moves[1].move, black)
	testing.expect_value(test, current_match(&app).difficulty, local_data.Difficulty.Hard)

	saved, load_error := local_data.load_profile(destination)
	defer local_data.destroy_profile(&saved)
	if !testing.expect_value(test, load_error, local_data.Error.None) do return
	testing.expect_value(test, len(saved.matches[0].moves), 2)
	entries, directory_error := os.read_all_directory_by_path(folder, context.temp_allocator)
	if !testing.expect(test, directory_error == nil) do return
	found_backup := false
	for entry in entries {
		if !strings.has_prefix(entry.name, "profile-before-import-") do continue
		path, _ := os.join_path({folder, entry.name}, context.temp_allocator)
		backup, error := local_data.load_profile(path)
		defer local_data.destroy_profile(&backup)
		if !testing.expect_value(test, error, local_data.Error.None) do return
		found_backup = true
		testing.expect_value(test, len(backup.matches), 2)
		testing.expect_value(test, backup.matches[1].difficulty, local_data.Difficulty.Easy)
		testing.expect_value(test, len(backup.matches[1].moves), 1)
	}
	testing.expect(test, found_backup)

	if !testing.expect(test, os.write_entire_file(archive, "corrupt file") == nil) do return
	import_local_data(&app, archive)
	testing.expect_value(test, len(app.game.moves), 2)
	reopened, reopened_error := local_data.load_profile(destination)
	defer local_data.destroy_profile(&reopened)
	if testing.expect_value(test, reopened_error, local_data.Error.None) {
		testing.expect_value(test, len(reopened.matches[0].moves), 2)
	}
}

@(test)
failed_save_rolls_back_the_move :: proc(test: ^testing.T) {
	folder, folder_error := os.make_directory_temp("", "wizards-save-failure-*", context.temp_allocator)
	if !testing.expect(test, folder_error == nil) do return
	defer os.remove_all(folder)
	path, _ := os.join_path({folder, "profile.json"}, context.temp_allocator)
	app := App{profile_path = path, game = chess.new_game(), next_difficulty = .Easy}
	defer {
		delete(app.status)
		chess.destroy_game(&app.game)
		local_data.destroy_profile(&app.profile)
	}
	start_match(&app)
	if !testing.expect(test, current_match(&app) != nil) do return
	app.profile_path, _ = os.join_path({folder, "missing", "save.json"}, context.temp_allocator)
	move, parsed := chess.parse_uci("e2e4")
	if !testing.expect(test, parsed) do return
	commit_move(&app, .White, move)
	testing.expect_value(test, len(app.game.moves), 0)
	testing.expect_value(test, len(current_match(&app).moves), 0)
	testing.expect_value(test, app.game.position.turn, chess.Side.White)
	disk, error := local_data.load_profile(path)
	defer local_data.destroy_profile(&disk)
	if testing.expect_value(test, error, local_data.Error.None) {
		testing.expect_value(test, len(disk.matches[0].moves), 0)
	}
}

@(test)
engine_opens_for_black_and_rejects_an_old_search :: proc(test: ^testing.T) {
	folder, folder_error := os.make_directory_temp("", "wizards-engine-turn-test-*", context.temp_allocator)
	if !testing.expect(test, folder_error == nil) do return
	defer os.remove_all(folder)
	path, _ := os.join_path({folder, "profile.json"}, context.temp_allocator)
	app := App{profile_path = path, game = chess.new_game(), next_side = .Black, next_difficulty = .Easy}
	defer {
		if app.engine.worker != nil do thread.destroy(app.engine.worker)
		delete(app.status)
		chess.destroy_game(&app.game)
		local_data.destroy_profile(&app.profile)
	}

	start_match(&app)
	update_engine(&app)
	if !testing.expect(test, app.engine.worker != nil) do return
	thread.join(app.engine.worker)
	update_engine(&app)
	testing.expect_value(test, len(app.game.moves), 1)
	testing.expect_value(test, app.game.position.turn, chess.Side.Black)

	start_match(&app)
	update_engine(&app)
	if !testing.expect(test, app.engine.worker != nil) do return
	app.next_side = .White
	start_match(&app)
	thread.join(app.engine.worker)
	update_engine(&app)
	testing.expect_value(test, len(app.game.moves), 0)
	testing.expect_value(test, len(current_match(&app).moves), 0)
	testing.expect_value(test, app.game.position.turn, chess.Side.White)
}

@(test)
local_profile_lock_blocks_a_second_writer :: proc(test: ^testing.T) {
	folder, folder_error := os.make_directory_temp("", "wizards-profile-lock-test-*", context.temp_allocator)
	if !testing.expect(test, folder_error == nil) do return
	defer os.remove_all(folder)
	path, _ := os.join_path({folder, "profile.lock"}, context.temp_allocator)
	first, first_error := os.open(path, {.Read, .Write, .Create})
	if !testing.expect(test, first_error == nil) do return
	defer os.close(first)
	if !testing.expect(test, lock_profile_file(first)) do return

	second, second_error := os.open(path, {.Read, .Write})
	if !testing.expect(test, second_error == nil) do return
	defer os.close(second)
	testing.expect(test, !lock_profile_file(second))
	close_error := os.close(first)
	first = nil
	if !testing.expect(test, close_error == nil) do return
	testing.expect(test, lock_profile_file(second))
}
