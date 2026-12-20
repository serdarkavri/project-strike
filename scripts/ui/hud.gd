class_name Hud
extends CanvasLayer
## Bullet Force style HUD following the gd.html schematic: radar (top-left), score pill
## (top-centre), pooled killfeed + FPS (top-right), bonus feed (right), health & ammo
## (bottom-left), killstreak slots (bottom-right), event feed, telemetry, pause menu.

const FEED_SLOTS := 5
const FEED_SECONDS := 4.0
const BONUS_SLOTS := 4
const BONUS_SECONDS := 2.4
const EVENT_SLOTS := 4
const EVENT_SECONDS := 4.5
const STREAK_LABELS: Dictionary = {
	&"uav": "UAV",
	&"counter_uav": "C-UAV",
	&"haste": "HASTE",
	&"airstrike": "STRIKE",
	&"super_soldier": "SUPER",
	&"nuke": "NUKE",
}

var controller: MatchController
var player: Player

var _overlay: HudOverlay
var _minimap: Minimap
var _touch: TouchControls

# Score pill
var _score_root: VBoxContainer
var _time_label: Label
var _blue_score: Label
var _red_score: Label
var _blue_tag: Label
var _red_tag: Label
var _goal_label: Label
var _points: Label
var _nuke_banner: Label
var _centre: Label

# Killfeed (pooled cards)
var _fps_badge: PanelContainer
var _fps_label: Label
var _feed_box: VBoxContainer
var _feed_panels: Array[PanelContainer] = []
var _feed_styles: Array[StyleBoxFlat] = []
var _feed_killer: Array[Label] = []
var _feed_weapon: Array[Label] = []
var _feed_victim: Array[Label] = []
var _feed_age: Array[float] = []
var _feed_next := 0

# Event feed (pooled)
var _event_box: VBoxContainer
var _event_labels: Array[Label] = []
var _event_age: Array[float] = []
var _event_next := 0

# Bonus feed (pooled)
var _bonus_box: VBoxContainer
var _bonus_panels: Array[PanelContainer] = []
var _bonus_labels: Array[Label] = []
var _bonus_age: Array[float] = []
var _bonus_next := 0

var _kill_banner: Label
var _kill_tween: Tween
var _pickup_prompt: PanelContainer
var _pickup_label: Label

# Health & ammo
var _vitals_panel: PanelContainer
var _health_label: Label
var _health_bar: ProgressBar
var _health_fill: StyleBoxFlat
var _bleed_label: Label
var _ammo: Label
var _reserve: Label
var _weapon_name: Label
var _grenade_lbl: Label
var _ammo_panel: PanelContainer
var _mag_bar: ProgressBar
var _mag_fill: StyleBoxFlat
## Phones: health, killstreaks and ammo share one row at the bottom centre.
var _bottom_bar: HBoxContainer

# Killstreak slots
var _streak_box: HBoxContainer
var _streak_styles: Array[StyleBoxFlat] = []
var _streak_labels: Array[Label] = []

# Telemetry
var _telemetry_panel: PanelContainer
var _telemetry_label: Label

# Scoreboard, pause menu, live settings
var _board: PanelContainer
var _board_grid: GridContainer
var _menu: PanelContainer
var _menu_title: Label
var _resume: Button
var _settings_overlay: SettingsMenu
var _board_refresh := 0.0
var _fps_accum := 0.0
var _pulse := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	controller = get_parent() as MatchController
	controller.ready.connect(_bind, CONNECT_ONE_SHOT)


func _exit_tree() -> void:
	if Settings.applied.is_connected(_apply_hud_settings):
		Settings.applied.disconnect(_apply_hud_settings)


func _bind() -> void:
	player = controller.player
	_build()
	controller.kill_logged.connect(_on_kill)
	controller.event_logged.connect(_on_event)
	controller.reward.connect(_on_reward)
	controller.nuke_started.connect(_on_nuke_started)
	controller.finished.connect(_on_finished)
	player.landed_hit.connect(_overlay.show_hitmarker)
	player.damage_dealt.connect(_overlay.show_damage_number)
	player.was_hit.connect(_overlay.show_damage)
	player.shot_fired.connect(_overlay.kick)
	player.health_changed.connect(_on_health_changed)
	player.ammo_changed.connect(_on_ammo_changed)
	player.weapon_changed.connect(_on_weapon_changed)
	player.bleed_changed.connect(_on_bleed_changed)
	controller.player_killed.connect(_on_player_kill)
	Settings.applied.connect(_apply_hud_settings)
	_apply_hud_settings()
	_on_health_changed(player.health, player.max_health())
	_on_bleed_changed(false, false)
	_on_weapon_changed()
	_capture_mouse(true)


