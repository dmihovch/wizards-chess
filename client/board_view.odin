package client

import "core:fmt"
import "core:math"
import "vendor:raylib"
import "../shared/chess"

Board_View :: struct {
	flat, reduced_motion, capture_closeups: bool,
	focus, inspected: Maybe(chess.Square),
	inspection_ply: int,
}

reset_board_view :: proc(view: ^Board_View) {
	view.focus = nil
	view.inspected = nil
	view.inspection_ply = 0
}

inspected_board_square :: proc(app: ^App) -> chess.Square {
	square, inspected := app.board_view.inspected.?
	ply := app.board_view.inspection_ply
	if !inspected || ply < 0 || ply > len(app.game.moves) do return chess.NO_SQUARE
	// Advance the placement against committed receipts so talk stays with the same piece through castling and promotion.
	square = followed_board_piece(square, app.game.moves[ply:])
	if square == chess.NO_SQUARE do return square
	piece := app.game.position.board[square]
	return square if piece.kind != .Empty && piece.side == app_side(app) else chess.NO_SQUARE
}

followed_board_piece :: proc(start: chess.Square, moves: []chess.Receipt) -> chess.Square {
	square := start
	for receipt in moves {
		if receipt.captured.kind != .Empty && receipt.captured_at == square do return chess.NO_SQUARE
		if receipt.move.from == square {
			square = receipt.move.to
		} else if rook, castled := receipt.rook_move.?; castled && rook.from == square {
			square = rook.to
		}
	}
	return square
}

update_play_board :: proc(app: ^App, panel_height: f32, input_blocked: bool = false) {
	view := &app.board_view
	inspected := inspected_board_square(app)
	view.inspected = nil
	if inspected != chess.NO_SQUARE do view.inspected = inspected
	view.inspection_ply = len(app.game.moves)
	if view.reduced_motion do app.animation.elapsed = app.animation.duration
	if input_blocked do return

	side := app_side(app)
	mouse := raylib.GetMousePosition()
	if raylib.IsKeyPressed(.R) {
		view.inspected = nil
		app.camera = default_camera(side)
	} else if !view.flat && mouse.y >= panel_height {
		if raylib.IsMouseButtonDown(.RIGHT) || raylib.GetMouseWheelMove() != 0 do view.inspected = nil
		update_camera(&app.camera, side)
	}
	if raylib.IsKeyPressed(.ESCAPE) {
		view.inspected = nil
		app.selected = chess.NO_SQUARE
		return
	}

	mouse_select := raylib.IsMouseButtonPressed(.LEFT) && mouse.y >= panel_height
	keyboard_select := raylib.IsKeyPressed(.ENTER) || raylib.IsKeyPressed(.SPACE)
	file_step := int(board_arrow_pressed(.RIGHT)) - int(board_arrow_pressed(.LEFT))
	row_step := int(board_arrow_pressed(.DOWN)) - int(board_arrow_pressed(.UP))
	if file_step != 0 || row_step != 0 || keyboard_select {
		focus, has_focus := view.focus.?
		if !has_focus {
			focus = app.selected if chess.is_valid_square(app.selected) else chess.square_at(4, chess.home_rank(side))
		}
		view.focus = step_board_focus(focus, file_step, row_step, side)
	}
	target := chess.NO_SQUARE
	if mouse_select {
		if view.flat {
			board := flat_board(f32(raylib.GetScreenWidth()), f32(raylib.GetScreenHeight()), panel_height, side)
			target = flat_square_at_pointer(board, mouse)
		} else {
			target = square_at_pointer(play_board_camera(app, panel_height))
		}
		if target != chess.NO_SQUARE do view.focus = target
	} else if keyboard_select {
		target = view.focus.?
	}
	if raylib.IsKeyPressed(.I) do toggle_piece_inspection(app)
	if (mouse_select || keyboard_select) && current_match(app) != nil &&
	   app.game.outcome == .Playing && app.game.position.turn == side && !app.promoting {
		select_square(app, target)
	}
}

step_board_focus :: proc(square: chess.Square, file_step, row_step: int, side: chess.Side) -> chess.Square {
	column, row := board_cell_for_square(square, side)
	return board_square_for_cell(clamp(column + file_step, 0, 7), clamp(row + row_step, 0, 7), side)
}

board_arrow_pressed :: proc(key: raylib.KeyboardKey) -> bool {
	return raylib.IsKeyPressed(key) || raylib.IsKeyPressedRepeat(key)
}

board_inspection_target :: proc(app: ^App) -> chess.Square {
	if current_match(app) == nil do return chess.NO_SQUARE
	side := app_side(app)
	if focus, has_focus := app.board_view.focus.?; has_focus {
		piece := app.game.position.board[focus]
		if piece.kind != .Empty && piece.side == side do return focus
	}
	if chess.is_valid_square(app.selected) {
		piece := app.game.position.board[app.selected]
		if piece.kind != .Empty && piece.side == side do return app.selected
	}
	return chess.NO_SQUARE
}

