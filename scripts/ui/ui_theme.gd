class_name UiTheme
extends RefCounted
## Tactical dark-slate palette and reusable Control builders (gd.html blueprint).

const PAPER := Color(0.059, 0.071, 0.086, 1.0)     # #0F1216
const BAND := Color(0.086, 0.106, 0.133, 0.96)     # #161B22
const CARD := Color(0.102, 0.125, 0.161, 0.92)     # #1A2029
const HAIR := Color(0.149, 0.176, 0.216, 1.0)      # #262D37
const INK := Color(0.949, 0.961, 0.973, 1.0)       # #F2F5F8
const INK2 := Color(0.784, 0.820, 0.863, 1.0)      # #C8D1DC
const MUTED := Color(0.639, 0.682, 0.737, 1.0)     # #A3AEBC
const EMERALD := Color(0.180, 0.898, 0.616, 1.0)   # #2EE59D
const EMERALD_DARK := Color(0.07, 0.34, 0.23, 1.0)
const BLUE := Color(0.345, 0.651, 1.0, 1.0)        # #58A6FF
const RED := Color(1.0, 0.278, 0.278, 1.0)         # #FF4747
const AMBER := Color(1.0, 0.706, 0.231, 1.0)       # #FFB43B


static func panel_box(bg: Color = BAND, border: Color = HAIR, radius: int = 6, margin: int = 16) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	panel.add_theme_stylebox_override("panel", style)
	return panel


static func apply_button_style(btn: Button, accent: Color = EMERALD, primary := false) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(accent.r * 0.22, accent.g * 0.22, accent.b * 0.22, 0.95) if primary else CARD
	normal.border_color = accent if primary else HAIR
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(5)
	normal.set_content_margin_all(10)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(accent.r * 0.34, accent.g * 0.34, accent.b * 0.34, 0.98) if primary else Color(0.14, 0.17, 0.22, 0.98)
	hover.border_color = accent

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(accent.r * 0.45, accent.g * 0.45, accent.b * 0.45, 1.0)
	pressed.border_color = accent

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_color_override("font_color", INK)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)


static func button(text: String, font_size: int = 18, primary := false, accent: Color = EMERALD) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.add_theme_font_size_override("font_size", font_size)
	apply_button_style(btn, accent, primary)
	return btn


static func label(text: String, font_size: int = 16, color: Color = INK2, outline := false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	if outline:
		lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		lbl.add_theme_constant_override("outline_size", 4)
	return lbl


static func badge(text: String, color: Color = EMERALD) -> PanelContainer:
	var box := panel_box(Color(color.r, color.g, color.b, 0.14), Color(color.r, color.g, color.b, 0.55), 4, 4)
	var lbl := label(text, 12, color)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(lbl)
	return box


static func draw_cs2_crosshair(canvas: CanvasItem, centre: Vector2, spread_gap: float = 0.0, recoil_offset: Vector2 = Vector2.ZERO) -> void:
	var col := Settings.crosshair_color()
	var outline_col := Color(0.0, 0.0, 0.0, col.a * 0.85)
	var pos := centre + recoil_offset
	var len_px := Settings.crosshair_length
	var thick := Settings.crosshair_thickness
	var outline_w := Settings.crosshair_outline_thickness
	var gap := Settings.crosshair_gap
	if Settings.crosshair_style == 0:
		gap += spread_gap
	elif Settings.crosshair_style == 1:
		gap += spread_gap * 0.45

	if Settings.crosshair_style != 3:
		var dirs: Array[Vector2] = [Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
		if not Settings.crosshair_t_style:
			dirs.append(Vector2.UP)
		for dir in dirs:
			var p1 := pos + dir * gap
			var p2 := pos + dir * (gap + len_px)
			if Settings.crosshair_outline:
				canvas.draw_line(p1 - dir * outline_w * 0.5, p2 + dir * outline_w * 0.5, outline_col, thick + outline_w * 2.0)
			canvas.draw_line(p1, p2, col, thick)

	if Settings.crosshair_dot or Settings.crosshair_style == 3:
		var dot_r := maxf(thick * 0.65, 1.5)
		if Settings.crosshair_outline:
			canvas.draw_circle(pos, dot_r + outline_w * 0.85, outline_col)
		canvas.draw_circle(pos, dot_r, col)
