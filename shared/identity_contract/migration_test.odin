package identity_contract

import "core:testing"
import "../chess"

LEGACY_FIXTURE :: Legacy_Source{"legacy_release", .Release, LEGACY_GO_SCHEMA_VERSION}

@(test)
migration_preserves_identity_values_and_detects_collisions :: proc(test: ^testing.T) {
	allocations := []Account_Allocation{
		{LEGACY_FIXTURE.key, "raven", "player_a"},
		{LEGACY_FIXTURE.key, "rook", "player_b"},
		{LEGACY_FIXTURE.key, "raven", "player_a"},
	}
	accounts, status := index_allocations(LEGACY_FIXTURE, allocations)
	defer delete(accounts.players)
	testing.expect_value(test, status, Migration_Status.OK)

	rows := []Legacy_Identity{{"google", "CaseSensitive", "raven"}, {"github", "42", "rook"}}
	bindings, identity_status := index_historical_identities(LEGACY_FIXTURE, rows, accounts)
	defer delete(bindings)
	testing.expect_value(test, identity_status, Migration_Status.OK)
	testing.expect_value(test, bindings[{.Google, "CaseSensitive"}], Player_ID("player_a"))
	testing.expect_value(test, bindings[{.GitHub, "42"}], Player_ID("player_b"))
	testing.expect_value(test, bindings[{.Google, "casesensitive"}], Player_ID(""))

	_, status = index_allocations(LEGACY_FIXTURE, {
		{LEGACY_FIXTURE.key, "raven", "player_a"},
		{LEGACY_FIXTURE.key, "rook", "player_a"},
	})
	testing.expect_value(test, status, Migration_Status.Account_Collision)
	_, status = index_historical_identities(LEGACY_FIXTURE, {
		{"google", "CaseSensitive", "raven"},
		{"google", "CaseSensitive", "rook"},
	}, accounts)
	testing.expect_value(test, status, Migration_Status.Identity_Collision)
	_, status = index_historical_identities(LEGACY_FIXTURE, {{"github", "42", "missing"}}, accounts)
	testing.expect_value(test, status, Migration_Status.Missing_Account)
	_, status = index_historical_identities(LEGACY_FIXTURE, {{"steam", "42", "raven"}}, accounts)
	testing.expect_value(test, status, Migration_Status.Invalid_Identity)
}

@(test)
migration_replays_and_preserves_match_seats_and_history :: proc(test: ^testing.T) {
	accounts, status := index_allocations(LEGACY_FIXTURE, {
		{LEGACY_FIXTURE.key, "raven", "player_a"},
		{LEGACY_FIXTURE.key, "rook", "player_b"},
	})
	defer delete(accounts.players)
	testing.expect_value(test, status, Migration_Status.OK)
	open := Legacy_Match{
		id = "invite_open", white_username = "raven", revision = 1, created_at_unix = 1730051200,
	}
	projection, match_status := project_match(LEGACY_FIXTURE, open, accounts)
	testing.expect_value(test, match_status, Migration_Status.OK)
	testing.expect_value(test, projection.id, open.id)
	testing.expect_value(test, projection.revision, open.revision)
	testing.expect_value(test, projection.white_player, Player_ID("player_a"))
	testing.expect_value(test, projection.black_player, Player_ID(""))
	testing.expect_value(test, projection.outcome, chess.Outcome.Playing)

	played := Legacy_Match{
		id = "invite_played", white_username = "raven", black_username = "rook",
		revision = 4, created_at_unix = 1730051201, moves = []string{"e2e4", "e7e5"},
	}
	projection, match_status = project_match(LEGACY_FIXTURE, played, accounts)
	testing.expect_value(test, match_status, Migration_Status.OK)
	testing.expect_value(test, projection.id, played.id)
	testing.expect_value(test, projection.revision, played.revision)
	testing.expect_value(test, projection.created_at_unix, played.created_at_unix)
	testing.expect_value(test, projection.white_player, Player_ID("player_a"))
	testing.expect_value(test, projection.black_player, Player_ID("player_b"))
	testing.expect_value(test, projection.moves[0], "e2e4")
	testing.expect_value(test, projection.moves[1], "e7e5")
	testing.expect_value(test, projection.position.board[chess.square_at(4, 3)], chess.Piece{.Pawn, .White})
	testing.expect_value(test, projection.position.board[chess.square_at(4, 4)], chess.Piece{.Pawn, .Black})

	unmapped := played
	unmapped.black_username = "missing"
	_, match_status = project_match(LEGACY_FIXTURE, unmapped, accounts)
	testing.expect_value(test, match_status, Migration_Status.Missing_Account)
	illegal := played
	illegal.moves = []string{"e2e5"}
	_, match_status = project_match(LEGACY_FIXTURE, illegal, accounts)
	testing.expect_value(test, match_status, Migration_Status.Invalid_Move_History)
	incorrect_schema := LEGACY_FIXTURE
	incorrect_schema.schema_version = 99
	_, match_status = project_match(incorrect_schema, played, accounts)
	testing.expect_value(test, match_status, Migration_Status.Unsupported_Source)
	incorrect_environment := LEGACY_FIXTURE
	incorrect_environment.environment = .Development
	_, match_status = project_match(incorrect_environment, played, accounts)
	testing.expect_value(test, match_status, Migration_Status.Unsupported_Source)
}

