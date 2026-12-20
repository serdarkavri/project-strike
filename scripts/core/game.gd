extends Node
## Autoload "Game": match settings, player profile, weapon registry, attachments, input map.

enum Mode { FREE_FOR_ALL, TEAM_DEATHMATCH, CONQUEST, GUN_GAME }
enum Perk {
	NONE,
	QUICK_HANDS,
	LIGHT_FOOT,
	KEVLAR,
	SCAVENGER,
	ACCELERATE,
	RAPID_HEAL,
	EXTENDED_MAG,
	FMJ,
	UNDETECTABLE,
}

const MODE_NAMES: Array[String] = ["Free For All", "Team Deathmatch", "Conquest", "Gun Game"]
const MODE_DESCS: Array[String] = [
	"Every soldier for themselves. First to 25 kills wins.",
	"Blue vs Red squad skirmish. First team to 50 kills wins.",
	"Capture and hold points A, B and C to reach 200 points.",
	"Advance through all 8 weapons by scoring kills.",
]
const PERK_NAMES: Array[String] = [
	"No Perk",
	"Quick Hands",
	"Light Foot",
	"Kevlar",
	"Scavenger",
	"Accelerate",
	"Rapid Heal",
	"Extended Mag",
	"FMJ Rounds",
	"Undetectable",
]
const PERK_DESCS: Array[String] = [
	"Standard combat kit with no passive modifier.",
	"Reload 35% faster and swap weapons quicker.",
	"Move 10% faster across sprints and strafes.",
	"Reduce incoming damage by 15% and halve hit tagging.",
	"Double reserve ammunition on every spawn.",
	"Lower every killstreak threshold by 1 kill.",
	"Start regenerating health after 2.5s at 50 HP/s.",
	"Increase magazine capacity by 35%.",
	"Punch through thin concrete and wooden cover.",
	"Stay hidden from enemy UAV sweeps and radar.",
]
const DIFFICULTY_NAMES: Array[String] = ["Easy", "Normal", "Hard", "Pro"]
const PROFILE_PATH := "user://profile.cfg"
const MENU_SCENE := "res://scenes/main_menu.tscn"
const MATCH_SCENE := "res://scenes/match.tscn"

const WEAPONS: Array[WeaponData] = [
	preload("res://data/weapons/ranger.tres"),
	preload("res://data/weapons/lr300.tres"),
	preload("res://data/weapons/hammer.tres"),
	preload("res://data/weapons/scar_h.tres"),
	preload("res://data/weapons/wasp.tres"),
	preload("res://data/weapons/scorpion.tres"),
	preload("res://data/weapons/breacher.tres"),
	preload("res://data/weapons/longbow.tres"),
	preload("res://data/weapons/bulwark.tres"),
	preload("res://data/weapons/sidekick.tres"),
	preload("res://data/weapons/marshal.tres"),
]
## Gun Game ladder. Finishing the last weapon wins the match.
const GUN_GAME_LADDER: Array[StringName] = [&"wasp", &"scorpion", &"ranger", &"lr300", &"hammer",
	&"scar_h", &"bulwark", &"breacher", &"longbow", &"marshal", &"sidekick"]

# Match settings chosen in the menu.
var mode: Mode = Mode.TEAM_DEATHMATCH
var map_id := "depot"
var bot_count := 7
var difficulty := 1
var primary: StringName = &"ranger"
var secondary: StringName = &"sidekick"
var perk: Perk = Perk.NONE
var primary_attachments: Dictionary = AttachmentData.default_loadout_map(false)
var secondary_attachments: Dictionary = AttachmentData.default_loadout_map(true)

# Persistent profile and legacy-compatible settings proxies.
var sensitivity := 1.0:
	get:
		return Settings.sensitivity
	set(value):
		Settings.sensitivity = value
var volume := 0.85:
	get:
		return Settings.master_volume
	set(value):
		Settings.master_volume = value

var xp := 0
var total_kills := 0
var total_deaths := 0
var matches_won := 0
var save_enabled := true


func _ready() -> void:
	_setup_input()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://maps"))
	load_profile()


static func map_directories() -> Array[String]:
	return ["res://assets/maps", "user://maps", "/storage/emulated/0/Download/strike_maps"]


func list_maps() -> Array[Dictionary]:
	var out: Array[Dictionary] = [{
		"id": "depot",
		"name": "Depot (Built-in Arena)",
		"kind": "builtin",
		"path": "",
	}]
	var seen: Dictionary[String, bool] = {}
	for dir_path in map_directories():
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if not dir.current_is_dir() and fname.to_lower().ends_with(".bsp"):
				var full := dir_path.path_join(fname)
				if not seen.has(full):
					seen[full] = true
					var label := fname.get_basename().to_upper() + " (.bsp)"
					out.append({
						"id": full,
						"name": label,
						"kind": "bsp",
						"path": full,
					})
			fname = dir.get_next()
		dir.list_dir_end()
	return out


func weapon(id: StringName) -> WeaponData:
	for data in WEAPONS:
		if data.id == id:
			return data
	push_error("Unknown weapon: %s" % id)
	return WEAPONS[0]


func weapon_in_slot(id: StringName, slot: WeaponData.Slot) -> WeaponData:
	var candidate := weapon(id)
	if candidate.slot == slot:
		return candidate
	var fallback := weapons_in_slot(slot)
	return fallback[0] if not fallback.is_empty() else WEAPONS[0]


