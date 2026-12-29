package client

import "core:fmt"
import "core:strings"
import "vendor:raylib"
import "../shared/chess"
import "../shared/local_data"
import "../shared/match_contract"
import "../shared/voice_contract"

PLAY_PANEL_BASE :: f32(184)
HUMAN_PANEL_TOP :: f32(185)
MAX_REPLY_BYTES :: 140
MAX_MOOD_NUDGE :: 8

Human_Move_Intent :: struct {
	offer: local_data.Social_Offer,
	kind: match_contract.Decision_Kind,
}

Human_Move_Preview :: struct {
	revision: Match_Revision,
	move: chess.Move,
	offer: Maybe(local_data.Social_Offer),
	choosing_substitute, alternate_ready: bool,
}

Human_Playtest :: struct {
	preview: Maybe(Human_Move_Preview),
	working: local_data.Social_State,
	talk_target: Maybe(chess.Square),
	encouragement: [local_data.ROSTER_SIZE]int,
	reply: [MAX_REPLY_BYTES + 1]byte,
	reply_active, reply_selected: bool,
	line: [184]byte,
	event_line: [184]byte,
}

play_panel_height :: proc(app: ^App) -> f32 {
	if current_match(app) == nil || app.game.outcome != .Playing do return PLAY_PANEL_BASE
	if app.human.preview != nil || app.human.talk_target != nil do return 274
	if has_voice_order(app) do return 250
	return 222
}

human_voice_target :: proc(app: ^App) -> chess.Square {
	if current_match(app) == nil || app.game.outcome != .Playing do return chess.NO_SQUARE
	if target, talking := app.human.talk_target.?; talking && is_friendly_square(app, target) do return target
	inspected := inspected_board_square(app)
	if is_friendly_square(app, inspected) do return inspected
	return board_inspection_target(app)
}

@(private)
is_friendly_square :: proc(app: ^App, square: chess.Square) -> bool {
	if !chess.is_valid_square(square) do return false
	piece := app.game.position.board[square]
	return piece.kind != .Empty && piece.side == app_side(app)
}

stage_human_move :: proc(app: ^App, move: chess.Move) {
	match := current_match(app)
	if match == nil || app.game.outcome != .Playing || app.game.position.turn != match.human_side ||
	   !chess.is_legal(&app.game.position, move) {
		return
	}
	revision := match_revision(app)
	if preview, staged := app.human.preview.?; staged && preview.revision == revision && preview.choosing_substitute {
		offer := preview.offer.?
		if _, allowed := local_data.social_decision(match, &app.game, offer, .Bargain, move).?; allowed {
			preview.move = move
			preview.alternate_ready = true
			app.human.preview = preview
			set_status(app, "")
		} else {
			set_status(app, "That move does not meet the bargain.")
		}
		return
	}
	app.human.preview = Human_Move_Preview{revision = revision, move = move,
		offer = local_data.social_offer(&app.profile, match, &app.game, move)}
	app.human.reply_active = false
	app.selected = move.from
	app.view = .Play
	set_status(app, "")
}

update_human_shortcuts :: proc(app: ^App) -> bool {
	if app.human.reply_active || voice_is_editing(app) do return true
	if app.promoting {
		keys := [4]raylib.KeyboardKey{.ONE, .TWO, .THREE, .FOUR}
		promotions := chess.PROMOTIONS
		for key, index in keys {
			if raylib.IsKeyPressed(key) {
				complete_promotion(app, promotions[index])
				break
			}
		}
		if raylib.IsKeyPressed(.ESCAPE) do app.promoting = false
		return true
	}

	preview, has_preview := app.human.preview.?
	if !has_preview do return false
	if preview.revision != match_revision(app) {
		app.human.preview = nil
		return false
	}
	if raylib.IsKeyPressed(.ESCAPE) {
		app.human.preview = nil
		set_status(app, "")
		return true
	}
	if preview.choosing_substitute && !preview.alternate_ready do return false
	if raylib.IsKeyPressed(.ENTER) || raylib.IsKeyPressed(.SPACE) {
		confirm_human_preview(app, preview)
	}
	return true
}

complete_promotion :: proc(app: ^App, kind: chess.Kind) {
	move := app.promotion
	move.promotion = kind
	app.promoting = false
	stage_human_move(app, move)
}

