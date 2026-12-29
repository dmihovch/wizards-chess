package client

import "core:fmt"
import "core:os"
import "core:strings"
import "vendor:raylib"
import "../shared/chess"
import "../shared/local_data"

PANEL_HEIGHT :: 153
View :: enum { Play, My_Pieces, Review, Voice, Save_Data }

App :: struct {
	profile: local_data.Profile,
	profile_path: string,
	game: chess.Game,
	models: Models,
	board_view: Board_View,
	camera: Camera_Control,
	animation: Animation,
	selected: chess.Square,
	promotion: chess.Move,
	promoting: bool,
	next_side: chess.Side,
	next_difficulty: local_data.Difficulty,
	next_obliviate: bool,
	assessment: Assessment_Job,
	assessment_search: local_data.Assessment_Search,
	next_assessment_match: int,
	profile_generation: u64,
	assessment_paused: bool,
	generation: u64,
	engine: Engine_Job,
	engine_search: Engine_Search,
	engine_paused: bool,
	opponent_exchange: Opponent_Exchange,
	captions_hidden: bool,
	human: Human_Playtest,
	voice: Voice_Playtest,
	view: View,
	review_game: chess.Game,
	review_camera: Camera_Control,
	review_match, review_ply: int,
	review_social: []local_data.Social_Effect,
	review_effect_ply, review_effect_index: int,
	roster_selection: int,
	roster_peer: int,
	edit_piece_name, name_field_active, name_field_selected: bool,
	piece_name: [local_data.MAX_PIECE_NAME_BYTES + 1]byte,
	edit_archive, archive_selected, confirm_import: bool,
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
	raylib.SetExitKey(.KEY_NULL)
	raylib.SetWindowMinSize(720, 560)
	raylib.SetTargetFPS(60)
	load_ui_font()
	defer unload_ui_font()
	app := App{
		profile = profile, profile_path = profile_path,
		game = chess.new_game(), models = load_models(),
		camera = default_camera(.White), selected = chess.NO_SQUARE,
		next_difficulty = .Medium,
	}
	copy(app.archive_path[:], "wizards-chess-export.json")
	initialize_voice(&app.voice)
	defer {
		release_engine_job(&app.engine)
		release_assessment_job(&app.assessment)
		destroy_voice(&app.voice)
		delete(app.status)
		delete(app.review_social)
		unload_models(&app.models)
		chess.destroy_game(&app.game)
		chess.destroy_game(&app.review_game)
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
		if app.view == .Play || app.view == .Voice do update_engine(&app, elapsed)
		update_assessment(&app)
		update_voice(&app)
		mouse := raylib.GetMousePosition()
		if app.view == .Play {
			block_board_input := update_human_shortcuts(&app)
			update_play_board(&app, play_panel_height(&app), block_board_input)
		}
		if mouse.y >= REVIEW_PANEL_HEIGHT && app.view == .Review && !app.board_view.flat && len(app.profile.matches) > 0 {
			update_camera(&app.review_camera, app.profile.matches[app.review_match].human_side)
		}
		app.animation.elapsed += elapsed

		raylib.BeginDrawing()
		raylib.ClearBackground(UI_BACKGROUND)
		switch app.view {
		case .Play:
			draw_match_board(&app, play_panel_height(&app))
		case .Save_Data:
			draw_match_board(&app, PANEL_HEIGHT)
		case .Review:
			draw_review_board(&app, REVIEW_PANEL_HEIGHT)
		case .My_Pieces, .Voice:
		}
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
		if draft, staged := app.human.preview.?; staged && draft.choosing_substitute do return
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
				stage_human_move(app, move)
			}
			return
		}
		if chess.is_pseudo_legal(position, move) do return
	}
	if piece.kind != .Empty && piece.side == app_side(app) {
		if preview, staged := app.human.preview.?; staged && preview.choosing_substitute && target != app.selected do return
		app.selected = target
	}
}

