package local_data

import "core:os"
import "core:path/filepath"
import "core:testing"
import "../chess"
import "../match_contract"

@(test)
portable_archive_restores_all_matches :: proc(test: ^testing.T) {
	directory, directory_error := os.make_directory_temp("", "wizards-archive-test-*", context.temp_allocator)
	if !testing.expect(test, directory_error == nil) do return
	defer os.remove_all(directory)
	save_path, _ := filepath.join({directory, "profile.json"}, context.temp_allocator)
	export_path, _ := filepath.join({directory, "copy.json"}, context.temp_allocator)

	profile: Profile
	defer destroy_profile(&profile)
	append(&profile.matches, test_match(.White, .Easy, {
		"g1f3", "g8f6", "f3g1", "f6g8", "g1f3", "g8f6", "f3g1", "f6g8",
	}, .Threefold_Repetition))
	append(&profile.matches, test_match(.Black, .Hard, {"e2e4", "c7c5", "g1f3"}))

	testing.expect_value(test, save_profile(save_path, &profile), Error.None)
	testing.expect_value(test, export_profile(export_path, &profile), Error.None)
	restored, import_error := load_profile(export_path)
	defer destroy_profile(&restored)
	if !testing.expect_value(test, import_error, Error.None) do return
	if !testing.expect_value(test, len(restored.matches), 2) do return

	previous, previous_ok := restore_match(&restored.matches[0])
	defer chess.destroy_game(&previous)
	testing.expect(test, previous_ok)
	testing.expect_value(test, previous.outcome, chess.Outcome.Threefold_Repetition)
	testing.expect_value(test, restored.matches[0].difficulty, Difficulty.Easy)

	active, active_ok := restore_match(&restored.matches[1])
	defer chess.destroy_game(&active)
	testing.expect(test, active_ok)
	testing.expect_value(test, restored.matches[1].human_side, chess.Side.Black)
	testing.expect_value(test, restored.matches[1].difficulty, Difficulty.Hard)
	testing.expect_value(test, active.position.turn, chess.Side.Black)
	testing.expect_value(test, len(active.moves), 3)
	knight_square, _ := chess.parse_square("f3")
	testing.expect_value(test, active.position.board[knight_square], chess.Piece{.Knight, .White})
}

@(test)
invalid_or_newer_archives_are_rejected :: proc(test: ^testing.T) {
	directory, directory_error := os.make_directory_temp("", "wizards-invalid-archive-*", context.temp_allocator)
	if !testing.expect(test, directory_error == nil) do return
	defer os.remove_all(directory)
	path, _ := filepath.join({directory, "import.json"}, context.temp_allocator)

	empty: Profile
	testing.expect_value(test, save_profile(path, &empty), Error.None)
	reopened, load_error := load_profile(path)
	defer destroy_profile(&reopened)
	testing.expect_value(test, load_error, Error.None)
	testing.expect_value(test, len(reopened.matches), 0)

	rejected := [?]string{
		`{"format":"wizards-chess-profile","version":1,"matches":[]} {"trailing":true}`,
		`{"format":"wizards-chess-profile","version":1,"matches":[[[[[[]]]]]]}`,
		`{"format":"wizards-chess-profile","version":1}`,
		`{"format":"wizards-chess-profile","version":1,"matches":null}`,
		`{"format":"wizards-chess-profile","version":1,"matches":[{"human_side":"white","difficulty":"easy","draw":"none"}]}`,
		`{"format":"wizards-chess-profile","version":1,"matches":[{"human_side":"purple","difficulty":"easy","draw":"none","moves":[]}]}`,
		`{"format":"wizards-chess-profile","version":1,"matches":[{"human_side":"white","difficulty":"novice","draw":"none","moves":[]}]}`,
		`{"format":"wizards-chess-profile","version":1,"matches":[{"human_side":"white","difficulty":"easy","draw":"none","moves":["e2e5"]}]}`,
		`{"format":"wizards-chess-profile","version":1,"matches":[{"human_side":"white","difficulty":"easy","draw":"threefold","moves":[]}]}`,
		`{"format":"wizards-chess-profile","version":1,"matches":[{"human_side":"white","difficulty":"easy","draw":"none","moves":["f2f3","e7e5","g2g4","d8h4","e2e4"]}]}`,
	}
	for sample in rejected {
		testing.expect(test, os.write_entire_file(path, sample) == nil)
		profile, error := load_profile(path)
		testing.expect(test, error == .Invalid_Data, sample)
		destroy_profile(&profile)
	}
	testing.expect(test, os.write_entire_file(path, `{"format":"wizards-chess-profile","version":3,"matches":[]}`) == nil)
	newer, version_error := load_profile(path)
	defer destroy_profile(&newer)
	testing.expect_value(test, version_error, Error.Unsupported_Version)

	file, open_error := os.open(path, {.Write})
	if !testing.expect(test, open_error == nil) do return
	testing.expect(test, os.truncate(file, MAX_ARCHIVE_BYTES + 1) == nil)
	testing.expect(test, os.close(file) == nil)
	oversized, size_error := load_profile(path)
	defer destroy_profile(&oversized)
	testing.expect_value(test, size_error, Error.Too_Large)
}

