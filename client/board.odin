package client

import "core:math"
import "core:math/linalg"
import "core:c"
import "vendor:raylib"
import "vendor:raylib/rlgl"
import "../shared/chess"

Camera_Control :: struct {
	yaw, pitch, zoom: f32,
}

Piece_Model :: struct {
	model: raylib.Model,
	tint: raylib.Color,
	scale, height_offset: f32,
	loaded: bool,
}

Models :: [2][7]Piece_Model

Animation :: struct {
	receipt: chess.Receipt,
	elapsed: f32,
	duration: f32,
}

Board_Preview :: enum { None, Legal, King_Blocked }

default_camera :: proc(side: chess.Side) -> Camera_Control {
	return {0 if side == .White else math.PI, 0.83, 11}
}

board_camera :: proc(control: Camera_Control, target: raylib.Vector3 = {}) -> raylib.Camera3D {
	radius: f32 = 15
	horizontal := radius * math.cos(control.pitch)
	return {
		position = target + raylib.Vector3{horizontal * math.sin(control.yaw), radius * math.sin(control.pitch), horizontal * math.cos(control.yaw)},
		target = target,
		up = {0, 1, 0},
		fovy = control.zoom,
		projection = .ORTHOGRAPHIC,
	}
}

frame_board_camera :: proc(camera: raylib.Camera3D, height, panel_height: f32) -> raylib.Camera3D {
	// Preserve scale within the playable region while keeping the Raylib screen and picking coordinates aligned.
	if height <= 0 do return camera
	framed := camera
	playable_height := max(1, height - panel_height)
	framed.fovy *= height / playable_height
	forward := linalg.normalize(camera.target - camera.position)
	right := linalg.normalize(linalg.cross(forward, camera.up))
	screen_up := linalg.cross(right, forward)
	offset := screen_up * (panel_height * 0.5 * framed.fovy / height)
	framed.position += offset
	framed.target += offset
	return framed
}

update_camera :: proc(control: ^Camera_Control, side: chess.Side) {
	if raylib.IsMouseButtonDown(.RIGHT) {
		delta := raylib.GetMouseDelta()
		control.yaw -= delta.x * 0.007
		control.pitch = clamp(control.pitch + delta.y * 0.007, 0.25, 1.5)
	}
	control.zoom = clamp(control.zoom - raylib.GetMouseWheelMove() * 0.8, 5, 17)
	if raylib.IsKeyPressed(.R) do control^ = default_camera(side)
}

square_center :: proc(square: chess.Square) -> raylib.Vector3 {
	return {f32(chess.file_of(square)) - 3.5, 0, 3.5 - f32(chess.rank_of(square))}
}

square_at_pointer :: proc(camera: raylib.Camera3D) -> chess.Square {
	ray := raylib.GetScreenToWorldRay(raylib.GetMousePosition(), camera)
	if ray.direction.y >= -0.001 do return chess.NO_SQUARE
	distance := -ray.position.y / ray.direction.y
	if distance < 0 do return chess.NO_SQUARE
	point := ray.position + ray.direction * distance
	file, rank := int(math.floor(point.x + 4)), int(math.floor(4 - point.z))
	if file < 0 || file > 7 || rank < 0 || rank > 7 do return chess.NO_SQUARE
	return chess.square_at(file, rank)
}

load_models :: proc() -> Models {
	models: Models
	names := [7]string{"", "pawn", "knight", "bishop", "rook", "queen", "king"}
	numbers := [7]int{0, 11, 7, 5, 9, 3, 1}
	for side in chess.Side {
		for kind in chess.Kind {
			if kind == .Empty do continue
			number := numbers[kind] + int(side)
			color := "light" if side == .White else "dark"
			path := raylib.TextFormat("assets/3D_Chess_Pieces_Pack_LowPoly/models/%02d_%s_%s.glb", number, names[kind], color)
			if !raylib.FileExists(path) do continue
			model := raylib.LoadModel(path)
			if !raylib.IsModelValid(model) {
				raylib.UnloadModel(model)
				continue
			}
			bounds := raylib.GetModelBoundingBox(model)
			height := bounds.max.y - bounds.min.y
			width := max(bounds.max.x - bounds.min.x, bounds.max.z - bounds.min.z)
			if width <= 0 || height <= 0 {
				raylib.UnloadModel(model)
				continue
			}
			target_height := 0.48 + 0.08 * f32(kind)
			scale := min(target_height / height, 0.72 / width)
			tint := raylib.WHITE
			if side == .Black {
				tint = raylib.DARKGRAY
				if model.meshMaterial != nil {
					material_index := model.meshMaterial[0]
					if 0 <= material_index && material_index < model.materialCount {
						material := &model.materials[material_index]
						if material.maps != nil {
							albedo := material.maps[raylib.MaterialMapIndex.ALBEDO].texture.id
							if albedo != 0 && albedo != rlgl.GetTextureIdDefault() do tint = raylib.WHITE
						}
					}
				}
			}
			models[side][kind] = {model, tint, scale, -bounds.min.y * scale, true}
		}
	}
	return models
}

