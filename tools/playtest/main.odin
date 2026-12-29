package main

import "core:fmt"
import "core:os"
import "../../shared/chess"
import "../../shared/local_data"
import "../../shared/match_contract"

Scenario :: enum { Bargain, Pending_Refusal, Mate, Pinned_Pawn, Override_Recovery }

Fixture :: struct {
	filename: string,
	scenario: Scenario,
	side: chess.Side,
	difficulty: local_data.Difficulty,
	seed: u64,
	memory: match_contract.Memory_Policy,
	opening: []string,
}

main :: proc() {
	if len(os.args) != 2 {
		fmt.eprintln("Usage: odin run tools/playtest -- <existing-output-directory>")
		os.exit(2)
	}
	directory := os.args[1]
	info, directory_error := os.stat(directory, context.temp_allocator)
	if directory_error != nil || info.type != .Directory {
		fmt.eprintf("Choose an existing output directory. Could not open %s.\n", directory)
		os.exit(2)
	}

	scholars_mate := []string{"e2e4", "e7e5", "f1c4", "b8c6", "d1h5", "g8f6"}
	// The 1858 Opera Game supplies the final forced-mate position.
	mating_sacrifice := []string{
		"e2e4", "e7e5", "g1f3", "d7d6", "d2d4", "c8g4", "d4e5", "g4f3",
		"d1f3", "d6e5", "f1c4", "g8f6", "f3b3", "d8e7", "b1c3", "c7c6",
		"c1g5", "b7b5", "c3b5", "c6b5", "c4b5", "b8d7", "e1c1", "a8d8",
		"d1d7", "d8d7", "h1d1", "e7e6", "b5d7", "f6d7",
	}
	fixtures := [?]Fixture{
		{"bargain.json", .Bargain, .White, .Easy, 0, .Remember, {"a2a3", "d7d5", "h2h3", "e7e5"}},
		{"pending-refusal.json", .Pending_Refusal, .Black, .Easy, 34, .Remember, nil},
		{"mate-remember.json", .Mate, .White, .Medium, 0, .Remember, scholars_mate},
		{"mate-obliviate.json", .Mate, .White, .Medium, 0, .Obliviate, scholars_mate},
		{"pinned-pawn.json", .Pinned_Pawn, .Black, .Easy, 0, .Remember, {"e2e4", "e7e5", "g1f3", "d7d6", "f1b5", "c7c6", "h2h3"}},
		{"override-recovery.json", .Override_Recovery, .White, .Easy, 0, .Remember, mating_sacrifice},
	}
	if !export_fixtures(directory, fixtures[:]) do os.exit(1)
}

export_fixtures :: proc(directory: string, fixtures: []Fixture) -> bool {
	paths := make([]string, len(fixtures), context.temp_allocator)
	profiles := make([]local_data.Profile, len(fixtures), context.temp_allocator)
	defer for &profile in profiles do local_data.destroy_profile(&profile)

	// Preflight every file before exporting so an existing fixture leaves the directory unchanged.
	for fixture, index in fixtures {
		path, path_error := os.join_path({directory, fixture.filename}, context.temp_allocator)
		if path_error != nil {
			fmt.eprintf("Could not build the path for %s (%v).\n", fixture.filename, path_error)
			return false
		}
		_, status := os.lstat(path, context.temp_allocator)
		if status == nil {
			fmt.eprintf("%s already exists. Choose a folder without existing fixtures.\n", path)
			return false
		}
		if status != .Not_Exist {
			fmt.eprintf("Could not check %s (%v).\n", path, status)
			return false
		}
		paths[index] = path
		profile := &profiles[index]
		profile.id = u64(index) + 1
		if !prepare_fixture(profile, fixture) {
			fmt.eprintf("The scripted position no longer matches %s.\n", fixture.filename)
			return false
		}
	}
	for path, index in paths {
		if error := local_data.export_profile(path, &profiles[index]); error != .None {
			fmt.eprintf("Could not export %s (%v).\n", path, error)
			return false
		}
		fmt.println(path)
	}
	return true
}

prepare_fixture :: proc(profile: ^local_data.Profile, fixture: Fixture) -> bool {
	match := local_data.new_match(fixture.side, fixture.difficulty, fixture.seed, fixture.memory)
	local_data.enable_match_social(&match, profile)
	append(&profile.matches, match)
	active := &profile.matches[0]
	game := chess.new_game()
	defer chess.destroy_game(&game)

	for notation in fixture.opening {
		move, parsed := chess.parse_uci(notation)
		if !parsed || !chess.play(&game, move) do return false
		append(&active.moves, move)
	}
	if game.outcome != .Playing do return false
	if fixture.scenario != .Pending_Refusal && game.position.turn != fixture.side do return false

	switch fixture.scenario {
	case .Bargain: return has_bargain_with_capture(profile, active, &game)
	case .Pending_Refusal:
		candidate, _ := chess.parse_uci("e2e4")
		replacement, _ := chess.parse_uci("g1h3")
		order := match_contract.resolve_opponent_order(&game.position, candidate, active.opponent_seed, len(game.moves))
		if order.response != .Refuse || order.chosen != replacement do return false
		append(&active.orders, order)
		return true
	case .Mate:
		finish, _ := chess.parse_uci("h5f7")
		return chess.play(&game, finish) && game.outcome == .White_Mates
	case .Pinned_Pawn:
		pinned, _ := chess.parse_uci("c6c5")
		capture, _ := chess.parse_uci("c6b5")
		return chess.is_pseudo_legal(&game.position, pinned) && !chess.is_legal(&game.position, pinned) &&
			chess.is_legal(&game.position, capture)
	case .Override_Recovery: return has_override_recovery(profile, active, &game)
	}
	return false
}

has_bargain_with_capture :: proc(profile: ^local_data.Profile, match: ^local_data.Match, game: ^chess.Game) -> bool {
	candidate, _ := chess.parse_uci("c2c4")
	substitute, _ := chess.parse_uci("f2f4")
	capture, _ := chess.parse_uci("e5f4")
	offer, found := local_data.social_offer(profile, match, game, candidate).?
	if !found || local_data.social_decision(match, game, offer, .Bargain, substitute) == nil do return false
	if !chess.play(game, substitute) do return false
	reply, found_reply := chess.engine_move(&game.position, int(match.difficulty) + 1)
	if !found_reply do return false
	order := match_contract.resolve_opponent_order(&game.position, reply, match.opponent_seed, len(game.moves))
	return order.chosen == capture && order.response == .Accept
}

has_override_recovery :: proc(profile: ^local_data.Profile, match: ^local_data.Match, game: ^chess.Game) -> bool {
	sacrifice, _ := chess.parse_uci("b3b8")
	capture, _ := chess.parse_uci("d7b8")
	finish, _ := chess.parse_uci("d1d8")
	offer, found := local_data.social_offer(profile, match, game, sacrifice).?
	if !found do return false
	decision, allowed := local_data.social_decision(match, game, offer, .Override, sacrifice).?
	if !allowed || !chess.play(game, sacrifice) do return false
	cursor: chess.Move_Cursor
	reply, found_reply := chess.next_legal_move(&game.position, &cursor)
	_, has_alternative := chess.next_legal_move(&game.position, &cursor)
	if !found_reply || reply != capture || has_alternative || !chess.play(game, reply) || !chess.play(game, finish) {
		return false
	}
	append(&match.social_decisions, decision)
	defer pop(&match.social_decisions)
	for effect in local_data.social_effects(match, game) {
		if effect.stage == .Override_Recovery && effect.roster_index == offer.speaker && effect.delta == 1 do return true
	}
	return false
}