func weapons_in_slot(slot: WeaponData.Slot) -> Array[WeaponData]:
	return WEAPONS.filter(func(data: WeaponData) -> bool: return data.slot == slot)


func attachments_for_slot(slot: AttachmentData.Slot) -> Array[AttachmentData]:
	return AttachmentData.list_for_slot(slot)


func attachment(id: StringName, slot_fallback: AttachmentData.Slot = AttachmentData.Slot.OPTIC) -> AttachmentData:
	return AttachmentData.find(id, slot_fallback)


func level() -> int:
	return 1 + int(sqrt(xp / 500.0))


func xp_for_level(value: int) -> int:
	return 500 * (value - 1) * (value - 1)


func is_team_mode() -> bool:
	return mode == Mode.TEAM_DEATHMATCH or mode == Mode.CONQUEST


## Tests and screenshots can ask for the phone layout on a desktop.
var force_touch := false


func uses_touch() -> bool:
	return force_touch or DisplayServer.is_touchscreen_available()


func apply_volume() -> void:
	Settings.apply_all()


func load_profile() -> void:
	var file := ConfigFile.new()
	if file.load(PROFILE_PATH) == OK:
		xp = maxi(file.get_value("profile", "xp", 0), 0)
		total_kills = maxi(file.get_value("profile", "kills", 0), 0)
		total_deaths = maxi(file.get_value("profile", "deaths", 0), 0)
		matches_won = maxi(file.get_value("profile", "wins", 0), 0)
		mode = clampi(file.get_value("match", "mode", mode), 0, MODE_NAMES.size() - 1) as Mode
		var saved_map: String = str(file.get_value("match", "map", "depot"))
		map_id = saved_map if (saved_map == "depot" or FileAccess.file_exists(saved_map)) else "depot"
		bot_count = clampi(file.get_value("match", "bots", bot_count), 1, 19)
		difficulty = clampi(file.get_value("match", "difficulty", difficulty), 0, DIFFICULTY_NAMES.size() - 1)
		primary = weapon_in_slot(file.get_value("match", "primary", primary) as StringName, WeaponData.Slot.PRIMARY).id
		secondary = weapon_in_slot(file.get_value("match", "secondary", secondary) as StringName, WeaponData.Slot.SECONDARY).id
		perk = clampi(file.get_value("match", "perk", perk), 0, PERK_NAMES.size() - 1) as Perk
		primary_attachments = _load_attach_map(file, "primary_attachments", false)
		secondary_attachments = _load_attach_map(file, "secondary_attachments", true)
	Settings.apply_all()


func _load_attach_map(file: ConfigFile, section: String, is_secondary: bool) -> Dictionary:
	var defaults := AttachmentData.default_loadout_map(is_secondary)
	var slots := {
		"optic": AttachmentData.Slot.OPTIC,
		"barrel": AttachmentData.Slot.BARREL,
		"rail": AttachmentData.Slot.RAIL,
		"camo": AttachmentData.Slot.CAMO,
	}
	var loaded := {}
	for key: String in defaults:
		var raw: StringName = StringName(str(file.get_value(section, key, defaults[key])))
		loaded[key] = AttachmentData.find(raw, slots[key] as AttachmentData.Slot).id
	return loaded


func save_profile() -> void:
	if not save_enabled:
		return
	var file := ConfigFile.new()
	file.set_value("profile", "xp", xp)
	file.set_value("profile", "kills", total_kills)
	file.set_value("profile", "deaths", total_deaths)
	file.set_value("profile", "wins", matches_won)
	file.set_value("match", "mode", mode)
	file.set_value("match", "map", map_id)
	file.set_value("match", "bots", bot_count)
	file.set_value("match", "difficulty", difficulty)
	file.set_value("match", "primary", primary)
	file.set_value("match", "secondary", secondary)
	file.set_value("match", "perk", perk)
	for key: String in primary_attachments:
		file.set_value("primary_attachments", key, String(primary_attachments[key]))
	for key: String in secondary_attachments:
		file.set_value("secondary_attachments", key, String(secondary_attachments[key]))
	var error := file.save(PROFILE_PATH)
	if error != OK:
		push_warning("Profile not saved: %s" % error_string(error))
	Settings.save_settings()


func _setup_input() -> void:
	_key("move_forward", KEY_W)
	_key("move_back", KEY_S)
	_key("move_left", KEY_A)
	_key("move_right", KEY_D)
	_key("jump", KEY_SPACE)
	_key("sprint", KEY_SHIFT)
	_key("crouch", KEY_C)
	_key("reload", KEY_R)
	_key("switch_weapon", KEY_Q)
	_key("slot_primary", KEY_1)
	_key("slot_secondary", KEY_2)
	_key("pickup", KEY_E)
	_key("grenade", KEY_G)
	_key("melee", KEY_V)
	_key("killstreak", KEY_F)
	_key("scoreboard", KEY_TAB)
	_key("pause", KEY_ESCAPE)
	# Touches are also emulated as left clicks, which would fire on every tap.
	_mouse("fire", MOUSE_BUTTON_LEFT, not uses_touch())
	_mouse("aim", MOUSE_BUTTON_RIGHT, not uses_touch())


func _key(action: StringName, key: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var event := InputEventKey.new()
	event.physical_keycode = key
	if not InputMap.action_has_event(action, event):
		InputMap.action_add_event(action, event)


func _mouse(action: StringName, button: MouseButton, bind: bool) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	if bind:
		var event := InputEventMouseButton.new()
		event.button_index = button
		if not InputMap.action_has_event(action, event):
			InputMap.action_add_event(action, event)
