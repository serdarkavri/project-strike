extends Node
## Autoload "Settings": CS2-style crosshair, camera, graphics, audio, controls and HUD settings.

signal changed(key: StringName)
signal applied

const PATH := "user://settings.cfg"

const CROSSHAIR_COLORS: Array[Color] = [
	Color(0.18, 0.90, 0.62, 1.0),  # Laser Emerald
	Color(0.28, 0.90, 1.00, 1.0),  # Tactical Cyan
	Color(1.00, 0.88, 0.26, 1.0),  # High-Vis Yellow
	Color(0.96, 0.97, 0.99, 1.0),  # Pure White
	Color(1.00, 0.27, 0.27, 1.0),  # Alert Red
	Color(1.00, 0.31, 0.85, 1.0),  # Neon Magenta
]

const CROSSHAIR_COLOR_NAMES: Array[String] = ["Emerald", "Cyan", "Yellow", "White", "Red", "Magenta"]
const CROSSHAIR_STYLES: Array[String] = ["Dynamic", "Classic", "Static", "Dot Only"]
const CROSSHAIR_PRESETS: Array[String] = ["CS2 Classic", "Pro Dot", "Dynamic Spray", "T-Style"]
const GRAPHICS_PRESETS: Array[String] = ["Low", "Medium", "High", "Ultra", "240 FPS Comp"]
const MSAA_NAMES: Array[String] = ["Off", "2x", "4x"]
const SHADOW_QUALITY_NAMES: Array[String] = ["Low", "Medium", "High"]
const MAX_FPS_VALUES: Array[int] = [0, 60, 120, 144, 240]
const MAX_FPS_NAMES: Array[String] = ["Unlimited", "60", "120", "144", "240"]
const PARTICLE_QUALITY_NAMES: Array[String] = ["Low", "Medium", "High"]
const HIT_SOUND_NAMES: Array[String] = ["CS2 Crisp", "Metallic", "Classic"]
const GYRO_MODES: Array[String] = ["Off", "While Aiming", "Always"]

var save_enabled := true

# Crosshair (CS2 style)
var crosshair_style := 0
var crosshair_color_index := 0
var crosshair_custom_color := Color(0.18, 0.90, 0.62, 1.0)
var crosshair_length := 10.0
var crosshair_thickness := 2.0
var crosshair_gap := 4.0
var crosshair_dot := true
var crosshair_outline := true
var crosshair_outline_thickness := 1.5
var crosshair_alpha := 0.92
var crosshair_t_style := false
var crosshair_recoil_follow := true
var crosshair_show_in_ads := false

# Camera & Viewmodel
var fov := 75.0
var ads_fov_scale := 1.0
var viewmodel_fov := 75.0
var viewmodel_offset_x := 0.0
var viewmodel_offset_y := 0.0
var viewmodel_offset_z := 0.0
var viewmodel_bob := 1.0
var camera_shake := 1.0
var physics_interpolation := false

# Graphics
var graphics_preset := 2
var resolution_scale := 1.0
var msaa := 1
var shadows_enabled := true
var shadow_quality := 1
var max_fps := 0
var vsync := false
var particles_quality := 2
var decals_enabled := true
var ragdoll_enabled := true
var fog_enabled := true
var brightness := 1.0

# Audio
var master_volume := 0.85
var sfx_volume := 0.9
var ui_volume := 0.8
var hit_sound_style := 0
var reverb_enabled := true

# Controls
var sensitivity := 1.0
var ads_sensitivity := 0.75
var invert_y := false
var toggle_ads := false
var toggle_crouch := true
var touch_sensitivity := 1.0
var touch_button_scale := 1.0
var touch_opacity := 0.75
## Phone helpers: fire when the crosshair is on an enemy, slow the view over one, tilt to aim.
var auto_fire := false
var aim_assist := true
var gyro_mode := 0
var gyro_sensitivity := 1.0
var left_fire_button := true

# HUD & Gameplay
var show_fps := true
var show_telemetry := true
var show_minimap := true
var minimap_rotate := true
var minimap_zoom := 24.0
var show_killfeed := true
var show_damage_numbers := true
var hud_scale := 1.0
var hardcore_mode := false
var show_hit_markers := true
var hud_opacity := 1.0

