package client

import "core:os"
import "core:testing"
import "core:thread"
import "../shared/chess"
import "../shared/local_data"
import "../shared/match_contract"

@(test)
terminal_save_settles_once_and_obliviate_skips_lifetime_roster :: proc(test: ^testing.T) {
	folder, folder_error := os.make_directory_temp("", "wizards-settlement-*", context.temp_allocator)
	if !testing.expect(test, folder_error == nil) do return
	defer os.remove_all(folder)
	path, _ := os.join_path({folder, "profile.json"}, context.temp_allocator)
	bad_path, _ := os.join_path({folder, "missing", "profile.json"}, context.temp_allocator)
	export_path, _ := os.join_path({folder, "transfer.json"}, context.temp_allocator)
	app := App{profile_path = path, game = chess.new_game(), next_difficulty = .Medium}
	defer {
		release_assessment_job(&app.assessment)
		delete(app.status)
		chess.destroy_game(&app.game)
		chess.destroy_game(&app.review_game)
		local_data.destroy_profile(&app.profile)
	}

	opening := []string{"e2e4", "e7e5", "f1c4", "b8c6", "d1h5", "g8f6"}
	mate, _ := chess.parse_uci("h5f7")
	queen: local_data.Piece_Progress
	for game_index in 0..<2 {
		app.next_obliviate = game_index == 1
		start_match(&app)
		match := current_match(&app)
		match.opponent_seed = 10
		if !fixture_commits(test, &app, opening) do return
		app.next_difficulty = .Hard
		revision := match_revision(&app)
		if game_index == 0 {
			app.profile_path = bad_path
			testing.expect(test, !commit_move(&app, revision, .Human, mate))
			testing.expect_value(test, app.game.outcome, chess.Outcome.Playing)
			testing.expect(test, match.settlement == nil)
			testing.expect_value(test, local_data.profile_rating(&app.profile), i32(match_contract.INITIAL_RATING))
			before_retry, read_error := local_data.load_profile(path)
			defer local_data.destroy_profile(&before_retry)
			if !testing.expect_value(test, read_error, local_data.Error.None) do return
			testing.expect_value(test, len(before_retry.matches[0].moves), len(opening))
			testing.expect(test, before_retry.matches[0].settlement == nil)
			testing.expect_value(test, local_data.piece_trust(before_retry.roster[3]), local_data.INITIAL_TRUST)
			app.profile_path = path
		}
		if !testing.expect(test, commit_move(&app, revision, .Human, mate)) do return
		testing.expect(test, !commit_move(&app, revision, .Human, mate))
		receipt, settled := match.settlement.?
		if !testing.expect(test, settled) do return
		testing.expect_value(test, receipt.outcome, chess.Outcome.White_Mates)
		testing.expect_value(test, receipt.rating.anchor, i32(120_000))
		testing.expect_value(test, receipt.rating.score, f64(1))
		testing.expect_value(test, local_data.profile_rating(&app.profile), receipt.rating.after)
		if game_index == 0 {
			testing.expect_value(test, receipt.rating.after, i32(121_600))
			queen = app.profile.roster[3]
			testing.expect_value(test, queen.captures, 1)
			testing.expect_value(test, queen.good_moves, 1)
			testing.expect_value(test, queen.moves, 2)
			testing.expect_value(test, local_data.piece_trust(queen), 52)
			testing.expect_value(test, queen.tactic_link, local_data.Evidence_Link{0, 7})
		} else {
			testing.expect_value(test, receipt.rating.before, i32(121_600))
			testing.expect(test, receipt.rating.after > receipt.rating.before && receipt.tactic == nil)
			testing.expect_value(test, app.profile.roster[3], queen)
		}
		app.next_difficulty = .Medium
	}

	copy(app.piece_name[:], "Regent")
	save_piece_name(&app, 3)
	open_match_review(&app, queen.tactic_link.match_index, queen.tactic_link.ply)
	testing.expect_value(test, app.view, View.Review)
	testing.expect_value(test, app.review_ply, 7)
	testing.expect_value(test, app.review_game.outcome, chess.Outcome.White_Mates)
	testing.expect_value(test, app.review_game.moves[app.review_ply - 1].move, mate)
	if !testing.expect_value(test, local_data.export_profile(export_path, &app.profile), local_data.Error.None) do return
	archives := [?]string{path, export_path}
	for archive in archives {
		reopened, error := local_data.load_profile(archive)
		defer local_data.destroy_profile(&reopened)
		if !testing.expect_value(test, error, local_data.Error.None) do return
		testing.expect_value(test, reopened.id, app.profile.id)
		testing.expect_value(test, local_data.profile_rating(&reopened), local_data.profile_rating(&app.profile))
		testing.expect_value(test, reopened.roster[3], queen)
		testing.expect_value(test, reopened.piece_names[3], "Regent")
		testing.expect_value(test, len(reopened.matches), 2)
	}

	receipt := app.profile.matches[1].settlement.?
	receipt.rating.before += 1
	app.profile.matches[1].settlement = receipt
	if !testing.expect_value(test, local_data.save_profile(export_path, &app.profile), local_data.Error.None) do return
	contradictory, error := local_data.load_profile(export_path)
	defer local_data.destroy_profile(&contradictory)
	testing.expect_value(test, error, local_data.Error.Invalid_Data)
}

