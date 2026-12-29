package local_data

import "core:encoding/json"
import "core:mem"
import "core:mem/virtual"
import "core:os"
import "core:strings"
import "../chess"
import "../match_contract"

ARCHIVE_FORMAT :: "wizards-chess-profile"
ARCHIVE_VERSION :: 4
MAX_ARCHIVE_BYTES :: 16 * 1024 * 1024
MAX_JSON_DEPTH :: 7

@(private)
Archive :: struct {
	format: string,
	version: int,
	matches: Maybe([]Archive_Match),
	profile_id: u64,
	piece_names: Maybe([]string),
	piece_voices: Maybe([]string),
}

@(private)
Archive_Match :: struct {
	human_side: string,
	difficulty: string,
	draw: string,
	moves: Maybe([]string),
	rules_version, engine_preset_version, opponent_policy_version: match_contract.Policy_Version,
	opponent_seed: Maybe(u64),
	orders: Maybe([]Archive_Order),
	progression: Maybe(Progression_Setup),
	settlement: Maybe(Settlement),
	social_start: Maybe(Social_Baseline),
	social_decisions: Maybe([]Social_Decision),
}

@(private)
Archive_Order :: struct {
	ply: Maybe(int),
	candidate, chosen, response: string,
}

load_profile :: proc(path: string) -> (profile: Profile, error: Error) {
	if path == "" || strings.contains(path, "\x00") do return {}, .IO
	flags := os.File_Flags{.Read}
	when ODIN_OS != .Windows {
		flags += {.Non_Blocking}
	}
	file, open_error := os.open(path, flags)
	if open_error == .Not_Exist do return {}, .Not_Found
	if open_error != nil do return {}, .IO
	defer os.close(file)

	arena: virtual.Arena
	if virtual.arena_init_growing(&arena) != nil do return {}, .IO
	defer virtual.arena_destroy(&arena)
	scratch := virtual.arena_allocator(&arena)

	info, stat_error := os.fstat(file, scratch)
	if stat_error != nil || info.type != .Regular || info.size < 0 do return {}, .IO
	if info.size > MAX_ARCHIVE_BYTES do return {}, .Too_Large
	data, allocation_error := make([]byte, int(info.size) + 1, scratch)
	if allocation_error != nil do return {}, .IO

	// Allow a byte beyond the measured size so a growing file cannot be read as a valid prefix.
	total := 0
	for total < len(data) {
		count, read_error := os.read(file, data[total:])
		total += count
		if read_error == .EOF do break
		if read_error != nil || count == 0 do return {}, .IO
	}
	if total != int(info.size) do return {}, .IO

	document := data[:total]
	if !has_bounded_document(document) do return {}, .Invalid_Data
	payload: Archive
	if json.unmarshal(document, &payload, .JSON, scratch) != nil ||
	   payload.format != ARCHIVE_FORMAT || payload.version < 1 {
		return {}, .Invalid_Data
	}
	if payload.version > ARCHIVE_VERSION do return {}, .Unsupported_Version
	matches, has_matches := payload.matches.?
	if !has_matches do return {}, .Invalid_Data
	if payload.version >= 3 {
		names, has_names := payload.piece_names.?
		if !has_names || len(names) != ROSTER_SIZE do return {}, .Invalid_Data
		profile.id = payload.profile_id
		for name, index in names {
			if !valid_piece_name(name) {
				destroy_profile(&profile)
				return {}, .Invalid_Data
			}
			profile.piece_names[index] = strings.clone(name)
		}
	}
	if voices, supplied := payload.piece_voices.?; payload.version >= 4 && supplied {
		if len(voices) != ROSTER_SIZE {
			destroy_profile(&profile)
			return {}, .Invalid_Data
		}
		for voice, index in voices {
			switch voice {
			case "auto": profile.piece_voices[index] = .Auto
			case "low": profile.piece_voices[index] = .Low
			case "high": profile.piece_voices[index] = .High
			case:
				destroy_profile(&profile)
				return {}, .Invalid_Data
			}
		}
	}

	profile.matches = make([dynamic]Match, len(matches))
	for entry, index in matches {
		match := &profile.matches[index]
		if !decode_match(entry, payload.version, index, match) {
			destroy_profile(&profile)
			return {}, .Invalid_Data
		}
		game, valid := restore_match(match)
		if valid {
			valid = validate_settlement(profile.id, profile_rating(&profile), match, &game)
			if valid do project_settlement(&profile, index, &game)
			chess.destroy_game(&game)
		}
		if !valid {
			destroy_profile(&profile)
			return {}, .Invalid_Data
		}
	}
	refresh_roster_tactics(&profile)
	return
}

