class_name SettingsMenu
extends PanelContainer
## Tabbed settings panel (Crosshair, Camera, Graphics, Audio, Controls, HUD).
## Can be embedded inside MainMenu or popped up inside the in-match Pause Menu.

signal closed

const TABS: Array[String] = ["CROSSHAIR", "CAMERA", "GRAPHICS", "AUDIO", "CONTROLS", "HUD"]

var _active_tab := 0
var _tab_buttons: Array[Button] = []
var _content_box: VBoxContainer
var _close_btn: Button
var _preview: CrosshairPreview


func _ready() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = UiTheme.BAND
	style.border_color = UiTheme.HAIR
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(16)
	add_theme_stylebox_override("panel", style)
	_build_shell()
	_select_tab(0)


func set_show_close(show_btn: bool) -> void:
	if _close_btn != null:
		_close_btn.visible = show_btn


func _build_shell() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	root.add_child(header)

	for i in TABS.size():
		var btn := UiTheme.button(TABS[i], 14, false, UiTheme.EMERALD)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_select_tab.bind(i))
		header.add_child(btn)
		_tab_buttons.append(btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	_content_box = VBoxContainer.new()
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_content_box)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	root.add_child(footer)

	var reset_btn := UiTheme.button("RESET DEFAULTS", 14, false, UiTheme.RED)
	reset_btn.pressed.connect(_on_reset_pressed)
	footer.add_child(reset_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)

	var save_btn := UiTheme.button("APPLY & SAVE", 15, true, UiTheme.EMERALD)
	save_btn.custom_minimum_size.x = 160
	save_btn.pressed.connect(_on_save_pressed)
	footer.add_child(save_btn)

	_close_btn = UiTheme.button("CLOSE", 15, false, UiTheme.BLUE)
	_close_btn.custom_minimum_size.x = 120
	_close_btn.pressed.connect(_on_close_pressed)
	_close_btn.visible = false
	footer.add_child(_close_btn)


func _select_tab(index: int) -> void:
	_active_tab = index
	for i in _tab_buttons.size():
		UiTheme.apply_button_style(_tab_buttons[i], UiTheme.EMERALD, i == index)
	for child in _content_box.get_children():
		_content_box.remove_child(child)
		child.queue_free()
	_preview = null
	match index:
		0: _build_crosshair_tab()
		1: _build_camera_tab()
		2: _build_graphics_tab()
		3: _build_audio_tab()
		4: _build_controls_tab()
		5: _build_hud_tab()


func _build_crosshair_tab() -> void:
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 18)
	_content_box.add_child(split)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	split.add_child(left)

	_preview = CrosshairPreview.new()
	left.add_child(_preview)

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 6)
	left.add_child(preset_row)
	for i in Settings.CROSSHAIR_PRESETS.size():
		var pbtn := UiTheme.button(Settings.CROSSHAIR_PRESETS[i], 12, false, UiTheme.BLUE)
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.pressed.connect(_on_crosshair_preset.bind(i))
		preset_row.add_child(pbtn)

	var color_row := HBoxContainer.new()
	color_row.add_theme_constant_override("separation", 6)
	left.add_child(color_row)
	for i in Settings.CROSSHAIR_COLORS.size():
		var cbtn := UiTheme.button(Settings.CROSSHAIR_COLOR_NAMES[i], 12, Settings.crosshair_color_index == i, Settings.CROSSHAIR_COLORS[i])
		cbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cbtn.pressed.connect(_on_crosshair_color.bind(i))
		color_row.add_child(cbtn)

	var spray_toggle := CheckBox.new()
	spray_toggle.text = "Animate Spray & Recoil in Preview"
	spray_toggle.button_pressed = true
	spray_toggle.toggled.connect(func(v: bool) -> void:
		if _preview != null:
			_preview.simulate_spray = v)
	left.add_child(spray_toggle)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	split.add_child(right)

	_add_option(right, "Style", Settings.CROSSHAIR_STYLES, Settings.crosshair_style, &"crosshair_style")
	_add_slider(right, "Length", 2.0, 24.0, 0.5, Settings.crosshair_length, &"crosshair_length")
	_add_slider(right, "Thickness", 1.0, 6.0, 0.5, Settings.crosshair_thickness, &"crosshair_thickness")
	_add_slider(right, "Center Gap", -4.0, 20.0, 0.5, Settings.crosshair_gap, &"crosshair_gap")
	_add_slider(right, "Alpha", 0.2, 1.0, 0.05, Settings.crosshair_alpha, &"crosshair_alpha")
	_add_slider(right, "Outline Size", 0.5, 3.0, 0.25, Settings.crosshair_outline_thickness, &"crosshair_outline_thickness")
	_add_toggle(right, "Center Dot", Settings.crosshair_dot, &"crosshair_dot")
	_add_toggle(right, "Outline", Settings.crosshair_outline, &"crosshair_outline")
	_add_toggle(right, "T-Style (No Top Bar)", Settings.crosshair_t_style, &"crosshair_t_style")
	_add_toggle(right, "CS2 Follow Recoil", Settings.crosshair_recoil_follow, &"crosshair_recoil_follow")
	_add_toggle(right, "Show While ADS", Settings.crosshair_show_in_ads, &"crosshair_show_in_ads")


