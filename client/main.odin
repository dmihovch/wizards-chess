package client

import "core:fmt"
import "core:os"
import "core:strings"
import "vendor:raylib"
import "../shared/chess"
import "../shared/local_data"

PANEL_HEIGHT :: 153

App :: struct {
	profile: local_data.Profile,
	profile_path: string,
	game: chess.Game,
	models: Models,
	camera: Camera_Control,
	animation: Animation,
	selected: chess.Square,
	promotion: chess.Move,
	promoting: bool,
	next_side: chess.Side,
	next_difficulty: local_data.Difficulty,
	generation: u64,
	engine: Engine_Job,
	engine_search: Engine_Search,
	engine_paused: bool,
	opponent_exchange: Opponent_Exchange,
	captions_hidden: bool,
	data_open, edit_archive, archive_selected, confirm_import: bool,
	archive_path: [4096]byte,
	status: string,
}

main :: proc() {
	base, base_error := os.user_data_dir(context.temp_allocator)
	if base_error != nil {
		fmt.eprintln("Could not find the local application data folder.")
		os.exit(1)
	}
	profile_path, lock := open_local_profile(base)
	if lock == nil do os.exit(1)
	defer os.close(lock)
	defer delete(profile_path)

	profile, loaded := local_data.load_profile(profile_path)
	if loaded != .None && loaded != .Not_Found {
		fmt.eprintf("Could not read the local save at %s (%v).\n", profile_path, loaded)
		os.exit(1)
	}

	raylib.SetConfigFlags({.WINDOW_RESIZABLE, .MSAA_4X_HINT})
	raylib.InitWindow(1100, 800, "Wizards Chess")
	if !raylib.IsWindowReady() {
		fmt.eprintln("Could not open the game window. Check the display and graphics driver.")
		os.exit(1)
	}
	defer raylib.CloseWindow()
	raylib.SetWindowMinSize(720, 560)
	raylib.SetTargetFPS(60)
	app := App{
		profile = profile, profile_path = profile_path,
		game = chess.new_game(), models = load_models(),
		camera = default_camera(.White), selected = chess.NO_SQUARE,
		next_difficulty = .Medium,
	}
	copy(app.archive_path[:], "wizards-chess-export.json")
	defer {
		release_engine_job(&app.engine)
		delete(app.status)
		unload_models(&app.models)
		chess.destroy_game(&app.game)
		local_data.destroy_profile(&app.profile)
	}
	if match := current_match(&app); match != nil {
		if game, ok := local_data.restore_match(match); ok {
			set_game(&app, game)
		} else {
			fmt.eprintln("Could not restore the active match.")
			return
		}
	}

	for !raylib.WindowShouldClose() {
		elapsed := raylib.GetFrameTime()
		if !app.data_open do update_engine(&app, elapsed)
		mouse := raylib.GetMousePosition()
		if mouse.y >= PANEL_HEIGHT && !app.data_open do update_camera(&app.camera, app_side(&app))
		camera := board_camera(app.camera)
		if !app.data_open && current_match(&app) != nil && app.game.outcome == .Playing &&
		   app.game.position.turn == app_side(&app) && !app.promoting &&
		   raylib.IsMouseButtonPressed(.LEFT) && mouse.y >= PANEL_HEIGHT {
			select_square(&app, square_at_pointer(camera))
		}
		app.animation.elapsed += elapsed

		raylib.BeginDrawing()
		raylib.ClearBackground(raylib.RAYWHITE)
		draw_board(&app.game, &app.models, app.selected, camera, app.animation)
		draw_panel(&app)
		raylib.EndDrawing()
		free_all(context.temp_allocator)
	}
}

current_match :: proc(app: ^App) -> ^local_data.Match {
	if len(app.profile.matches) == 0 do return nil
	return &app.profile.matches[len(app.profile.matches) - 1]
}

app_side :: proc(app: ^App) -> chess.Side {
	if match := current_match(app); match != nil do return match.human_side
	return app.next_side
}

set_status :: proc(app: ^App, message: string) {
	if app.status == message do return
	delete(app.status)
	app.status = strings.clone(message)
}

select_square :: proc(app: ^App, target: chess.Square) {
	if !chess.is_valid_square(target) {
		app.selected = chess.NO_SQUARE
		return
	}
	position := &app.game.position
	piece := position.board[target]
	if app.selected != chess.NO_SQUARE {
		move := preview_move(position, app.selected, target)
		if chess.is_legal(position, move) {
			if move.promotion != .Empty {
				app.promotion = move
				app.promoting = true
			} else {
				commit_move(app, match_revision(app), .Human, move)
			}
			return
		}
		if chess.is_pseudo_legal(position, move) do return
	}
	if piece.kind != .Empty && piece.side == app_side(app) do app.selected = target
}

