package client

import "core:os"
import "core:strings"
import "core:testing"
import "core:thread"
import "../shared/chess"
import "../shared/local_data"
import "../shared/match_contract"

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
	commit_move(&app, match_revision(&app), .Human, white)
	revision := match_revision(&app)
	accept_engine_reply(&app, {revision, black})
	order := local_data.pending_order(current_match(&app))
	if !testing.expect(test, order != nil) do return
	played_black := order.chosen
	commit_move(&app, revision, .Engine, played_black)
	if !testing.expect_value(test, len(app.game.moves), 2) do return
	if !testing.expect_value(test, local_data.export_profile(archive, &app.profile), local_data.Error.None) do return

	app.profile_path = destination
	app.next_difficulty = .Easy
	start_match(&app)
	commit_move(&app, match_revision(&app), .Human, white)
	import_local_data(&app, archive)
	if !testing.expect_value(test, len(app.game.moves), 2) do return
	testing.expect_value(test, app.game.moves[1].move, played_black)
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
	commit_move(&app, match_revision(&app), .Human, move)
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
	app := App{profile_path = path, game = chess.new_game(), next_side = .Black, next_difficulty = .Easy, captions_hidden = true}
	defer {
		release_engine_job(&app.engine)
		delete(app.status)
		chess.destroy_game(&app.game)
		local_data.destroy_profile(&app.profile)
	}

	start_match(&app)
	old_revision := match_revision(&app)
	update_engine(&app, 0)
	if !testing.expect(test, app.engine.worker != nil) do return
	thread.join(app.engine.worker)
	update_engine(&app, 0)
	testing.expect_value(test, len(app.game.moves), 0)
	update_engine(&app, 0)
	testing.expect_value(test, len(app.game.moves), 1)
	testing.expect_value(test, app.game.position.turn, chess.Side.Black)

	start_match(&app)
	update_engine(&app, 0)
	if !testing.expect(test, app.engine.worker != nil) do return
	app.next_side = .White
	start_match(&app)
	thread.join(app.engine.worker)
	update_engine(&app, 0)
	testing.expect_value(test, len(app.game.moves), 0)
	testing.expect_value(test, len(current_match(&app).moves), 0)
	testing.expect_value(test, app.game.position.turn, chess.Side.White)
	legal, _ := chess.parse_uci("e2e4")
	testing.expect(test, !commit_move(&app, old_revision, .Human, legal))
	testing.expect(test, !commit_move(&app, match_revision(&app), .Engine, legal))
}

@(test)
refusal_replays_the_same_commit_after_restart_or_caption_skip :: proc(test: ^testing.T) {
	folder, folder_error := os.make_directory_temp("", "wizards-refusal-test-*", context.temp_allocator)
	if !testing.expect(test, folder_error == nil) do return
	defer os.remove_all(folder)
	path, _ := os.join_path({folder, "profile.json"}, context.temp_allocator)
	pending_path, _ := os.join_path({folder, "pending.json"}, context.temp_allocator)
	app := App{profile_path = path, game = chess.new_game(), next_side = .Black, next_difficulty = .Medium}
	defer {
		delete(app.status)
		chess.destroy_game(&app.game)
		local_data.destroy_profile(&app.profile)
	}
	start_match(&app)
	current_match(&app).opponent_seed = 34
	candidate, _ := chess.parse_uci("e2e4")
	accept_engine_reply(&app, {match_revision(&app), candidate})
	if !testing.expect(test, len(current_match(&app).orders) == 1) do return
	order := current_match(&app).orders[0]
	testing.expect_value(test, order.response, match_contract.Opponent_Response.Refuse)
	testing.expect(test, order.chosen != candidate)
	testing.expect(test, !commit_move(&app, match_revision(&app), .Engine, candidate))
	testing.expect_value(test, app.opponent_exchange.count, 5)
	testing.expect(test, strings.contains(string(cstring(&app.opponent_exchange.lines[2][0])), "after the battle"))
	update_engine(&app, CAPTION_SECONDS * 2)
	testing.expect_value(test, len(app.game.moves), 0)
	if !testing.expect_value(test, local_data.export_profile(pending_path, &app.profile), local_data.Error.None) do return

	for playback in 0..<5 {
		saved, error := local_data.load_profile(pending_path)
		if !testing.expect_value(test, error, local_data.Error.None) do return
		game, valid := local_data.restore_match(&saved.matches[0])
		if !testing.expect(test, valid) {
			local_data.destroy_profile(&saved)
			return
		}
		local_data.destroy_profile(&app.profile)
		app.profile = saved
		set_game(&app, game)
		app.captions_hidden = playback == 2 || playback == 3
		app.voice.muted = playback == 1
		app.voice.profile = .Cloud if playback == 4 else .Local
		app.voice.speech.device_ready = playback >= 3
		app.voice.speech.render = proc(job: ^Speech_Job) {} if playback >= 3 else nil
		if playback != 2 {
			update_engine(&app, 0)
			testing.expect_value(test, app.opponent_exchange.count, 5)
			testing.expect_value(test, len(app.game.moves), 0)
		}
		duration := opponent_exchange_duration(&app.opponent_exchange)
		if playback == 0 {
			app.profile_path, _ = os.join_path({folder, "missing", "profile.json"}, context.temp_allocator)
			update_engine(&app, duration)
			testing.expect(test, app.engine_paused)
			testing.expect_value(test, len(app.game.moves), 0)
			testing.expect(test, local_data.pending_order(current_match(&app)) != nil)
			app.profile_path = path
			app.engine_paused = false
		}
		if playback == 1 do app.opponent_exchange.elapsed = duration
		update_engine(&app, duration if playback == 0 || playback >= 3 else 0)
		if !testing.expect_value(test, len(app.game.moves), 1) do return
		testing.expect_value(test, app.game.moves[0].move, order.chosen)
		testing.expect_value(test, current_match(&app).orders[0], order)
		testing.expect(test, local_data.pending_order(current_match(&app)) == nil)
	}
}

