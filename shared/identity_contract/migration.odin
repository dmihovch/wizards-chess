package identity_contract

import "../chess"

LEGACY_GO_SCHEMA_VERSION :: 1

Source_Key :: distinct string
Match_ID :: distinct string

Legacy_Source :: struct {
	key: Source_Key,
	environment: Environment,
	schema_version: u16,
}

Account_Allocation :: struct {
	source_key: Source_Key,
	username: string,
	player: Player_ID,
}

Account_Index :: struct {
	source: Legacy_Source,
	players: map[string]Player_ID,
}

Legacy_Identity :: struct {
	provider, subject, username: string,
}

Legacy_Match :: struct {
	id: Match_ID,
	white_username, black_username: string,
	revision: u64,
	created_at_unix: i64,
	moves: []string,
	draw_claim: string,
}

Match_Projection :: struct {
	source: Legacy_Source,
	id: Match_ID,
	white_player, black_player: Player_ID,
	revision: u64,
	created_at_unix: i64,
	moves: []string,
	legacy_draw_claim: string,
	draw: string,
	position: chess.Position,
	outcome: chess.Outcome,
}

Migration_Status :: enum u8 {
	OK,
	Unsupported_Source,
	Invalid_Account,
	Account_Collision,
	Missing_Account,
	Invalid_Identity,
	Identity_Collision,
	Invalid_Match,
	Invalid_Move_History,
	Invalid_Draw_Claim,
}

// The caller persists IDs before projecting rows. The same persisted allocations
// identify the same accounts after retries and handle collisions without renaming.
index_allocations :: proc(
	source: Legacy_Source,
	allocations: []Account_Allocation,
	allocator := context.allocator,
) -> (index: Account_Index, status: Migration_Status) {
	if !is_supported_source(source) do return {}, .Unsupported_Source

	players := make(map[string]Player_ID, allocator)
	defer if status != .OK do delete(players)

	assigned := make(map[Player_ID]string, allocator)
	defer delete(assigned)
	for allocation in allocations {
		if allocation.source_key != source.key || !is_opaque_id(allocation.username) ||
		   !is_opaque_id(string(allocation.player)) {
			return {}, .Invalid_Account
		}
		player := players[allocation.username]
		username := assigned[allocation.player]
		if (player != "" && player != allocation.player) ||
		   (username != "" && username != allocation.username) {
			return {}, .Account_Collision
		}
		players[allocation.username] = allocation.player
		assigned[allocation.player] = allocation.username
	}
	return {source, players}, .OK
}

index_historical_identities :: proc(
	source: Legacy_Source,
	rows: []Legacy_Identity,
	accounts: Account_Index,
	allocator := context.allocator,
) -> (bindings: map[Identity_Key]Player_ID, status: Migration_Status) {
	if !is_supported_source(source) || accounts.source != source do return nil, .Unsupported_Source

	owners := make(map[Identity_Key]Player_ID, allocator)
	defer if status != .OK do delete(owners)

	for row in rows {
		key := Identity_Key{subject = row.subject}
		switch row.provider {
		case "google": key.provider = .Google
		case "github": key.provider = .GitHub
		case: return nil, .Invalid_Identity
		}
		if !is_valid_identity_key(key) do return nil, .Invalid_Identity

		player := accounts.players[row.username]
		if player == "" do return nil, .Missing_Account
		existing_player := owners[key]
		if existing_player != "" && existing_player != player do return nil, .Identity_Collision
		owners[key] = player
	}
	return owners, .OK
}

project_match :: proc(
	source: Legacy_Source,
	row: Legacy_Match,
	accounts: Account_Index,
) -> (Match_Projection, Migration_Status) {
	if !is_supported_source(source) || accounts.source != source do return {}, .Unsupported_Source
	if !is_opaque_id(string(row.id)) || row.revision == 0 ||
	   (row.black_username == "" && (len(row.moves) != 0 || row.draw_claim != "")) {
		return {}, .Invalid_Match
	}

	white_player := accounts.players[row.white_username]
	black_player := accounts.players[row.black_username]
	if white_player == "" || (row.black_username != "" && black_player == "") {
		return {}, .Missing_Account
	}
	if white_player == black_player do return {}, .Invalid_Match

	game := chess.new_game()
	defer chess.destroy_game(&game)
	for uci in row.moves {
		move, parsed := chess.parse_uci(uci)
		if !parsed || !chess.play(&game, move) do return {}, .Invalid_Move_History
	}

	draw: string
	switch row.draw_claim {
	case "":
	case "ThreefoldRepetition":
		if !chess.claim_draw(&game, .Threefold_Repetition) do return {}, .Invalid_Draw_Claim
		draw = "threefold"
	case "FiftyMoveRule":
		if !chess.claim_draw(&game, .Fifty_Move_Rule) do return {}, .Invalid_Draw_Claim
		draw = "fifty_move"
	case: return {}, .Invalid_Draw_Claim
	}

	return {
		source = source,
		id = row.id,
		white_player = white_player,
		black_player = black_player,
		revision = row.revision,
		created_at_unix = row.created_at_unix,
		moves = row.moves,
		legacy_draw_claim = row.draw_claim,
		draw = draw,
		position = game.position,
		outcome = game.outcome,
	}, .OK
}

@(private)
is_supported_source :: proc(source: Legacy_Source) -> bool {
	return source.schema_version == LEGACY_GO_SCHEMA_VERSION &&
	       is_known_environment(source.environment) && is_opaque_id(string(source.key))
}
