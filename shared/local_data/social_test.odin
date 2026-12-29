package local_data

import "core:os"
import "core:path/filepath"
import "core:testing"
import "../chess"
import "../match_contract"

@(test)
committed_bargain_projects_once_and_obliviate_preserves_only_match_effects :: proc(test: ^testing.T) {
	folder, directory_error := os.make_directory_temp("", "wizards-social-*", context.temp_allocator)
	if !testing.expect_value(test, directory_error, os.Error(nil)) do return
	defer os.remove_all(folder)
	path, _ := filepath.join({folder, "profile.json"}, context.temp_allocator)
	memory_policies := [?]match_contract.Memory_Policy{.Remember, .Obliviate}
	for memory in memory_policies {
		profile := Profile{id = 48}
		defer destroy_profile(&profile)
		match := new_match(.White, .Medium, 5, memory)
		enable_match_social(&match, &profile)
		append(&profile.matches, match)
		active := &profile.matches[0]
		game := chess.new_game()
		defer chess.destroy_game(&game)
		if !social_play_codes(test, active, &game, {"a2a3", "d7d5", "h2h3", "e7e5"}) do return

		candidate, _ := chess.parse_uci("c2c4")
		offer, reported := social_offer(&profile, active, &game, candidate).?
		if !testing.expect(test, reported && offer.substitute != nil) do return
		substitute := offer.substitute.?
		testing.expect_value(test, offer.speaker, 10)
		testing.expect_value(test, len(active.social_decisions), 0)
		testing.expect_value(test, len(social_effects(active, &game)), 0)
		testing.expect(test, social_decision(active, &game, offer, .Bargain, candidate) == nil)

		initial := working_social(&profile, active, &game)
		profile.roster[offer.speaker].trust = 79
		testing.expect_value(test, working_social(&profile, active, &game).trust[offer.speaker], INITIAL_TRUST)
		profile.roster[offer.speaker].trust = nil
		chosen, decision := find_bargain_move(active, &game, offer)
		if !testing.expect(test, decision != nil) do return
		append(&active.social_decisions, decision.?)
		if !record_social_move(test, active, &game, chosen) do return
		testing.expect(test, social_decision(active, &game, offer, .Override, candidate) == nil)

		staged := working_social(&profile, active, &game)
		testing.expect_value(test, staged.trust[offer.speaker], 52)
		testing.expect_value(test, staged.trust[substitute], 48)
		testing.expect_value(test, staged.allegiance[offer.speaker][substitute], initial.allegiance[offer.speaker][substitute] + 2)
		testing.expect_value(test, staged.allegiance[substitute][offer.speaker], initial.allegiance[substitute][offer.speaker] - 3)
		testing.expect(test, staged.mood[substitute] < 0)
		testing.expect(test, has_social_stage(social_effects(active, &game), .Bargain_Committed, 5, substitute))
		testing.expect(test, !has_social_stage(social_effects(active, &game), .Substitute_Captured, 6, substitute))

		capture, available := find_social_capture(&game.position, chosen.to)
		if !testing.expect(test, available) do return
		if !record_social_move(test, active, &game, capture) do return
		testing.expect(test, has_social_stage(social_effects(active, &game), .Substitute_Captured, 6, substitute))
		testing.expect_value(test, working_social(&profile, active, &game).trust[substitute], 46)

		repetition := []string{"g1f3", "g8f6", "f3g1", "f6g8", "g1f3", "g8f6", "f3g1", "f6g8"}
		if !social_play_codes(test, active, &game, repetition) do return
		if !testing.expect(test, chess.claim_draw(&game, .Threefold_Repetition)) do return
		active.draw = .Threefold_Repetition
		active.settlement = prepare_settlement(&profile, active, &game)
		project_settlement(&profile, 0, &game)
		refresh_roster_tactics(&profile)
		profile.piece_voices[substitute] = .Low
		if !testing.expect_value(test, save_profile(path, &profile), Error.None) do return
		reopened, load_error := load_profile(path)
		defer destroy_profile(&reopened)
		if !testing.expect_value(test, load_error, Error.None) do return
		remembered := memory == .Remember
		testing.expect_value(test, reopened.piece_voices[substitute], Piece_Voice.Low)
		testing.expect_value(test, reopened.roster[substitute].losses, 1 if remembered else 0)
		testing.expect_value(test, piece_trust(reopened.roster[substitute]), 46 if remembered else 50)
		testing.expect_value(test, reopened.rating.?, i32(match_contract.INITIAL_RATING))
		expected_peer := initial.allegiance[substitute][offer.speaker] - (3 if remembered else 0)
		testing.expect_value(test, peer_allegiance(&reopened, substitute, offer.speaker), expected_peer)
		restored, valid := restore_match(&reopened.matches[0])
		defer chess.destroy_game(&restored)
		if !testing.expect(test, valid) do return
		testing.expect_value(test, working_social(&reopened, &reopened.matches[0], &restored).trust[substitute], 46)
		testing.expect_value(test, restored.outcome, chess.Outcome.Threefold_Repetition)
	}
}