@(test)
engine_retries_without_changing_the_board_after_an_invalid_reply :: proc(test: ^testing.T) {
	folder, folder_error := os.make_directory_temp("", "wizards-bad-engine-test-*", context.temp_allocator)
	if !testing.expect(test, folder_error == nil) do return
	defer os.remove_all(folder)
	path, _ := os.join_path({folder, "profile.json"}, context.temp_allocator)
	app := App{profile_path = path, game = chess.new_game(), next_side = .Black, captions_hidden = true}
	defer {
		release_engine_job(&app.engine)
		delete(app.status)
		chess.destroy_game(&app.game)
		local_data.destroy_profile(&app.profile)
	}

	start_match(&app)
	app.engine_search = proc(request: ^Engine_Request) -> Engine_Reply {
		candidate, _ := chess.parse_uci("e2e5")
		return {request.revision, candidate}
	}
	update_engine(&app, 0)
	if !testing.expect(test, app.engine.worker != nil) do return
	thread.join(app.engine.worker)
	update_engine(&app, 0)
	testing.expect(test, app.engine_paused)
	testing.expect_value(test, app.game.outcome, chess.Outcome.Playing)
	testing.expect_value(test, len(app.game.moves), 0)
	testing.expect_value(test, len(current_match(&app).orders), 0)

	app.engine_paused = false
	app.engine_search = nil
	update_engine(&app, 0)
	if !testing.expect(test, app.engine.worker != nil) do return
	thread.join(app.engine.worker)
	update_engine(&app, 0)
	update_engine(&app, 0)
	testing.expect_value(test, len(app.game.moves), 1)
}

@(test)
built_in_engine_finishes_games_with_two_locked_presets :: proc(test: ^testing.T) {
	folder, folder_error := os.make_directory_temp("", "wizards-engine-match-test-*", context.temp_allocator)
	if !testing.expect(test, folder_error == nil) do return
	defer os.remove_all(folder)
	path, _ := os.join_path({folder, "profile.json"}, context.temp_allocator)
	app := App{profile_path = path, game = chess.new_game(), captions_hidden = true}
	defer {
		release_engine_job(&app.engine)
		delete(app.status)
		chess.destroy_game(&app.game)
		local_data.destroy_profile(&app.profile)
	}
	difficulties := [?]local_data.Difficulty{.Easy, .Hard}
	for difficulty in difficulties {
		app.next_difficulty = difficulty
		start_match(&app)
		current_match(&app).opponent_seed = 6
		for _ in 0..<600 {
			if app.game.outcome != .Playing do break
			if app.game.position.turn == app_side(&app) {
				move, found := chess.engine_move(&app.game.position, 2)
				if !testing.expect(test, found && commit_move(&app, match_revision(&app), .Human, move)) do return
			} else {
				app.animation.elapsed = app.animation.duration
				update_engine(&app, 0)
				if !testing.expect(test, app.engine.worker != nil) do return
				thread.join(app.engine.worker)
				update_engine(&app, 0)
				update_engine(&app, 0)
				if !testing.expect_value(test, app.game.position.turn, app_side(&app)) do return
			}
		}
		if !testing.expect(test, app.game.outcome != .Playing) do return
		replay, valid := local_data.restore_match(current_match(&app))
		defer chess.destroy_game(&replay)
		testing.expect(test, valid)
		testing.expect_value(test, replay.outcome, app.game.outcome)
		testing.expect_value(test, current_match(&app).difficulty, difficulty)
	}
}

@(test)
opens_an_existing_local_profile_folder :: proc(test: ^testing.T) {
	folder, folder_error := os.make_directory_temp("", "wizards-reopen-folder-*", context.temp_allocator)
	if !testing.expect(test, folder_error == nil) do return
	defer os.remove_all(folder)

	first_path, first_lock := open_local_profile(folder)
	defer delete(first_path)
	if !testing.expect(test, first_lock != nil) do return
	if !testing.expect(test, os.close(first_lock) == nil) do return

	reopened_path, reopened_lock := open_local_profile(folder)
	defer delete(reopened_path)
	if !testing.expect(test, reopened_lock != nil) do return
	defer os.close(reopened_lock)
	testing.expect_value(test, reopened_path, first_path)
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