func _apply_hud_settings() -> void:
	var hc := Settings.hardcore_mode
	var over := controller.phase == MatchController.Phase.OVER
	if _minimap != null:
		_minimap.visible = Settings.show_minimap and not hc
	if _fps_badge != null:
		_fps_badge.visible = Settings.show_fps
	if _telemetry_panel != null:
		_telemetry_panel.visible = Settings.show_telemetry
	if _vitals_panel != null:
		_vitals_panel.visible = not hc and not over
		_ammo_panel.visible = not hc and not over
	if _feed_box != null:
		_feed_box.visible = Settings.show_killfeed
	if _bonus_box != null:
		_bonus_box.visible = not hc
	var s := clampf(Settings.hud_scale, 0.8, 1.25)
	var scaled: Array[Control] = [_minimap, _score_root, _feed_box, _bonus_box]
	if _bottom_bar != null:
		scaled.append(_bottom_bar)
	else:
		scaled.append_array([_vitals_panel, _ammo_panel, _streak_box])
	for node: Control in scaled:
		if node != null:
			node.scale = Vector2.ONE * s
	var alpha := clampf(Settings.hud_opacity, 0.3, 1.0)
	for node: Control in [_minimap, _score_root, _vitals_panel, _ammo_panel, _streak_box, _feed_box, _bonus_box, _telemetry_panel, _fps_badge]:
		if node != null:
			node.modulate.a = alpha


func _process(delta: float) -> void:
	if player == null:
		return
	if Input.is_action_just_pressed("pause") and controller.phase != MatchController.Phase.OVER:
		if _settings_overlay.visible:
			_close_settings()
		else:
			set_paused(not get_tree().paused)
	_pulse += delta
	_tick_pools(delta)
	_update_status(delta)
	var show_board := Input.is_action_pressed("scoreboard") or controller.phase == MatchController.Phase.OVER
	_board.visible = show_board and not get_tree().paused
	_board_refresh -= delta
	if _board.visible and _board_refresh <= 0.0:
		_board_refresh = 0.3
		_fill_board()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if player != null and controller.phase != MatchController.Phase.OVER:
			set_paused(true)


func set_paused(value: bool) -> void:
	get_tree().paused = value
	_menu.visible = value
	if not value:
		_settings_overlay.visible = false
	_capture_mouse(not value)


func _capture_mouse(value: bool) -> void:
	if not Game.uses_touch():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if value else Input.MOUSE_MODE_VISIBLE


# --- Signal handlers ---------------------------------------------------------

func _on_health_changed(current: float, maximum: float) -> void:
	if _health_bar == null:
		return
	_health_bar.max_value = maximum
	_health_bar.value = current
	_health_label.text = str(ceili(current))
	var col := Color.WHITE
	if current <= 25.0:
		col = UiTheme.RED
	elif current <= 55.0:
		col = UiTheme.AMBER
	_health_label.add_theme_color_override("font_color", col)
	_health_fill.bg_color = UiTheme.RED if current <= 25.0 else (UiTheme.AMBER if current <= 55.0 else UiTheme.EMERALD)


func _on_bleed_changed(bleeding: bool, regenerating: bool) -> void:
	if _bleed_label == null:
		return
	if bleeding:
		_bleed_label.text = "BLEEDING"
		_bleed_label.add_theme_color_override("font_color", UiTheme.RED)
		_bleed_label.visible = true
	elif regenerating:
		_bleed_label.text = "REGENERATING"
		_bleed_label.add_theme_color_override("font_color", UiTheme.EMERALD)
		_bleed_label.visible = true
	else:
		_bleed_label.visible = false


func _on_weapon_changed() -> void:
	var state := player.weapon()
	if state == null or _weapon_name == null:
		return
	var tags: Array[String] = []
	var optic: AttachmentData = state.mods.get("optic") as AttachmentData
	if optic != null and optic.id != &"iron":
		tags.append(optic.display_name.split(" ")[0].to_upper())
	if state.is_suppressed():
		tags.append("SUPP")
	var rail: AttachmentData = state.mods.get("rail") as AttachmentData
	if rail != null and rail.laser_color.a > 0.0:
		tags.append("LASER")
	var suffix := ("  ·  " + " / ".join(tags)) if not tags.is_empty() else ""
	_weapon_name.text = state.data.display_name.to_upper() + suffix
	_on_ammo_changed(state.ammo, state.reserve, state.is_reloading())


