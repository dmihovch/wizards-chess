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
	app.human = {}
	reset_board_view(&app.board_view)
	reset_voice_match(&app.voice)
	if match := current_match(app); match != nil {
		app.next_side = match.human_side
		app.next_difficulty = match.difficulty
		setup, enrolled := match.progression.?
		app.next_obliviate = enrolled && setup.memory == .Obliviate
	}
	app.camera = default_camera(app_side(app))
	refresh_human_playtest(app)
}

start_match :: proc(app: ^App) {
	previous_id := app.profile.id
	if app.profile.id == 0 do app.profile.id = max(1, rand.uint64())
	memory := match_contract.Memory_Policy.Obliviate if app.next_obliviate else .Remember
	match := local_data.new_match(app.next_side, app.next_difficulty, rand.uint64(), memory)
	local_data.enable_match_social(&match, &app.profile)
	append(&app.profile.matches, match)
	if !persist(app) {
		pop(&app.profile.matches)
		app.profile.id = previous_id
		return
	}
	set_game(app, chess.new_game())
	set_status(app, "")
}

commit_move :: proc(app: ^App, revision: Match_Revision, actor: match_contract.Participant_Kind, move: chess.Move,
                    intent: Maybe(Human_Move_Intent) = nil) -> bool {
	match := current_match(app)
	if match == nil || revision != match_revision(app) || app.game.outcome != .Playing do return false
	switch actor {
	case .Human:
		if app.game.position.turn != match.human_side do return false
	case .Engine:
		order := local_data.pending_order(match)
		if app.game.position.turn == match.human_side || order == nil || order.chosen != move || intent != nil do return false
	}
	decision: Maybe(local_data.Social_Decision)
	if social, has_intent := intent.?; has_intent {
		decision = local_data.social_decision(match, &app.game, social.offer, social.kind, move)
		if decision == nil do return false
	}
	previous := app.game.position
	outcome := app.game.outcome
	if !chess.play(&app.game, move) do return false
	append(&match.moves, move)
	if recorded, has_decision := decision.?; has_decision do append(&match.social_decisions, recorded)
	if !persist_match_change(app, match) {
		// Keep the displayed position consistent with the last successful save.
		pop(&match.moves)
		if decision != nil do pop(&match.social_decisions)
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
	human_receipt_committed(app, app.animation.receipt)
	return true
}

claim_local_draw :: proc(app: ^App, revision: Match_Revision, reason: chess.Outcome) {
	match := current_match(app)
	if match == nil || revision != match_revision(app) ||
	   app.game.position.turn != match.human_side || !chess.claim_draw(&app.game, reason) {
		return
	}
	match.draw = reason
	if !persist_match_change(app, match) {
		match.draw = .Playing
		app.game.outcome = .Playing
		return
	}
	app.selected = chess.NO_SQUARE
	app.human.preview = nil
	set_status(app, "")
}

persist_match_change :: proc(app: ^App, match: ^local_data.Match) -> bool {
	settlement, eligible := local_data.prepare_settlement(&app.profile, match, &app.game).?
	if eligible do match.settlement = settlement
	if !persist(app) {
		if eligible do match.settlement = nil
		return false
	}
	if eligible {
		local_data.project_settlement(&app.profile, len(app.profile.matches) - 1, &app.game)
		if settlement.tactic != nil || len(match.social_decisions) > 0 do local_data.refresh_roster_tactics(&app.profile)
	}
	return true
}

persist :: proc(app: ^App) -> bool {
	error := local_data.save_profile(app.profile_path, &app.profile)
	if error == .None do return true
	set_status(app, fmt.tprintf("Could not save the profile (%v).", error))
	return false
}
