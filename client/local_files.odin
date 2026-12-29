package client

import "core:fmt"
import "core:os"
import "core:strings"
import "vendor:raylib"
import "../shared/chess"
import "../shared/local_data"

open_local_profile :: proc(base: string) -> (string, ^os.File) {
	directory, directory_error := os.join_path({base, "Wizards Chess"}, context.temp_allocator)
	if directory_error != nil {
		fmt.eprintln("Could not resolve the local save folder.")
		return "", nil
	}
	create_error := os.make_directory_all(directory, {.Read_User, .Write_User, .Execute_User})
	if create_error != nil && !(create_error == .Exist && os.is_directory(directory)) {
		fmt.eprintln("Could not create the local save folder.", directory)
		return "", nil
	}
	path, path_error := os.join_path({directory, "profile.json"}, context.allocator)
	if path_error != nil do return "", nil
	lock, lock_error := os.open(fmt.tprintf("%s.lock", path), {.Read, .Write, .Create}, {.Read_User, .Write_User})
	if lock_error != nil {
		fmt.eprintln("Could not open the local save lock.", lock_error)
		delete(path)
		return "", nil
	}
	if !lock_profile_file(lock) {
		fmt.eprintln("Could not lock the local save. Close any other Wizards Chess window and try again.")
		os.close(lock)
		delete(path)
		return "", nil
	}
	return path, lock
}

draw_archive_panel :: proc(app: ^App, width: f32) {
	path := string(cstring(&app.archive_path[0]))
	if app.confirm_import {
		draw_ui_text("Replace local data with this archive? Your current save will be backed up.", 18, 49, UI_TEXT_SIZE, raylib.DARKGRAY)
		raylib.BeginScissorMode(18, 72, raylib.GetScreenWidth() - 325, 34)
		draw_ui_text(raylib.TextFormat("%s", path), 18, 83, UI_TEXT_SIZE, raylib.BLACK)
		raylib.EndScissorMode()
		if button({width - 308, 75, 190, 30}, "Replace local data") {
			app.confirm_import = false
			import_local_data(app, path)
		}
		if button({width - 109, 75, 92, 30}, "Cancel") {
			app.confirm_import = false
			set_status(app, "")
		}
		return
	}
	draw_ui_text("Archive path", 18, 49, UI_TEXT_SIZE, raylib.DARKGRAY)
	text_field({18, 74, width - 238, 30}, app.archive_path[:], &app.edit_archive, &app.archive_selected)
	path = string(cstring(&app.archive_path[0]))
	if button({width - 209, 74, 92, 30}, "Export") {
		if path == "" {
			set_status(app, "Enter an archive path.")
		} else {
			error := local_data.export_profile(path, &app.profile)
			#partial switch error {
			case .None: set_status(app, "Exported all local games to the archive.")
			case .Already_Exists: set_status(app, "That file already exists. Choose a new file name.")
			case: set_status(app, fmt.tprintf("Could not export the archive (%v).", error))
			}
		}
	}
	if button({width - 109, 74, 92, 30}, "Import") {
		if path == "" {
			set_status(app, "Enter the path of an exported archive.")
		} else {
			app.confirm_import = true
			app.edit_archive = false
			set_status(app, "")
		}
	}
	if app.status == "" {
		set_status(app, fmt.tprintf("Local save: %s", app.profile_path))
	}
}

import_local_data :: proc(app: ^App, path: string) {
	incoming, load_error := local_data.load_profile(path)
	if load_error != .None {
		set_status(app, fmt.tprintf("Could not import the archive (%v).", load_error))
		return
	}
	defer local_data.destroy_profile(&incoming)

	game: chess.Game
	if len(incoming.matches) > 0 {
		restored, ok := local_data.restore_match(&incoming.matches[len(incoming.matches) - 1])
		if !ok {
			set_status(app, "Could not restore the imported match.")
			return
		}
		game = restored
	} else {
		game = chess.new_game()
	}
	defer chess.destroy_game(&game)

	if os.is_file(app.profile_path) && !backup_local_data(app) do return
	if error := local_data.save_profile(app.profile_path, &incoming); error != .None {
		set_status(app, fmt.tprintf("Could not save the imported profile (%v).", error))
		return
	}
	local_data.destroy_profile(&app.profile)
	app.profile, incoming = incoming, {}
	app.profile_generation += 1
	app.next_assessment_match = 0
	app.assessment_paused = false
	set_game(app, game)
	game = {}
	set_status(app, fmt.tprintf("Imported %d local games.", len(app.profile.matches)))
}

backup_local_data :: proc(app: ^App) -> bool {
	folder := os.dir(app.profile_path)
	file, open_error := os.create_temp_file(folder, "profile-before-import-*.json")
	if open_error != nil {
		set_status(app, "Could not create a backup of the current save.")
		return false
	}
	path := strings.clone(os.name(file), context.temp_allocator)
	if os.close(file) == nil && local_data.save_profile(path, &app.profile) == .None do return true
	os.remove(path)
	set_status(app, "Could not write a backup of the current save.")
	return false
}