func _on_ammo_changed(ammo: int, reserve: int, reloading: bool) -> void:
	if _ammo == null or player.weapon() == null:
		return
	if reloading:
		_ammo.text = "--"
		_reserve.text = " RELOADING"
	else:
		_ammo.text = str(ammo)
		_reserve.text = " / %d" % reserve
	var low := ammo <= player.weapon().max_magazine() * 0.25
	_ammo.add_theme_color_override("font_color", UiTheme.RED if (low or reloading) else Color.WHITE)
	_mag_bar.max_value = maxi(player.weapon().max_magazine(), 1)
	_mag_bar.value = 0 if reloading else ammo
	_mag_fill.bg_color = UiTheme.RED if low else Color(1, 1, 1, 0.85)


func _on_kill(killer: Combatant, victim: Combatant, weapon_name: String, headshot: bool) -> void:
	if not Settings.show_killfeed:
		return
	var i := _feed_next
	_feed_next = (_feed_next + 1) % FEED_SLOTS
	var source := killer.display_name if killer != null and killer != victim else "WORLD"
	_feed_killer[i].text = source.to_upper()
	_feed_weapon[i].text = "[ %s%s ]" % [weapon_name.to_upper(), "  HS" if headshot else ""]
	_feed_victim[i].text = victim.display_name.to_upper()
	_feed_killer[i].add_theme_color_override("font_color", _name_color(killer))
	_feed_victim[i].add_theme_color_override("font_color", _name_color(victim))
	_feed_weapon[i].add_theme_color_override("font_color", UiTheme.AMBER if headshot else UiTheme.INK2)
	var involved := killer == player or victim == player
	_feed_styles[i].border_color = (UiTheme.EMERALD if killer == player else UiTheme.RED) if involved else UiTheme.HAIR
	_feed_styles[i].bg_color = Color(0.09, 0.2, 0.16, 0.86) if killer == player else Color(0.059, 0.071, 0.086, 0.78)
	_feed_age[i] = 0.0
	_feed_panels[i].visible = true
	_feed_panels[i].modulate.a = 1.0
	_feed_box.move_child(_feed_panels[i], -1)


func _on_event(text: String, color: Color) -> void:
	var i := _event_next
	_event_next = (_event_next + 1) % EVENT_SLOTS
	_event_labels[i].text = text
	_event_labels[i].add_theme_color_override("font_color", color)
	_event_age[i] = 0.0
	_event_labels[i].visible = true
	_event_labels[i].modulate.a = 1.0
	_event_box.move_child(_event_labels[i], -1)


func _on_reward(text: String, points: int) -> void:
	if Settings.hardcore_mode:
		return
	var i := _bonus_next
	_bonus_next = (_bonus_next + 1) % BONUS_SLOTS
	_bonus_labels[i].text = ("+%d  %s" % [points, text]) if points > 0 else text
	_bonus_labels[i].add_theme_color_override("font_color", UiTheme.AMBER if points > 0 else UiTheme.EMERALD)
	_bonus_age[i] = 0.0
	_bonus_panels[i].visible = true
	_bonus_panels[i].modulate.a = 1.0
	_bonus_box.move_child(_bonus_panels[i], 0)


func _on_nuke_started(_seconds: float, _caller: Combatant) -> void:
	_overlay.trigger_nuke_flash()


func _on_player_kill(victim: Combatant, headshot: bool) -> void:
	if Settings.hardcore_mode:
		return
	_kill_banner.text = ("HEADSHOT  " if headshot else "ELIMINATED  ") + victim.display_name.to_upper()
	_kill_banner.modulate = UiTheme.AMBER if headshot else UiTheme.RED
	if _kill_tween != null:
		_kill_tween.kill()
	_kill_banner.pivot_offset = _kill_banner.size * 0.5
	_kill_banner.scale = Vector2.ONE * 1.35
	_kill_tween = create_tween()
	_kill_tween.tween_property(_kill_banner, "scale", Vector2.ONE, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_kill_tween.tween_interval(1.3)
	_kill_tween.tween_property(_kill_banner, "modulate:a", 0.0, 0.3)


func _on_finished(won: bool, headline: String) -> void:
	if controller.nuke_caller != null:
		_overlay.trigger_nuke_flash()
	_menu_title.text = headline
	_menu_title.modulate = UiTheme.EMERALD if won else UiTheme.AMBER
	_resume.text = "Play Again"
	_menu.visible = true
	_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 16)
	_touch.visible = false
	_vitals_panel.visible = false
	_ammo_panel.visible = false
	_streak_box.visible = false
	_pickup_prompt.visible = false
	_capture_mouse(false)


func _on_resume_pressed() -> void:
	Sfx.play(&"ui_click", 1.1, -5.0, &"UI")
	if controller.phase == MatchController.Phase.OVER:
		get_tree().reload_current_scene()
	else:
		set_paused(false)


