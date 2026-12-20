class_name WeaponState
extends RefCounted
## Runtime ammo, cooldown, reload and attachment modifier state for one carried weapon.

var data: WeaponData
var attachments: Dictionary = {}
var mods: Dictionary = {}
var extended_mag := false
var ammo := 0
var reserve := 0
var cooldown := 0.0
var reload_left := 0.0


func _init(weapon: WeaponData, attach_ids: Dictionary = {}, has_extended_mag := false) -> void:
	data = weapon
	attachments = attach_ids.duplicate()
	mods = AttachmentData.compute_modifiers(attachments)
	extended_mag = has_extended_mag
	refill()


func max_magazine() -> int:
	if extended_mag and data.magazine > 1:
		return int(ceilf(float(data.magazine) * 1.35))
	return data.magazine


func refill() -> void:
	ammo = max_magazine()
	reserve = data.reserve
	cooldown = 0.0
	reload_left = 0.0


func is_reloading() -> bool:
	return reload_left > 0.0


func can_fire() -> bool:
	return ammo > 0 and cooldown <= 0.0 and not is_reloading()


func consume_shot(fire_rate_mult: float = 1.0) -> void:
	ammo -= 1
	# Carry the negative remainder so fire rate stays exact at any tick rate.
	cooldown += data.seconds_per_shot() / maxf(fire_rate_mult, 0.1)


func start_reload(speed := 1.0) -> bool:
	if is_reloading() or ammo >= max_magazine() or reserve <= 0:
		return false
	reload_left = data.reload_time / speed
	return true


func cancel_reload() -> void:
	reload_left = 0.0


func effective_damage() -> float:
	return data.damage * (mods.get("damage_mult", 1.0) as float)


func effective_recoil() -> float:
	return data.recoil * (mods.get("recoil_mult", 1.0) as float)


func effective_hip_spread() -> float:
	return data.hip_spread * (mods.get("hip_spread_mult", 1.0) as float)


func effective_aim_spread() -> float:
	return data.aim_spread * (mods.get("aim_spread_mult", 1.0) as float)


func effective_range() -> float:
	return data.max_range * (mods.get("range_mult", 1.0) as float)


func effective_aim_fov() -> float:
	var override_fov: float = mods.get("ads_fov_override", 0.0)
	if not data.has_scope and not data.is_pistol() and override_fov > 0.0:
		return override_fov
	return data.aim_fov


func effective_ads_speed() -> float:
	return mods.get("ads_speed_mult", 1.0) as float


func is_suppressed() -> bool:
	return mods.get("suppresses_radar", false) as bool


## Returns true on the tick a reload completes.
func tick(delta: float, trigger_held: bool) -> bool:
	cooldown -= delta
	if not trigger_held or ammo == 0:
		cooldown = maxf(cooldown, 0.0)
	else:
		cooldown = maxf(cooldown, -delta)
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			reload_left = 0.0
			var moved := mini(max_magazine() - ammo, reserve)
			ammo += moved
			reserve -= moved
			return true
	return false