draw_panel :: proc(app: ^App) {
	width := f32(raylib.GetScreenWidth())
	height := f32(PANEL_HEIGHT)
	if app.view == .Play do height = play_panel_height(app)
	if app.view == .Review do height = REVIEW_PANEL_HEIGHT
	raylib.DrawRectangle(0, 0, raylib.GetScreenWidth(), i32(height), UI_BACKGROUND)
	draw_ui_text("Wizards Chess", 18, 9, 26 if width < 810 else 31, raylib.BLACK)
	tabs := [View]cstring{.Play = "Play", .My_Pieces = "My Pieces", .Review = "Match review",
		.Voice = "Voice", .Save_Data = "Save data"}
	for tab, view in tabs {
		area := raylib.Rectangle{width - 525 + 102 * f32(view), 14, 98, 29}
		if button(area, tab) && app.view != view {
			if view == .Review {
				open_match_review(app, len(app.profile.matches) - 1)
			} else {
				app.view = view
				set_status(app, "")
			}
			app.edit_piece_name = false
			app.edit_archive = false
			app.confirm_import = false
		}
		if app.view == view do raylib.DrawRectangleRec({area.x, area.y + area.height - 3, area.width, 3}, raylib.BLUE)
	}

	switch app.view {
	case .Play:
		draw_play_panel(app, width)
		draw_board_controls(app, 151)
		draw_human_panel(app, width)
		draw_voice_stop(app, width - 107, HUMAN_PANEL_TOP)
	case .Save_Data: draw_archive_panel(app, width)
	case .My_Pieces: draw_roster_panel(app, width)
	case .Review: draw_review_panel(app, width)
	case .Voice: draw_voice_panel(app, 18, 52, width - 36)
	}

	if app.status != "" {
		status_y: i32 = 126
		if app.view == .My_Pieces || app.view == .Review || app.view == .Voice do status_y = raylib.GetScreenHeight() - 28
		raylib.BeginScissorMode(18, status_y - 2, raylib.GetScreenWidth() - 36, 25)
		draw_ui_text(raylib.TextFormat("%s", app.status), 18, status_y, UI_TEXT_SIZE, raylib.DARKGRAY)
		raylib.EndScissorMode()
	} else if app.view == .Play {
		exchange := &app.opponent_exchange
		index := opponent_line_index(exchange)
		if !app.captions_hidden && index < exchange.count {
			line := cstring(&exchange.lines[index][0])
			font_size := fit_ui_text(line, UI_TEXT_SIZE, raylib.GetScreenWidth() - 36)
			draw_ui_text(line, 18, 126, font_size, raylib.BLACK)
		} else if app.game.outcome != .Playing {
			if result, settled := current_match(app).settlement.?; settled {
				draw_ui_text(rating_receipt_text(result.rating), 18, 126, UI_TEXT_SIZE, raylib.DARKGRAY)
			}
		} else if app.human.event_line[0] != 0 {
			draw_ui_text(cstring(&app.human.event_line[0]), 18, 126, UI_TEXT_SIZE, raylib.DARKGRAY)
		} else {
			draw_ui_text(board_help_text(app), 18, 126, UI_TEXT_SIZE, raylib.DARKGRAY)
		}
	}
}

draw_play_panel :: proc(app: ^App, width: f32) {
	if app.promoting {
		names := [?]cstring{"Queen", "Rook", "Bishop", "Knight"}
		for kind, index in chess.PROMOTIONS {
			if button({18 + 82 * f32(index), 54, 76, 28}, names[index]) {
				complete_promotion(app, kind)
				break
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
	if button({407, 49, 139, 29}, "Obliviate" if app.next_obliviate else "Remember pieces") {
		app.next_obliviate = !app.next_obliviate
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
		draw_ui_text(label, 18, 93, fit_ui_text(label, UI_TEXT_SIZE, i32(width) - 169), raylib.DARKGRAY)
		if app.game.outcome != .Playing {
			if button({width - 141, 84, 124, 29}, "Review result") {
				open_match_review(app, len(app.profile.matches) - 1)
			}
		} else if app.engine_paused && position.turn != match.human_side {
			if button({width - 120, 84, 103, 29}, "Retry move") {
				app.engine_paused = false
				set_status(app, "")
			}
		} else if app.opponent_exchange.count > 0 && (!app.captions_hidden || voice_presents_exchange(app)) {
			if button({width - 141, 84, 124, 29}, "Skip dialogue") {
				app.opponent_exchange.elapsed = opponent_exchange_duration(&app.opponent_exchange)
				cancel_voice_line(&app.voice)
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
		draw_ui_text("Choose a difficulty and color, then start a game.", 18, 93, 18, raylib.DARKGRAY)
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