@(private)
confirm_human_preview :: proc(app: ^App, preview: Human_Move_Preview) {
	if preview.choosing_substitute && !preview.alternate_ready do return
	intent: Maybe(Human_Move_Intent)
	if offer, offered := preview.offer.?; offered {
		kind := match_contract.Decision_Kind.Bargain if preview.alternate_ready else .Override
		intent = Human_Move_Intent{offer, kind}
	}
	commit_move(app, preview.revision, .Human, preview.move, intent)
}

refresh_human_playtest :: proc(app: ^App) {
	if match := current_match(app); match != nil {
		app.human.working = local_data.working_social(&app.profile, match, &app.game)
	}
}

human_receipt_committed :: proc(app: ^App, receipt: chess.Receipt) {
	app.human.preview = nil
	if target, talking := app.human.talk_target.?; talking {
		if receipt.captured.kind != .Empty && receipt.captured_at == target {
			close_conversation(app)
		} else if receipt.move.from == target {
			app.human.talk_target = receipt.move.to
		} else if rook, castled := receipt.rook_move.?; castled && rook.from == target {
			app.human.talk_target = rook.to
		}
	}
	refresh_human_playtest(app)
	app.human.event_line = {}
	match := current_match(app)
	for effect in local_data.social_effects(match, &app.game) {
		if effect.cause_ply != len(app.game.moves) || effect.peer_subject != nil do continue
		fmt.bprintf(app.human.event_line[:len(app.human.event_line) - 1],
			"%s  |  %s  |  Trust %+d", roster_name(&app.profile, effect.roster_index),
			social_stage_text(effect.stage), effect.delta)
		break
	}
}

social_stage_text :: proc(stage: match_contract.Effect_Stage) -> string {
	switch stage {
	case .Bargain_Committed: return "Bargain honoured"
	case .Substitute_Captured: return "Substitute taken"
	case .Override_Committed: return "Order insisted"
	case .Override_Recovery: return "Trust partly restored"
	}
	return ""
}

roster_name :: proc(profile: ^local_data.Profile, index: int) -> string {
	if profile.piece_names[index] != "" do return profile.piece_names[index]
	names := PIECE_SLOT_NAMES
	return string(names[index])
}

draw_human_panel :: proc(app: ^App, width: f32) {
	if current_match(app) == nil || app.game.outcome != .Playing do return
	if preview, staged := app.human.preview.?; staged && !app.promoting {
		draw_human_preview(app, preview, width)
		return
	}
	if has_voice_order(app) {
		draw_voice_confirmation(app, 18, HUMAN_PANEL_TOP)
		return
	}

	target, talking := app.human.talk_target.?
	if talking && is_friendly_square(app, target) {
		draw_conversation(app, target, width)
		return
	}
	if target := human_voice_target(app); target != chess.NO_SQUARE {
		if button({18, HUMAN_PANEL_TOP, 112, 27}, "Talk to piece") {
			app.human.talk_target = target
			write_conversation_line(app, target, .Ask_Concern)
		}
	}
	if listening := voice_listening_text(app); listening != "" {
		draw_ui_text(raylib.TextFormat("%s", listening), 148, i32(HUMAN_PANEL_TOP + 6), UI_TEXT_SIZE, raylib.DARKGRAY)
	}
}

@(private)
draw_human_preview :: proc(app: ^App, preview: Human_Move_Preview, width: f32) {
	offer, offered := preview.offer.?
	substitute, has_substitute := offer.substitute.?
	notation: [5]byte
	uci := chess.write_uci(preview.move, &notation)
	label := raylib.TextFormat("Confirm move %s", uci)
	if offered {
		speaker := roster_name(&app.profile, offer.speaker)
		label = raylib.TextFormat("%s: I'd rather keep clear of that square.", speaker)
	}
	if preview.choosing_substitute {
		name := roster_name(&app.profile, substitute)
		if preview.alternate_ready {
			label = raylib.TextFormat("Confirm the bargain with %s on %s.", name, uci)
		} else {
			label = raylib.TextFormat("Choose a legal destination for %s.", name)
		}
	} else if offered && has_substitute {
		label = raylib.TextFormat("%s: Could %s take the risk instead?", roster_name(&app.profile, offer.speaker),
			roster_name(&app.profile, substitute))
	}
	raylib.BeginScissorMode(18, i32(HUMAN_PANEL_TOP), i32(width) - 36, 25)
	draw_ui_text(label, 18, i32(HUMAN_PANEL_TOP + 2), UI_TEXT_SIZE, raylib.BLACK)
	raylib.EndScissorMode()
	y := HUMAN_PANEL_TOP + 29
	if !preview.choosing_substitute || preview.alternate_ready {
		action: cstring = "Confirm move"
		if offered do action = "Insist" if !preview.alternate_ready else "Commit bargain"
		if button({18, y, 137, 29}, action) {
			confirm_human_preview(app, preview)
			return
		}
	}
	if offered && has_substitute && !preview.choosing_substitute {
		if button({163, y, 153, 29}, "Consider bargain") {
			for origin, index in match_contract.piece_origins(app.game.moves[:]) {
				if origin != chess.NO_SQUARE && is_friendly_square(app, chess.Square(index)) &&
				   local_data.roster_slot(origin) == substitute {
					draft := preview
					draft.choosing_substitute = true
					app.human.preview = draft
					app.selected = chess.Square(index)
					break
				}
			}
		}
	} else if preview.choosing_substitute {
		if button({163, y, 153, 29}, "Original order") {
			draft := preview
			draft.choosing_substitute, draft.alternate_ready = false, false
			draft.move = offer.candidate
			app.human.preview = draft
			app.selected = offer.candidate.from
		}
	}
	if button({324, y, 83, 29}, "Cancel") {
		app.human.preview = nil
		set_status(app, "")
	}
}