toggle_piece_inspection :: proc(app: ^App) {
	previous := inspected_board_square(app)
	target := board_inspection_target(app)
	if previous != chess.NO_SQUARE && (target == previous || target == chess.NO_SQUARE) {
		app.board_view.inspected = nil
	} else if target != chess.NO_SQUARE {
		app.board_view.inspected = target
		app.board_view.inspection_ply = len(app.game.moves)
	}
}

draw_board_controls :: proc(app: ^App, y: f32) {
	view := &app.board_view
	if button({18, y, 104, 27}, "Angled board" if view.flat else "Flat board") do view.flat = !view.flat
	if button({130, y, 128, 27}, "Full motion" if view.reduced_motion else "Reduce motion") {
		view.reduced_motion = !view.reduced_motion
		if view.reduced_motion do app.animation.elapsed = app.animation.duration
	}
	if button({266, y, 138, 27}, "Close-ups on" if view.capture_closeups else "Close-ups off") {
		view.capture_closeups = !view.capture_closeups
	}
	inspected := inspected_board_square(app)
	target := board_inspection_target(app)
	if inspected != chess.NO_SQUARE || target != chess.NO_SQUARE {
		end_inspection := inspected != chess.NO_SQUARE && (target == inspected || target == chess.NO_SQUARE)
		if button({412, y, 122, 27}, "End inspection" if end_inspection else "Inspect piece") {
			toggle_piece_inspection(app)
		}
	}
	if animation_is_active(app.animation) && button({542, y, 135, 27}, "Skip animation") {
		app.animation.elapsed = app.animation.duration
	}
}

board_help_text :: proc(app: ^App) -> cstring {
	if square, focused := app.board_view.focus.?; focused {
		name := chess.square_name(square)
		piece := app.game.position.board[square]
		description := "Empty square"
		if piece.kind != .Empty {
			description = fmt.tprintf("%v %s", piece.side, piece_role_name(piece.kind))
		}
		if inspected_board_square(app) == square {
			return fmt.ctprintf("%s  |  %s  |  Inspecting", string(name[:]), description)
		}
		if square == app.selected {
			return fmt.ctprintf("%s  |  %s  |  Selected", string(name[:]), description)
		}
		switch board_preview(&app.game, app.selected, square) {
		case .Legal: return fmt.ctprintf("%s  |  %s  |  Legal destination", string(name[:]), description)
		case .King_Blocked: return fmt.ctprintf("%s  |  %s  |  Blocked by king safety", string(name[:]), description)
		case .None: return fmt.ctprintf("%s  |  %s", string(name[:]), description)
		}
	}
	return "Arrows focus  |  Enter or Space selects  |  I inspects" if app.board_view.flat else
		"Right drag orbits  |  Wheel zooms  |  R resets  |  Arrows focus"
}

play_board_camera :: proc(app: ^App, panel_height: f32) -> raylib.Camera3D {
	control := app.camera
	target: raylib.Vector3
	if inspected := inspected_board_square(app); inspected != chess.NO_SQUARE {
		control.zoom = min(control.zoom, 4.2)
		target = square_center(inspected)
	} else if app.board_view.capture_closeups && !app.board_view.reduced_motion && animation_is_active(app.animation) &&
	          app.animation.receipt.captured.kind != .Empty {
		receipt := app.animation.receipt
		progress := animation_progress(app.animation)
		blend := math.sin(math.PI * progress)
		from, to := square_center(receipt.move.from), square_center(receipt.move.to)
		attacker := from + (to - from) * progress
		target = (attacker + square_center(receipt.captured_at)) * (0.5 * blend)
		control.zoom += (min(control.zoom, 6.4) - control.zoom) * blend
	}
	return frame_board_camera(board_camera(control, target), f32(raylib.GetScreenHeight()), panel_height)
}

draw_match_board :: proc(app: ^App, panel_height: f32) {
	focus, focused := app.board_view.focus.?
	if !focused do focus = chess.NO_SQUARE
	inspected := inspected_board_square(app)
	side := app_side(app)
	animation := Animation{} if app.board_view.reduced_motion else app.animation
	if app.board_view.flat {
		board := flat_board(f32(raylib.GetScreenWidth()), f32(raylib.GetScreenHeight()), panel_height, side)
		draw_flat_board(&app.game, board, app.selected, focus, inspected, animation)
	} else {
		camera := play_board_camera(app, panel_height)
		draw_board(&app.game, &app.models, app.selected, camera, animation, focus, inspected, side)
	}
}

draw_review_board :: proc(app: ^App, panel_height: f32) {
	if len(app.review_game.positions) == 0 do return
	side := app.profile.matches[app.review_match].human_side
	frame := chess.Game{position = app.review_game.positions[app.review_ply]}
	height := f32(raylib.GetScreenHeight())
	if app.board_view.flat {
		board := flat_board(f32(raylib.GetScreenWidth()), height, panel_height, side)
		draw_flat_board(&frame, board, chess.NO_SQUARE, chess.NO_SQUARE, chess.NO_SQUARE, {})
	} else {
		camera := frame_board_camera(board_camera(app.review_camera), height, panel_height)
		draw_board(&frame, &app.models, chess.NO_SQUARE, camera, {}, side = side)
	}
}