func _build_camera_tab() -> void:
	_add_slider(_content_box, "World FOV (deg)", 60.0, 120.0, 1.0, Settings.fov, &"fov")
	_add_slider(_content_box, "ADS FOV Scale", 0.6, 1.2, 0.05, Settings.ads_fov_scale, &"ads_fov_scale")
	_add_slider(_content_box, "Viewmodel FOV (deg)", 55.0, 85.0, 1.0, Settings.viewmodel_fov, &"viewmodel_fov")
	_add_slider(_content_box, "Viewmodel Offset X", -0.06, 0.06, 0.005, Settings.viewmodel_offset_x, &"viewmodel_offset_x")
	_add_slider(_content_box, "Viewmodel Offset Y", -0.06, 0.06, 0.005, Settings.viewmodel_offset_y, &"viewmodel_offset_y")
	_add_slider(_content_box, "Viewmodel Offset Z", -0.06, 0.06, 0.005, Settings.viewmodel_offset_z, &"viewmodel_offset_z")
	_add_slider(_content_box, "Weapon Bobbing", 0.0, 1.5, 0.05, Settings.viewmodel_bob, &"viewmodel_bob")
	_add_slider(_content_box, "Camera Shake", 0.0, 1.5, 0.05, Settings.camera_shake, &"camera_shake")
	_add_toggle(_content_box, "3D Physics Interpolation (240Hz Smoothness)", Settings.physics_interpolation, &"physics_interpolation")


func _build_graphics_tab() -> void:
	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 8)
	_content_box.add_child(preset_row)
	preset_row.add_child(UiTheme.label("Quick Preset:", 16, UiTheme.INK2))
	for i in Settings.GRAPHICS_PRESETS.size():
		var pbtn := UiTheme.button(Settings.GRAPHICS_PRESETS[i], 13, Settings.graphics_preset == i, UiTheme.EMERALD)
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.pressed.connect(_on_graphics_preset.bind(i))
		preset_row.add_child(pbtn)

	_add_slider(_content_box, "3D Resolution Scale", 0.5, 1.0, 0.05, Settings.resolution_scale, &"resolution_scale")
	_add_option(_content_box, "Anti-Aliasing (MSAA)", Settings.MSAA_NAMES, Settings.msaa, &"msaa")
	_add_toggle(_content_box, "Dynamic Sun Shadows", Settings.shadows_enabled, &"shadows_enabled")
	_add_option(_content_box, "Shadow Distance", Settings.SHADOW_QUALITY_NAMES, Settings.shadow_quality, &"shadow_quality")
	var fps_idx := Settings.MAX_FPS_VALUES.find(Settings.max_fps)
	_add_option(_content_box, "FPS Limit", Settings.MAX_FPS_NAMES, maxi(fps_idx, 0), &"max_fps_index")
	_add_toggle(_content_box, "V-Sync", Settings.vsync, &"vsync")
	_add_option(_content_box, "Particle Quality", Settings.PARTICLE_QUALITY_NAMES, Settings.particles_quality, &"particles_quality")
	_add_toggle(_content_box, "Bullet Holes & Blood Decals", Settings.decals_enabled, &"decals_enabled")
	_add_toggle(_content_box, "Physical Ragdolls (explosion kills)", Settings.ragdoll_enabled, &"ragdoll_enabled")
	_add_toggle(_content_box, "Atmospheric Fog", Settings.fog_enabled, &"fog_enabled")
	_add_slider(_content_box, "Brightness", 0.6, 1.5, 0.05, Settings.brightness, &"brightness")


