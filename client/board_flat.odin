package client

import "core:c"
import "core:math"
import "vendor:raylib"
import "../shared/chess"

Flat_Board :: struct {
	origin: raylib.Vector2,
	tile: f32,
	side: chess.Side,
}

flat_board :: proc(width, height, panel_height: f32, side: chess.Side) -> Flat_Board {
	label_space :: 24
	available_height := height - panel_height - label_space
	tile := max(0, math.floor(min(width - 2 * label_space, available_height) / 8))
	return {{(width - 8 * tile) / 2, panel_height + (available_height - 8 * tile) / 2}, tile, side}
}

board_square_for_cell :: proc(column, row: int, side: chess.Side) -> chess.Square {
	return chess.square_at(column, 7 - row) if side == .White else chess.square_at(7 - column, row)
}

board_cell_for_square :: proc(square: chess.Square, side: chess.Side) -> (column, row: int) {
	file, rank := chess.file_of(square), chess.rank_of(square)
	if side == .White do return file, 7 - rank
	return 7 - file, rank
}

flat_square_at_pointer :: proc(board: Flat_Board, point: raylib.Vector2) -> chess.Square {
	if board.tile <= 0 do return chess.NO_SQUARE
	relative := point - board.origin
	if relative.x < 0 || relative.y < 0 || relative.x >= 8 * board.tile || relative.y >= 8 * board.tile {
		return chess.NO_SQUARE
	}
	return board_square_for_cell(int(relative.x / board.tile), int(relative.y / board.tile), board.side)
}

flat_square_center :: proc(board: Flat_Board, square: chess.Square) -> raylib.Vector2 {
	column, row := board_cell_for_square(square, board.side)
	return board.origin + board.tile * raylib.Vector2{f32(column) + 0.5, f32(row) + 0.5}
}

draw_flat_board :: proc(game: ^chess.Game, board: Flat_Board, selected, focus, inspected: chess.Square, animation: Animation) {
	if board.tile <= 0 do return
	raylib.DrawRectangleLinesEx({board.origin.x - 1, board.origin.y - 1, 8 * board.tile + 2, 8 * board.tile + 2}, 1, raylib.BLACK)
	animating := animation_is_active(animation)
	progress := animation_progress(animation)
	receipt := animation.receipt
	rook, castled := receipt.rook_move.?
	rook_destination := rook.to if animating && castled else chess.NO_SQUARE
	for piece, index in game.position.board {
		square := chess.Square(index)
		center := flat_square_center(board, square)
		tile := board.tile
		bounds := raylib.Rectangle{center.x - tile / 2, center.y - tile / 2, tile, tile}
		light := (chess.file_of(square) + chess.rank_of(square)) % 2 == 1
		color := raylib.BEIGE if light else raylib.BROWN
		if square == selected do color = raylib.SKYBLUE
		if square == inspected && square != selected do color = raylib.GOLD
		raylib.DrawRectangleRec(bounds, color)
		if piece.kind != .Empty && square != rook_destination && !(animating && square == receipt.move.to) {
			draw_flat_piece(piece, center, tile)
		}
	}
	if animating {
		from, to := flat_square_center(board, receipt.move.from), flat_square_center(board, receipt.move.to)
		if receipt.captured.kind != .Empty && progress < CAPTURE_REMOVAL_PROGRESS {
			draw_flat_piece(receipt.captured, flat_square_center(board, receipt.captured_at), board.tile)
		}
		if castled {
			rook_from, rook_to := flat_square_center(board, rook.from), flat_square_center(board, rook.to)
			draw_flat_piece(game.position.board[rook.to], rook_from + (rook_to - rook_from) * progress, board.tile)
		}
		draw_flat_piece(animated_mover(receipt, progress), from + (to - from) * progress, board.tile)
	}

	files := BOARD_FILES
	ranks := BOARD_RANKS
	for index in 0..<8 {
		horizontal_square := board_square_for_cell(index, 7, board.side)
		vertical_square := board_square_for_cell(0, index, board.side)
		file_center := raylib.Vector2{flat_square_center(board, horizontal_square).x, board.origin.y + 8 * board.tile + 11}
		rank_center := raylib.Vector2{board.origin.x - 12, flat_square_center(board, vertical_square).y}
		draw_centered_glyph(files[chess.file_of(horizontal_square)], file_center, UI_TEXT_SIZE, raylib.DARKGRAY)
		draw_centered_glyph(ranks[chess.rank_of(vertical_square)], rank_center, UI_TEXT_SIZE, raylib.DARKGRAY)
	}

	if focus != chess.NO_SQUARE {
		center := flat_square_center(board, focus)
		tile := board.tile
		outline := raylib.Rectangle{center.x - tile / 2 + 2, center.y - tile / 2 + 2, tile - 4, tile - 4}
		raylib.DrawRectangleLinesEx(outline, 4, raylib.BLACK)
		outline.x, outline.y, outline.width, outline.height = outline.x + 1, outline.y + 1, outline.width - 2, outline.height - 2
		raylib.DrawRectangleLinesEx(outline, 2, raylib.YELLOW)
	}
	if selected == chess.NO_SQUARE do return
	for index in 0..<64 {
		target := chess.Square(index)
		marker := board_preview(game, selected, target)
		if marker == .None do continue
		center := flat_square_center(board, target)
		center += board.tile * raylib.Vector2{0.31, -0.31}
		draw_move_marker(marker, center, min(8, board.tile * 0.12))
	}
}

draw_flat_piece :: proc(piece: chess.Piece, center: raylib.Vector2, tile: f32) {
	glyphs := PIECE_GLYPHS
	is_white := piece.side == .White
	radius := tile * 0.29
	raylib.DrawCircleV(center, radius + 2, raylib.BLACK)
	raylib.DrawCircleV(center, radius, raylib.RAYWHITE if is_white else raylib.DARKGRAY)
	draw_centered_glyph(glyphs[piece.kind], center, c.int(tile * 0.42), raylib.BLACK if is_white else raylib.WHITE)
}
