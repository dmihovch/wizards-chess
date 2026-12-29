package client

import "core:testing"
import "vendor:raylib"
import "../shared/chess"
import "../shared/local_data"

@(test)
flat_board_fits_play_area_and_maps_each_square_for_both_seats :: proc(test: ^testing.T) {
	width, height, panel_height :: 720, 560, 260
	for side in chess.Side {
		board := flat_board(width, height, panel_height, side)
		testing.expect(test, board.origin.y >= panel_height && board.origin.y + 8 * board.tile < height)
		testing.expect(test, board.tile >= 30)
		testing.expect_value(test, flat_square_at_pointer(board, board.origin),
			chess.square_at(0, 7) if side == .White else chess.square_at(7, 0))
		for index in 0..<64 {
			square := chess.Square(index)
			testing.expect_value(test, flat_square_at_pointer(board, flat_square_center(board, square)), square)
		}
		testing.expect_value(test, flat_square_at_pointer(board, board.origin - {1, 0}), chess.NO_SQUARE)
		testing.expect_value(test, flat_square_at_pointer(board, board.origin + {board.tile * 8, 0}), chess.NO_SQUARE)
		testing.expect_value(test, flat_square_at_pointer(board, board.origin + {0, board.tile * 8}), chess.NO_SQUARE)
	}
}

@(test)
keyboard_focus_respects_seat_orientation_and_clamps_edges :: proc(test: ^testing.T) {
	e2, _ := chess.parse_square("e2")
	f2, _ := chess.parse_square("f2")
	d2, _ := chess.parse_square("d2")
	e1, _ := chess.parse_square("e1")
	e3, _ := chess.parse_square("e3")
	a8, _ := chess.parse_square("a8")
	h1, _ := chess.parse_square("h1")
	testing.expect_value(test, step_board_focus(e2, 1, 0, .White), f2)
	testing.expect_value(test, step_board_focus(e2, 0, -1, .White), e3)
	testing.expect_value(test, step_board_focus(e2, 1, 0, .Black), d2)
	testing.expect_value(test, step_board_focus(e2, 0, -1, .Black), e1)
	testing.expect_value(test, step_board_focus(a8, -1, -1, .White), a8)
	testing.expect_value(test, step_board_focus(h1, -1, -1, .Black), h1)
}

@(test)
board_previews_distinguish_a_pin_from_a_legal_destination :: proc(test: ^testing.T) {
	game := chess.Game{position = {en_passant = chess.NO_SQUARE}}
	white_king, _ := chess.parse_square("e1")
	black_king, _ := chess.parse_square("h8")
	black_rook, _ := chess.parse_square("e8")
	origin, _ := chess.parse_square("e2")
	along_pin, _ := chess.parse_square("e3")
	across_pin, _ := chess.parse_square("f2")
	game.position.board[white_king] = {.King, .White}
	game.position.board[black_king] = {.King, .Black}
	game.position.board[black_rook] = {.Rook, .Black}
	game.position.board[origin] = {.Rook, .White}
	testing.expect_value(test, board_preview(&game, origin, along_pin), Board_Preview.Legal)
	testing.expect_value(test, board_preview(&game, origin, across_pin), Board_Preview.King_Blocked)
	testing.expect_value(test, board_preview(&game, chess.NO_SQUARE, across_pin), Board_Preview.None)
	app := App{game = game, selected = origin}
	append(&app.profile.matches, local_data.new_match(.White, .Easy, 0))
	defer local_data.destroy_profile(&app.profile)
	defer delete(app.status)
	select_square(&app, across_pin)
	testing.expect(test, app.human.preview == nil && len(app.game.moves) == 0)
	testing.expect_value(test, app.selected, origin)
	select_square(&app, along_pin)
	preview, staged := app.human.preview.?
	testing.expect(test, staged && preview.move.to == along_pin && len(app.game.moves) == 0)
	game.outcome = .Threefold_Repetition
	testing.expect_value(test, board_preview(&game, origin, along_pin), Board_Preview.None)
}

@(test)
inspection_tracks_castling_and_en_passant_removes_the_correct_victim :: proc(test: ^testing.T) {
	start, _ := chess.parse_square("h1")
	rook_home, _ := chess.parse_square("f1")
	rook_move, _ := chess.parse_uci("h1f1")
	king_move, _ := chess.parse_uci("e1g1")
	castle := chess.Receipt{move = king_move, piece = {.King, .White}, rook_move = rook_move}
	testing.expect_value(test, followed_board_piece(start, {castle}), rook_home)

	victim, _ := chess.parse_square("d5")
	en_passant, _ := chess.parse_uci("e5d6")
	capture := chess.Receipt{move = en_passant, captured = {.Pawn, .Black}, captured_at = victim}
	testing.expect_value(test, followed_board_piece(victim, {capture}), chess.NO_SQUARE)
	testing.expect_value(test, followed_board_piece(en_passant.from, {capture}), en_passant.to)
}

@(test)
framed_camera_centers_the_board_below_the_panel :: proc(test: ^testing.T) {
	width, height, panel_height :: 720, 560, 260
	camera := frame_board_camera(board_camera(default_camera(.Black)), height, panel_height)
	center := raylib.GetWorldToScreenEx({}, camera, width, height)
	testing.expect(test, abs(center.x - width / 2) < 1 && abs(center.y - (height + panel_height) / 2) < 1)
}