func _build_audio_tab() -> void:
	_add_slider(_content_box, "Master Volume", 0.0, 1.0, 0.05, Settings.master_volume, &"master_volume")
	_add_slider(_content_box, "Combat & Weapons SFX", 0.0, 1.0, 0.05, Settings.sfx_volume, &"sfx_volume")
	_add_slider(_content_box, "UI & Hitmarker Audio", 0.0, 1.0, 0.05, Settings.ui_volume, &"ui_volume")
	_add_option(_content_box, "Hit Confirmation Style", Settings.HIT_SOUND_NAMES, Settings.hit_sound_style, &"hit_sound_style")
	_add_toggle(_content_box, "Arena Reverb Acoustics", Settings.reverb_enabled, &"reverb_enabled")


func _build_controls_tab() -> void:
	_add_slider(_content_box, "Mouse Sensitivity", 0.2, 4.0, 0.05, Settings.sensitivity, &"sensitivity")
	_add_slider(_content_box, "ADS Sensitivity Multiplier", 0.2, 1.5, 0.05, Settings.ads_sensitivity, &"ads_sensitivity")
	_add_toggle(_content_box, "Invert Mouse Y", Settings.invert_y, &"invert_y")
	_add_toggle(_content_box, "Toggle Aim (ADS)", Settings.toggle_ads, &"toggle_ads")
	_add_toggle(_content_box, "Toggle Crouch", Settings.toggle_crouch, &"toggle_crouch")
	_add_slider(_content_box, "Touch Look Sensitivity", 0.2, 4.0, 0.05, Settings.touch_sensitivity, &"touch_sensitivity")
	_add_slider(_content_box, "Touch Button Scale", 0.7, 1.4, 0.05, Settings.touch_button_scale, &"touch_button_scale")
	_add_slider(_content_box, "Touch Controls Opacity", 0.25, 1.0, 0.05, Settings.touch_opacity, &"touch_opacity")
	_add_toggle(_content_box, "Left Fire Button (Touch)", Settings.left_fire_button, &"left_fire_button")
	_add_toggle(_content_box, "Auto Fire On Target (Touch)", Settings.auto_fire, &"auto_fire")
	_add_toggle(_content_box, "Aim Assist Slowdown (Touch)", Settings.aim_assist, &"aim_assist")
	_add_option(_content_box, "Gyroscope Aiming", Settings.GYRO_MODES, Settings.gyro_mode, &"gyro_mode")
	_add_slider(_content_box, "Gyroscope Sensitivity", 0.2, 3.0, 0.05, Settings.gyro_sensitivity, &"gyro_sensitivity")


