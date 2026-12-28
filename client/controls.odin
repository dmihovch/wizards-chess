package client

import "core:c"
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

text_field :: proc(bounds: raylib.Rectangle, buffer: []byte, active: ^bool) {
	if raylib.IsMouseButtonPressed(.LEFT) {
		active^ = raylib.CheckCollisionPointRec(raylib.GetMousePosition(), bounds)
	}
	value := cstring(raw_data(buffer))
	length := len(value)
	if active^ {
		if raylib.IsKeyPressed(.BACKSPACE) || raylib.IsKeyPressedRepeat(.BACKSPACE) {
			length = max(0, length - 1)
		}
		if raylib.IsKeyDown(.LEFT_CONTROL) && raylib.IsKeyPressed(.V) {
			for character in string(raylib.GetClipboardText()) {
				if length == len(buffer) - 1 do break
				if 32 <= character && character < 127 {
					buffer[length] = byte(character)
					length += 1
				}
			}
		}
		for key := raylib.GetCharPressed(); key > 0; key = raylib.GetCharPressed() {
			if key >= 32 && key < 127 && length < len(buffer) - 1 {
				buffer[length] = byte(key)
				length += 1
			}
		}
		buffer[length] = 0
	}
	border := raylib.BLUE if active^ else raylib.GRAY
	raylib.DrawRectangleRec(bounds, raylib.WHITE)
	raylib.DrawRectangleLinesEx(bounds, 1, border)
	raylib.DrawText(value, c.int(bounds.x + 7), c.int(bounds.y + (bounds.height - 16) / 2), 16, raylib.BLACK)
}
