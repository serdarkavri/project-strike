extends Control
## Tactical front end: Play, Loadout (with modular attachments & stats), Settings and Credits.

const NAV_TABS: Array[String] = ["PLAY", "LOADOUT", "SETTINGS"]
const Backdrop := preload("res://scripts/ui/menu_backdrop.gd")
## See-through cards so the lobby scene shows behind them.
const GLASS := Color(0.05, 0.065, 0.085, 0.8)
## Cards on the Play and Loadout pages keep this width; the middle stays open for the soldiers.
const CARD_WIDTH := 430.0

var _nav_buttons: Array[Button] = []
var _pages: Array[Control] = []
var _active_tab := 0

# Play tab refs
var _mode_desc: Label
var _hardcore_chk: CheckButton
var _map_option: OptionButton
var _map_sub: Label
var _maps_list: Array[Dictionary] = []

# Loadout tab refs
var _editing_slot := 0  # 0 = Primary, 1 = Secondary
var _slot_btns: Array[Button] = []
var _attach_options: Dictionary[String, OptionButton] = {}
var _perk_desc: Label
var _stat_bars: Dictionary[String, ProgressBar] = {}
var _stat_vals: Dictionary[String, Label] = {}
var _loadout_title: Label

var _settings_menu: SettingsMenu
var _backdrop: SubViewportContainer


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.stop_all()

	var background := ColorRect.new()
	background.color = UiTheme.PAPER
	add_child(background)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_backdrop = Backdrop.new()
	add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	# Darkens the edges so the cards stay readable over the scene.
	var shade := TextureRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.38, 0.62, 1.0])
	ramp.colors = PackedColorArray([Color(0, 0, 0, 0.72), Color(0, 0, 0, 0.12), Color(0, 0, 0, 0.12), Color(0, 0, 0, 0.72)])
	var shade_texture := GradientTexture2D.new()
	shade_texture.gradient = ramp
	shade_texture.width = 256
	shade_texture.height = 4
	shade.texture = shade_texture
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 36)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 14)
	margin.add_child(shell)

	_build_header(shell)
	_build_nav(shell)

	var stack := Control.new()
	stack.size_flags_vertical = SIZE_EXPAND_FILL
	shell.add_child(stack)

	var play_page := _build_play_page()
	var loadout_page := _build_loadout_page()
	_settings_menu = SettingsMenu.new()
	_settings_menu.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	_pages = [play_page, loadout_page, _settings_menu]
	for page in _pages:
		stack.add_child(page)
		page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	_select_tab(0)


func _build_header(parent: VBoxContainer) -> void:
	var bar := UiTheme.panel_box(GLASS, UiTheme.HAIR, 6, 12)
	parent.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	bar.add_child(row)

	var title_box := HBoxContainer.new()
	title_box.size_flags_horizontal = SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 12)
	row.add_child(title_box)

	var title := UiTheme.label("PROJECT STRIKE", 30, UiTheme.INK)
	title_box.add_child(title)
	var ver_badge := UiTheme.badge("TAC-OPS v0.1", UiTheme.EMERALD)
	ver_badge.size_flags_vertical = SIZE_SHRINK_CENTER
	title_box.add_child(ver_badge)

	var ratio := Game.total_kills / float(maxi(Game.total_deaths, 1))
	var stats_text := "LVL %d   |   XP %d / %d   |   K/D %.2f   |   WINS %d" % [
		Game.level(), Game.xp, Game.xp_for_level(Game.level() + 1), ratio, Game.matches_won
	]
	var stats := UiTheme.label(stats_text, 15, UiTheme.BLUE)
	stats.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(stats)

	var credits_btn := UiTheme.button("CREDITS", 14, false, UiTheme.BLUE)
	credits_btn.custom_minimum_size = Vector2(110, 38)
	credits_btn.pressed.connect(_show_credits)
	row.add_child(credits_btn)