func _build_hud_tab() -> void:
	_add_toggle(_content_box, "Hardcore Mode (60 HP, Minimal HUD)", Settings.hardcore_mode, &"hardcore_mode")
	_add_toggle(_content_box, "Show FPS Counter", Settings.show_fps, &"show_fps")
	_add_toggle(_content_box, "Show Frame & Tick Telemetry", Settings.show_telemetry, &"show_telemetry")
	_add_toggle(_content_box, "Show Radar Minimap", Settings.show_minimap, &"show_minimap")
	_add_toggle(_content_box, "Rotate Minimap with View", Settings.minimap_rotate, &"minimap_rotate")
	_add_slider(_content_box, "Minimap Range (m)", 16.0, 40.0, 2.0, Settings.minimap_zoom, &"minimap_zoom")
	_add_toggle(_content_box, "Show Killfeed", Settings.show_killfeed, &"show_killfeed")
	_add_toggle(_content_box, "Show Floating Damage Numbers", Settings.show_damage_numbers, &"show_damage_numbers")
	_add_slider(_content_box, "HUD Scale", 0.8, 1.25, 0.05, Settings.hud_scale, &"hud_scale")
	_add_slider(_content_box, "HUD Opacity", 0.3, 1.0, 0.05, Settings.hud_opacity, &"hud_opacity")
	_add_toggle(_content_box, "Show Hit Markers", Settings.show_hit_markers, &"show_hit_markers")


func _add_slider(parent: Control, label_text: String, low: float, high: float, step: float, value: float, key: StringName) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 36
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var lbl := UiTheme.label(label_text, 15, UiTheme.INK2)
	lbl.custom_minimum_size.x = 220
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)

	var pattern := "%.3f" if step < 0.01 else ("%.2f" if step < 0.5 else ("%.1f" if step < 1.0 else "%d"))
	var num := UiTheme.label(pattern % value, 15, UiTheme.EMERALD)
	num.custom_minimum_size.x = 64
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	num.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(num)

	slider.value_changed.connect(func(v: float) -> void:
		num.text = pattern % v
		Settings.set_value(key, v))


func _add_toggle(parent: Control, label_text: String, value: bool, key: StringName) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 34
	parent.add_child(row)

	var lbl := UiTheme.label(label_text, 15, UiTheme.INK2)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lbl)

	var toggle := CheckButton.new()
	toggle.button_pressed = value
	toggle.toggled.connect(func(v: bool) -> void: Settings.set_value(key, v))
	row.add_child(toggle)


func _add_option(parent: Control, label_text: String, items: Array[String], selected: int, key: StringName) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 38
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var lbl := UiTheme.label(label_text, 15, UiTheme.INK2)
	lbl.custom_minimum_size.x = 220
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lbl)

	var btn := OptionButton.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 15)
	for item in items:
		btn.add_item(item)
	btn.select(clampi(selected, 0, items.size() - 1))
	btn.item_selected.connect(func(idx: int) -> void:
		if key == &"max_fps_index":
			Settings.set_value(&"max_fps", Settings.MAX_FPS_VALUES[idx])
		else:
			Settings.set_value(key, idx))
	row.add_child(btn)


func _on_crosshair_preset(preset_idx: int) -> void:
	Sfx.play(&"ui_click", 1.0, -6.0, &"UI")
	Settings.apply_crosshair_preset(preset_idx)
	_select_tab(0)


func _on_crosshair_color(color_idx: int) -> void:
	Sfx.play(&"ui_click", 1.1, -6.0, &"UI")
	Settings.set_value(&"crosshair_color_index", color_idx)
	_select_tab(0)


func _on_graphics_preset(preset_idx: int) -> void:
	Sfx.play(&"ui_click", 1.0, -6.0, &"UI")
	Settings.apply_graphics_preset(preset_idx)
	_select_tab(2)


func _on_reset_pressed() -> void:
	Sfx.play(&"ui_click", 0.85, -4.0, &"UI")
	Settings.reset_defaults()
	_select_tab(_active_tab)


func _on_save_pressed() -> void:
	Sfx.play(&"ui_click", 1.15, -4.0, &"UI")
	Settings.apply_all()
	Settings.save_settings()


func _on_close_pressed() -> void:
	Sfx.play(&"ui_click", 0.95, -5.0, &"UI")
	Settings.save_settings()
	closed.emit()