@(test)
migration_normalizes_only_replayable_legacy_draw_claims :: proc(test: ^testing.T) {
	accounts, status := index_allocations(LEGACY_FIXTURE, {
		{LEGACY_FIXTURE.key, "raven", "player_a"},
		{LEGACY_FIXTURE.key, "rook", "player_b"},
	})
	defer delete(accounts.players)
	testing.expect_value(test, status, Migration_Status.OK)

	drawn := Legacy_Match{
		id = "invite_draw", white_username = "raven", black_username = "rook",
		revision = 11, created_at_unix = 1730051203,
		moves = []string{"g1f3", "g8f6", "f3g1", "f6g8", "g1f3", "g8f6", "f3g1", "f6g8"},
		draw_claim = "ThreefoldRepetition",
	}
	projection, match_status := project_match(LEGACY_FIXTURE, drawn, accounts)
	testing.expect_value(test, match_status, Migration_Status.OK)
	testing.expect_value(test, projection.legacy_draw_claim, "ThreefoldRepetition")
	testing.expect_value(test, projection.draw, "threefold")
	testing.expect_value(test, projection.outcome, chess.Outcome.Threefold_Repetition)
	testing.expect_value(test, projection.revision, drawn.revision)
	drawn.draw_claim = "FiftyMoveRule"
	_, match_status = project_match(LEGACY_FIXTURE, drawn, accounts)
	testing.expect_value(test, match_status, Migration_Status.Invalid_Draw_Claim)

	// The knights stay on their own halves for 100 plies without captures or fivefold repetition.
	drawn.moves = []string{
		"g1f3", "b8a6", "b1c3", "a6b8", "f3d4", "g8f6", "c3a4", "f6g8", "d4b3", "g8f6",
		"a4c3", "f6h5", "c3b1", "b8a6", "b1c3", "a6c5", "c3a4", "c5a6", "a4c3", "a6b8",
		"c3e4", "b8c6", "b3d4", "c6a5", "d4f3", "a5c6", "f3h4", "c6e5", "e4g3", "e5g6",
		"h4f3", "g6e5", "f3d4", "e5g6", "d4f3", "g6e5", "f3d4", "h5f6", "d4f3", "f6g8",
		"f3h4", "e5g6", "g3e4", "g8h6", "e4c3", "h6g8", "c3a4", "g8f6", "h4f3", "f6h5",
		"a4c3", "h5f6", "c3b1", "f6d5", "f3g1", "d5b6", "g1h3", "g6e5", "h3g1", "e5g6",
		"g1h3", "b6d5", "b1c3", "d5b6", "c3e4", "g6e5", "e4g3", "e5c6", "h3f4", "c6e5",
		"g3e4", "e5g6", "e4c3", "b6d5", "f4d3", "g6e5", "d3b4", "d5b6", "c3e4", "b6d5",
		"b4d3", "d5f6", "e4c3", "e5c6", "c3a4", "c6e5", "d3b4", "f6d5", "a4c3", "e5g6",
		"b4d3", "d5b6", "d3b4", "b6d5", "c3e4", "g6e5", "b4d3", "d5b6", "e4c3", "e5c6",
	}
	drawn.revision = 103
	projection, match_status = project_match(LEGACY_FIXTURE, drawn, accounts)
	testing.expect_value(test, match_status, Migration_Status.OK)
	testing.expect_value(test, projection.legacy_draw_claim, "FiftyMoveRule")
	testing.expect_value(test, projection.draw, "fifty_move")
	testing.expect_value(test, projection.outcome, chess.Outcome.Fifty_Move_Rule)
}