func _on_settings_pressed() -> void:
	Sfx.play(&"ui_click", 1.0, -5.0, &"UI")
	_menu.visible = false
	_settings_overlay.visible = true


func _close_settings() -> void:
	_settings_overlay.visible = false
	_menu.visible = true


func _on_restart_pressed() -> void:
	Sfx.play(&"ui_click", 0.95, -5.0, &"UI")
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_leave_pressed() -> void:
	Sfx.play(&"ui_click", 0.9, -5.0, &"UI")
	get_tree().paused = false
	get_tree().change_scene_to_file(Game.MENU_SCENE)


# --- Per-frame ----------------------------------------------------------------

func _tick_pools(delta: float) -> void:
	for i in FEED_SLOTS:
		if not _feed_panels[i].visible:
			continue
		_feed_age[i] += delta
		_feed_panels[i].modulate.a = clampf((FEED_SECONDS - _feed_age[i]) / 0.4, 0.0, 1.0)
		if _feed_age[i] >= FEED_SECONDS:
			_feed_panels[i].visible = false
	for i in EVENT_SLOTS:
		if not _event_labels[i].visible:
			continue
		_event_age[i] += delta
		_event_labels[i].modulate.a = clampf((EVENT_SECONDS - _event_age[i]) / 0.5, 0.0, 1.0)
		if _event_age[i] >= EVENT_SECONDS:
			_event_labels[i].visible = false
	for i in BONUS_SLOTS:
		if not _bonus_panels[i].visible:
			continue
		_bonus_age[i] += delta
		_bonus_panels[i].modulate.a = clampf((BONUS_SECONDS - _bonus_age[i]) / 0.35, 0.0, 1.0)
		if _bonus_age[i] >= BONUS_SECONDS:
			_bonus_panels[i].visible = false


func _update_status(delta: float) -> void:
	var seconds := ceili(controller.time_left)
	_time_label.text = "%02d:%02d" % [seconds / 60, seconds % 60]
	var hc_tag := "  ·  HARDCORE" if Settings.hardcore_mode else ""
	if Game.is_team_mode():
		_blue_tag.text = "BLU"
		_red_tag.text = "RED"
		_blue_score.text = str(int(controller.team_scores[0]))
		_red_score.text = str(int(controller.team_scores[1]))
		_goal_label.text = "FIRST TO %d%s" % [controller.score_limit(), hc_tag]
	elif Game.mode == Game.Mode.GUN_GAME:
		_blue_tag.text = "YOU"
		_red_tag.text = "TOP"
		_blue_score.text = str(mini(player.gun_level + 1, controller.score_limit()))
		_red_score.text = str(mini(controller.standings()[0].gun_level + 1, controller.score_limit()))
		_goal_label.text = "GUN LEVEL / %d%s" % [controller.score_limit(), hc_tag]
	else:
		_blue_tag.text = "YOU"
		_red_tag.text = "TOP"
		_blue_score.text = str(player.kills)
		_red_score.text = str(controller.standings()[0].kills)
		_goal_label.text = "FIRST TO %d%s" % [controller.score_limit(), hc_tag]

	_points.visible = Game.mode == Game.Mode.CONQUEST
	if _points.visible:
		var parts: Array[String] = []
		for i in 3:
			var who := controller.point_owner[i]
			parts.append("%s %s" % ["ABC"[i], MatchController.TEAM_NAMES[who] if who >= 0 else "%d%%" % int(absf(controller.capture[i]) * 100)])
		_points.text = "   ".join(parts)

	_centre.text = ""
	if controller.phase == MatchController.Phase.COUNTDOWN:
		_centre.text = "%s\n%d" % [Game.MODE_NAMES[Game.mode].to_upper(), ceili(controller.countdown_left)]
	elif controller.phase == MatchController.Phase.LIVE and not player.alive:
		_centre.text = "RESPAWN IN %d" % ceili(controller.respawn_time(player))

	_nuke_banner.visible = controller.nuke_left >= 0.0
	if _nuke_banner.visible:
		_nuke_banner.text = "TACTICAL NUKE INBOUND  %.1f" % maxf(controller.nuke_left, 0.0)

	_grenade_lbl.text = "FRAG x%d" % player.grenades
	if _bleed_label.visible and player.is_bleeding():
		_bleed_label.modulate.a = 0.55 + 0.45 * absf(sin(_pulse * 6.0))
	else:
		_bleed_label.modulate.a = 1.0

	if is_instance_valid(player.nearby_pickup) and player.nearby_pickup.weapon_data != null:
		_pickup_prompt.visible = true
		var key := "PICKUP" if Game.uses_touch() else "[E]"
		_pickup_label.text = "%s  SWAP FOR %s  (%d / %d)" % [key,
			player.nearby_pickup.weapon_data.display_name.to_upper(),
			player.nearby_pickup.ammo, player.nearby_pickup.reserve]
	else:
		_pickup_prompt.visible = false

	_update_streak_slots()

	_fps_accum += delta
	if _fps_accum >= 0.25:
		_fps_accum = 0.0
		_fps_label.text = "FPS: %d" % Engine.get_frames_per_second()
		_telemetry_label.text = "FRAME %.2f ms   TICK 60 Hz   PING 0 ms" % (delta * 1000.0)


