package client

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"
import "core:thread"
import "vendor:curl"
import "vendor:raylib"
import "../shared/chess"
import "../shared/protocol"

PANEL_HEIGHT :: 137

App :: struct {
	job: Request_Job,
	game: chess.Game,
	models: Models,
	camera: Camera_Control,
	animation: Animation,
	selected: chess.Square,
	promotion: chess.Move,
	promoting: bool,
	pending_move: chess.Move,
	pending_revision: int,
	username: [25]byte,
	match_input: [17]byte,
	edit_username, edit_match: bool,
	session, match_id, white, black, status: string,
	revision: int,
	next_poll: f64,
}

main :: proc() {
	port := 8080
	if len(os.args) > 2 {
		fmt.eprintln("Usage: wizards-chess [development-server-port]")
		os.exit(2)
	}
	if len(os.args) == 2 {
		parsed, ok := strconv.parse_int(os.args[1])
		if !ok || parsed < 1 || parsed > 65535 {
			fmt.eprintln("Invalid development server port.")
			os.exit(2)
		}
		port = parsed
	}
	if curl.global_init(curl.GLOBAL_DEFAULT) != .E_OK {
		fmt.eprintln("Could not initialize networking.")
		os.exit(1)
	}
	defer curl.global_cleanup()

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
		game = chess.new_game(), models = load_models(),
		camera = default_camera(.White), selected = chess.NO_SQUARE,
		status = strings.clone("Start the Odin development server and sign in."),
	}
	app.job.endpoint = development_endpoint(port)
	app.job.response = make([]byte, protocol.MAX_RESPONSE_BYTES)
	defer {
		if app.job.worker != nil do thread.destroy(app.job.worker)
		delete(app.job.endpoint)
		delete(app.job.response)
		delete(app.session)
		delete(app.match_id)
		delete(app.white)
		delete(app.black)
		delete(app.status)
		unload_models(&app.models)
		chess.destroy_game(&app.game)
	}
	for !raylib.WindowShouldClose() {
		process_network(&app)
		mouse := raylib.GetMousePosition()
		if mouse.y >= PANEL_HEIGHT do update_camera(&app.camera, app_side(&app))
		camera := board_camera(app.camera)
		if raylib.IsMouseButtonPressed(.LEFT) && mouse.y >= PANEL_HEIGHT &&
		   app.black != "" && app.game.outcome == .Playing && !app.promoting {
			select_square(&app, square_at_pointer(camera))
		}
		app.animation.elapsed += raylib.GetFrameTime()
		raylib.BeginDrawing()
		raylib.ClearBackground(raylib.RAYWHITE)
		draw_board(&app.game, &app.models, app.selected, camera, app.animation)
		draw_panel(&app)
		raylib.EndDrawing()
		free_all(context.temp_allocator)
	}
}

app_side :: proc(app: ^App) -> chess.Side {
	return .Black if app.black != "" && app.black == string(cstring(&app.username[0])) else .White
}

update_string :: proc(target: ^string, source: string) {
	if target^ == source do return
	delete(target^)
	target^ = strings.clone(source)
}

send :: proc(app: ^App, command: protocol.Command) {
	if app.job.worker != nil do return
	request := command
	request.session = app.session
	if request.match_id == "" do request.match_id = app.match_id
	request.revision = app.revision
	if !start_request(&app.job, request) do update_string(&app.status, "Could not start the server request.")
}

process_network :: proc(app: ^App) {
	response, ready := poll_request(&app.job)
	if ready {
		if response.session != "" {
			update_string(&app.session, response.session)
			update_string(&app.status, "Start a match or join with a match code.")
		}
		if response.match.id != "" && (app.match_id != response.match.id || app.revision != response.match.revision) {
			update_match(app, response.match)
		}
		if response.error != "" do update_string(&app.status, response.error)
		app.next_poll = raylib.GetTime() + 0.8
		if app.pending_revision != 0 {
			revision := app.pending_revision
			app.pending_revision = 0
			if response.error == "" && revision == app.revision do send_move(app, app.pending_move)
		}
	}
	if app.job.worker == nil && app.match_id != "" && raylib.GetTime() >= app.next_poll {
		send(app, {action = "get"})
	}
}

update_match :: proc(app: ^App, match: protocol.Match) {
	game := chess.new_game()
	for code in match.moves {
		move, parsed := chess.parse_uci(code)
		if !parsed || !chess.play(&game, move) {
			chess.destroy_game(&game)
			update_string(&app.status, "The server returned an invalid match history.")
			return
		}
	}
	switch match.draw {
	case "threefold": chess.claim_draw(&game, .Threefold_Repetition)
	case "fifty_move": chess.claim_draw(&game, .Fifty_Move_Rule)
	}
	changed_match := match.id != app.match_id
	if !changed_match && len(game.moves) == len(app.game.moves) + 1 {
		app.animation = {receipt = game.moves[len(game.moves)-1], duration = 0.28}
	} else {
		app.animation = {}
	}
	chess.destroy_game(&app.game)
	app.game = game
	app.revision = match.revision
	app.selected = chess.NO_SQUARE
	app.promoting = false
	update_string(&app.match_id, match.id)
	update_string(&app.white, match.white)
	update_string(&app.black, match.black)
	if changed_match do app.camera = default_camera(app_side(app))
	update_string(&app.status, "")
}