unload_models :: proc(models: ^Models) {
	for pieces in models^ {
		for entry in pieces {
			if entry.loaded do raylib.UnloadModel(entry.model)
		}
	}
}

draw_piece :: proc(models: ^Models, piece: chess.Piece, position: raylib.Vector3, opacity: f32) {
	entry := &models[piece.side][piece.kind]
	if entry.loaded {
		origin := position + raylib.Vector3{0, entry.height_offset, 0}
		raylib.DrawModel(entry.model, origin, entry.scale, raylib.Fade(entry.tint, opacity))
		return
	}
	height := 0.48 + 0.08 * f32(piece.kind)
	color := raylib.RAYWHITE if piece.side == .White else raylib.DARKGRAY
	raylib.DrawCylinder(position, 0.20, 0.32, height, 12, raylib.Fade(color, opacity))
}

draw_board :: proc(game: ^chess.Game, models: ^Models, selected: chess.Square, camera: raylib.Camera3D, animation: Animation,
                   focus: chess.Square = chess.NO_SQUARE, inspected: chess.Square = chess.NO_SQUARE, side: chess.Side = .White) {
	raylib.BeginMode3D(camera)
	raylib.DrawCube({0, -0.17, 0}, 8.12, 0.3, 8.12, raylib.DARKGRAY)
	animating := animation_is_active(animation)
	rook, castled := animation.receipt.rook_move.?
	rook_destination := rook.to if animating && castled else chess.NO_SQUARE
	for piece, index in game.position.board {
		square := chess.Square(index)
		center := square_center(square)
		light := (chess.file_of(square) + chess.rank_of(square)) % 2 == 1
		color := raylib.BEIGE if light else raylib.BROWN
		if square == selected do color = raylib.SKYBLUE
		if square == inspected && square != selected do color = raylib.GOLD
		raylib.DrawCube(center - raylib.Vector3{0, 0.026, 0}, 1, 0.05, 1, color)
		if piece.kind != .Empty && square != rook_destination && !(animating && square == animation.receipt.move.to) {
			draw_piece(models, piece, center, 1)
		}
	}
	if animating {
		receipt := animation.receipt
		progress := animation_progress(animation)
		from, to := square_center(receipt.move.from), square_center(receipt.move.to)
		location := from + (to - from) * progress
		location.y += 0.17 * math.sin(progress * math.PI)
		if receipt.captured.kind != .Empty && progress < CAPTURE_REMOVAL_PROGRESS {
			victim := square_center(receipt.captured_at)
			draw_piece(models, receipt.captured, victim, 1)
		}
		if castled {
			rook_from, rook_to := square_center(rook.from), square_center(rook.to)
			draw_piece(models, game.position.board[rook.to], rook_from + (rook_to - rook_from) * progress, 1)
		}
		draw_piece(models, animated_mover(receipt, progress), location, 1)
	}
	raylib.EndMode3D()

	near_rank := chess.home_rank(side)
	near_file := 0 if side == .White else 7
	glyphs := PIECE_GLYPHS
	files := BOARD_FILES
	ranks := BOARD_RANKS
	for index in 0..<8 {
		file_label := square_center(chess.square_at(index, near_rank))
		file_label.z += 1.15 if side == .White else -1.15
		rank_label := square_center(chess.square_at(near_file, index))
		rank_label.x += -0.86 if side == .White else 0.86
		draw_centered_glyph(files[index], raylib.GetWorldToScreen(file_label, camera), 16, raylib.DARKGRAY)
		draw_centered_glyph(ranks[index], raylib.GetWorldToScreen(rank_label, camera), 16, raylib.DARKGRAY)
	}
	for piece, index in game.position.board {
		if piece.kind == .Empty || models[piece.side][piece.kind].loaded do continue
		if chess.Square(index) == rook_destination || (animating && chess.Square(index) == animation.receipt.move.to) do continue
		label := square_center(chess.Square(index)) + raylib.Vector3{0, 0.50 + 0.08 * f32(piece.kind), 0}
		screen := raylib.GetWorldToScreen(label, camera)
		draw_centered_glyph(glyphs[piece.kind], screen, 18, raylib.BLACK)
	}
	if focus != chess.NO_SQUARE {
		screen := raylib.GetWorldToScreen(square_center(focus) + raylib.Vector3{0, 0.045, 0}, camera)
		raylib.DrawCircleLinesV(screen, 14, raylib.BLACK)
		raylib.DrawCircleLinesV(screen, 13, raylib.YELLOW)
	}
	if selected == chess.NO_SQUARE do return
	for index in 0..<64 {
		target := chess.Square(index)
		marker := board_preview(game, selected, target)
		if marker == .None do continue
		screen := raylib.GetWorldToScreen(square_center(target) + raylib.Vector3{0, 0.035, 0}, camera)
		draw_move_marker(marker, screen, 7)
	}
}