@(private)
decode_match :: proc(entry: Archive_Match, version, index: int, match: ^Match) -> bool {
	// A v1 match has only chess history. Its next order uses the initial policy and a stable local seed.
	match^ = new_match(.White, .Easy, u64(index))
	switch entry.human_side {
	case "white": match.human_side = .White
	case "black": match.human_side = .Black
	case: return false
	}
	switch entry.difficulty {
	case "easy": match.difficulty = .Easy
	case "medium": match.difficulty = .Medium
	case "hard": match.difficulty = .Hard
	case: return false
	}
	switch entry.draw {
	case "none": match.draw = .Playing
	case "threefold": match.draw = .Threefold_Repetition
	case "fifty_move": match.draw = .Fifty_Move_Rule
	case: return false
	}

	moves, has_moves := entry.moves.?
	if !has_moves do return false
	match.moves = make([dynamic]chess.Move, len(moves))
	for uci, index in moves {
		move, valid := chess.parse_uci(uci)
		if !valid do return false
		match.moves[index] = move
	}
	if version == 1 do return true

	seed, has_seed := entry.opponent_seed.?
	orders, has_orders := entry.orders.?
	if !has_seed || !has_orders || len(orders) > len(moves) + 1 do return false
	match.rules_version = entry.rules_version
	match.engine_preset_version = entry.engine_preset_version
	match.opponent_policy_version = entry.opponent_policy_version
	match.opponent_seed = seed
	match.orders = make([dynamic]match_contract.Opponent_Order, len(orders))
	for record, index in orders {
		ply, has_ply := record.ply.?
		candidate, valid_candidate := chess.parse_uci(record.candidate)
		chosen, valid_chosen := chess.parse_uci(record.chosen)
		if !has_ply || !valid_candidate || !valid_chosen do return false
		order := &match.orders[index]
		order^ = {ply = ply, candidate = candidate, chosen = chosen}
		switch record.response {
		case "accept": order.response = .Accept
		case "plead": order.response = .Plead
		case "refuse": order.response = .Refuse
		case: return false
		}
	}
	if version >= 3 {
		match.progression = entry.progression
		match.settlement = entry.settlement
	}
	if version >= 4 {
		decisions, has_decisions := entry.social_decisions.?
		if !has_decisions || len(decisions) > len(moves) do return false
		match.social_start = entry.social_start
		append(&match.social_decisions, ..decisions)
	}
	return true
}

@(private)
has_bounded_document :: proc(data: []byte) -> bool {
	// The standard JSON parser validates syntax. This pass bounds its nesting and rejects trailing values.
	if strings.contains(string(data), "\x00") do return false
	tokenizer := json.make_tokenizer(string(data), .JSON, true)
	first, first_error := json.get_token(&tokenizer)
	if first_error != nil || first.kind != .Open_Brace do return false

	depth := 1
	for depth > 0 {
		token, token_error := json.get_token(&tokenizer)
		if token_error != nil || token.kind == .EOF do return false
		#partial switch token.kind {
		case .Open_Brace, .Open_Bracket:
			depth += 1
			if depth > MAX_JSON_DEPTH do return false
		case .Close_Brace, .Close_Bracket:
			depth -= 1
		}
	}
	final, final_error := json.get_token(&tokenizer)
	return final.kind == .EOF && final_error == .EOF
}

// The app calls this only with history already validated by the local match authority.
save_profile :: proc(path: string, profile: ^Profile) -> Error {
	return write_archive(path, profile, false)
}

export_profile :: proc(path: string, profile: ^Profile) -> Error {
	rating: i32 = match_contract.INITIAL_RATING
	for &match in profile.matches {
		game, restored := restore_match(&match)
		if !restored do return .Invalid_Data
		valid := validate_settlement(profile.id, rating, &match, &game)
		chess.destroy_game(&game)
		if !valid do return .Invalid_Data
		if result, settled := match.settlement.?; settled do rating = result.rating.after
	}
	return write_archive(path, profile, true)
}