@(private)
draw_conversation :: proc(app: ^App, target: chess.Square, width: f32) {
	raylib.BeginScissorMode(18, i32(HUMAN_PANEL_TOP), i32(width) - 36, 24)
	draw_ui_text(cstring(&app.human.line[0]), 18, i32(HUMAN_PANEL_TOP + 1), UI_TEXT_SIZE, raylib.BLACK)
	raylib.EndScissorMode()
	y := HUMAN_PANEL_TOP + 26
	if button({18, y, 117, 27}, "Encourage") do write_conversation_line(app, target, .Encourage)
	if button({143, y, 122, 27}, "Ask concern") do write_conversation_line(app, target, .Ask_Concern)
	text_field({273, y, width - 462, 27}, app.human.reply[:], &app.human.reply_active, &app.human.reply_selected)
	if button({width - 181, y, 68, 27}, "Reply") || (app.human.reply_active && raylib.IsKeyPressed(.ENTER)) {
		reply := strings.trim_space(string(cstring(&app.human.reply[0])))
		if reply != "" {
			action := voice_contract.Quick_Action.Ask_Concern
			lowercase := strings.to_lower(reply, context.temp_allocator)
			if strings.contains(lowercase, "steady") || strings.contains(lowercase, "trust") ||
			   strings.contains(lowercase, "well done") {
				action = .Encourage
			}
			write_conversation_line(app, target, action)
			app.human.reply = {}
		}
	}
	if button({width - 105, y, 87, 27}, "Close talk") || raylib.IsKeyPressed(.ESCAPE) {
		close_conversation(app)
		return
	}
	if listening := voice_listening_text(app); listening != "" {
		draw_ui_text(raylib.TextFormat("%s", listening), 18, i32(y + 35), UI_TEXT_SIZE, raylib.DARKGRAY)
	}
}

@(private)
close_conversation :: proc(app: ^App) {
	app.human.talk_target = nil
	app.human.reply_active = false
	app.human.reply = {}
	app.human.line = {}
}

@(private)
write_conversation_line :: proc(app: ^App, target: chess.Square, action: voice_contract.Quick_Action) {
	origins := match_contract.piece_origins(app.game.moves[:])
	index := local_data.roster_slot(origins[target])
	name := roster_name(&app.profile, index)
	working := &app.human.working
	reply: string
	#partial switch action {
	case .Encourage:
		app.human.encouragement[index] = min(MAX_MOOD_NUDGE, app.human.encouragement[index] + 2)
		reply = "Much obliged. Steadier already."
	case .Ask_Concern:
		mood := working.mood[index] + app.human.encouragement[index]
		if mood < 0 {
			reply = "I'm still thinking about whom we lost."
		} else if working.trust[index] < local_data.INITIAL_TRUST {
			reply = "I would like a little care with my next order."
		} else {
			concerns := [3]string{"I'll do my part. Mind the others, won't you?",
				"Tell me what you need. I can hold steady.", "Keep me close enough to hear the order."}
			reply = concerns[index % len(concerns)]
		}
	case: return
	}
	app.human.line = {}
	fmt.bprintf(app.human.line[:len(app.human.line) - 1], "%s: %s", name, reply)
	speak_human_line(app, string(cstring(&app.human.line[0])), Voice_Tone(app.profile.piece_voices[index]))
}
