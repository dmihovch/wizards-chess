package client

import "core:math"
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

default_camera :: proc(side: chess.Side) -> Camera_Control {
	return {0 if side == .White else math.PI, 0.83, 11}
}

board_camera :: proc(control: Camera_Control) -> raylib.Camera3D {
	radius: f32 = 15
	horizontal := radius * math.cos(control.pitch)
	return {
		position = {horizontal * math.sin(control.yaw), radius * math.sin(control.pitch), horizontal * math.cos(control.yaw)},
		target = {0, 0, 0},
		up = {0, 1, 0},
		fovy = control.zoom,
		projection = .ORTHOGRAPHIC,
	}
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
			material := model.materials[model.meshMaterial[0]]
			albedo := material.maps[raylib.MaterialMapIndex.ALBEDO].texture.id
			if side == .Black && (albedo == 0 || albedo == rlgl.GetTextureIdDefault()) {
				tint = raylib.DARKGRAY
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

draw_board :: proc(game: ^chess.Game, models: ^Models, selected: chess.Square, camera: raylib.Camera3D, animation: Animation) {
	raylib.BeginMode3D(camera)
	raylib.DrawCube({0, -0.17, 0}, 8.12, 0.3, 8.12, raylib.DARKGRAY)
	animating := animation.elapsed < animation.duration
	rook, castled := animation.receipt.rook_move.?
	rook_destination := rook.to if animating && castled else chess.NO_SQUARE
	for piece, index in game.position.board {
		square := chess.Square(index)
		center := square_center(square)
		light := (chess.file_of(square) + chess.rank_of(square)) % 2 == 1
		color := raylib.BEIGE if light else raylib.BROWN
		if square == selected do color = raylib.SKYBLUE
		raylib.DrawCube(center - raylib.Vector3{0, 0.026, 0}, 1, 0.05, 1, color)
		if piece.kind != .Empty && square != rook_destination && !(animating && square == animation.receipt.move.to) {
			draw_piece(models, piece, center, 1)
		}
	}
	if animating {
		receipt := animation.receipt
		progress := clamp(animation.elapsed / animation.duration, 0, 1)
		from, to := square_center(receipt.move.from), square_center(receipt.move.to)
		location := from + (to - from) * progress
		location.y += 0.17 * math.sin(progress * math.PI)
		if receipt.captured.kind != .Empty && progress < 0.75 {
			draw_piece(models, receipt.captured, square_center(receipt.captured_at), 1)
		}
		if castled {
			rook_from, rook_to := square_center(rook.from), square_center(rook.to)
			draw_piece(models, game.position.board[rook.to], rook_from + (rook_to - rook_from) * progress, 1)
		}
		draw_piece(models, receipt.piece, location, 1)
	}
	raylib.EndMode3D()

	for piece, index in game.position.board {
		if piece.kind == .Empty || models[piece.side][piece.kind].loaded do continue
		if chess.Square(index) == rook_destination || (animating && chess.Square(index) == animation.receipt.move.to) do continue
		glyphs := [7]cstring{"", "P", "N", "B", "R", "Q", "K"}
		glyph := glyphs[piece.kind]
		label := square_center(chess.Square(index)) + raylib.Vector3{0, 0.50 + 0.08 * f32(piece.kind), 0}
		screen := raylib.GetWorldToScreen(label, camera)
		raylib.DrawText(glyph, c.int(screen.x - 5), c.int(screen.y - 10), 18, raylib.BLACK)
	}
	if selected == chess.NO_SQUARE do return
	for index in 0..<64 {
		target := chess.Square(index)
		move := preview_move(&game.position, selected, target)
		if !chess.is_pseudo_legal(&game.position, move) do continue
		screen := raylib.GetWorldToScreen(square_center(target) + raylib.Vector3{0, 0.035, 0}, camera)
		if chess.is_legal(&game.position, move) && game.outcome == .Playing {
			raylib.DrawCircleV(screen, 7, raylib.GREEN)
		} else {
			for segment in 0..<4 {
				start := f32(segment) * 90
				raylib.DrawRing(screen, 7, 9, start, start + 45, 4, raylib.ORANGE)
			}
		}
	}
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
