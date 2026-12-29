package client

import "vendor:raylib"
import "../shared/chess"
import "../shared/local_data"
import "../shared/match_contract"

REVIEW_PANEL_HEIGHT :: 214

open_match_review :: proc(app: ^App, index: int, ply: int = -1) {
	if len(app.profile.matches) == 0 {
		chess.destroy_game(&app.review_game)
		delete(app.review_social)
		app.review_social = nil
		app.view = .Review
		set_status(app, "")
		return
	}
	if index < 0 || index >= len(app.profile.matches) do return
	match := &app.profile.matches[index]
	game, restored := local_data.restore_match(match)
	if !restored {
		set_status(app, "Could not replay the selected game.")
		return
	}
	chess.destroy_game(&app.review_game)
	app.review_game = game
	app.review_match = index
	app.review_ply = len(game.moves) if ply < 0 else clamp(ply, 0, len(game.moves))
	app.review_effect_ply = -1
	refresh_review_social(app, match)
	app.review_camera = default_camera(match.human_side)
	app.view = .Review
	set_status(app, "")
}

draw_review_panel :: proc(app: ^App, width: f32) {
	if len(app.profile.matches) == 0 {
		draw_ui_text("Game history will appear here after you start a game.", 18, 58, 18, raylib.DARKGRAY)
		return
	}
	if app.review_match > 0 && button({width - 251, 49, 114, 28}, "Previous game") {
		open_match_review(app, app.review_match - 1)
	}
	if app.review_match + 1 < len(app.profile.matches) && button({width - 129, 49, 112, 28}, "Next game") {
		open_match_review(app, app.review_match + 1)
	}
	match := &app.profile.matches[app.review_match]
	game := &app.review_game
	label := raylib.TextFormat("Game %d of %d  |  %s  |  %s", app.review_match + 1, len(app.profile.matches),
		difficulty_text(match.difficulty), "White" if match.human_side == .White else "Black")
	draw_ui_text(label, 18, 52, 19, raylib.BLACK)
	outcome := outcome_text(game.outcome) if game.outcome != .Playing else "Unfinished game"
	draw_ui_text(raylib.TextFormat("%s", outcome), 18, 81, UI_TEXT_SIZE, raylib.BLACK)
	setup, eligible := match.progression.?
	result, settled := match.settlement.?
	if settled {
		draw_ui_text(rating_receipt_text(result.rating), 18, 103, UI_TEXT_SIZE, raylib.DARKGRAY)
	} else if eligible {
		draw_ui_text(raylib.TextFormat("Provisional anchor %.0f  |  Rating settles when the game finishes",
			rating_points(setup.anchor)), 18, 103, UI_TEXT_SIZE, raylib.DARKGRAY)
	} else {
		draw_ui_text("Earlier save  |  Unrated", 18, 103, UI_TEXT_SIZE, raylib.DARKGRAY)
	}
	if eligible {
		memory := "Obliviate  |  Lifetime roster skipped" if setup.memory == .Obliviate else "Remember pieces"
		tactic, assessed := result.tactic.?
		if assessed {
			detail := "Checkmate delivered" if tactic.kind == .Good_Move else "Mate allowed with a safe alternative"
			draw_ui_text(raylib.TextFormat("%s  |  %s at ply %d", memory, detail, tactic.ply), 18, 125, UI_TEXT_SIZE, raylib.DARKGRAY)
			if button({width - 127, 118, 110, 26}, "Show evidence") do app.review_ply = tactic.ply
		} else {
			if result.assessment_pending {
				memory = "Remember pieces  |  Tactical assessment pending"
				if app.assessment_paused && button({width - 150, 118, 133, 26}, "Retry assessment") {
					app.assessment_paused = false
					set_status(app, "")
				}
			} else if settled && setup.memory == .Remember {
				memory = "Remember pieces  |  No verified tactical evidence"
			}
			draw_ui_text(raylib.TextFormat("%s", memory), 18, 125, UI_TEXT_SIZE, raylib.DARKGRAY)
		}
	}

	last_ply := len(game.moves)
	if button({width - 442, 147, 77, 27}, "Start") do app.review_ply = 0
	if button({width - 357, 147, 119, 27}, "Previous move") || raylib.IsKeyPressed(.LEFT) {
		app.review_ply = max(0, app.review_ply - 1)
	}
	if button({width - 230, 147, 120, 27}, "Next move") || raylib.IsKeyPressed(.RIGHT) {
		app.review_ply = min(last_ply, app.review_ply + 1)
	}
	if button({width - 102, 147, 85, 27}, "End") do app.review_ply = last_ply
	variation := ""
	notation: [5]byte
	alternative: [5]byte
	if app.review_ply > 0 {
		variation = chess.write_uci(game.moves[app.review_ply - 1].move, &notation)
	}
	raylib.BeginScissorMode(18, 147, i32(width) - 465, 27)
	if tactic, assessed := result.tactic.?; assessed && tactic.ply == app.review_ply && tactic.alternative != nil {
		countermove := chess.write_uci(tactic.alternative.?, &alternative)
		draw_ui_text(raylib.TextFormat("Ply %d  %s  |  Safe %s", app.review_ply, variation, countermove),
			18, 154, UI_TEXT_SIZE, raylib.BLACK)
	} else {
		move_label := raylib.TextFormat("Ply %d of %d   %s", app.review_ply, last_ply, variation)
		if app.review_ply > 0 && game.moves[app.review_ply - 1].captured.kind != .Empty {
			captured := game.moves[app.review_ply - 1].captured.kind
			move_label = raylib.TextFormat("Ply %d   %s takes %s", app.review_ply, variation, piece_role_name(captured))
		}
		draw_ui_text(move_label, 18, 154, UI_TEXT_SIZE, raylib.BLACK)
	}
	raylib.EndScissorMode()
	draw_social_evidence(app, width)
}

