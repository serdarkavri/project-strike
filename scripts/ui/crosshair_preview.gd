class_name CrosshairPreview
extends Control
## Live interactive CS2 crosshair preview canvas inside Settings.

const BACKGROUNDS: Array[Color] = [
	Color(0.11, 0.13, 0.16),  # Dark Slate
	Color(0.55, 0.54, 0.50),  # Concrete Depot
	Color(0.32, 0.50, 0.72),  # Sky Blue
	Color(0.76, 0.72, 0.64),  # Bright Sand
]

var bg_index := 0
var simulate_spray := true

var _time := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(260, 170)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		bg_index = (bg_index + 1) % BACKGROUNDS.size()
		queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var bg := BACKGROUNDS[bg_index]
	draw_rect(Rect2(Vector2.ZERO, size), bg)
	# Subtle tactical grid lines
	var grid_col := Color(1, 1, 1, 0.06) if bg.get_luminance() < 0.4 else Color(0, 0, 0, 0.08)
	for x in range(0, int(size.x), 32):
		draw_line(Vector2(x, 0), Vector2(x, size.y), grid_col, 1.0)
	for y in range(0, int(size.y), 32):
		draw_line(Vector2(0, y), Vector2(size.x, y), grid_col, 1.0)

	var bloom := 0.0
	var recoil := Vector2.ZERO
	if simulate_spray:
		var pulse := maxf(sin(_time * 2.8), 0.0)
		bloom = pulse * 10.0
		if Settings.crosshair_recoil_follow:
			recoil = Vector2(sin(_time * 5.2) * 3.0 * pulse, -pulse * 9.0)

	UiTheme.draw_cs2_crosshair(self, size * 0.5, bloom, recoil)
	draw_rect(Rect2(Vector2.ZERO, size), UiTheme.HAIR, false, 1.5)
	var font := get_theme_default_font()
	var hint := "Click to cycle background"
	draw_string(font, Vector2(8, size.y - 8), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.65) if bg.get_luminance() < 0.4 else Color(0, 0, 0, 0.65))
