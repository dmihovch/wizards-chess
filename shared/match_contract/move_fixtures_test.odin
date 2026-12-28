package match_contract

import "core:fmt"
import "core:testing"
import "../chess"

Fixture_Match :: struct {
	game: chess.Game,
	pieces: [64]Match_Piece_ID,
	revision: Revision,
}

starting_fixture :: proc() -> Fixture_Match {
	fixture := Fixture_Match{game = chess.new_game(), revision = 2}
	copy(fixture.pieces[0:16], []Match_Piece_ID{
		"a1", "b1", "c1", "d1", "e1", "f1", "g1", "h1",
		"a2", "b2", "c2", "d2", "e2", "f2", "g2", "h2",
	})
	copy(fixture.pieces[48:64], []Match_Piece_ID{
		"a7", "b7", "c7", "d7", "e7", "f7", "g7", "h7",
		"a8", "b8", "c8", "d8", "e8", "f8", "g8", "h8",
	})
	return fixture
}

fixture_moves :: proc(test: ^testing.T, fixture: ^Fixture_Match, codes: []string) -> Move_Committed {
	event: Move_Committed
	for code in codes {
		move, parsed := chess.parse_uci(code)
		before := fixture.game.position
		if !testing.expect(test, parsed && chess.play(&fixture.game, move), code) do return {}
		receipt := fixture.game.moves[len(fixture.game.moves) - 1]
		fixture.revision += 1
		event = {
			header = {
				match_id = "fixture_match",
				event_id = Event_ID(fmt.tprintf("move_%d", len(fixture.game.moves))),
				version = VERSION,
				revision = fixture.revision,
				ply = Ply(len(fixture.game.moves)),
			},
			uci = code,
			move = receipt.move,
			side = receipt.piece.side,
			mover_id = fixture.pieces[move.from],
		}

		variable_uci: [5]byte
		testing.expect_value(test, chess.write_uci(event.move, &variable_uci), event.uci)
		if receipt.captured.kind != .Empty {
			event.capture = Capture{fixture.pieces[receipt.captured_at], receipt.captured_at}
			fixture.pieces[receipt.captured_at] = ""
		}
		fixture.pieces[move.from] = ""
		fixture.pieces[move.to] = event.mover_id

		// An allied rook transition accompanying a committed king move is the castling displacement.
		if receipt.piece.kind == .King {
			from, to := chess.NO_SQUARE, chess.NO_SQUARE
			rook := chess.Piece{.Rook, receipt.piece.side}
			for previous, index in before.board {
				current := fixture.game.position.board[index]
				if previous == rook && current != rook do from = chess.Square(index)
				if previous != rook && current == rook do to = chess.Square(index)
			}
			if from != chess.NO_SQUARE && to != chess.NO_SQUARE {
				event.rook_move = Rook_Move{fixture.pieces[from], from, to}
				fixture.pieces[to] = fixture.pieces[from]
				fixture.pieces[from] = ""
			}
		}
	}
	return event
}

@(test)
quiet_move_and_direct_capture_facts :: proc(test: ^testing.T) {
	fixture := starting_fixture()
	defer chess.destroy_game(&fixture.game)
	quiet := fixture_moves(test, &fixture, {"e2e4"})
	testing.expect_value(test, quiet.header.ply, Ply(1))
	testing.expect_value(test, quiet.header.revision, Revision(3))
	testing.expect_value(test, quiet.mover_id, Match_Piece_ID("e2"))
	testing.expect(test, quiet.capture == nil && quiet.rook_move == nil)
	testing.expect_value(test, quiet.move.promotion, chess.Kind.Empty)
	testing.expect_value(test, fixture.game.position.board[quiet.move.to], chess.Piece{.Pawn, .White})

	capture := fixture_moves(test, &fixture, {"d7d5", "e4d5"})
	victim, has_victim := capture.capture.?
	testing.expect(test, has_victim)
	testing.expect_value(test, victim, Capture{"d7", capture.move.to})
	testing.expect_value(test, fixture.pieces[capture.move.to], quiet.mover_id)
	testing.expect_value(test, fixture.game.position.board[capture.move.to], chess.Piece{.Pawn, .White})
}

