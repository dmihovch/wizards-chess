package client

import "core:fmt"
import "core:math/rand"
import "../shared/chess"
import "../shared/local_data"
import "../shared/match_contract"

Match_Revision :: struct {
	generation: u64,
	ply: int,
	draw_claimed: bool,
}

match_revision :: proc(app: ^App) -> Match_Revision {
	match := current_match(app)
	return {app.generation, len(app.game.moves), match != nil && match.draw != .Playing}
}

set_game :: proc(app: ^App, game: chess.Game) {
	chess.destroy_game(&app.game)
	app.game = game
	app.generation += 1
	app.selected = chess.NO_SQUARE
	app.promoting = false
	app.engine_paused = false
	app.opponent_exchange = {}
	app.animation = {}
	if match := current_match(app); match != nil {
		app.next_side = match.human_side
		app.next_difficulty = match.difficulty
	}
	app.camera = default_camera(app_side(app))
}

start_match :: proc(app: ^App) {
	append(&app.profile.matches, local_data.new_match(app.next_side, app.next_difficulty, rand.uint64()))
	if !persist(app) {
		pop(&app.profile.matches)
		return
	}
	set_game(app, chess.new_game())
	set_status(app, "")
}

commit_move :: proc(app: ^App, revision: Match_Revision, actor: match_contract.Participant_Kind, move: chess.Move) -> bool {
	match := current_match(app)
	if match == nil || revision != match_revision(app) || app.game.outcome != .Playing do return false
	switch actor {
	case .Human:
		if app.game.position.turn != match.human_side do return false
	case .Engine:
		order := local_data.pending_order(match)
		if app.game.position.turn == match.human_side || order == nil || order.chosen != move do return false
	}
	previous := app.game.position
	outcome := app.game.outcome
	if !chess.play(&app.game, move) do return false
	append(&match.moves, move)
	if !persist(app) {
		// Keep the displayed position consistent with the last successful save.
		pop(&match.moves)
		pop(&app.game.moves)
		pop(&app.game.positions)
		app.game.position = previous
		app.game.outcome = outcome
		return false
	}
	app.animation = {receipt = app.game.moves[len(app.game.moves) - 1], duration = 0.28}
	app.selected = chess.NO_SQUARE
	app.promoting = false
	set_status(app, "")
	return true
}

claim_local_draw :: proc(app: ^App, revision: Match_Revision, reason: chess.Outcome) {
	match := current_match(app)
	if match == nil || revision != match_revision(app) ||
	   app.game.position.turn != match.human_side || !chess.claim_draw(&app.game, reason) {
		return
	}
	match.draw = reason
	if !persist(app) {
		match.draw = .Playing
		app.game.outcome = .Playing
		return
	}
	app.selected = chess.NO_SQUARE
	set_status(app, "")
}

persist :: proc(app: ^App) -> bool {
	error := local_data.save_profile(app.profile_path, &app.profile)
	if error == .None do return true
	set_status(app, fmt.tprintf("Could not save the profile (%v).", error))
	return false
}