func _build_nav(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	for i in NAV_TABS.size():
		var btn := UiTheme.button(NAV_TABS[i], 16, false, UiTheme.EMERALD)
		btn.custom_minimum_size.y = 44
		btn.size_flags_horizontal = SIZE_EXPAND_FILL
		btn.pressed.connect(_select_tab.bind(i))
		row.add_child(btn)
		_nav_buttons.append(btn)


func _select_tab(index: int) -> void:
	_active_tab = index
	for i in _nav_buttons.size():
		UiTheme.apply_button_style(_nav_buttons[i], UiTheme.EMERALD, i == index)
		_pages[i].visible = (i == index)


func _build_play_page() -> Control:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 18)
	root.add_child(cols)

	# Left card: Match setup
	var match_card := UiTheme.panel_box(GLASS, UiTheme.HAIR, 6, 18)
	match_card.custom_minimum_size.x = CARD_WIDTH
	cols.add_child(match_card)
	cols.add_child(_spacer())
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 12)
	match_card.add_child(left)

	left.add_child(UiTheme.label("MATCH CONFIGURATION", 18, UiTheme.EMERALD))
	_option(left, "Game Mode", Game.MODE_NAMES, Game.mode, func(i: int) -> void:
		Game.mode = i as Game.Mode
		_mode_desc.text = Game.MODE_DESCS[i])
	_mode_desc = UiTheme.label(Game.MODE_DESCS[Game.mode], 14, UiTheme.MUTED)
	_mode_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_mode_desc)

	_option(left, "Bot Difficulty", Game.DIFFICULTY_NAMES, Game.difficulty, func(i: int) -> void:
		Game.difficulty = i)
	_slider(left, "Bots (Total Players - 1)", 1, 19, 1, Game.bot_count, func(v: float) -> void:
		Game.bot_count = int(v))

	var hc_row := HBoxContainer.new()
	left.add_child(hc_row)
	var hc_lbl := UiTheme.label("Hardcore Mode (60 HP, No Crosshair/Radar)", 15, UiTheme.AMBER)
	hc_lbl.size_flags_horizontal = SIZE_EXPAND_FILL
	hc_row.add_child(hc_lbl)
	_hardcore_chk = CheckButton.new()
	_hardcore_chk.button_pressed = Settings.hardcore_mode
	_hardcore_chk.toggled.connect(func(v: bool) -> void:
		Settings.set_value(&"hardcore_mode", v)
		Settings.save_settings())
	hc_row.add_child(_hardcore_chk)

	# Right card: Arena & Killstreak Intel
	var intel_card := UiTheme.panel_box(GLASS, UiTheme.HAIR, 6, 18)
	intel_card.custom_minimum_size.x = CARD_WIDTH
	cols.add_child(intel_card)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 12)
	intel_card.add_child(right)

	right.add_child(UiTheme.label("MAP & CS:SOURCE (.BSP) SELECT", 18, UiTheme.BLUE))
	var map_box := UiTheme.panel_box(UiTheme.CARD, UiTheme.HAIR, 5, 12)
	right.add_child(map_box)
	var map_v := VBoxContainer.new()
	map_v.add_theme_constant_override("separation", 6)
	map_box.add_child(map_v)
	var map_row := HBoxContainer.new()
	map_row.add_theme_constant_override("separation", 8)
	map_v.add_child(map_row)
	_map_option = OptionButton.new()
	_map_option.size_flags_horizontal = SIZE_EXPAND_FILL
	_map_option.add_theme_font_size_override("font_size", 15)
	_map_option.item_selected.connect(_on_map_selected)
	map_row.add_child(_map_option)
	var refresh_btn := UiTheme.button("SCAN .BSP", 13, false, UiTheme.BLUE)
	refresh_btn.pressed.connect(_populate_maps)
	map_row.add_child(refresh_btn)
	_map_sub = UiTheme.label("", 12, UiTheme.MUTED)
	_map_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	map_v.add_child(_map_sub)
	_populate_maps()

	right.add_child(UiTheme.label("6-TIER KILLSTREAK LADDER", 15, UiTheme.INK2))
	var streaks_txt := UiTheme.label(
		"4 Kills: UAV Sweep (18s)\n" +
		"5 Kills: Counter-UAV Jammer (18s)\n" +
		"6 Kills: Haste (+Speed / +Reload / +ROF)\n" +
		"8 Kills: Precision Airstrike\n" +
		"10 Kills: Super Soldier (150 HP + Armor)\n" +
		"25 Kills: Tactical Nuke (Instant Victory)",
		14, UiTheme.INK2
	)
	right.add_child(streaks_txt)

	var controls_hint := UiTheme.label("Controls: WASD Move · Shift Sprint · C Crouch/Slide · R Reload · Q/1/2 Swap · E Pickup · F Streak · G Frag · V Knife", 13, UiTheme.MUTED)
	controls_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(controls_hint)

	# Bottom Play Bar
	var play := UiTheme.button("DEPLOY TO MATCH", 26, true, UiTheme.EMERALD)
	play.custom_minimum_size.y = 66
	play.pressed.connect(_on_play_pressed)
	root.add_child(play)
	play.grab_focus.call_deferred()
	return root