refresh_review_social :: proc(app: ^App, match: ^local_data.Match) {
	delete(app.review_social)
	app.review_social = local_data.social_effects(match, &app.review_game, context.allocator)
}

@(private)
draw_social_evidence :: proc(app: ^App, width: f32) {
	if app.review_effect_ply != app.review_ply {
		app.review_effect_ply = app.review_ply
		app.review_effect_index = 0
	}
	first, count := 0, 0
	for effect, index in app.review_social {
		if effect.cause_ply == app.review_ply {
			if count == 0 do first = index
			count += 1
		} else if count > 0 {
			break
		}
	}
	if count == 0 {
		if len(app.review_social) > 0 && button({18, 180, 143, 26}, "First social event") {
			app.review_ply = app.review_social[0].cause_ply
		}
		return
	}
	app.review_effect_index = clamp(app.review_effect_index, 0, count - 1)
	if count > 1 && button({width - 151, 180, 134, 26}, "Next effect") {
		app.review_effect_index = (app.review_effect_index + 1) % count
	}
	effect := app.review_social[first + app.review_effect_index]
	name := roster_name(&app.profile, effect.roster_index)
	stage := social_stage_text(effect.stage)
	label := raylib.TextFormat("%s  |  %s  |  Trust %d to %d", stage, name, effect.before, effect.after)
	if subject, directed := effect.peer_subject.?; directed {
		label = raylib.TextFormat("%s  |  %s -> %s  |  Allegiance %d to %d", stage, name,
			roster_name(&app.profile, subject), effect.before, effect.after)
	}
	raylib.BeginScissorMode(18, 180, i32(width) - 181, 26)
	draw_ui_text(label, 18, 185, UI_TEXT_SIZE, raylib.DARKGRAY)
	raylib.EndScissorMode()
}

rating_points :: proc(value: i32) -> f64 {
	return f64(value) / match_contract.RATING_SCALE
}

rating_receipt_text :: proc(receipt: match_contract.Personal_Rating_Receipt) -> cstring {
	return raylib.TextFormat("Rating %.2f to %.2f  |  Provisional anchor %.0f",
		rating_points(receipt.before), rating_points(receipt.after), rating_points(receipt.anchor))
}