@(test)
export_refuses_to_overwrite_an_existing_archive :: proc(test: ^testing.T) {
	directory, directory_error := os.make_directory_temp("", "wizards-export-test-*", context.temp_allocator)
	if !testing.expect(test, directory_error == nil) do return
	defer os.remove_all(directory)
	path, _ := filepath.join({directory, "archive.json"}, context.temp_allocator)

	profile: Profile
	defer destroy_profile(&profile)
	append(&profile.matches, test_match(.White, .Easy, {"e2e4"}))
	if !testing.expect_value(test, export_profile(path, &profile), Error.None) do return
	profile.matches[0].difficulty = .Hard
	testing.expect_value(test, export_profile(path, &profile), Error.Already_Exists)

	original, error := load_profile(path)
	defer destroy_profile(&original)
	if !testing.expect_value(test, error, Error.None) do return
	if !testing.expect_value(test, len(original.matches), 1) do return
	testing.expect_value(test, original.matches[0].difficulty, Difficulty.Easy)
	testing.expect_value(test, len(original.matches[0].moves), 1)
}

@(test)
legacy_profile_loads_and_round_trips_with_versioned_orders :: proc(test: ^testing.T) {
	directory, directory_error := os.make_directory_temp("", "wizards-legacy-archive-*", context.temp_allocator)
	if !testing.expect(test, directory_error == nil) do return
	defer os.remove_all(directory)
	path, _ := filepath.join({directory, "profile.json"}, context.temp_allocator)
	legacy := `{"format":"wizards-chess-profile","version":1,"matches":[{"human_side":"white","difficulty":"medium","draw":"none","moves":["e2e4"]}]}`
	if !testing.expect(test, os.write_entire_file(path, legacy) == nil) do return
	profile, error := load_profile(path)
	defer destroy_profile(&profile)
	if !testing.expect_value(test, error, Error.None) do return
	match := &profile.matches[0]
	testing.expect_value(test, len(match.moves), 1)
	testing.expect_value(test, len(match.orders), 0)
	testing.expect_value(test, match.engine_preset_version, ENGINE_PRESET_VERSION)
	match.opponent_seed = max(u64)
	candidate, _ := chess.parse_uci("e7e5")
	replacement, _ := chess.parse_uci("c7c5")
	order := match_contract.Opponent_Order{1, candidate, replacement, .Refuse}
	append(&match.orders, order)
	if !testing.expect_value(test, save_profile(path, &profile), Error.None) do return
	reopened, reopen_error := load_profile(path)
	defer destroy_profile(&reopened)
	if !testing.expect_value(test, reopen_error, Error.None) do return
	restored := &reopened.matches[0]
	testing.expect_value(test, restored.opponent_seed, max(u64))
	pending := pending_order(restored)
	if testing.expect(test, pending != nil) do testing.expect_value(test, pending^, order)

	// A legal but different committed move still contradicts the recorded order.
	append(&match.moves, candidate)
	testing.expect_value(test, save_profile(path, &profile), Error.None)
	rejected, reject_error := load_profile(path)
	defer destroy_profile(&rejected)
	testing.expect_value(test, reject_error, Error.Invalid_Data)
}

@(private)
test_match :: proc(side: chess.Side, difficulty: Difficulty, history: []string,
                   draw: chess.Outcome = .Playing) -> Match {
	match := new_match(side, difficulty, 0)
	match.draw = draw
	for code in history {
		move, valid := chess.parse_uci(code)
		assert(valid)
		append(&match.moves, move)
	}
	return match
}
