package client

import "core:os"
import "core:testing"
import "../shared/chess"
import "../shared/local_data"
import "../shared/match_contract"

@(test)
confirmed_social_order_is_atomic_and_bound_to_the_match_revision :: proc(test: ^testing.T) {
	folder, folder_error := os.make_directory_temp("", "wizards-confirm-offer-*", context.temp_allocator)
	if !testing.expect(test, folder_error == nil) do return
	defer os.remove_all(folder)
	path, _ := os.join_path({folder, "profile.json"}, context.temp_allocator)
	bad_path, _ := os.join_path({folder, "missing", "profile.json"}, context.temp_allocator)
	app := App{profile_path = path, game = chess.new_game(), next_difficulty = .Medium}
	defer {
		delete(app.status)
		chess.destroy_game(&app.game)
		local_data.destroy_profile(&app.profile)
	}
	start_match(&app)
	match := current_match(&app)
	match.opponent_seed = 5
	if !fixture_commits(test, &app, {"a2a3", "d7d5", "h2h3", "e7e5"}) do return

	candidate, _ := chess.parse_uci("c2c4")
	select_square(&app, candidate.from)
	select_square(&app, candidate.to)
	preview, staged := app.human.preview.?
	if !testing.expect(test, staged && preview.offer != nil) do return
	offer := preview.offer.?
	testing.expect_value(test, len(app.game.moves), 4)
	testing.expect_value(test, len(match.social_decisions), 0)

	app.profile_path = bad_path
	confirm_human_preview(&app, preview)
	testing.expect_value(test, len(app.game.moves), 4)
	testing.expect_value(test, len(match.social_decisions), 0)
	testing.expect(test, app.human.preview != nil)

	app.profile_path = path
	confirm_human_preview(&app, preview)
	testing.expect_value(test, len(app.game.moves), 5)
	if !testing.expect_value(test, len(match.social_decisions), 1) do return
	testing.expect_value(test, match.social_decisions[0].kind, match_contract.Decision_Kind.Override)
	testing.expect_value(test, app.human.working.trust[offer.speaker], local_data.INITIAL_TRUST - 3)
	testing.expect_value(test, local_data.piece_trust(app.profile.roster[offer.speaker]), local_data.INITIAL_TRUST)

	loaded, error := local_data.load_profile(path)
	defer local_data.destroy_profile(&loaded)
	if !testing.expect_value(test, error, local_data.Error.None) do return
	testing.expect_value(test, len(loaded.matches[0].social_decisions), 1)
	start_match(&app)
	testing.expect(test, app.human.preview == nil)
	confirm_human_preview(&app, preview)
	testing.expect_value(test, len(app.game.moves), 0)
	testing.expect_value(test, len(current_match(&app).social_decisions), 0)
}