func _build_loadout_page() -> Control:
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)

	# Left: Weapon & Perk selection
	var left_card := UiTheme.panel_box(GLASS, UiTheme.HAIR, 6, 16)
	left_card.custom_minimum_size.x = CARD_WIDTH
	cols.add_child(left_card)
	cols.add_child(_spacer())
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left_card.add_child(left)

	left.add_child(UiTheme.label("WEAPONS & PERKS", 18, UiTheme.EMERALD))
	_weapon_option(left, "Primary", WeaponData.Slot.PRIMARY)
	_weapon_option(left, "Secondary", WeaponData.Slot.SECONDARY)
	_option(left, "Combat Perk", Game.PERK_NAMES, Game.perk, func(i: int) -> void:
		Game.perk = i as Game.Perk
		_perk_desc.text = Game.PERK_DESCS[i])
	_perk_desc = UiTheme.label(Game.PERK_DESCS[Game.perk], 13, UiTheme.MUTED)
	_perk_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_perk_desc)

	var slot_row := HBoxContainer.new()
	slot_row.add_theme_constant_override("separation", 8)
	left.add_child(slot_row)
	for s in ["CUSTOMIZE PRIMARY", "CUSTOMIZE SECONDARY"]:
		var idx := _slot_btns.size()
		var sbtn := UiTheme.button(s, 14, idx == 0, UiTheme.BLUE)
		sbtn.size_flags_horizontal = SIZE_EXPAND_FILL
		sbtn.pressed.connect(_select_custom_slot.bind(idx))
		slot_row.add_child(sbtn)
		_slot_btns.append(sbtn)

	# Right: Attachments + Live Stat Bars
	var right_card := UiTheme.panel_box(GLASS, UiTheme.HAIR, 6, 16)
	right_card.custom_minimum_size.x = CARD_WIDTH
	cols.add_child(right_card)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right_card.add_child(right)

	_loadout_title = UiTheme.label("", 17, UiTheme.BLUE)
	right.add_child(_loadout_title)

	_attach_selector(right, "Optic", "optic", AttachmentData.Slot.OPTIC)
	_attach_selector(right, "Barrel", "barrel", AttachmentData.Slot.BARREL)
	_attach_selector(right, "Rail", "rail", AttachmentData.Slot.RAIL)
	_attach_selector(right, "Camo", "camo", AttachmentData.Slot.CAMO)

	right.add_child(UiTheme.label("EFFECTIVE STATS", 15, UiTheme.INK))
	for stat_key: String in ["Damage", "Fire Rate", "Accuracy", "Control", "Range"]:
		_build_stat_row(right, stat_key)

	_refresh_loadout_ui()
	return cols


func _select_custom_slot(slot_idx: int) -> void:
	_editing_slot = slot_idx
	for i in _slot_btns.size():
		UiTheme.apply_button_style(_slot_btns[i], UiTheme.BLUE, i == slot_idx)
	_refresh_loadout_ui()


func _attach_selector(parent: Control, title: String, map_key: String, slot: AttachmentData.Slot) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 38
	parent.add_child(row)
	var lbl := UiTheme.label(title, 15, UiTheme.INK2)
	lbl.custom_minimum_size.x = 110
	row.add_child(lbl)
	var list := Game.attachments_for_slot(slot)
	var opt := OptionButton.new()
	opt.size_flags_horizontal = SIZE_EXPAND_FILL
	opt.add_theme_font_size_override("font_size", 15)
	for item in list:
		opt.add_item(item.display_name)
	opt.item_selected.connect(func(idx: int) -> void:
		var target_map := Game.primary_attachments if _editing_slot == 0 else Game.secondary_attachments
		target_map[map_key] = list[idx].id
		_refresh_loadout_ui())
	row.add_child(opt)
	_attach_options[map_key] = opt