const _KEYS: Array[StringName] = [
	&"crosshair_style", &"crosshair_color_index", &"crosshair_custom_color",
	&"crosshair_length", &"crosshair_thickness", &"crosshair_gap",
	&"crosshair_dot", &"crosshair_outline", &"crosshair_outline_thickness",
	&"crosshair_alpha", &"crosshair_t_style", &"crosshair_recoil_follow",
	&"crosshair_show_in_ads",
	&"fov", &"ads_fov_scale", &"viewmodel_fov",
	&"viewmodel_offset_x", &"viewmodel_offset_y", &"viewmodel_offset_z",
	&"viewmodel_bob", &"camera_shake", &"physics_interpolation",
	&"graphics_preset", &"resolution_scale", &"msaa", &"shadows_enabled",
	&"shadow_quality", &"max_fps", &"vsync", &"particles_quality",
	&"decals_enabled", &"ragdoll_enabled", &"fog_enabled", &"brightness",
	&"master_volume", &"sfx_volume", &"ui_volume", &"hit_sound_style", &"reverb_enabled",
	&"sensitivity", &"ads_sensitivity", &"invert_y", &"toggle_ads", &"toggle_crouch",
	&"touch_sensitivity", &"touch_button_scale", &"touch_opacity",
	&"auto_fire", &"aim_assist", &"gyro_mode", &"gyro_sensitivity", &"left_fire_button",
	&"show_fps", &"show_telemetry", &"show_minimap", &"minimap_rotate",
	&"minimap_zoom", &"show_killfeed", &"show_damage_numbers", &"hud_scale",
	&"hardcore_mode", &"show_hit_markers", &"hud_opacity",
]


func _ready() -> void:
	load_settings()
	apply_all()


func crosshair_color() -> Color:
	var base := CROSSHAIR_COLORS[clampi(crosshair_color_index, 0, CROSSHAIR_COLORS.size() - 1)]
	if crosshair_color_index < 0:
		base = crosshair_custom_color
	return Color(base.r, base.g, base.b, crosshair_alpha)


func set_value(key: StringName, value: Variant) -> void:
	set(key, value)
	changed.emit(key)
	apply_all()


func apply_crosshair_preset(preset_index: int) -> void:
	match preset_index:
		0:  # CS2 Classic
			crosshair_style = 0
			crosshair_color_index = 0
			crosshair_length = 10.0
			crosshair_thickness = 2.0
			crosshair_gap = 4.0
			crosshair_dot = true
			crosshair_outline = true
			crosshair_outline_thickness = 1.5
			crosshair_alpha = 0.92
			crosshair_t_style = false
			crosshair_recoil_follow = true
		1:  # Pro Dot
			crosshair_style = 3
			crosshair_color_index = 1
			crosshair_length = 2.0
			crosshair_thickness = 3.0
			crosshair_gap = 0.0
			crosshair_dot = true
			crosshair_outline = true
			crosshair_outline_thickness = 1.5
			crosshair_alpha = 1.0
			crosshair_t_style = false
			crosshair_recoil_follow = false
		2:  # Dynamic Spray
			crosshair_style = 0
			crosshair_color_index = 2
			crosshair_length = 12.0
			crosshair_thickness = 2.0
			crosshair_gap = 6.0
			crosshair_dot = false
			crosshair_outline = true
			crosshair_outline_thickness = 1.5
			crosshair_alpha = 0.9
			crosshair_t_style = false
			crosshair_recoil_follow = true
		3:  # T-Style
			crosshair_style = 1
			crosshair_color_index = 0
			crosshair_length = 9.0
			crosshair_thickness = 2.0
			crosshair_gap = 3.0
			crosshair_dot = true
			crosshair_outline = true
			crosshair_outline_thickness = 1.5
			crosshair_alpha = 0.95
			crosshair_t_style = true
			crosshair_recoil_follow = false
	changed.emit(&"crosshair_preset")
	apply_all()