@(test)
checkmate_loss_records_a_verified_alternative_for_the_responsible_piece :: proc(test: ^testing.T) {
	folder, folder_error := os.make_directory_temp("", "wizards-assessment-*", context.temp_allocator)
	if !testing.expect(test, folder_error == nil) do return
	defer os.remove_all(folder)
	path, _ := os.join_path({folder, "profile.json"}, context.temp_allocator)
	bad_path, _ := os.join_path({folder, "missing", "profile.json"}, context.temp_allocator)
	pending_path, _ := os.join_path({folder, "pending.json"}, context.temp_allocator)
	new_profile_path, _ := os.join_path({folder, "new-profile.json"}, context.temp_allocator)
	app := App{profile_path = path, game = chess.new_game(), next_difficulty = .Medium}
	defer {
		release_assessment_job(&app.assessment)
		delete(app.status)
		chess.destroy_game(&app.game)
		local_data.destroy_profile(&app.profile)
	}
	start_match(&app)
	current_match(&app).opponent_seed = 10
	if !fixture_commits(test, &app, {"f2f3", "e7e5", "g2g4", "d8h4"}) do return
	result, settled := current_match(&app).settlement.?
	if !testing.expect(test, settled) do return
	testing.expect_value(test, result.rating.after, i32(118_400))
	testing.expect(test, result.assessment_pending && result.tactic == nil)
	testing.expect_value(test, app.profile.roster[14].blunders, 0)
	if !testing.expect_value(test, local_data.export_profile(pending_path, &app.profile), local_data.Error.None) do return

	saved, load_error := local_data.load_profile(path)
	if !testing.expect_value(test, load_error, local_data.Error.None) do return
	game, valid := local_data.restore_match(&saved.matches[0])
	if !testing.expect(test, valid) {
		local_data.destroy_profile(&saved)
		return
	}
	local_data.destroy_profile(&app.profile)
	app.profile = saved
	set_game(&app, game)

	app.profile_path = bad_path
	update_assessment(&app)
	if !testing.expect(test, app.assessment.worker != nil) do return
	thread.join(app.assessment.worker)
	update_assessment(&app)
	testing.expect(test, current_match(&app).settlement.?.assessment_pending && app.assessment_paused)
	testing.expect_value(test, local_data.profile_rating(&app.profile), i32(118_400))

	app.profile_path = path
	app.assessment_paused = false
	update_assessment(&app)
	if !testing.expect(test, app.assessment.worker != nil) do return
	thread.join(app.assessment.worker)
	update_assessment(&app)
	update_assessment(&app)
	testing.expect(test, app.assessment.worker == nil)
	result = current_match(&app).settlement.?
	testing.expect(test, !result.assessment_pending)
	tactic, assessed := result.tactic.?
	if !testing.expect(test, assessed) do return
	testing.expect_value(test, tactic.kind, match_contract.Assessment_Kind.Blunder)
	testing.expect_value(test, tactic.ply, 3)
	testing.expect(test, tactic.alternative != nil)
	testing.expect_value(test, result.rating.after, i32(118_400))
	pawn := app.profile.roster[14]
	testing.expect_value(test, pawn.blunders, 1)
	testing.expect_value(test, local_data.piece_trust(pawn), 47)
	testing.expect_value(test, app.profile.roster[13].blunders, 0)
	testing.expect_value(test, pawn.tactic_link, local_data.Evidence_Link{0, 3})
	reopened, error := local_data.load_profile(path)
	defer local_data.destroy_profile(&reopened)
	if !testing.expect_value(test, error, local_data.Error.None) do return
	testing.expect_value(test, reopened.roster[14], pawn)

	import_local_data(&app, pending_path)
	update_assessment(&app)
	if !testing.expect(test, app.assessment.worker != nil) do return
	thread.join(app.assessment.worker)
	new_profile: local_data.Profile
	if !testing.expect_value(test, local_data.save_profile(new_profile_path, &new_profile), local_data.Error.None) do return
	import_local_data(&app, new_profile_path)
	update_assessment(&app)
	testing.expect(test, app.assessment.worker == nil && len(app.profile.matches) == 0)
	testing.expect_value(test, local_data.profile_rating(&app.profile), i32(match_contract.INITIAL_RATING))
}