@(private)
write_archive :: proc(path: string, profile: ^Profile, export: bool) -> Error {
	if path == "" || strings.contains(path, "\x00") do return .IO

	arena: virtual.Arena
	if virtual.arena_init_growing(&arena) != nil do return .IO
	defer virtual.arena_destroy(&arena)
	scratch := virtual.arena_allocator(&arena)
	for name in profile.piece_names {
		if !valid_piece_name(name) do return .Invalid_Data
	}
	voice_ids: [ROSTER_SIZE]string
	for voice, index in profile.piece_voices {
		switch voice {
		case .Auto: voice_ids[index] = "auto"
		case .Low: voice_ids[index] = "low"
		case .High: voice_ids[index] = "high"
		}
	}

	// Bound staging allocations before serializing. Each row, move, and order uses at least these byte counts.
	byte_budget := MAX_ARCHIVE_BYTES
	for match in profile.matches {
		if byte_budget < 100 || len(match.moves) > (byte_budget - 100) / 6 do return .Too_Large
		byte_budget -= 100 + len(match.moves) * 6
		if len(match.orders) > byte_budget / 50 do return .Too_Large
		byte_budget -= len(match.orders) * 50
		if len(match.social_decisions) > byte_budget / 50 do return .Too_Large
		byte_budget -= len(match.social_decisions) * 50
	}

	rows := make([]Archive_Match, len(profile.matches), scratch)
	for &match, index in profile.matches {
		row := &rows[index]
		row.rules_version = match.rules_version
		row.engine_preset_version = match.engine_preset_version
		row.opponent_policy_version = match.opponent_policy_version
		row.opponent_seed = match.opponent_seed
		row.progression = match.progression
		row.settlement = match.settlement
		row.social_start = match.social_start
		row.social_decisions = match.social_decisions[:]
		switch match.human_side {
		case .White: row.human_side = "white"
		case .Black: row.human_side = "black"
		case: return .Invalid_Data
		}
		switch match.difficulty {
		case .Easy: row.difficulty = "easy"
		case .Medium: row.difficulty = "medium"
		case .Hard: row.difficulty = "hard"
		case: return .Invalid_Data
		}
		#partial switch match.draw {
		case .Playing: row.draw = "none"
		case .Threefold_Repetition: row.draw = "threefold"
		case .Fifty_Move_Rule: row.draw = "fifty_move"
		case: return .Invalid_Data
		}

		moves := make([]string, len(match.moves), scratch)
		uci_buffers := make([][5]byte, len(match.moves), scratch)
		for move, index in match.moves {
			uci, valid := encode_move(move, &uci_buffers[index])
			if !valid do return .Invalid_Data
			moves[index] = uci
		}
		row.moves = moves

		orders := make([]Archive_Order, len(match.orders), scratch)
		order_buffers := make([][2][5]byte, len(orders), scratch)
		for order, index in match.orders {
			candidate, valid_candidate := encode_move(order.candidate, &order_buffers[index][0])
			chosen, valid_chosen := encode_move(order.chosen, &order_buffers[index][1])
			if !valid_candidate || !valid_chosen do return .Invalid_Data
			record := &orders[index]
			record^ = {ply = order.ply, candidate = candidate, chosen = chosen}
			switch order.response {
			case .Accept: record.response = "accept"
			case .Plead: record.response = "plead"
			case .Refuse: record.response = "refuse"
			}
		}
		row.orders = orders
	}

	payload := Archive{format = ARCHIVE_FORMAT, version = ARCHIVE_VERSION, matches = rows,
		profile_id = profile.id, piece_names = profile.piece_names[:], piece_voices = voice_ids[:]}
	document, marshal_error := json.marshal(payload, allocator = scratch)
	if marshal_error != nil do return .IO
	if len(document) > MAX_ARCHIVE_BYTES do return .Too_Large
	return stage_archive(path, document, export, scratch)
}

@(private)
encode_move :: proc(move: chess.Move, buffer: ^[5]byte) -> (string, bool) {
	if !chess.is_valid_square(move.from) || !chess.is_valid_square(move.to) do return "", false
	#partial switch move.promotion {
	case .Empty, .Queen, .Rook, .Bishop, .Knight:
	case: return "", false
	}
	return chess.write_uci(move, buffer), true
}

@(private)
stage_archive :: proc(path: string, document: []byte, export: bool, scratch: mem.Allocator) -> Error {
	// The staging file shares the destination filesystem, allowing publication without a partial archive.
	directory := os.dir(path)
	if directory == "" do directory = "."
	file, create_error := os.create_temp_file(directory, ".wizards-save-*")
	if create_error != nil do return .IO
	stage := strings.clone(os.name(file), scratch)
	defer os.remove(stage)

	count, write_error := os.write(file, document)
	sync_error := os.sync(file)
	close_error := os.close(file)
	if write_error != nil || count != len(document) || sync_error != nil || close_error != nil do return .IO
	if export do return publish_new_archive(stage, path)
	return .None if os.rename(stage, path) == nil else .IO
}
