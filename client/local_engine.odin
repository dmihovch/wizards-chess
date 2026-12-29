package client

import "core:slice"
import "core:thread"
import "../shared/chess"
import "../shared/local_data"
import "../shared/match_contract"

// A job owns its snapshot and history until the worker is joined.
Engine_Request :: struct {
	revision: Match_Revision,
	position: chess.Position,
	history: []chess.Move,
	difficulty: local_data.Difficulty,
	preset_version: match_contract.Policy_Version,
}

Engine_Reply :: struct {
	revision: Match_Revision,
	candidate: Maybe(chess.Move),
}

Engine_Search :: #type proc(request: ^Engine_Request) -> Engine_Reply

Engine_Job :: struct {
	worker: ^thread.Thread,
	search: Engine_Search,
	request: Engine_Request,
	reply: Engine_Reply,
}

release_engine_job :: proc(job: ^Engine_Job) {
	if job.worker != nil do thread.destroy(job.worker)
	delete(job.request.history)
	job^ = {}
}

update_engine :: proc(app: ^App, elapsed: f32) {
	if app.engine.worker != nil {
		if !thread.is_done(app.engine.worker) do return
		requested := app.engine.request.revision
		reply := app.engine.reply
		release_engine_job(&app.engine)
		if requested == match_revision(app) do accept_engine_reply(app, reply)
		return
	}

	match := current_match(app)
	if match == nil || app.game.outcome != .Playing || app.engine_paused ||
	   app.game.position.turn == match.human_side || app.animation.elapsed < app.animation.duration {
		return
	}

	if order := local_data.pending_order(match); order != nil {
		if app.opponent_exchange.count == 0 {
			app.opponent_exchange = opponent_captions(&app.game, order^, match.orders[:], match.opponent_seed)
		}
		exchange := &app.opponent_exchange
		exchange.elapsed += elapsed
		if (app.captions_hidden && !voice_presents_exchange(app)) || opponent_line_index(exchange) == exchange.count {
			if commit_move(app, match_revision(app), .Engine, order.chosen) {
				exchange^ = {}
			} else {
				app.engine_paused = true
			}
		}
		return
	}

	history, allocation_error := slice.clone(match.moves[:])
	if allocation_error != nil {
		app.engine_paused = true
		set_status(app, "Could not copy the position history for the engine.")
		return
	}
	app.engine = {
		request = {match_revision(app), app.game.position, history, match.difficulty, match.engine_preset_version},
		search = app.engine_search,
	}
	if app.engine.search == nil do app.engine.search = search_builtin
	app.engine.worker = thread.create_and_start_with_poly_data(&app.engine, run_engine_job)
	if app.engine.worker == nil {
		release_engine_job(&app.engine)
		app.engine_paused = true
		set_status(app, "Could not start the engine search.")
	}
}

accept_engine_reply :: proc(app: ^App, reply: Engine_Reply) {
	match := current_match(app)
	if match == nil || reply.revision != match_revision(app) || app.game.outcome != .Playing ||
	   app.game.position.turn == match.human_side || local_data.pending_order(match) != nil {
		return
	}

	candidate, found := reply.candidate.?
	if !found || !chess.is_legal(&app.game.position, candidate) {
		app.engine_paused = true
		set_status(app, "The engine could not choose a legal move.")
		return
	}
	order := match_contract.resolve_opponent_order(&app.game.position, candidate, match.opponent_seed, reply.revision.ply)
	append(&match.orders, order)
	if !persist(app) {
		pop(&match.orders)
		app.engine_paused = true
		return
	}
	app.opponent_exchange = opponent_captions(&app.game, order, match.orders[:], match.opponent_seed)
}

@(private)
run_engine_job :: proc(job: ^Engine_Job) {
	job.reply = job.search(&job.request)
}

@(private)
search_builtin :: proc(request: ^Engine_Request) -> Engine_Reply {
	reply := Engine_Reply{revision = request.revision}
	if request.preset_version != local_data.ENGINE_PRESET_VERSION do return reply
	if move, found := chess.engine_move(&request.position, int(request.difficulty) + 1); found {
		reply.candidate = move
	}
	return reply
}