@(test)
check_preview_cannot_produce_move_facts :: proc(test: ^testing.T) {
	fixture := starting_fixture()
	defer chess.destroy_game(&fixture.game)
	check := fixture_moves(test, &fixture, {"e2e4", "f7f6", "d1h5"})
	blocked, parsed := chess.parse_uci("a7a6")
	testing.expect(test, parsed && chess.is_in_check(&fixture.game.position, .Black))
	testing.expect(test, chess.is_pseudo_legal(&fixture.game.position, blocked))
	testing.expect(test, !chess.play(&fixture.game, blocked))
	testing.expect_value(test, len(fixture.game.moves), int(check.header.ply))

	evade := fixture_moves(test, &fixture, {"g7g6"})
	testing.expect_value(test, evade.header.ply, check.header.ply + 1)
	testing.expect_value(test, evade.mover_id, Match_Piece_ID("g7"))
	testing.expect(test, !chess.is_in_check(&fixture.game.position, .Black))
}

@(test)
en_passant_carries_victim_square :: proc(test: ^testing.T) {
	fixture := starting_fixture()
	defer chess.destroy_game(&fixture.game)
	event := fixture_moves(test, &fixture, {"e2e4", "a7a6", "e4e5", "d7d5", "e5d6"})
	victim, has_victim := event.capture.?
	testing.expect(test, has_victim)
	testing.expect_value(test, victim, Capture{"d7", chess.square_at(3, 4)})
	testing.expect(test, victim.square != event.move.to)
	testing.expect_value(test, fixture.pieces[event.move.to], Match_Piece_ID("e2"))
	testing.expect_value(test, fixture.game.position.board[victim.square].kind, chess.Kind.Empty)
}

@(test)
castling_carries_both_piece_paths :: proc(test: ^testing.T) {
	kingside := starting_fixture()
	defer chess.destroy_game(&kingside.game)
	white := fixture_moves(test, &kingside, {"e2e4", "e7e5", "g1f3", "g8f6", "f1e2", "f8e7", "e1g1"})
	white_rook, has_white_rook := white.rook_move.?
	testing.expect(test, has_white_rook)
	testing.expect_value(test, white.mover_id, Match_Piece_ID("e1"))
	testing.expect_value(test, white_rook, Rook_Move{"h1", chess.square_at(7, 0), chess.square_at(5, 0)})
	testing.expect_value(test, kingside.pieces[chess.square_at(5, 0)], Match_Piece_ID("h1"))

	queenside := starting_fixture()
	defer chess.destroy_game(&queenside.game)
	black := fixture_moves(test, &queenside, {"d2d4", "d7d5", "c1f4", "c8f5", "b1c3", "b8c6", "d1d2", "d8d7", "e2e3", "e8c8"})
	black_rook, has_black_rook := black.rook_move.?
	testing.expect(test, has_black_rook)
	testing.expect_value(test, black.mover_id, Match_Piece_ID("e8"))
	testing.expect_value(test, black_rook, Rook_Move{"a8", chess.square_at(0, 7), chess.square_at(3, 7)})
	testing.expect_value(test, queenside.pieces[chess.square_at(3, 7)], Match_Piece_ID("a8"))
}

@(test)
promotion_keeps_piece_identity :: proc(test: ^testing.T) {
	square := chess.square_at(0, 6)
	destination := chess.square_at(1, 7)
	codes := [?]string{"a7b8q", "a7b8r", "a7b8b", "a7b8n"}
	for role, index in chess.PROMOTIONS {
		fixture := Fixture_Match{revision = 2}
		defer chess.destroy_game(&fixture.game)
		fixture.game.position.en_passant = chess.NO_SQUARE
		fixture.game.position.board[chess.square_at(4, 0)] = {.King, .White}
		fixture.game.position.board[chess.square_at(4, 7)] = {.King, .Black}
		fixture.game.position.board[square] = {.Pawn, .White}
		fixture.game.position.board[destination] = {.Rook, .Black}
		fixture.pieces[square], fixture.pieces[destination] = "a_pawn", "b_rook"

		event := fixture_moves(test, &fixture, codes[index:index + 1])
		victim, has_victim := event.capture.?
		testing.expect(test, has_victim)
		testing.expect_value(test, event.mover_id, Match_Piece_ID("a_pawn"))
		testing.expect_value(test, event.move.promotion, role)
		testing.expect_value(test, victim, Capture{"b_rook", destination})
		testing.expect_value(test, fixture.pieces[destination], event.mover_id)
		testing.expect_value(test, fixture.game.position.board[destination].kind, role)
	}
}
