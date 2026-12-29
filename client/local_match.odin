package client

import "core:fmt"
import "core:thread"
import "../shared/chess"
import "../shared/local_data"

Engine_Job :: struct {
	worker: ^thread.Thread,
	position: chess.Position,
	generation: u64,
	ply, depth: int,
	move: chess.Move,
	valid: bool,
}

set_game :: proc(app: ^App, game: chess.Game) {
	chess.destroy_game(&app.game)
	app.game = game
	app.generation += 1
	app.selected = chess.NO_SQUARE
	app.promoting = false
	app.engine_paused = false
	app.animation = {}
	if match := current_match(app); match != nil {
		app.next_side = match.human_side
		app.next_difficulty = match.difficulty
	}
	app.camera = default_camera(app_side(app))
}

start_match :: proc(app: ^App) {
	append(&app.profile.matches, local_data.Match{human_side = app.next_side, difficulty = app.next_difficulty})
	if !persist(app) {
		pop(&app.profile.matches)
		return
	}
	set_game(app, chess.new_game())
	set_status(app, "")
}

commit_move :: proc(app: ^App, side: chess.Side, move: chess.Move) {
	match := current_match(app)
	if match == nil || app.game.position.turn != side do return
	previous := app.game.position
	outcome := app.game.outcome
	if !chess.play(&app.game, move) do return
	append(&match.moves, move)
	if !persist(app) {
		// Keep the displayed position consistent with the last successful save.
		pop(&match.moves)
		pop(&app.game.moves)
		pop(&app.game.positions)
		app.game.position = previous
		app.game.outcome = outcome
		app.engine_paused = true
		return
	}
	app.animation = {receipt = app.game.moves[len(app.game.moves) - 1], duration = 0.28}
	app.selected = chess.NO_SQUARE
	app.promoting = false
	set_status(app, "")
}

claim_local_draw :: proc(app: ^App, reason: chess.Outcome) {
	match := current_match(app)
	if match == nil || app.game.position.turn != match.human_side || !chess.claim_draw(&app.game, reason) do return
	match.draw = reason
	if !persist(app) {
		match.draw = .Playing
		app.game.outcome = .Playing
		return
	}
	app.selected = chess.NO_SQUARE
	set_status(app, "")
}

update_engine :: proc(app: ^App) {
	if app.engine.worker != nil {
		if !thread.is_done(app.engine.worker) do return
		thread.destroy(app.engine.worker)
		app.engine.worker = nil
		if app.engine.generation == app.generation && app.engine.ply == len(app.game.moves) &&
		   app.game.outcome == .Playing && app.game.position.turn != app_side(app) {
			if !app.engine.valid || !chess.is_legal(&app.game.position, app.engine.move) {
				app.engine_paused = true
				set_status(app, "The engine could not choose a legal move.")
				return
			}
			commit_move(app, chess.opponent(app_side(app)), app.engine.move)
		}
		return
	}

	match := current_match(app)
	if match == nil || app.game.outcome != .Playing || app.engine_paused ||
	   app.game.position.turn == match.human_side || app.animation.elapsed < app.animation.duration {
		return
	}

	app.engine = {
		position = app.game.position, generation = app.generation, ply = len(app.game.moves),
		depth = int(match.difficulty) + 1,
	}
	app.engine.worker = thread.create_and_start_with_data(&app.engine, search_engine_move)
	if app.engine.worker == nil {
		app.engine_paused = true
		set_status(app, "Could not start the engine search.")
	}
}

search_engine_move :: proc(context_pointer: rawptr) {
	job := cast(^Engine_Job)context_pointer
	job.move, job.valid = chess.engine_move(&job.position, job.depth)
}

persist :: proc(app: ^App) -> bool {
	error := local_data.save_profile(app.profile_path, &app.profile)
	if error == .None do return true
	set_status(app, fmt.tprintf("Could not save the profile (%v).", error))
	return false
}
