package client

import "core:strings"
import "vendor:raylib"
import "../shared/local_data"

PIECE_SLOT_NAMES :: [local_data.ROSTER_SIZE]cstring{
	"a-file rook", "b-file knight", "c-file bishop", "Queen", "King", "f-file bishop", "g-file knight", "h-file rook",
	"a-file pawn", "b-file pawn", "c-file pawn", "d-file pawn", "e-file pawn", "f-file pawn", "g-file pawn", "h-file pawn",
}

draw_roster_panel :: proc(app: ^App, width: f32) {
	slot_names := PIECE_SLOT_NAMES
	draw_ui_text(raylib.TextFormat("Personal rating %.2f", rating_points(local_data.profile_rating(&app.profile))),
		18, 52, 19, raylib.BLACK)
	columns := [?]i32{18, 217, 291, 375, 466, 547, 626}
	headers := [?]cstring{"Piece", "Trust", "Moves", "Captures", "Taken", "Good", "Blunders"}
	for header, index in headers do draw_ui_text(header, columns[index], 84, UI_TEXT_SIZE, raylib.DARKGRAY)

	for piece, index in app.profile.roster {
		y := i32(106 + 20 * index)
		bounds := raylib.Rectangle{12, f32(y - 2), width - 24, 20}
		if raylib.CheckCollisionPointRec(raylib.GetMousePosition(), bounds) && raylib.IsMouseButtonReleased(.LEFT) {
			app.roster_selection = index
			if app.roster_peer == index do app.roster_peer = (index + 1) % local_data.ROSTER_SIZE
			app.edit_piece_name = false
			set_status(app, "")
		}
		if index == app.roster_selection {
			raylib.DrawRectangleRec(bounds, raylib.SKYBLUE)
		} else if index % 2 == 0 {
			raylib.DrawRectangleRec(bounds, UI_ALTERNATE_ROW)
		}
		name := slot_names[index]
		if app.profile.piece_names[index] != "" do name = raylib.TextFormat("%s", app.profile.piece_names[index])
		raylib.BeginScissorMode(columns[0], y - 2, columns[1] - columns[0] - 10, 20)
		draw_ui_text(name, columns[0], y, UI_TEXT_SIZE, raylib.BLACK)
		raylib.EndScissorMode()
		values := [?]int{local_data.piece_trust(piece), piece.moves, piece.captures, piece.losses, piece.good_moves, piece.blunders}
		for value, column in values do draw_ui_text(raylib.TextFormat("%d", value), columns[column + 1], y, UI_TEXT_SIZE, raylib.BLACK)
	}
	index := app.roster_selection
	piece := app.profile.roster[index]
	if app.edit_piece_name {
		text_field({18, 435, 265, 29}, app.piece_name[:], &app.name_field_active, &app.name_field_selected)
		if button({291, 435, 78, 29}, "Save name") do save_piece_name(app, index)
		if button({377, 435, 78, 29}, "Cancel") || raylib.IsKeyPressed(.ESCAPE) do app.edit_piece_name = false
	} else {
		draw_ui_text(raylib.TextFormat("%s  |  %d remembered games  |  %d of %d moves assessed",
			slot_names[index], piece.games, piece.good_moves + piece.blunders, piece.moves),
			18, 441, UI_TEXT_SIZE, raylib.DARKGRAY)
		if button({width - 122, 434, 105, 29}, "Rename piece") {
			app.piece_name = {}
			copy(app.piece_name[:], app.profile.piece_names[index])
			app.edit_piece_name = true
			app.name_field_active, app.name_field_selected = true, true
			set_status(app, "")
		}
	}
	links := [?]local_data.Evidence_Link{piece.capture_link, piece.loss_link, piece.tactic_link, piece.social_link}
	labels := [?]cstring{"Last capture", "Last time taken", "Last assessment", "Last social event"}
	has_evidence := false
	for link, column in links {
		if link.ply == 0 do continue
		has_evidence = true
		if button({18 + 150 * f32(column), 475, 142, 29}, labels[column]) {
			open_match_review(app, link.match_index, link.ply)
		}
	}
	if !has_evidence {
		draw_ui_text("Capture, tactical and social evidence appears after remembered games.",
			18, 480, UI_TEXT_SIZE, raylib.DARKGRAY)
	}
	if app.roster_peer == index do app.roster_peer = (index + 1) % local_data.ROSTER_SIZE
	peer := app.roster_peer
	if button({18, 510, 106, 27}, "Next ally") {
		peer = (peer + 1) % local_data.ROSTER_SIZE
		if peer == index do peer = (peer + 1) % local_data.ROSTER_SIZE
		app.roster_peer = peer
	}
	allegiance := local_data.peer_allegiance(&app.profile, index, peer)
	relation := "Friend" if allegiance >= local_data.FRIEND_AFFINITY else "Ally"
	raylib.BeginScissorMode(132, 509, i32(width) - 278, 29)
	draw_ui_text(raylib.TextFormat("%s -> %s  |  %s  %d", roster_name(&app.profile, index),
		roster_name(&app.profile, peer), relation, allegiance), 132, 515, UI_TEXT_SIZE, raylib.DARKGRAY)
	raylib.EndScissorMode()
	voices := [local_data.Piece_Voice]cstring{.Auto = "Voice auto", .Low = "Lower voice", .High = "Higher voice"}
	current_voice := app.profile.piece_voices[index]
	if button({width - 138, 510, 121, 27}, voices[current_voice]) {
		app.profile.piece_voices[index] = local_data.Piece_Voice((int(current_voice) + 1) % len(voices))
		if !persist(app) do app.profile.piece_voices[index] = current_voice
	}
}

@(private)
save_piece_name :: proc(app: ^App, index: int) {
	name := strings.trim_space(string(cstring(&app.piece_name[0])))
	if !local_data.valid_piece_name(name) {
		set_status(app, "Enter a valid name within 28 bytes.")
		return
	}
	previous := app.profile.piece_names[index]
	if previous != name {
		app.profile.piece_names[index] = strings.clone(name)
		if !persist(app) {
			delete(app.profile.piece_names[index])
			app.profile.piece_names[index] = previous
			return
		}
		delete(previous)
	}
	app.edit_piece_name = false
	set_status(app, "")
}