func _update_streak_slots() -> void:
	var count := controller.pending_streaks.size()
	for i in 3:
		var lbl := _streak_labels[i]
		var style := _streak_styles[i]
		if i < count:
			var sid: StringName = controller.pending_streaks[count - 1 - i]
			var tag: String = STREAK_LABELS.get(sid, String(sid).to_upper()) as String
			var ready := i == 0
			lbl.text = ("[F]\n" + tag) if ready and not Game.uses_touch() else tag
			lbl.add_theme_color_override("font_color", UiTheme.EMERALD if ready else UiTheme.BLUE)
			style.border_color = UiTheme.EMERALD if ready else UiTheme.BLUE
			var glow := 0.18 + 0.12 * absf(sin(_pulse * 4.0)) if ready else 0.12
			var base := UiTheme.EMERALD if ready else UiTheme.BLUE
			style.bg_color = Color(base.r * glow, base.g * glow, base.b * glow, 0.92)
		else:
			lbl.text = "-"
			lbl.add_theme_color_override("font_color", UiTheme.MUTED)
			style.border_color = UiTheme.HAIR
			style.bg_color = Color(0.06, 0.08, 0.1, 0.55)


func _fill_board() -> void:
	for child in _board_grid.get_children():
		_board_grid.remove_child(child)
		child.queue_free()
	var rows: Array = [["PLAYER", "SCORE", "K", "D", "A"]]
	for entry in controller.standings():
		rows.append([entry.display_name, str(entry.score), str(entry.kills), str(entry.deaths), str(entry.assists), entry])
	for row: Array in rows:
		for column in 5:
			var label := _label(17)
			label.text = row[column]
			label.custom_minimum_size.x = 190 if column == 0 else 70
			if row.size() == 5:
				label.modulate = UiTheme.MUTED
			elif row[5] == player:
				label.modulate = UiTheme.EMERALD
			elif (row[5] as Combatant).team >= 0:
				label.modulate = MatchController.TEAM_COLORS[(row[5] as Combatant).team].lightened(0.4)
			_board_grid.add_child(label)


func _name_color(who: Combatant) -> Color:
	if who == null:
		return UiTheme.MUTED
	if who == player:
		return UiTheme.EMERALD
	if who.team >= 0:
		return UiTheme.BLUE if who.team == 0 else UiTheme.RED
	return UiTheme.INK


# --- Construction ---------------------------------------------------------------

