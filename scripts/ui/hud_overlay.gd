class_name HudOverlay
extends Control
## CS2 crosshair, hitmarker, floating damage numbers, active bleeding drips (stops on regen),
## sniper scope, directional damage arc and nuke flash.

var player: Player

var _hit_left := 0.0
var _hit_color := Color.WHITE
var _hurt := 0.0
var _hurt_from := Vector3.ZERO
var _gap := 8.0
var _hit_size := 1.0
var _nuke_flash := 0.0
var _bleed_intensity := 0.0
var _regen_flash := 0.0
var _was_bleeding := false
var _drip_spawn := 0.0
## 1 while wounded, eases to 0 over ~2 s once regeneration starts: fades the drips smoothly.
var _drip_wet := 0.0
const MAX_DRIPS := 36
var _drips: Array[Dictionary] = []
var _dmg_popups: Array[Dictionary] = []


func show_hitmarker(headshot: bool, killed: bool) -> void:
	if Settings.hardcore_mode or not Settings.show_hit_markers:
		return
	_hit_left = 0.42 if killed else 0.22
	_hit_size = 1.9 if killed else 1.45
	_hit_color = Color(1.0, 0.24, 0.2) if killed else (Color(1.0, 0.82, 0.22) if headshot else Color.WHITE)


func show_damage_number(amount: float, world_pos: Vector3, headshot: bool, killed: bool) -> void:
	if Settings.hardcore_mode or not Settings.show_damage_numbers:
		return
	_dmg_popups.append({
		"pos": world_pos + Vector3(randf_range(-0.12, 0.12), 0.18, randf_range(-0.12, 0.12)),
		"text": str(int(round(amount))) + ("!" if headshot else ""),
		"color": UiTheme.RED if killed else (UiTheme.AMBER if headshot else Color.WHITE),
		"age": 0.0,
		"size": 20 if headshot or killed else 15,
	})
	if _dmg_popups.size() > 14:
		_dmg_popups.pop_front()


## Crosshair blooms with every shot.
func kick(data: WeaponData) -> void:
	_gap += 4.5 + data.recoil * 4.5


func show_damage(amount: float, from: Vector3) -> void:
	_hurt = clampf(_hurt + amount / 45.0, 0.35, 1.0)
	_hurt_from = from
	# Immediate impact blood streaks on screen edge
	var count := clampi(int(amount / 18.0) + 1, 1, 4)
	for i in count:
		_spawn_screen_drip(clampf(amount / 60.0, 0.3, 1.0))


func trigger_nuke_flash() -> void:
	_nuke_flash = 1.0


## `heat` (0..1) is how hurt the player is: heavier bleeding makes longer, fatter, faster drips.
func _spawn_screen_drip(heat := 0.4) -> void:
	if size.x <= 1.0:
		return
	var edge := randi() % 3  # 0=top, 1=left, 2=right
	var x := randf_range(24.0, size.x - 24.0)
	var y := randf_range(0.0, 28.0)
	if edge == 1:
		x = randf_range(4.0, 44.0)
		y = randf_range(20.0, size.y * 0.55)
	elif edge == 2:
		x = randf_range(size.x - 44.0, size.x - 4.0)
		y = randf_range(20.0, size.y * 0.55)
	if _drips.size() >= MAX_DRIPS:
		_drips.remove_at(0)
	_drips.append({
		"x": x,
		"y": y,
		"len": randf_range(14.0, 30.0) * lerpf(0.8, 1.7, heat),
		"speed": randf_range(18.0, 44.0) * lerpf(0.8, 1.5, heat),
		"radius": randf_range(2.6, 4.6) * lerpf(0.85, 1.5, heat),
		"phase": randf() * TAU,
		"age": 0.0,
		"life": randf_range(2.2, 3.6),
	})


func _process(delta: float) -> void:
	_hit_left = maxf(_hit_left - delta, 0.0)
	_hit_size = lerpf(_hit_size, 1.0, 1.0 - exp(-20.0 * delta))
	_hurt = maxf(_hurt - delta * 1.1, 0.0)
	_nuke_flash = maxf(_nuke_flash - delta * 0.6, 0.0)
	_regen_flash = maxf(_regen_flash - delta * 1.6, 0.0)

	if player != null and player.alive and player.weapon() != null:
		var half_fov := deg_to_rad(player.camera.fov) * 0.5
		var target := tan(deg_to_rad(player.current_spread(player.aiming))) / maxf(tan(half_fov), 0.01) * size.y * 0.38
		_gap = lerpf(_gap, clampf(target, 0.0, 96.0), 1.0 - exp(-18.0 * delta))

	# Active screen bleeding while wounded; immediately stops & clears once regen begins.
	var bleeding := player != null and player.is_bleeding()
	var regenerating := player != null and player.is_regenerating()
	if _was_bleeding and regenerating:
		_regen_flash = 0.65
	_was_bleeding = bleeding
	var target_bleed := clampf(1.0 - player.health / maxf(player.max_health(), 1.0), 0.25, 1.0) if bleeding else 0.0
	_bleed_intensity = lerpf(_bleed_intensity, target_bleed, 1.0 - exp((-4.5 if bleeding else -2.6) * delta))

	_drip_wet = move_toward(_drip_wet, 1.0 if bleeding else 0.0, delta * (2.5 if bleeding else 0.5))
	if bleeding:
		_drip_spawn -= delta
		if _drip_spawn <= 0.0:
			# Lower health: drips come faster and in pairs.
			_drip_spawn = lerpf(0.9, 0.14, _bleed_intensity)
			for i in 1 + int(_bleed_intensity * 1.8):
				_spawn_screen_drip(_bleed_intensity)

	# Drips slide and stretch, speeding up a little as they swell; once healing starts they
	# stop gaining length, slow down and fade with _drip_wet instead of vanishing.
	var slide := 1.0 if bleeding else 0.35
	for i in range(_drips.size() - 1, -1, -1):
		var d: Dictionary = _drips[i]
		d.age = (d.age as float) + delta * (1.0 if bleeding else 1.6)
		d.y = (d.y as float) + (d.speed as float) * delta * slide * (0.75 + 0.25 * sin((d.age as float) * 2.0 + (d.phase as float)))
		if bleeding:
			d.len = minf((d.len as float) + 5.0 * delta, 110.0)
		if (d.age as float) >= (d.life as float) or (not bleeding and _drip_wet < 0.02):
			_drips.remove_at(i)

	var alive_popups: Array[Dictionary] = []
	for p: Dictionary in _dmg_popups:
		p.age = (p.age as float) + delta
		p.pos = (p.pos as Vector3) + Vector3.UP * (0.65 * delta)
		if (p.age as float) < 0.75:
			alive_popups.append(p)
	_dmg_popups = alive_popups
	queue_redraw()


