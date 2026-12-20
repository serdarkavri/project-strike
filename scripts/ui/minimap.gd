class_name Minimap
extends Control
## Circular Bullet Force / gd.html tactical radar (Region 1): concentric range rings,
## N/E/S/W compass bezel, FOV cone, stealth/suppressor filtering and Counter-UAV NO SIGNAL.

const REVEAL_SECONDS := 1.6
const COMPASS: Array = [["N", -PI * 0.5], ["E", 0.0], ["S", PI * 0.5], ["W", PI]]

var controller: MatchController
var _redraw_accum := 0.0
var _noise_tick := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _process(delta: float) -> void:
	_redraw_accum += delta
	_noise_tick += delta
	if _redraw_accum >= 0.04:
		_redraw_accum = 0.0
		queue_redraw()


func _draw() -> void:
	if controller == null or controller.player == null:
		return
	if Settings.hardcore_mode or not Settings.show_minimap:
		return
	var centre := size * 0.5
	var radius := minf(size.x, size.y) * 0.43

	draw_circle(centre, radius, Color(0.059, 0.071, 0.086, 0.86))

	if controller.player_jammed_left > 0.0:
		_draw_no_signal(centre, radius)
		_draw_brackets(centre, radius)
		return

	var player := controller.player
	var metres := Settings.minimap_zoom
	var scale_ := radius / metres
	var map_rot := player.rotation.y if Settings.minimap_rotate else 0.0
	var view := Transform2D(map_rot, Vector2.ONE * scale_, 0.0, centre) \
			* Transform2D(0.0, -_flat(player.global_position))

	# Concentric range rings & tactical cross grid (gd.html img_0 schematic)
	var grid_col := Color(0.345, 0.651, 1.0, 0.14)
	draw_arc(centre, radius * 0.35, 0, TAU, 36, grid_col, 1.0, true)
	draw_arc(centre, radius * 0.70, 0, TAU, 48, grid_col, 1.0, true)
	draw_line(centre - Vector2(radius, 0), centre + Vector2(radius, 0), grid_col, 1.0)
	draw_line(centre - Vector2(0, radius), centre + Vector2(0, radius), grid_col, 1.0)

	# Player FOV cone
	var cone_angle := deg_to_rad(Settings.fov) * 0.5
	var view_angle := 0.0 if Settings.minimap_rotate else -player.rotation.y
	var cone_pts := PackedVector2Array([centre])
	for step in 11:
		var a := view_angle - PI * 0.5 + lerpf(-cone_angle, cone_angle, float(step) / 10.0)
		cone_pts.append(centre + Vector2(cos(a), sin(a)) * (radius * 0.78))
	draw_colored_polygon(cone_pts, Color(0.18, 0.90, 0.62, 0.14))

	# World geometry footprints
	for rect: Rect2 in controller.arena.footprints:
		var pts := PackedVector2Array([
			view * rect.position,
			view * Vector2(rect.end.x, rect.position.y),
			view * rect.end,
			view * Vector2(rect.position.x, rect.end.y),
		])
		if _any_inside(pts, centre, radius):
			draw_colored_polygon(pts, Color(0.45, 0.55, 0.65, 0.58))

	var font := get_theme_default_font()
	if Game.mode == Game.Mode.CONQUEST:
		for i in mini(3, controller.arena.conquest_points.size()):
			var p := view * _flat(controller.arena.conquest_points[i])
			if p.distance_to(centre) <= radius:
				var who := controller.point_owner[i]
				var col := MatchController.TEAM_COLORS[who] if who >= 0 else Color(0.85, 0.85, 0.85)
				draw_circle(p, MatchController.CAPTURE_RADIUS * scale_, Color(col, 0.35))
				draw_string(font, p + Vector2(-4, 4), "ABC"[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)

	for other in controller.combatants:
		if other == player or not other.alive:
			continue
		var enemy := player.is_enemy(other)
		if enemy:
			if other.perk == Game.Perk.UNDETECTABLE:
				continue
			var firing := other.clock - other.last_shot_at <= REVEAL_SECONDS
			var suppressed := other.weapon() != null and other.weapon().is_suppressed()
			if (not firing or suppressed) and controller.uav_left <= 0.0:
				continue
		var pos := view * _flat(other.global_position)
		if pos.distance_to(centre) > radius - 4.0:
			pos = centre + (pos - centre).normalized() * (radius - 4.0)
			draw_circle(pos, 3.0, Color(1.0, 0.3, 0.25, 0.68) if enemy else Color(0.35, 0.72, 1.0, 0.68))
		else:
			draw_circle(pos, 4.2, Color(1.0, 0.28, 0.25) if enemy else Color(0.35, 0.72, 1.0))

	# Clean circular mask around rim so polygon corners stay strictly inside disc
	draw_arc(centre, radius + 24.0, 0, TAU, 64, Color(0.059, 0.071, 0.086, 0.94), 48.0, true)
	var rim_col := Color(0.18, 0.90, 0.62, 0.78) if controller.uav_left > 0.0 else Color(0.345, 0.651, 1.0, 0.55)
	draw_arc(centre, radius, 0, TAU, 64, rim_col, 2.0, true)

	# Rotating N/E/S/W compass bezel letters
	for item: Array in COMPASS:
		var letter: String = item[0]
		var ang: float = (item[1] as float) + map_rot
		var pt := centre + Vector2(cos(ang), sin(ang)) * (radius + 9.0)
		var lcol := UiTheme.EMERALD if letter == "N" else UiTheme.MUTED
		draw_string(font, pt + Vector2(-4, 4), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, lcol)

	# Center player chevron
	var arrow_rot := 0.0 if Settings.minimap_rotate else -player.rotation.y
	var arrow := PackedVector2Array([
		centre + Vector2(0, -7).rotated(arrow_rot),
		centre + Vector2(5.5, 5.5).rotated(arrow_rot),
		centre + Vector2(-5.5, 5.5).rotated(arrow_rot),
	])
	draw_colored_polygon(arrow, UiTheme.EMERALD)
	_draw_brackets(centre, radius)


func _draw_brackets(centre: Vector2, radius: float) -> void:
	var pad := radius + 11.0
	var b := 9.0
	var col := Color(0.18, 0.90, 0.62, 0.6)
	var tl := centre + Vector2(-pad, -pad)
	var tr := centre + Vector2(pad, -pad)
	var bl := centre + Vector2(-pad, pad)
	var br := centre + Vector2(pad, pad)
	draw_line(tl, tl + Vector2(b, 0), col, 1.5)
	draw_line(tl, tl + Vector2(0, b), col, 1.5)
	draw_line(tr, tr + Vector2(-b, 0), col, 1.5)
	draw_line(tr, tr + Vector2(0, b), col, 1.5)
	draw_line(bl, bl + Vector2(b, 0), col, 1.5)
	draw_line(bl, bl + Vector2(0, -b), col, 1.5)
	draw_line(br, br + Vector2(-b, 0), col, 1.5)
	draw_line(br, br + Vector2(0, -b), col, 1.5)


func _draw_no_signal(centre: Vector2, radius: float) -> void:
	var lines := 10
	for i in lines:
		var y := lerpf(centre.y - radius * 0.7, centre.y + radius * 0.7, float(i) / float(lines - 1))
		var half_w := sqrt(maxf(radius * radius - (y - centre.y) * (y - centre.y), 0.0)) * 0.85
		var jitter := sin(_noise_tick * 31.0 + float(i) * 7.3) * 0.35 + 0.5
		draw_line(Vector2(centre.x - half_w, y), Vector2(centre.x + half_w, y), Color(0.65, 0.68, 0.72, 0.25 * jitter), 3.0)
	var font := get_theme_default_font()
	var msg := "NO SIGNAL"
	var w := font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string(font, centre + Vector2(-w * 0.5, 5.0), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiTheme.RED)
	draw_arc(centre, radius, 0, TAU, 64, Color(1.0, 0.28, 0.28, 0.7), 2.0, true)


func _any_inside(pts: PackedVector2Array, centre: Vector2, radius: float) -> bool:
	for p in pts:
		if p.distance_to(centre) <= radius + 40.0:
			return true
	return false


func _flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)