func _build() -> void:
	var touch := Game.uses_touch()

	_overlay = HudOverlay.new()
	_overlay.player = player
	_full(_overlay)

	# Region 1: circular radar
	_minimap = Minimap.new()
	_minimap.controller = controller
	add_child(_minimap)
	_minimap.position = Vector2(16, 16)
	_minimap.size = Vector2(166, 166)

	# Region 2: score pill
	_score_root = VBoxContainer.new()
	_score_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_score_root.alignment = BoxContainer.ALIGNMENT_CENTER
	_score_root.add_theme_constant_override("separation", 2)
	_place(_score_root, Control.PRESET_CENTER_TOP, Vector2(0, 10))
	_score_root.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_time_label = _label(15)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_label.add_theme_color_override("font_color", UiTheme.INK)
	_score_root.add_child(_time_label)
	var pill := UiTheme.panel_box(Color(0.059, 0.071, 0.086, 0.82), UiTheme.BLUE, 4, 6)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_score_root.add_child(pill)
	var pill_row := HBoxContainer.new()
	pill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_theme_constant_override("separation", 10)
	pill.add_child(pill_row)
	_blue_tag = _team_tag(pill_row, UiTheme.BLUE)
	_blue_score = _label(26)
	_blue_score.add_theme_color_override("font_color", UiTheme.BLUE)
	_blue_score.custom_minimum_size.x = 46
	_blue_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pill_row.add_child(_blue_score)
	var divider := _label(24)
	divider.text = "|"
	divider.add_theme_color_override("font_color", UiTheme.MUTED)
	pill_row.add_child(divider)
	_red_score = _label(26)
	_red_score.add_theme_color_override("font_color", UiTheme.RED)
	_red_score.custom_minimum_size.x = 46
	pill_row.add_child(_red_score)
	_red_tag = _team_tag(pill_row, UiTheme.RED)
	_goal_label = _label(12)
	_goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_goal_label.add_theme_color_override("font_color", UiTheme.MUTED)
	_score_root.add_child(_goal_label)
	_points = _label(14)
	_points.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_root.add_child(_points)

	_nuke_banner = _label(22)
	_nuke_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nuke_banner.add_theme_color_override("font_color", UiTheme.RED)
	_nuke_banner.visible = false
	_place(_nuke_banner, Control.PRESET_TOP_WIDE, Vector2(0, 116))

	_centre = _label(38)
	_centre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_centre, Control.PRESET_HCENTER_WIDE, Vector2(0, -190))

	# Region 3: FPS + pooled killfeed cards
	_fps_badge = UiTheme.panel_box(Color(0.059, 0.071, 0.086, 0.78), UiTheme.HAIR, 4, 5)
	_fps_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_place(_fps_badge, Control.PRESET_TOP_RIGHT, Vector2(-82, 18) if touch else Vector2(-16, 12))
	_fps_label = _label(13)
	_fps_label.add_theme_color_override("font_color", UiTheme.EMERALD)
	_fps_badge.add_child(_fps_label)

	_feed_box = VBoxContainer.new()
	_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed_box.add_theme_constant_override("separation", 4)
	_feed_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_place(_feed_box, Control.PRESET_TOP_RIGHT, Vector2(-16, 68) if touch else Vector2(-16, 46))
	for i in FEED_SLOTS:
		var card := PanelContainer.new()
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.059, 0.071, 0.086, 0.78)
		style.border_color = UiTheme.HAIR
		style.set_border_width_all(1)
		style.border_width_left = 3
		style.set_corner_radius_all(3)
		style.set_content_margin_all(5)
		style.content_margin_left = 9
		card.add_theme_stylebox_override("panel", style)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)
		var killer := _label(13)
		var weapon := _label(12)
		var victim := _label(13)
		row.add_child(killer)
		row.add_child(weapon)
		row.add_child(victim)
		card.visible = false
		_feed_box.add_child(card)
		_feed_panels.append(card)
		_feed_styles.append(style)
		_feed_killer.append(killer)
		_feed_weapon.append(weapon)
		_feed_victim.append(victim)
		_feed_age.append(99.0)

	# Bonus feed (right, below crosshair line)
	_bonus_box = VBoxContainer.new()
	_bonus_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bonus_box.add_theme_constant_override("separation", 3)
	_bonus_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_place(_bonus_box, Control.PRESET_CENTER_RIGHT, Vector2(-120 if touch else -40, 10))
	for i in BONUS_SLOTS:
		var bpanel := UiTheme.panel_box(Color(0.059, 0.071, 0.086, 0.74), UiTheme.BLUE, 3, 5)
		bpanel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var blbl := _label(15)
		bpanel.add_child(blbl)
		bpanel.visible = false
		_bonus_box.add_child(bpanel)
		_bonus_panels.append(bpanel)
		_bonus_labels.append(blbl)
		_bonus_age.append(99.0)

	# Region 4: event feed (left middle)
	_event_box = VBoxContainer.new()
	_event_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_event_box, Control.PRESET_CENTER_LEFT, Vector2(16, -30))
	for i in EVENT_SLOTS:
		var elbl := _label(13)
		elbl.visible = false
		_event_box.add_child(elbl)
		_event_labels.append(elbl)
		_event_age.append(99.0)

	# Centre kill banner + pickup prompt
	_kill_banner = _label(28)
	_kill_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kill_banner.modulate.a = 0.0
	_place(_kill_banner, Control.PRESET_HCENTER_WIDE, Vector2(0, 100))

	_pickup_prompt = UiTheme.panel_box(Color(0.059, 0.071, 0.086, 0.86), UiTheme.EMERALD, 4, 8)
	_pickup_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pickup_label = _label(15)
	_pickup_label.add_theme_color_override("font_color", UiTheme.EMERALD)
	_pickup_prompt.add_child(_pickup_label)
	_place(_pickup_prompt, Control.PRESET_CENTER_BOTTOM, Vector2(0, -230 if touch else -120))
	_pickup_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pickup_prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_pickup_prompt.visible = false

	# Region 6: health & ammo
	_build_vitals(touch)

	# Region 7: killstreak slots
	_streak_box = HBoxContainer.new()
	_streak_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_streak_box.add_theme_constant_override("separation", 8)
	if touch:
		_streak_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_streak_box.size_flags_vertical = Control.SIZE_SHRINK_END
		_bottom_bar.add_child(_streak_box)
		_bottom_bar.move_child(_streak_box, 1)
	else:
		_streak_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_streak_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_place(_streak_box, Control.PRESET_BOTTOM_RIGHT, Vector2(-16, -112))
	for i in 3:
		var slot := PanelContainer.new()
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.custom_minimum_size = Vector2(52, 52) if touch else Vector2(62, 62)
		var sstyle := StyleBoxFlat.new()
		sstyle.bg_color = Color(0.06, 0.08, 0.1, 0.55)
		sstyle.border_color = UiTheme.HAIR
		sstyle.set_border_width_all(2)
		sstyle.set_corner_radius_all(4)
		sstyle.set_content_margin_all(4)
		slot.add_theme_stylebox_override("panel", sstyle)
		var slbl := _label(11)
		slbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot.add_child(slbl)
		_streak_box.add_child(slot)
		_streak_styles.append(sstyle)
		_streak_labels.append(slbl)

	# Region 8: telemetry
	_telemetry_panel = UiTheme.panel_box(Color(0.059, 0.071, 0.086, 0.7), UiTheme.HAIR, 3, 5)
	_telemetry_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if touch:
		_place(_telemetry_panel, Control.PRESET_TOP_LEFT, Vector2(16, 192))
	else:
		_telemetry_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_place(_telemetry_panel, Control.PRESET_BOTTOM_LEFT, Vector2(16, -112))
	_telemetry_label = _label(11)
	_telemetry_label.add_theme_color_override("font_color", UiTheme.MUTED)
	_telemetry_panel.add_child(_telemetry_label)

	# Touch layer
	_touch = TouchControls.new()
	_touch.player = player
	_touch.visible = touch
	_full(_touch)

	# Tab scoreboard
	_board = UiTheme.panel_box(UiTheme.BAND, UiTheme.HAIR, 8, 20)
	_board_grid = GridContainer.new()
	_board_grid.columns = 5
	_board.add_child(_board_grid)
	_place(_board, Control.PRESET_CENTER, Vector2(0, -60))
	_board.visible = false

	# Pause / end menu
	_menu = UiTheme.panel_box(UiTheme.BAND, UiTheme.HAIR, 8, 22)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_menu.add_child(box)
	_menu_title = _label(28)
	_menu_title.text = "PAUSED"
	_menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_menu_title)
	_resume = UiTheme.button("Resume", 20, true, UiTheme.EMERALD)
	_resume.custom_minimum_size = Vector2(260, 48)
	_resume.pressed.connect(_on_resume_pressed)
	box.add_child(_resume)
	for spec: Array in [["Settings", UiTheme.BLUE, _on_settings_pressed], ["Restart Match", UiTheme.AMBER, _on_restart_pressed],
			["Main Menu", UiTheme.RED, _on_leave_pressed]]:
		var btn := UiTheme.button(spec[0] as String, 18, false, spec[1] as Color)
		btn.custom_minimum_size = Vector2(260, 46)
		btn.pressed.connect(spec[2] as Callable)
		box.add_child(btn)
	_place(_menu, Control.PRESET_CENTER, Vector2.ZERO)
	_menu.visible = false

	_settings_overlay = SettingsMenu.new()
	_settings_overlay.custom_minimum_size = Vector2(920, 560)
	add_child(_settings_overlay)
	_settings_overlay.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_settings_overlay.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_settings_overlay.grow_vertical = Control.GROW_DIRECTION_BOTH
	_settings_overlay.set_show_close(true)
	_settings_overlay.closed.connect(_close_settings)
	_settings_overlay.visible = false