PIECE_GLYPHS :: [7]cstring{"", "P", "N", "B", "R", "Q", "K"}
BOARD_FILES :: [8]cstring{"a", "b", "c", "d", "e", "f", "g", "h"}
BOARD_RANKS :: [8]cstring{"1", "2", "3", "4", "5", "6", "7", "8"}
CAPTURE_REMOVAL_PROGRESS :: f32(0.75)

draw_centered_glyph :: proc(text: cstring, position: raylib.Vector2, size: c.int, color: raylib.Color) {
	width := measure_ui_text(text, size)
	draw_ui_text(text, c.int(position.x) - width / 2, c.int(position.y) - size / 2, size, color)
}

draw_move_marker :: proc(marker: Board_Preview, screen: raylib.Vector2, radius: f32) {
	switch marker {
	case .Legal:
		raylib.DrawCircleV(screen, radius + 1, raylib.BLACK)
		raylib.DrawCircleV(screen, radius, raylib.GREEN)
	case .King_Blocked:
		for segment in 0..<4 {
			start := f32(segment) * 90
			raylib.DrawRing(screen, radius - 1, radius + 3, start, start + 45, 4, raylib.BLACK)
			raylib.DrawRing(screen, radius, radius + 2, start, start + 45, 4, raylib.ORANGE)
		}
	case .None:
	}
}

board_preview :: proc(game: ^chess.Game, selected, target: chess.Square) -> Board_Preview {
	if game.outcome != .Playing || !chess.is_valid_square(selected) || !chess.is_valid_square(target) do return .None
	move := preview_move(&game.position, selected, target)
	if !chess.is_pseudo_legal(&game.position, move) do return .None
	return .Legal if chess.is_legal(&game.position, move) else .King_Blocked
}

animation_is_active :: proc(animation: Animation) -> bool {
	return animation.duration > 0 && animation.elapsed < animation.duration
}

animation_progress :: proc(animation: Animation) -> f32 {
	return clamp(animation.elapsed / animation.duration, 0, 1) if animation_is_active(animation) else 1
}

animated_mover :: proc(receipt: chess.Receipt, progress: f32) -> chess.Piece {
	if receipt.move.promotion != .Empty && progress >= CAPTURE_REMOVAL_PROGRESS {
		return {receipt.move.promotion, receipt.piece.side}
	}
	return receipt.piece
}

preview_move :: proc(position: ^chess.Position, from, to: chess.Square) -> chess.Move {
	move := chess.Move{from = from, to = to}
	piece := position.board[from]
	if piece.kind == .Pawn && chess.rank_of(to) == chess.home_rank(chess.opponent(piece.side)) {
		move.promotion = .Queen
	}
	return move
}

material_value :: proc(position: ^chess.Position, side: chess.Side) -> int {
	values := [7]int{0, 1, 3, 3, 5, 9, 0}
	total := 0
	for piece in position.board {
		if piece.side == side do total += values[piece.kind]
	}
	return total
}
