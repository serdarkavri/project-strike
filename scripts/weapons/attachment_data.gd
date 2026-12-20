class_name AttachmentData
extends Resource
## Modular weapon attachment tuning: optics, barrels, tactical lasers and camos.

enum Slot { OPTIC, BARREL, RAIL, CAMO }

@export var id: StringName
@export var display_name := ""
@export var slot: Slot = Slot.OPTIC
@export var hip_spread_mult := 1.0
@export var aim_spread_mult := 1.0
@export var recoil_mult := 1.0
@export var damage_mult := 1.0
@export var range_mult := 1.0
@export var ads_speed_mult := 1.0
@export var ads_fov_override := 0.0
@export var suppresses_radar := false
@export var laser_color := Color(0, 0, 0, 0)
@export var camo_tint := Color(1, 1, 1, 1)
@export var optic_height := 0.0

static var _catalog: Dictionary[StringName, AttachmentData] = {}


static func _make(
	p_id: StringName,
	p_name: String,
	p_slot: Slot,
	p_hip := 1.0,
	p_aim := 1.0,
	p_recoil := 1.0,
	p_damage := 1.0,
	p_range := 1.0,
	p_ads_speed := 1.0,
	p_ads_fov := 0.0,
	p_suppress := false,
	p_laser := Color(0, 0, 0, 0),
	p_camo := Color(1, 1, 1, 1),
	p_optic_height := 0.0
) -> AttachmentData:
	var item := AttachmentData.new()
	item.id = p_id
	item.display_name = p_name
	item.slot = p_slot
	item.hip_spread_mult = p_hip
	item.aim_spread_mult = p_aim
	item.recoil_mult = p_recoil
	item.damage_mult = p_damage
	item.range_mult = p_range
	item.ads_speed_mult = p_ads_speed
	item.ads_fov_override = p_ads_fov
	item.suppresses_radar = p_suppress
	item.laser_color = p_laser
	item.camo_tint = p_camo
	item.optic_height = p_optic_height
	return item


static func catalog() -> Dictionary[StringName, AttachmentData]:
	if not _catalog.is_empty():
		return _catalog
	var items: Array[AttachmentData] = [
		# Optics
		_make(&"iron", "Iron Sights", Slot.OPTIC),
		_make(&"coyote", "Coyote RDS", Slot.OPTIC, 1.0, 0.88, 1.0, 1.0, 1.0, 1.15, 56.0, false, Color(0, 0, 0, 0), Color.WHITE, 0.008),
		_make(&"holo", "Holographic", Slot.OPTIC, 1.0, 0.82, 0.94, 1.0, 1.0, 1.05, 52.0, false, Color(0, 0, 0, 0), Color.WHITE, 0.012),
		_make(&"acog", "ACOG 2.5x", Slot.OPTIC, 1.04, 0.72, 0.92, 1.0, 1.08, 0.85, 34.0, false, Color(0, 0, 0, 0), Color.WHITE, 0.014),
		# Barrels
		_make(&"barrel_none", "Standard Barrel", Slot.BARREL),
		_make(&"suppressor", "Tactical Suppressor", Slot.BARREL, 1.0, 0.95, 0.90, 0.97, 0.92, 0.96, 0.0, true),
		_make(&"muzzle_brake", "Muzzle Brake", Slot.BARREL, 1.08, 0.94, 0.78, 1.0, 1.04, 0.98),
		# Rails
		_make(&"rail_none", "No Rail", Slot.RAIL),
		_make(&"laser_green", "Green Tactical Laser", Slot.RAIL, 0.75, 0.94, 1.0, 1.0, 1.0, 1.08, 0.0, false, Color(0.18, 0.95, 0.58, 1.0)),
		_make(&"laser_red", "Red Precision Laser", Slot.RAIL, 0.78, 0.90, 0.96, 1.0, 1.0, 1.05, 0.0, false, Color(1.0, 0.22, 0.22, 1.0)),
		# Camos
		_make(&"camo_default", "Factory Issue", Slot.CAMO, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.0, false, Color(0, 0, 0, 0), Color(1.0, 1.0, 1.0, 1.0)),
		_make(&"camo_slate", "Urban Slate", Slot.CAMO, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.0, false, Color(0, 0, 0, 0), Color(0.55, 0.62, 0.72, 1.0)),
		_make(&"camo_desert", "Desert Tan", Slot.CAMO, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.0, false, Color(0, 0, 0, 0), Color(0.88, 0.78, 0.58, 1.0)),
		_make(&"camo_stealth", "Carbon Stealth", Slot.CAMO, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.0, false, Color(0, 0, 0, 0), Color(0.32, 0.35, 0.40, 1.0)),
		_make(&"camo_emerald", "Laser Emerald", Slot.CAMO, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.0, false, Color(0, 0, 0, 0), Color(0.36, 0.88, 0.68, 1.0)),
		_make(&"camo_crimson", "Crimson Ops", Slot.CAMO, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.0, false, Color(0, 0, 0, 0), Color(0.86, 0.34, 0.34, 1.0)),
	]
	for item in items:
		_catalog[item.id] = item
	return _catalog


static func find(id: StringName, slot_fallback: Slot = Slot.OPTIC) -> AttachmentData:
	var table := catalog()
	if table.has(id):
		return table[id]
	for item: AttachmentData in table.values():
		if item.slot == slot_fallback:
			return item
	return table[&"iron"]


static func list_for_slot(slot_filter: Slot) -> Array[AttachmentData]:
	var result: Array[AttachmentData] = []
	for item: AttachmentData in catalog().values():
		if item.slot == slot_filter:
			result.append(item)
	return result


static func default_loadout_map(is_secondary: bool = false) -> Dictionary:
	return {
		"optic": &"iron",
		"barrel": &"barrel_none",
		"rail": &"rail_none" if is_secondary else &"laser_green",
		"camo": &"camo_default",
	}


static func compute_modifiers(ids: Dictionary) -> Dictionary:
	var optic := find(ids.get("optic", &"iron") as StringName, Slot.OPTIC)
	var barrel := find(ids.get("barrel", &"barrel_none") as StringName, Slot.BARREL)
	var rail := find(ids.get("rail", &"rail_none") as StringName, Slot.RAIL)
	var camo := find(ids.get("camo", &"camo_default") as StringName, Slot.CAMO)
	return {
		"optic": optic,
		"barrel": barrel,
		"rail": rail,
		"camo": camo,
		"hip_spread_mult": optic.hip_spread_mult * barrel.hip_spread_mult * rail.hip_spread_mult,
		"aim_spread_mult": optic.aim_spread_mult * barrel.aim_spread_mult * rail.aim_spread_mult,
		"recoil_mult": optic.recoil_mult * barrel.recoil_mult * rail.recoil_mult,
		"damage_mult": optic.damage_mult * barrel.damage_mult * rail.damage_mult,
		"range_mult": optic.range_mult * barrel.range_mult * rail.range_mult,
		"ads_speed_mult": optic.ads_speed_mult * barrel.ads_speed_mult * rail.ads_speed_mult,
		"ads_fov_override": optic.ads_fov_override,
		"suppresses_radar": barrel.suppresses_radar,
		"laser_color": rail.laser_color,
		"camo_tint": camo.camo_tint,
		"optic_height": optic.optic_height,
	}