func apply_graphics_preset(preset: int) -> void:
	graphics_preset = clampi(preset, 0, GRAPHICS_PRESETS.size() - 1)
	match graphics_preset:
		0:  # Low
			resolution_scale = 0.7
			msaa = 0
			shadows_enabled = false
			shadow_quality = 0
			particles_quality = 0
			decals_enabled = false
			ragdoll_enabled = false
			fog_enabled = false
		1:  # Medium
			resolution_scale = 0.85
			msaa = 0
			shadows_enabled = true
			shadow_quality = 0
			particles_quality = 1
			decals_enabled = true
			ragdoll_enabled = true
			fog_enabled = true
		2:  # High
			resolution_scale = 1.0
			msaa = 1
			shadows_enabled = true
			shadow_quality = 1
			particles_quality = 2
			decals_enabled = true
			ragdoll_enabled = true
			fog_enabled = true
		3:  # Ultra
			resolution_scale = 1.0
			msaa = 2
			shadows_enabled = true
			shadow_quality = 2
			particles_quality = 2
			decals_enabled = true
			ragdoll_enabled = true
			fog_enabled = true
		4:  # 240 FPS Comp
			resolution_scale = 0.9
			msaa = 0
			shadows_enabled = false
			shadow_quality = 0
			max_fps = 240
			vsync = false
			particles_quality = 1
			decals_enabled = true
			ragdoll_enabled = true
			fog_enabled = false
			physics_interpolation = false
	changed.emit(&"graphics_preset")
	apply_all()


func reset_defaults() -> void:
	crosshair_style = 0
	crosshair_color_index = 0
	crosshair_custom_color = Color(0.18, 0.90, 0.62, 1.0)
	crosshair_length = 10.0
	crosshair_thickness = 2.0
	crosshair_gap = 4.0
	crosshair_dot = true
	crosshair_outline = true
	crosshair_outline_thickness = 1.5
	crosshair_alpha = 0.92
	crosshair_t_style = false
	crosshair_recoil_follow = true
	crosshair_show_in_ads = false
	fov = 75.0
	ads_fov_scale = 1.0
	viewmodel_fov = 75.0
	viewmodel_offset_x = 0.0
	viewmodel_offset_y = 0.0
	viewmodel_offset_z = 0.0
	viewmodel_bob = 1.0
	camera_shake = 1.0
	physics_interpolation = false
	graphics_preset = 2
	resolution_scale = 1.0
	msaa = 1
	shadows_enabled = true
	shadow_quality = 1
	max_fps = 0
	vsync = false
	particles_quality = 2
	decals_enabled = true
	ragdoll_enabled = true
	fog_enabled = true
	brightness = 1.0
	master_volume = 0.85
	sfx_volume = 0.9
	ui_volume = 0.8
	hit_sound_style = 0
	reverb_enabled = true
	sensitivity = 1.0
	ads_sensitivity = 0.75
	invert_y = false
	toggle_ads = false
	toggle_crouch = true
	touch_sensitivity = 1.0
	touch_button_scale = 1.0
	touch_opacity = 0.75
	auto_fire = false
	aim_assist = true
	gyro_mode = 0
	gyro_sensitivity = 1.0
	left_fire_button = true
	show_fps = true
	show_telemetry = true
	show_minimap = true
	minimap_rotate = true
	minimap_zoom = 24.0
	show_killfeed = true
	show_damage_numbers = true
	hud_scale = 1.0
	hardcore_mode = false
	show_hit_markers = true
	hud_opacity = 1.0
	apply_all()
	save_settings()


func apply_all() -> void:
	Engine.max_fps = max_fps
	var tree := get_tree()
	if tree != null:
		tree.physics_interpolation = physics_interpolation
		var root := tree.root
		if root != null and DisplayServer.get_name() != "headless":
			root.scaling_3d_scale = clampf(resolution_scale, 0.5, 1.0)
			var msaa_modes := [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]
			root.msaa_3d = msaa_modes[clampi(msaa, 0, msaa_modes.size() - 1)]
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
		)
	_apply_buses()
	applied.emit()


func _apply_buses() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.0001)))
	var world_idx := AudioServer.get_bus_index(&"World")
	if world_idx >= 0:
		AudioServer.set_bus_volume_db(world_idx, linear_to_db(maxf(sfx_volume, 0.0001)))
		for effect_idx in AudioServer.get_bus_effect_count(world_idx):
			if AudioServer.get_bus_effect(world_idx, effect_idx) is AudioEffectReverb:
				AudioServer.set_bus_effect_enabled(world_idx, effect_idx, reverb_enabled)
	var ui_idx := AudioServer.get_bus_index(&"UI")
	if ui_idx >= 0:
		AudioServer.set_bus_volume_db(ui_idx, linear_to_db(maxf(ui_volume, 0.0001)))