@(test)
claimed_draw_sets_one_receipt_and_preserves_roster_identity_across_colors :: proc(test: ^testing.T) {
	folder, folder_error := os.make_directory_temp("", "wizards-draw-settlement-*", context.temp_allocator)
	if !testing.expect(test, folder_error == nil) do return
	defer os.remove_all(folder)
	path, _ := os.join_path({folder, "profile.json"}, context.temp_allocator)
	app := App{profile_path = path, game = chess.new_game(), next_difficulty = .Medium}
	defer {
		delete(app.status)
		chess.destroy_game(&app.game)
		local_data.destroy_profile(&app.profile)
	}
	for side in chess.Side {
		app.next_side = side
		start_match(&app)
		current_match(&app).opponent_seed = 10
		if side == .Black {
			// The repetition exists on White's turn first. One more cycle creates a Black claim.
			if !fixture_commits(test, &app, {"g1f3", "g8f6", "f3g1", "f6g8", "g1f3", "g8f6", "f3g1", "f6g8", "g1f3"}) do return
		} else {
			if !fixture_commits(test, &app, {"g1f3", "g8f6", "f3g1", "f6g8", "g1f3", "g8f6", "f3g1", "f6g8"}) do return
		}
		revision := match_revision(&app)
		claim_local_draw(&app, revision, .Threefold_Repetition)
		claim_local_draw(&app, revision, .Threefold_Repetition)
		result, settled := current_match(&app).settlement.?
		if !testing.expect(test, settled) do return
		testing.expect_value(test, result.rating.score, f64(0.5))
		testing.expect_value(test, result.rating.before, result.rating.after)
	}
	testing.expect_value(test, app.profile.roster[6].games, 2)
	testing.expect_value(test, app.profile.roster[6].moves, 8)
	testing.expect_value(test, local_data.piece_trust(app.profile.roster[6]), local_data.INITIAL_TRUST)
}

@(private)
fixture_commits :: proc(test: ^testing.T, app: ^App, codes: []string) -> bool {
	for code in codes {
		move, parsed := chess.parse_uci(code)
		if !testing.expect(test, parsed, code) do return false
		revision := match_revision(app)
		if app.game.position.turn == app_side(app) {
			if !testing.expect(test, commit_move(app, revision, .Human, move), code) do return false
		} else {
			accept_engine_reply(app, {revision, move})
			if !testing.expect(test, commit_move(app, revision, .Engine, move), code) do return false
		}
	}
	return true
}