func _build_stat_row(parent: Control, stat_name: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var lbl := UiTheme.label(stat_name, 14, UiTheme.MUTED)
	lbl.custom_minimum_size.x = 90
	row.add_child(lbl)

	var bar := ProgressBar.new()
	bar.max_value = 100.0
	bar.show_percentage = false
	bar.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.custom_minimum_size.y = 10
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = UiTheme.EMERALD
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill", fill)
	row.add_child(bar)

	var val := UiTheme.label("0", 14, UiTheme.INK)
	val.custom_minimum_size.x = 58
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	_stat_bars[stat_name] = bar
	_stat_vals[stat_name] = val


func _spacer() -> Control:
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.size_flags_horizontal = SIZE_EXPAND_FILL
	return gap


func _refresh_loadout_ui() -> void:
	if _backdrop != null:
		_backdrop.call("show_loadout", Game.weapon(Game.primary), Game.primary_attachments, Game.weapon(Game.secondary), Game.secondary_attachments)
	var weapon_id := Game.primary if _editing_slot == 0 else Game.secondary
	var attach_map := Game.primary_attachments if _editing_slot == 0 else Game.secondary_attachments
	var data := Game.weapon(weapon_id)
	var state := WeaponState.new(data, attach_map, Game.perk == Game.Perk.EXTENDED_MAG)
	if _loadout_title != null:
		_loadout_title.text = "%s — %s" % ["PRIMARY" if _editing_slot == 0 else "SECONDARY", data.display_name.to_upper()]

	var slots := {
		"optic": AttachmentData.Slot.OPTIC,
		"barrel": AttachmentData.Slot.BARREL,
		"rail": AttachmentData.Slot.RAIL,
		"camo": AttachmentData.Slot.CAMO,
	}
	for key: String in slots:
		if not _attach_options.has(key):
			continue
		var list := Game.attachments_for_slot(slots[key] as AttachmentData.Slot)
		var cur_id: StringName = attach_map.get(key, list[0].id)
		for i in list.size():
			if list[i].id == cur_id:
				_attach_options[key].select(i)
				break

	var dmg_total := state.effective_damage() * float(data.pellets)
	_set_stat("Damage", clampf(dmg_total, 0.0, 130.0) / 130.0 * 100.0, "%d" % int(round(dmg_total)))
	_set_stat("Fire Rate", clampf(data.rounds_per_minute, 0.0, 1000.0) / 1000.0 * 100.0, "%d" % int(data.rounds_per_minute))
	var acc := clampf(100.0 - state.effective_aim_spread() * 28.0, 12.0, 100.0)
	_set_stat("Accuracy", acc, "%d%%" % int(round(acc)))
	var ctrl := clampf(100.0 - state.effective_recoil() * 24.0, 12.0, 100.0)
	_set_stat("Control", ctrl, "%d%%" % int(round(ctrl)))
	_set_stat("Range", clampf(state.effective_range(), 0.0, 200.0) / 200.0 * 100.0, "%dm" % int(round(state.effective_range())))


func _set_stat(key: String, pct: float, txt: String) -> void:
	if _stat_bars.has(key):
		_stat_bars[key].value = pct
		_stat_vals[key].text = txt


func _show_credits() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "Credits & Licenses"
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(880, 420)
	var lbl := UiTheme.label(Credits.text(), 16, UiTheme.INK2)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = SIZE_EXPAND_FILL
	lbl.mouse_filter = MOUSE_FILTER_PASS
	scroll.add_child(lbl)
	dialog.add_child(scroll)
	add_child(dialog)
	dialog.popup_centered()
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())


func _populate_maps() -> void:
	_maps_list = Game.list_maps()
	_map_option.clear()
	var selected := 0
	for i in _maps_list.size():
		_map_option.add_item(_maps_list[i].name as String)
		if (_maps_list[i].id as String) == Game.map_id:
			selected = i
	_map_option.select(selected)
	_on_map_selected(selected)


func _on_map_selected(index: int) -> void:
	if index < 0 or index >= _maps_list.size():
		return
	var item := _maps_list[index]
	Game.map_id = item.id as String
	if (item.kind as String) == "builtin":
		_map_sub.text = "BUILT-IN ARENA · 60x60m symmetric shipping depot. Drop CS:Source .bsp files in user://maps/ or /sdcard/Download/strike_maps/."
	else:
		_map_sub.text = "CS:SOURCE VBSP · %s (world geometry, displacements, PAK VTF textures & CT/T spawns)." % (item.path as String)


func _on_play_pressed() -> void:
	Sfx.play(&"ui_click", 1.1, -4.0, &"UI")
	Game.save_profile()
	get_tree().change_scene_to_file(Game.MATCH_SCENE)


func _weapon_option(parent: Control, text: String, slot: WeaponData.Slot) -> void:
	var list := Game.weapons_in_slot(slot)
	var names: Array[String] = []
	var selected := 0
	for i in list.size():
		names.append(list[i].display_name)
		if list[i].id == (Game.primary if slot == WeaponData.Slot.PRIMARY else Game.secondary):
			selected = i
	_option(parent, text, names, selected, func(i: int) -> void:
		if slot == WeaponData.Slot.PRIMARY:
			Game.primary = list[i].id
		else:
			Game.secondary = list[i].id
		_refresh_loadout_ui())


func _row(parent: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 42
	parent.add_child(row)
	var lbl := UiTheme.label(text, 15, UiTheme.INK2)
	lbl.custom_minimum_size.x = 175
	lbl.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(lbl)
	return row


func _option(parent: Control, text: String, items: Array[String], selected: int, changed: Callable) -> void:
	var button := OptionButton.new()
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 16)
	button.get_popup().add_theme_font_size_override("font_size", 18)
	for item in items:
		button.add_item(item)
	button.select(clampi(selected, 0, items.size() - 1))
	button.item_selected.connect(changed)
	_row(parent, text).add_child(button)


func _slider(parent: Control, text: String, low: float, high: float, step: float, value: float, changed: Callable) -> void:
	var row := _row(parent, text)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = value
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(slider)
	var pattern := "%d" if step >= 1.0 else "%.2f"
	var number := UiTheme.label(pattern % value, 16, UiTheme.EMERALD)
	number.custom_minimum_size.x = 48
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(number)
	slider.value_changed.connect(func(v: float) -> void:
		number.text = pattern % v
		changed.call(v))