func load_settings() -> void:
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	for key in _KEYS:
		var section := _section_for(key)
		if file.has_section_key(section, String(key)):
			set(key, file.get_value(section, String(key), get(key)))
	crosshair_style = clampi(crosshair_style, 0, CROSSHAIR_STYLES.size() - 1)
	crosshair_color_index = clampi(crosshair_color_index, -1, CROSSHAIR_COLORS.size() - 1)
	crosshair_length = clampf(crosshair_length, 2.0, 24.0)
	crosshair_thickness = clampf(crosshair_thickness, 1.0, 6.0)
	crosshair_gap = clampf(crosshair_gap, -4.0, 20.0)
	crosshair_outline_thickness = clampf(crosshair_outline_thickness, 0.5, 3.0)
	crosshair_alpha = clampf(crosshair_alpha, 0.2, 1.0)
	fov = clampf(fov, 60.0, 120.0)
	ads_fov_scale = clampf(ads_fov_scale, 0.6, 1.2)
	viewmodel_fov = clampf(viewmodel_fov, 55.0, 85.0)
	viewmodel_offset_x = clampf(viewmodel_offset_x, -0.06, 0.06)
	viewmodel_offset_y = clampf(viewmodel_offset_y, -0.06, 0.06)
	viewmodel_offset_z = clampf(viewmodel_offset_z, -0.06, 0.06)
	viewmodel_bob = clampf(viewmodel_bob, 0.0, 1.5)
	camera_shake = clampf(camera_shake, 0.0, 1.5)
	resolution_scale = clampf(resolution_scale, 0.5, 1.0)
	msaa = clampi(msaa, 0, 2)
	shadow_quality = clampi(shadow_quality, 0, 2)
	particles_quality = clampi(particles_quality, 0, 2)
	master_volume = clampf(master_volume, 0.0, 1.0)
	sfx_volume = clampf(sfx_volume, 0.0, 1.0)
	ui_volume = clampf(ui_volume, 0.0, 1.0)
	hit_sound_style = clampi(hit_sound_style, 0, HIT_SOUND_NAMES.size() - 1)
	sensitivity = clampf(sensitivity, 0.2, 4.0)
	ads_sensitivity = clampf(ads_sensitivity, 0.2, 1.5)
	touch_sensitivity = clampf(touch_sensitivity, 0.2, 4.0)
	touch_button_scale = clampf(touch_button_scale, 0.7, 1.4)
	touch_opacity = clampf(touch_opacity, 0.25, 1.0)
	minimap_zoom = clampf(minimap_zoom, 16.0, 40.0)
	hud_scale = clampf(hud_scale, 0.8, 1.25)
	brightness = clampf(brightness, 0.6, 1.5)
	gyro_mode = clampi(gyro_mode, 0, GYRO_MODES.size() - 1)
	gyro_sensitivity = clampf(gyro_sensitivity, 0.2, 3.0)
	hud_opacity = clampf(hud_opacity, 0.3, 1.0)


func save_settings() -> void:
	if not save_enabled:
		return
	var file := ConfigFile.new()
	for key in _KEYS:
		file.set_value(_section_for(key), String(key), get(key))
	var error := file.save(PATH)
	if error != OK:
		push_warning("Settings not saved: %s" % error_string(error))


func _section_for(key: StringName) -> String:
	var s := String(key)
	if s.begins_with("crosshair_"):
		return "crosshair"
	if s.begins_with("viewmodel_") or s in ["fov", "ads_fov_scale", "camera_shake", "physics_interpolation"]:
		return "camera"
	if s in ["graphics_preset", "resolution_scale", "msaa", "shadows_enabled", "shadow_quality",
			"max_fps", "vsync", "particles_quality", "decals_enabled", "ragdoll_enabled", "fog_enabled", "brightness"]:
		return "graphics"
	if s in ["master_volume", "sfx_volume", "ui_volume", "hit_sound_style", "reverb_enabled"]:
		return "audio"
	if s in ["sensitivity", "ads_sensitivity", "invert_y", "toggle_ads", "toggle_crouch",
			"touch_sensitivity", "touch_button_scale", "touch_opacity", "auto_fire", "aim_assist",
			"gyro_mode", "gyro_sensitivity", "left_fire_button"]:
		return "controls"
	return "hud"