## Health and ammo sit apart: CS2 puts them in the bottom corners, phone shooters put them
## either side of the killstreak slots so the thumbs never cover them.
func _build_vitals(touch: bool) -> void:
	_vitals_panel = _hud_panel()
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	_vitals_panel.add_child(row)
	var cross := _label(26)
	cross.text = "+"
	cross.add_theme_color_override("font_color", UiTheme.EMERALD)
	cross.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(cross)
	_health_label = _label(30)
	_health_label.custom_minimum_size.x = 54
	_health_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_health_label)
	var bars := VBoxContainer.new()
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.alignment = BoxContainer.ALIGNMENT_CENTER
	bars.add_theme_constant_override("separation", 2)
	row.add_child(bars)
	_health_bar = ProgressBar.new()
	_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health_bar.show_percentage = false
	_health_bar.custom_minimum_size = Vector2(130 if touch else 160, 8)
	_health_fill = StyleBoxFlat.new()
	_health_fill.bg_color = UiTheme.EMERALD
	_health_fill.set_corner_radius_all(2)
	_health_bar.add_theme_stylebox_override("fill", _health_fill)
	_health_bar.add_theme_stylebox_override("background", _bar_back())
	bars.add_child(_health_bar)
	_bleed_label = _label(11)
	_bleed_label.text = " "
	bars.add_child(_bleed_label)

	_ammo_panel = _hud_panel()
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 1)
	_ammo_panel.add_child(col)
	_weapon_name = _label(12)
	_weapon_name.add_theme_color_override("font_color", UiTheme.BLUE)
	_weapon_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(_weapon_name)
	var counts := HBoxContainer.new()
	counts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	counts.alignment = BoxContainer.ALIGNMENT_END
	counts.add_theme_constant_override("separation", 2)
	col.add_child(counts)
	_grenade_lbl = _label(12)
	_grenade_lbl.add_theme_color_override("font_color", UiTheme.INK2)
	_grenade_lbl.size_flags_vertical = Control.SIZE_SHRINK_END
	counts.add_child(_grenade_lbl)
	var gap := Control.new()
	gap.custom_minimum_size.x = 12
	counts.add_child(gap)
	_ammo = _label(32)
	counts.add_child(_ammo)
	_reserve = _label(16)
	_reserve.add_theme_color_override("font_color", UiTheme.INK2)
	_reserve.size_flags_vertical = Control.SIZE_SHRINK_END
	counts.add_child(_reserve)
	_mag_bar = ProgressBar.new()
	_mag_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mag_bar.show_percentage = false
	_mag_bar.custom_minimum_size = Vector2(150, 4)
	_mag_fill = StyleBoxFlat.new()
	_mag_fill.bg_color = Color(1, 1, 1, 0.85)
	_mag_bar.add_theme_stylebox_override("fill", _mag_fill)
	_mag_bar.add_theme_stylebox_override("background", _bar_back())
	col.add_child(_mag_bar)

	if touch:
		_bottom_bar = HBoxContainer.new()
		_bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bottom_bar.add_theme_constant_override("separation", 14)
		_place_bottom(_bottom_bar, Control.PRESET_CENTER_BOTTOM, Vector2(0, -12), Control.GROW_DIRECTION_BOTH)
		_vitals_panel.size_flags_vertical = Control.SIZE_SHRINK_END
		_ammo_panel.size_flags_vertical = Control.SIZE_SHRINK_END
		_bottom_bar.add_child(_vitals_panel)
		_bottom_bar.add_child(_ammo_panel)
	else:
		_place_bottom(_vitals_panel, Control.PRESET_BOTTOM_LEFT, Vector2(16, -16), Control.GROW_DIRECTION_END)
		_place_bottom(_ammo_panel, Control.PRESET_BOTTOM_RIGHT, Vector2(-16, -16), Control.GROW_DIRECTION_BEGIN)


