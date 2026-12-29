package client

import "core:c"
import "core:math"
import "vendor:raylib"

UI_BACKGROUND :: raylib.Color{231, 231, 231, 255}
UI_CONTROL_BACKGROUND :: raylib.Color{211, 211, 211, 255}
UI_ALTERNATE_ROW :: raylib.Color{222, 222, 222, 255}
UI_FIELD_BACKGROUND :: raylib.Color{240, 240, 240, 255}
UI_TEXT_SIZE :: 18
UI_FONT_ATLAS_SIZE :: 48
UI_LETTER_SPACING :: f32(1.0 / 24.0)

// The native window owns this font for the lifetime of its graphics context.
@(private)
ui_font: raylib.Font

load_ui_font :: proc() {
	font_bytes := #load("../assets/fonts/Almendra/Almendra-Bold.ttf", []byte)
	// Include the bundled face's Latin repertoire for names, paths, and dialogue punctuation.
	ranges := [?][2]rune{
		{0x20, 0x7e}, {0xa0, 0xac}, {0xae, 0xff}, {0x127, 0x129}, {0x131, 0x135},
		{0x137, 0x138}, {0x13f, 0x144}, {0x152, 0x154}, {0x156, 0x159}, {0x237, 0x237},
		{0x2c6, 0x2c7}, {0x2da, 0x2da}, {0x2dc, 0x2dc}, {0x307, 0x307},
		{0x2013, 0x2014}, {0x2018, 0x201a}, {0x201c, 0x201e}, {0x2022, 0x2022},
		{0x2026, 0x2026}, {0x2039, 0x203a}, {0x2044, 0x2044}, {0x20ac, 0x20ac},
	}
	codepoints := make([dynamic]rune, 0, 256, context.temp_allocator)
	for span in ranges {
		for codepoint in span[0]..=span[1] do append(&codepoints, codepoint)
	}
	ui_font = raylib.GetFontDefault()
	font := raylib.LoadFontFromMemory(".ttf", raw_data(font_bytes), c.int(len(font_bytes)), UI_FONT_ATLAS_SIZE,
		raw_data(codepoints[:]), c.int(len(codepoints)))
	if font.glyphs == ui_font.glyphs do return
	if font.texture.id == 0 || !raylib.IsFontValid(font) {
		raylib.UnloadFont(font)
		return
	}
	raylib.GenTextureMipmaps(&font.texture)
	raylib.SetTextureFilter(font.texture, .TRILINEAR)
	ui_font = font
}

unload_ui_font :: proc() {
	if ui_font.glyphs != raylib.GetFontDefault().glyphs do raylib.UnloadFont(ui_font)
	ui_font = {}
}

draw_ui_text :: proc(text: cstring, x, y, size: c.int, color: raylib.Color) {
	raylib.DrawTextEx(ui_font, text, {f32(x), f32(y)}, f32(size), f32(size) * UI_LETTER_SPACING, color)
}

measure_ui_text :: proc(text: cstring, size: c.int) -> c.int {
	width := raylib.MeasureTextEx(ui_font, text, f32(size), f32(size) * UI_LETTER_SPACING).x
	return c.int(math.ceil(width))
}

fit_ui_text :: proc(text: cstring, size, available_width: c.int) -> c.int {
	width := max(1, measure_ui_text(text, size))
	return clamp(size * available_width / width, 1, size)
}