draw_panel :: proc(app: ^App) {
	raylib.DrawRectangle(0, 0, raylib.GetScreenWidth(), PANEL_HEIGHT, raylib.RAYWHITE)
	raylib.DrawText("Wizards Chess", 18, 12, 27, raylib.BLACK)
	width := f32(raylib.GetScreenWidth())
	if button({width - 117, 14, 100, 29}, "Play" if app.data_open else "Save data") {
		app.data_open = !app.data_open
		app.edit_archive = false
		app.confirm_import = false
		set_status(app, "")
	}
	if app.data_open {
		draw_archive_panel(app, width)
	} else {
		draw_play_panel(app, width)
	}

	if app.status != "" {
		raylib.BeginScissorMode(18, 124, raylib.GetScreenWidth() - 36, 23)
		raylib.DrawText(raylib.TextFormat("%s", app.status), 18, 126, 17, raylib.DARKGRAY)
		raylib.EndScissorMode()
	} else if !app.data_open {
		exchange := &app.opponent_exchange
		index := int(exchange.elapsed / CAPTION_SECONDS)
		if !app.captions_hidden && index < exchange.count {
			line := cstring(&exchange.lines[index][0])
			font_size := min(17, 17 * (raylib.GetScreenWidth() - 36) / max(1, raylib.MeasureText(line, 17)))
			raylib.DrawText(line, 18, 126, font_size, raylib.BLACK)
		} else {
			raylib.DrawText("Right drag to orbit  |  Wheel to zoom  |  R to reset", 18, 126, 17, raylib.DARKGRAY)
		}
	}
}

draw_play_panel :: proc(app: ^App, width: f32) {
	if app.promoting {
		names := [?]cstring{"Queen", "Rook", "Bishop", "Knight"}
		for kind, index in chess.PROMOTIONS {
			if button({18 + 82 * f32(index), 54, 76, 28}, names[index]) {
				move := app.promotion
				move.promotion = kind
				commit_move(app, match_revision(app), .Human, move)
			}
		}
		if button({350, 54, 76, 28}, "Cancel") do app.promoting = false
		return
	}

	if button({18, 49, 110, 29}, "New game") do start_match(app)
	if button({136, 49, 139, 29}, raylib.TextFormat("Level: %s", difficulty_text(app.next_difficulty))) {
		app.next_difficulty = local_data.Difficulty((int(app.next_difficulty) + 1) % 3)
	}
	if button({283, 49, 116, 29}, "Play White" if app.next_side == .White else "Play Black") {
		app.next_side = chess.opponent(app.next_side)
	}
	if button({width - 149, 49, 132, 29}, "Captions off" if app.captions_hidden else "Captions on") {
		app.captions_hidden = !app.captions_hidden
	}

	if match := current_match(app); match != nil {
		position := &app.game.position
		status := "Your turn" if position.turn == match.human_side else "Engine turn"
		if app.game.outcome != .Playing {
			status = outcome_text(app.game.outcome)
		} else if chess.is_in_check(position, position.turn) {
			status = "You're in check" if position.turn == match.human_side else "Engine is in check"
		} else if app.engine_paused {
			status = "Engine paused"
		} else if app.opponent_exchange.count > 0 {
			status = "Opponent orders"
		} else if position.turn != match.human_side {
			status = "Engine searching"
		}
		label := raylib.TextFormat("%s  |  %s  |  Material %d to %d  |  %d plies",
			status, difficulty_text(match.difficulty), material_value(position, .White),
			material_value(position, .Black), len(app.game.moves))
		raylib.DrawText(label, 18, 93, 18, raylib.DARKGRAY)
		if app.engine_paused && position.turn != match.human_side && app.game.outcome == .Playing {
			if button({width - 120, 84, 103, 29}, "Retry move") {
				app.engine_paused = false
				set_status(app, "")
			}
		} else if app.opponent_exchange.count > 0 && !app.captions_hidden {
			if button({width - 141, 84, 124, 29}, "Skip dialogue") {
				app.opponent_exchange.elapsed = CAPTION_SECONDS * f32(app.opponent_exchange.count)
			}
		} else if position.turn == match.human_side {
			reason := chess.Outcome.Playing
			if chess.can_claim(&app.game, .Threefold_Repetition) do reason = .Threefold_Repetition
			if chess.can_claim(&app.game, .Fifty_Move_Rule) do reason = .Fifty_Move_Rule
			if reason != .Playing && button({width - 120, 84, 103, 29}, "Claim draw") {
				claim_local_draw(app, match_revision(app), reason)
			}
		}
	} else {
		raylib.DrawText("Choose a difficulty and color, then start a game.", 18, 93, 18, raylib.DARKGRAY)
	}
}

difficulty_text :: proc(difficulty: local_data.Difficulty) -> string {
	switch difficulty {
	case .Easy: return "Easy"
	case .Medium: return "Medium"
	case .Hard: return "Hard"
	}
	return ""
}

outcome_text :: proc(outcome: chess.Outcome) -> string {
	switch outcome {
	case .Playing: return ""
	case .White_Mates: return "White wins by checkmate"
	case .Black_Mates: return "Black wins by checkmate"
	case .Stalemate: return "Draw by stalemate"
	case .Insufficient_Material: return "Draw by insufficient material"
	case .Threefold_Repetition, .Fivefold_Repetition: return "Draw by repetition"
	case .Fifty_Move_Rule, .Seventy_Five_Move_Rule: return "Draw by move rule"
	}
	return ""
}