## Dark, see-through plate with a thin top line, as CS2 draws its HUD blocks.
func _hud_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.04, 0.05, 0.62)
	style.border_color = Color(1, 1, 1, 0.16)
	style.border_width_top = 2
	style.set_corner_radius_all(3)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _bar_back() -> StyleBoxFlat:
	var back := StyleBoxFlat.new()
	back.bg_color = Color(1, 1, 1, 0.1)
	back.set_corner_radius_all(2)
	return back


func _place_bottom(control: Control, preset: Control.LayoutPreset, offset: Vector2, grow: Control.GrowDirection) -> void:
	_place(control, preset, offset)
	control.grow_horizontal = grow
	control.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _team_tag(parent: Control, color: Color) -> Label:
	var tag_panel := UiTheme.panel_box(Color(color.r, color.g, color.b, 0.2), color, 3, 3)
	tag_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var lbl := _label(11)
	lbl.add_theme_color_override("font_color", color)
	tag_panel.add_child(lbl)
	parent.add_child(tag_panel)
	return lbl


func _full(control: Control) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(control)
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _place(control: Control, preset: Control.LayoutPreset, offset: Vector2) -> void:
	if preset == Control.PRESET_CENTER:
		control.grow_horizontal = Control.GROW_DIRECTION_BOTH
		control.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(control)
	control.set_anchors_and_offsets_preset(preset)
	control.offset_left += offset.x
	control.offset_right += offset.x
	control.offset_top += offset.y
	control.offset_bottom += offset.y


func _label(font_size: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", 4)
	return label
