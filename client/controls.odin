package client

import "core:c"
import "core:unicode/utf8"
import "vendor:raylib"

button :: proc(bounds: raylib.Rectangle, label: cstring) -> bool {
	hovered := raylib.CheckCollisionPointRec(raylib.GetMousePosition(), bounds)
	background := raylib.SKYBLUE if hovered else raylib.LIGHTGRAY
	raylib.DrawRectangleRec(bounds, background)
	raylib.DrawRectangleLinesEx(bounds, 1, raylib.DARKGRAY)
	width := raylib.MeasureText(label, 16)
	raylib.DrawText(label, c.int(bounds.x + (bounds.width - f32(width)) / 2), c.int(bounds.y + (bounds.height - 16) / 2), 16, raylib.BLACK)
	return hovered && raylib.IsMouseButtonReleased(.LEFT)
}

text_field :: proc(bounds: raylib.Rectangle, buffer: []byte, active, selected: ^bool) {
	if raylib.IsMouseButtonPressed(.LEFT) {
		hovered := raylib.CheckCollisionPointRec(raylib.GetMousePosition(), bounds)
		selected^ = hovered && !active^
		active^ = hovered
	}
	value := cstring(raw_data(buffer))
	length := len(value)
	if active^ {
		modifier := raylib.IsKeyDown(.LEFT_CONTROL) || raylib.IsKeyDown(.RIGHT_CONTROL) ||
			raylib.IsKeyDown(.LEFT_SUPER) || raylib.IsKeyDown(.RIGHT_SUPER)
		if modifier && raylib.IsKeyPressed(.A) do selected^ = true
		if raylib.IsKeyPressed(.BACKSPACE) || raylib.IsKeyPressedRepeat(.BACKSPACE) {
			_, width := utf8.decode_last_rune_in_string(string(value))
			length = 0 if selected^ else length - min(length, width)
			selected^ = false
		}
		if modifier && raylib.IsKeyPressed(.V) {
			if selected^ do length = 0
			selected^ = false
			for character in string(raylib.GetClipboardText()) {
				append_path_character(buffer, &length, character)
			}
		}
		for key := raylib.GetCharPressed(); key > 0; key = raylib.GetCharPressed() {
			if modifier do continue
			if selected^ do length = 0
			selected^ = false
			append_path_character(buffer, &length, rune(key))
		}
		buffer[length] = 0
	}
	border := raylib.BLUE if active^ else raylib.GRAY
	raylib.DrawRectangleRec(bounds, raylib.SKYBLUE if active^ && selected^ else raylib.WHITE)
	raylib.DrawRectangleLinesEx(bounds, 1, border)
	width := raylib.MeasureText(value, 16)
	offset := max(0, width - c.int(bounds.width - 14)) if active^ else 0
	raylib.BeginScissorMode(c.int(bounds.x + 7), c.int(bounds.y), c.int(bounds.width - 14), c.int(bounds.height))
	raylib.DrawText(value, c.int(bounds.x + 7) - offset, c.int(bounds.y + (bounds.height - 16) / 2), 16, raylib.BLACK)
	raylib.EndScissorMode()
}

append_path_character :: proc(buffer: []byte, length: ^int, character: rune) {
	if character < 32 || character == 127 do return
	encoded, width := utf8.encode_rune(character)
	if length^ + width >= len(buffer) do return
	length^ += copy(buffer[length^:], encoded[:width])
}