select_square :: proc(app: ^App, target: chess.Square) {
	if !chess.is_valid_square(target) {
		app.selected = chess.NO_SQUARE
		return
	}
	position := &app.game.position
	piece := position.board[target]
	if app.selected != chess.NO_SQUARE && position.turn == app_side(app) {
		move := preview_move(position, app.selected, target)
		if chess.is_legal(position, move) {
			if move.promotion != .Empty {
				app.promotion = move
				app.promoting = true
			} else {
				send_move(app, move)
			}
			return
		}
		// Preserve the selection when a captured target would expose the player's king.
		if chess.is_pseudo_legal(position, move) do return
	}
	if piece.kind != .Empty do app.selected = target
}

send_move :: proc(app: ^App, move: chess.Move) {
	if app.job.worker != nil {
		app.pending_move = move
		app.pending_revision = app.revision
		return
	}
	uci_buffer: [5]byte
	send(app, {action = "move", move = chess.write_uci(move, &uci_buffer)})
}

draw_panel :: proc(app: ^App) {
	raylib.DrawRectangle(0, 0, raylib.GetScreenWidth(), PANEL_HEIGHT, raylib.RAYWHITE)
	raylib.DrawText("Wizards Chess", 18, 12, 27, raylib.BLACK)
	if app.session == "" {
		text_field({18, 48, 215, 30}, app.username[:], &app.edit_username)
		if button({242, 48, 132, 30}, "Test sign-in") {
			send(app, {action = "fixture_sign_in", username = string(cstring(&app.username[0]))})
		}
		raylib.DrawText("Test username", 18, 86, 17, raylib.DARKGRAY)
	} else if app.match_id == "" {
		if button({18, 48, 130, 30}, "Create match") do send(app, {action = "create"})
		text_field({165, 48, 175, 30}, app.match_input[:], &app.edit_match)
		if button({349, 48, 115, 30}, "Join match") {
			send(app, {action = "join", match_id = string(cstring(&app.match_input[0]))})
		}
		raylib.DrawText("Match code", 165, 86, 17, raylib.DARKGRAY)
	} else {
		draw_match_panel(app)
	}
	if app.status != "" {
		raylib.DrawText(raylib.TextFormat("%s", app.status), 18, 112, 17, raylib.DARKGRAY)
	} else {
		raylib.DrawText("Right drag to orbit  |  Wheel to zoom  |  R to reset", 18, 112, 17, raylib.DARKGRAY)
	}
}

draw_match_panel :: proc(app: ^App) {
	match_label := raylib.TextFormat("Match %s  |  %s vs %s", app.match_id, app.white, app.black if app.black != "" else "waiting")
	raylib.DrawText(match_label, 18, 49, 18, raylib.BLACK)
	if button({f32(raylib.GetScreenWidth()) - 116, 14, 100, 29}, "Copy code") {
		raylib.SetClipboardText(raylib.TextFormat("%s", app.match_id))
	}
	if app.promoting {
		names := [?]cstring{"Queen", "Rook", "Bishop", "Knight"}
		for kind, index in chess.PROMOTIONS {
			if button({18 + 82 * f32(index), 76, 76, 28}, names[index]) && app.job.worker == nil {
				move := app.promotion
				move.promotion = kind
				send_move(app, move)
				app.promoting = false
			}
		}
		if button({350, 76, 76, 28}, "Cancel") do app.promoting = false
		return
	}
	position := &app.game.position
	status := "White to move" if position.turn == .White else "Black to move"
	if app.black == "" {
		status = "Waiting for a second player"
	} else if app.game.outcome != .Playing {
		status = outcome_text(app.game.outcome)
	} else if chess.is_in_check(position, position.turn) {
		status = "White in check" if position.turn == .White else "Black in check"
	}
	label := raylib.TextFormat("%s   |   Material %d to %d   |   %d plies", status,
		material_value(position, .White), material_value(position, .Black), len(app.game.moves))
	raylib.DrawText(label, 18, 80, 18, raylib.DARKGRAY)
	if app.black != "" && position.turn == app_side(app) {
		reason := ""
		if chess.can_claim(&app.game, .Threefold_Repetition) do reason = "threefold"
		if chess.can_claim(&app.game, .Fifty_Move_Rule) do reason = "fifty_move"
		if reason != "" && button({f32(raylib.GetScreenWidth()) - 116, 74, 100, 29}, "Claim draw") {
			send(app, {action = "draw", draw = reason})
		}
	}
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