@(test)
late_capture_expires_bargain_and_archive_rejects_forged_offer :: proc(test: ^testing.T) {
	profile := Profile{id = 81}
	defer destroy_profile(&profile)
	match := new_match(.White, .Medium, 5, .Remember)
	enable_match_social(&match, &profile)
	append(&profile.matches, match)
	active := &profile.matches[0]
	game := chess.new_game()
	defer chess.destroy_game(&game)
	if !social_play_codes(test, active, &game, {"a2a3", "d7d5", "h2h3", "e7e5"}) do return
	candidate, _ := chess.parse_uci("c2c4")
	offer, reported := social_offer(&profile, active, &game, candidate).?
	if !testing.expect(test, reported && offer.substitute != nil) do return
	chosen, decision := find_bargain_move(active, &game, offer)
	if !testing.expect(test, decision != nil) do return
	append(&active.social_decisions, decision.?)
	if !record_social_move(test, active, &game, chosen) do return
	if !social_play_codes(test, active, &game, {"h7h6", "g1f3"}) do return
	capture, available := find_social_capture(&game.position, chosen.to)
	if !testing.expect(test, available) do return
	if !record_social_move(test, active, &game, capture) do return
	testing.expect(test, !has_social_stage(social_effects(active, &game), .Substitute_Captured, 8, offer.substitute.?))

	active.social_decisions[0].offer.id += 1
	restored, valid := restore_match(active)
	defer chess.destroy_game(&restored)
	testing.expect(test, !valid)
}

@(test)
verified_mating_sacrifice_recovers_part_of_override_loss :: proc(test: ^testing.T) {
	profile := Profile{id = 32}
	defer destroy_profile(&profile)
	match := new_match(.White, .Medium, 0, .Remember)
	enable_match_social(&match, &profile)
	append(&profile.matches, match)
	active := &profile.matches[0]
	game := chess.new_game()
	defer chess.destroy_game(&game)

	// The final mating pattern from the 1858 Opera Game supplies a legal forced-sacrifice fixture.
	opening := []string{
		"e2e4", "e7e5", "g1f3", "d7d6", "d2d4", "c8g4", "d4e5", "g4f3",
		"d1f3", "d6e5", "f1c4", "g8f6", "f3b3", "d8e7", "b1c3", "c7c6",
		"c1g5", "b7b5", "c3b5", "c6b5", "c4b5", "b8d7", "e1c1", "a8d8",
		"d1d7", "d8d7", "h1d1", "e7e6", "b5d7", "f6d7",
	}
	if !social_play_codes(test, active, &game, opening) do return
	candidate, _ := chess.parse_uci("b3b8")
	offer, reported := social_offer(&profile, active, &game, candidate).?
	if !testing.expect(test, reported) do return
	decision, allowed := social_decision(active, &game, offer, .Override, candidate).?
	if !testing.expect(test, allowed) do return
	append(&active.social_decisions, decision)
	if !record_social_move(test, active, &game, candidate) do return
	testing.expect_value(test, working_social(&profile, active, &game).trust[offer.speaker], 47)
	if !social_play_codes(test, active, &game, {"d7b8", "d1d8"}) do return
	testing.expect_value(test, game.outcome, chess.Outcome.White_Mates)
	events := social_effects(active, &game)
	testing.expect(test, has_social_stage(events, .Override_Committed, 31, offer.speaker))
	testing.expect(test, has_social_stage(events, .Override_Recovery, 33, offer.speaker))
	active.settlement = prepare_settlement(&profile, active, &game)
	project_settlement(&profile, 0, &game)
	refresh_roster_tactics(&profile)
	testing.expect_value(test, piece_trust(profile.roster[offer.speaker]), 48)
	testing.expect_value(test, profile.roster[offer.speaker].good_moves, 0)
	testing.expect_value(test, profile.roster[offer.speaker].social_link, Evidence_Link{0, 33})
}

@(private)
social_play_codes :: proc(test: ^testing.T, match: ^Match, game: ^chess.Game, codes: []string) -> bool {
	for code in codes {
		move, parsed := chess.parse_uci(code)
		if !testing.expect(test, parsed, code) || !record_social_move(test, match, game, move) do return false
	}
	return true
}

@(private)
record_social_move :: proc(test: ^testing.T, match: ^Match, game: ^chess.Game, move: chess.Move) -> bool {
	buffer: [5]byte
	if !testing.expect(test, chess.play(game, move), chess.write_uci(move, &buffer)) do return false
	append(&match.moves, move)
	return true
}

@(private)
find_bargain_move :: proc(match: ^Match, game: ^chess.Game, offer: Social_Offer) -> (chess.Move, Maybe(Social_Decision)) {
	cursor: chess.Move_Cursor
	for move, found := chess.next_legal_move(&game.position, &cursor); found;
	    move, found = chess.next_legal_move(&game.position, &cursor) {
		if decision, valid := social_decision(match, game, offer, .Bargain, move).?; valid do return move, decision
	}
	return {}, nil
}

@(private)
find_social_capture :: proc(position: ^chess.Position, target: chess.Square) -> (chess.Move, bool) {
	cursor: chess.Move_Cursor
	for move, found := chess.next_legal_move(position, &cursor); found;
	    move, found = chess.next_legal_move(position, &cursor) {
		if chess.capture_square(position, move) == target do return move, true
	}
	return {}, false
}

@(private)
has_social_stage :: proc(events: []Social_Effect, stage: match_contract.Effect_Stage, ply, piece: int) -> bool {
	for event in events {
		if event.stage == stage && event.cause_ply == ply && event.roster_index == piece && event.peer_subject == nil {
			return true
		}
	}
	return false
}