func _draw() -> void:
	if player == null:
		return
	var centre := size * 0.5
	if player.is_scoped():
		_draw_scope(centre)
	elif player.alive and not Settings.hardcore_mode:
		if not player.aiming or Settings.crosshair_show_in_ads:
			UiTheme.draw_cs2_crosshair(self, centre, _gap, player.current_recoil_offset())

	if _hit_left > 0.0 and not Settings.hardcore_mode:
		for direction: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			var color := Color(_hit_color, clampf(_hit_left * 9.0, 0.0, 1.0))
			var from := centre + direction * 6.0 * _hit_size
			var to := centre + direction * 15.0 * _hit_size
			draw_line(from, to, Color(0, 0, 0, color.a * 0.55), 5.0)
			draw_line(from, to, color, 2.5)

	if not _dmg_popups.is_empty() and player.camera != null and not Settings.hardcore_mode:
		var font := get_theme_default_font()
		for p: Dictionary in _dmg_popups:
			var wp: Vector3 = p.pos
			if player.camera.is_position_behind(wp):
				continue
			var sp := player.camera.unproject_position(wp)
			var alpha := clampf(1.0 - (p.age as float) / 0.75, 0.0, 1.0)
			var col := Color(p.color as Color, alpha)
			draw_string(font, sp + Vector2(1, 1), p.text as String, HORIZONTAL_ALIGNMENT_CENTER, -1, p.size as int, Color(0, 0, 0, alpha * 0.8))
			draw_string(font, sp, p.text as String, HORIZONTAL_ALIGNMENT_CENTER, -1, p.size as int, col)

	# Crimson vignette while hurt or actively bleeding (clears cleanly during regen)
	var pulse := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.008)
	var red := maxf(_hurt * 0.6, _bleed_intensity * 0.45 * pulse)
	if red > 0.01:
		for i in 6:
			var inset := i * 14.0
			draw_rect(Rect2(Vector2.ONE * (inset + 7), size - Vector2.ONE * (inset * 2 + 14)), Color(0.62, 0.02, 0.02, red * (1.0 - i / 6.0)), false, 14.0)

	# Wet blood drips along the screen borders: tapered trail, heavy bead, glossy highlight
	for d: Dictionary in _drips:
		var frac := (d.age as float) / maxf(d.life as float, 0.01)
		var alpha := clampf((1.0 - frac * frac) * 0.82, 0.0, 0.82) * _drip_wet
		if alpha < 0.01:
			continue
		var x: float = d.x
		var y: float = d.y
		var seg_len: float = d.len
		var rad: float = d.radius
		var top := Vector2(x, maxf(y - seg_len, 0.0))
		draw_line(top, Vector2(x, y), Color(0.4, 0.01, 0.01, alpha * 0.55), rad * 0.5)
		draw_line(top.lerp(Vector2(x, y), 0.45), Vector2(x, y), Color(0.45, 0.01, 0.01, alpha * 0.85), rad * 0.9)
		draw_circle(Vector2(x, y), rad, Color(0.55, 0.015, 0.015, alpha))
		draw_circle(Vector2(x - rad * 0.3, y - rad * 0.3), rad * 0.32, Color(1.0, 0.45, 0.4, alpha * 0.5))

	# Subtle emerald heal edge flash when bleeding stops and regeneration begins
	if _regen_flash > 0.01:
		for i in 3:
			var inset := i * 10.0
			draw_rect(Rect2(Vector2.ONE * (inset + 5), size - Vector2.ONE * (inset * 2 + 10)), Color(0.18, 0.90, 0.62, _regen_flash * 0.22 * (1.0 - i / 3.0)), false, 10.0)

	if _hurt > 0.05 and player.alive:
		var local := player.to_local(_hurt_from)
		var angle := atan2(local.x, -local.z) - PI * 0.5
		draw_arc(centre, 120.0, angle - 0.3, angle + 0.3, 16, Color(1.0, 0.15, 0.1, _hurt), 7.0)

	if _nuke_flash > 0.01:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.96, 0.88, _nuke_flash * 0.9))


func _draw_scope(centre: Vector2) -> void:
	var radius := size.y * 0.46
	var thickness := size.length()
	draw_arc(centre, radius + thickness * 0.5, 0, TAU, 96, Color.BLACK, thickness)
	draw_line(centre - Vector2(radius, 0), centre + Vector2(radius, 0), Color(0, 0, 0, 0.85), 1.5)
	draw_line(centre - Vector2(0, radius), centre + Vector2(0, radius), Color(0, 0, 0, 0.85), 1.5)
	draw_circle(centre, 2.5, Color(1.0, 0.2, 0.1))
