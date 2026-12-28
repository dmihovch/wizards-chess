package chess

import "core:testing"

@(test)
opening_perft :: proc(test: ^testing.T) {
	position := starting_position()
	testing.expect_value(test, perft(&position, 1), 20)
	testing.expect_value(test, perft(&position, 2), 400)
	testing.expect_value(test, perft(&position, 3), 8902)
}

perft :: proc(position: ^Position, depth: int) -> int {
	if depth == 0 do return 1
	count := 0
	for piece, origin in position.board {
		if piece.kind == .Empty || piece.side != position.turn do continue
		for destination in 0..<64 {
			promotion := piece.kind == .Pawn && rank_of(Square(destination)) == home_rank(opponent(piece.side))
			kinds := [?]Kind{.Empty, .Queen, .Rook, .Bishop, .Knight}
			for kind in kinds {
				if promotion == (kind == .Empty) do continue
				move := Move{Square(origin), Square(destination), kind}
				if !is_legal(position, move) do continue
				next := position^
				apply_unchecked(&next, move)
				count += perft(&next, depth - 1)
			}
		}
	}
	return count
}

@(test)
check_keeps_pseudo_legal_previews :: proc(test: ^testing.T) {
	game := new_game()
	defer destroy_game(&game)
	play_codes(test, &game, {"e2e4", "f7f6", "d2d4", "a7a6", "d1h5"})
	testing.expect_value(test, game.outcome, Outcome.Playing)
	testing.expect(test, is_in_check(&game.position, .Black))
	move, parsed := parse_uci("a6a5")
	testing.expect(test, parsed)
	testing.expect(test, is_pseudo_legal(&game.position, move))
	testing.expect(test, !is_legal(&game.position, move))
	testing.expect(test, !play(&game, move))
	testing.expect_value(test, game.position.turn, Side.Black)
	play_codes(test, &game, {"g7g6"})
	testing.expect(test, !is_in_check(&game.position, .Black))
}

@(test)
special_moves_and_results :: proc(test: ^testing.T) {
	castle := new_game()
	defer destroy_game(&castle)
	play_codes(test, &castle, {"e2e4", "e7e5", "g1f3", "g8f6", "f1e2", "f8e7", "e1g1"})
	testing.expect_value(test, castle.position.board[square_at(5, 0)].kind, Kind.Rook)

	capture := new_game()
	defer destroy_game(&capture)
	play_codes(test, &capture, {"e2e4", "a7a6", "e4e5", "d7d5", "e5d6"})
	testing.expect_value(test, capture.moves[4].captured_at, square_at(3, 4))
	testing.expect_value(test, capture.moves[4].captured.kind, Kind.Pawn)

	mate := new_game()
	defer destroy_game(&mate)
	play_codes(test, &mate, {"f2f3", "e7e5", "g2g4", "d8h4"})
	testing.expect_value(test, mate.outcome, Outcome.Black_Mates)

	draw := new_game()
	defer destroy_game(&draw)
	for _ in 0..<2 do play_codes(test, &draw, {"g1f3", "g8f6", "f3g1", "f6g8"})
	testing.expect(test, claim_draw(&draw, .Threefold_Repetition))
}

@(test)
pinned_en_passant_is_a_preview_only :: proc(test: ^testing.T) {
	position := Position{en_passant = square_at(3, 5)}
	position.board[square_at(4, 0)] = {.King, .White}
	position.board[square_at(4, 4)] = {.Pawn, .White}
	position.board[square_at(3, 4)] = {.Pawn, .Black}
	position.board[square_at(4, 7)] = {.Rook, .Black}
	position.board[square_at(0, 7)] = {.King, .Black}
	move := Move{square_at(4, 4), square_at(3, 5), .Empty}
	testing.expect(test, is_pseudo_legal(&position, move))
	testing.expect(test, !is_legal(&position, move))
	testing.expect_value(test, repetition_position(&position).en_passant, NO_SQUARE)
}

play_codes :: proc(test: ^testing.T, game: ^Game, codes: []string) {
	for code in codes {
		move, valid := parse_uci(code)
		testing.expect(test, valid && play(game, move), code)
	}
}
