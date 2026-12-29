package match_contract

import "core:testing"
import "../chess"

@(test)
seeded_orders_exercise_all_responses :: proc(test: ^testing.T) {
	position := chess.starting_position()
	candidate, _ := chess.parse_uci("e2e4")
	alternative, _ := chess.parse_uci("g1h3")
	fixtures := [?]struct {
		seed: u64,
		response: Opponent_Response,
		chosen: chess.Move,
	}{
		{2, .Accept, candidate},
		{0, .Plead, candidate},
		{6, .Refuse, candidate},
		{34, .Refuse, alternative},
	}
	for fixture in fixtures {
		order := resolve_opponent_order(&position, candidate, fixture.seed, 0)
		testing.expect_value(test, order, Opponent_Order{0, candidate, fixture.chosen, fixture.response})
		testing.expect(test, is_valid_opponent_order(&position, order))
	}
}

@(test)
refusal_with_one_legal_move_insists :: proc(test: ^testing.T) {
	position := chess.Position{turn = .Black, en_passant = chess.NO_SQUARE}
	black_king, _ := chess.parse_square("a8")
	white_king, _ := chess.parse_square("c6")
	white_rook, _ := chess.parse_square("a1")
	position.board[black_king] = {.King, .Black}
	position.board[white_king] = {.King, .White}
	position.board[white_rook] = {.Rook, .White}
	candidate, _ := chess.parse_uci("a8b8")
	cursor: chess.Move_Cursor
	first, has_first := chess.next_legal_move(&position, &cursor)
	_, has_second := chess.next_legal_move(&position, &cursor)
	if !testing.expect(test, has_first && first == candidate && !has_second) do return
	order := resolve_opponent_order(&position, candidate, 34, 0)
	testing.expect_value(test, order, Opponent_Order{0, candidate, candidate, .Refuse})
}

@(test)
opponent_identity_survives_castling_and_promotion :: proc(test: ^testing.T) {
	fixture := starting_fixture()
	defer chess.destroy_game(&fixture.game)
	fixture_moves(test, &fixture, {"a2a4", "b7b5", "a4b5", "a7a6", "b5a6", "c7c6", "a6a7", "c6c5", "a7b8n"})
	origins := piece_origins(fixture.game.moves[:])
	a2, _ := chess.parse_square("a2")
	b8, _ := chess.parse_square("b8")
	b7, _ := chess.parse_square("b7")
	testing.expect_value(test, origins[b8], a2)
	testing.expect_value(test, origins[b7], chess.NO_SQUARE)

	castling := starting_fixture()
	defer chess.destroy_game(&castling.game)
	fixture_moves(test, &castling, {"g1f3", "g8f6", "e2e3", "e7e6", "f1e2", "f8e7", "e1g1"})
	origins = piece_origins(castling.game.moves[:])
	h1, _ := chess.parse_square("h1")
	f1, _ := chess.parse_square("f1")
	testing.expect_value(test, origins[f1], h1)
	testing.expect_value(test, origins[h1], chess.NO_SQUARE)
}
