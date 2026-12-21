class_name Combatant
extends CharacterBody3D
## Shared by player and bots: health, loadout, hitscan fire, FMJ, tagging, melee, grenades.

signal died(victim: Combatant, killer: Combatant, headshot: bool, weapon_name: String)
signal was_hit(amount: float, from_position: Vector3)
signal landed_hit(headshot: bool, killed: bool)
signal damage_dealt(amount: float, world_pos: Vector3, headshot: bool, killed: bool)
signal health_changed(current: float, maximum: float)
signal bleed_changed(bleeding: bool, regenerating: bool)
signal ammo_changed(ammo: int, reserve: int, reloading: bool)
signal weapon_changed
signal shot_fired(data: WeaponData)
signal reload_started(seconds: float)

const BASE_MAX_HEALTH := 100.0
const HARDCORE_MAX_HEALTH := 60.0
const SUPER_SOLDIER_HEALTH := 150.0
const MAX_HEALTH := 100.0
const REGEN_DELAY := 5.0
const REGEN_RATE := 30.0
const GRAVITY := 20.0
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.2
const MELEE_RANGE := 2.3
const MELEE_COOLDOWN := 0.8
const GRENADE_COOLDOWN := 1.0
const SPAWN_PROTECTION := 1.5
const WORLD_MASK := 1
const SHOT_MASK := 1 | 2

var display_name := "Soldier"
## -1 means no team (everyone is an enemy).
var team := -1
var perk: Game.Perk = Game.Perk.NONE
var controller: MatchController

var health := MAX_HEALTH
var alive := false
var crouching := false
var grenades := 2
var weapons: Array[WeaponState] = []
var weapon_index := 0

var kills := 0
var deaths := 0
var assists := 0
var score := 0
var streak := 0
var gun_level := 0

var clock := 0.0
var last_shot_at := -100.0
var last_hurt_at := -100.0
var protected_until := 0.0
var haste_left := 0.0
var super_soldier_left := 0.0

## Damage dealt to this combatant since spawning, keyed by attacker.
var damage_log: Dictionary[Combatant, float] = {}
var last_damage_at: Dictionary[Combatant, float] = {}

var _last_hit_impulse := Vector3.ZERO
var _last_hit_zone := &"chest"
## True when the killing blow was an explosion, which throws the body around.
var _last_hit_blast := false
## Ragdoll body that took the killing shot, and how many shots have hit the head so far.
var _last_hit_bone := &""
## Physics frame of the last hit, so the pellets of one shotgun blast add up their shove.
var _last_hit_frame := -1
var _head_hits := 0
var _wound_local := Vector3(0, 1.0, 0)
var _bleed_timer := 0.0
var _was_bleeding := false
var _was_regenerating := false
var _tag_left := 0.0
var _spray_shots := 0
var _spray_decay := 0.0
var _melee_ready_at := 0.0
var _grenade_ready_at := 0.0
var _trigger_held := false
## Seconds spent standing still on the ground; a settled shooter fires a sharp first bullet.
var _still_for := 0.0
## Counter-strafe feel: below this speed (m/s) a shooter counts as stopped.
const STILL_SPEED := 1.1
## Time to full steadiness after stopping, and the spread kept once settled.
const SETTLE_TIME := 0.14
const SETTLED_SPREAD := 0.55
## Running speed at which the movement penalty is at its full size.
const PENALTY_SPEED := 6.0

@onready var collider: CollisionShape3D = $Collider


func _ready() -> void:
	add_to_group("combatants")
	collision_layer = 2
	collision_mask = 1 | 2
	# Every instance resizes its own capsule when crouching.
	collider.shape = collider.shape.duplicate()
	set_crouching(false)


func _exit_tree() -> void:
	damage_log.clear()
	last_damage_at.clear()


func max_health() -> float:
	if super_soldier_left > 0.0:
		return SUPER_SOLDIER_HEALTH
	return HARDCORE_MAX_HEALTH if Settings.hardcore_mode else BASE_MAX_HEALTH


func spawn_at(point: Transform3D, loadout: Array[WeaponData], attach_maps: Array = []) -> void:
	global_transform = point
	velocity = Vector3.ZERO
	haste_left = 0.0
	super_soldier_left = 0.0
	_tag_left = 0.0
	_spray_shots = 0
	_spray_decay = 0.0
	_last_hit_impulse = Vector3.ZERO
	_last_hit_zone = &"chest"
	_last_hit_blast = false
	_last_hit_frame = -1
	_last_hit_bone = &""
	_head_hits = 0
	_wound_local = Vector3(0, 1.0, 0)
	_bleed_timer = 0.0
	_was_bleeding = false
	_was_regenerating = false
	health = max_health()
	alive = true
	streak = 0
	grenades = 2
	damage_log.clear()
	last_damage_at.clear()
	last_hurt_at = -100.0
	protected_until = clock + SPAWN_PROTECTION
	collider.set_deferred("disabled", false)
	visible = true
	set_crouching(false)
	set_loadout(loadout, attach_maps)
	health_changed.emit(health, max_health())
	bleed_changed.emit(false, false)


func set_loadout(loadout: Array[WeaponData], attach_maps: Array = []) -> void:
	weapons.clear()
	var ext_mag := perk == Game.Perk.EXTENDED_MAG
	for i in loadout.size():
		var data := loadout[i]
		var attach: Dictionary = attach_maps[i] if i < attach_maps.size() else {}
		var state := WeaponState.new(data, attach, ext_mag)
		if perk == Game.Perk.SCAVENGER:
			state.reserve *= 2
		weapons.append(state)
	weapon_index = 0
	_emit_weapon_signals()


func weapon() -> WeaponState:
	return weapons[weapon_index] if weapon_index < weapons.size() else null


func select_weapon_slot(idx: int) -> void:
	if not alive or idx < 0 or idx >= weapons.size() or idx == weapon_index:
		return
	weapon().cancel_reload()
	weapon_index = idx
	weapon().cooldown = 0.25 if perk == Game.Perk.QUICK_HANDS else 0.35
	_emit_weapon_signals()


func switch_weapon() -> void:
	if not alive or weapons.size() < 2:
		return
	select_weapon_slot((weapon_index + 1) % weapons.size())


func equip_dropped_weapon(dropped: DroppedWeapon) -> void:
	if not alive or dropped == null or dropped.weapon_data == null or weapons.is_empty():
		return
	var current := weapon()
	if current != null:
		current.cancel_reload()
		if controller != null:
			var drop_tf := Transform3D(global_basis, chest_position() + (-global_basis.z) * 0.5)
			controller.spawn_dropped_weapon(current, drop_tf, (-global_basis.z) * 2.4 + Vector3.UP * 1.4)
	var picked := WeaponState.new(dropped.weapon_data, dropped.attachments, perk == Game.Perk.EXTENDED_MAG)
	picked.ammo = clampi(dropped.ammo, 0, picked.max_magazine())
	picked.reserve = maxi(dropped.reserve, 0)
	weapons[weapon_index] = picked
	dropped.queue_free()
	_emit_weapon_signals()


func reload() -> void:
	if not alive or weapon() == null:
		return
	var speed := 1.35 if perk == Game.Perk.QUICK_HANDS else 1.0
	if haste_left > 0.0:
		speed *= 1.35
	if weapon().start_reload(speed):
		Sfx.play_at(weapon().data.reload_sound, eye_position(), 1.0, -5.0)
		reload_started.emit(weapon().reload_left)
		ammo_changed.emit(weapon().ammo, weapon().reserve, true)


func move_factor() -> float:
	var factor := weapon().data.move_multiplier if weapon() else 1.0
	if perk == Game.Perk.LIGHT_FOOT:
		factor *= 1.1
	if haste_left > 0.0:
		factor *= 1.2
	if _tag_left > 0.0:
		factor *= 0.85 if perk == Game.Perk.KEVLAR else 0.7
	return factor


func is_enemy(other: Combatant) -> bool:
	return other != self and (team == -1 or other.team != team)


func body_height() -> float:
	return CROUCH_HEIGHT if crouching else STAND_HEIGHT


func eye_position() -> Vector3:
	return global_position + Vector3.UP * (body_height() - 0.15)


func chest_position() -> Vector3:
	return global_position + Vector3.UP * (body_height() * 0.62)


## Overridden to return the visible gun's muzzle; only used for tracers.
func muzzle_position() -> Vector3:
	return eye_position()


func set_crouching(value: bool) -> void:
	if not value and crouching and not _has_headroom():
		return
	crouching = value
	var capsule := collider.shape as CapsuleShape3D
	capsule.height = body_height()
	collider.position.y = body_height() * 0.5


func current_regen_delay() -> float:
	return 2.5 if (perk == Game.Perk.RAPID_HEAL or super_soldier_left > 0.0) else REGEN_DELAY


func is_bleeding() -> bool:
	return alive and health < max_health() - 0.5 and (clock - last_hurt_at) <= current_regen_delay()


func is_regenerating() -> bool:
	return alive and health < max_health() - 0.05 and (clock - last_hurt_at) > current_regen_delay()


## Advances timers. Subclasses call this once per physics tick.
func tick(delta: float, trigger_held: bool) -> void:
	clock += delta
	_trigger_held = trigger_held
	if is_on_floor() and Vector2(velocity.x, velocity.z).length() < STILL_SPEED:
		_still_for += delta
	else:
		_still_for = 0.0
	haste_left = maxf(haste_left - delta, 0.0)
	super_soldier_left = maxf(super_soldier_left - delta, 0.0)
	_tag_left = maxf(_tag_left - delta, 0.0)
	if not trigger_held:
		_spray_decay += delta
		if _spray_decay > 0.12:
			_spray_shots = maxi(_spray_shots - 1, 0)
			_spray_decay = 0.0
	if not alive:
		if _was_bleeding or _was_regenerating:
			_was_bleeding = false
			_was_regenerating = false
			bleed_changed.emit(false, false)
		return
	if weapon() and weapon().tick(delta, trigger_held):
		_emit_weapon_signals()
	var regen_delay := current_regen_delay()
	var regen_rate := 50.0 if (perk == Game.Perk.RAPID_HEAL or super_soldier_left > 0.0) else REGEN_RATE
	var mh := max_health()
	if health < mh and clock - last_hurt_at > regen_delay:
		health = minf(health + regen_rate * delta, mh)
		health_changed.emit(health, mh)

	# Active bleeding while wounded; immediately stops once health regeneration begins.
	var bleeding := is_bleeding()
	var regenerating := is_regenerating()
	if bleeding != _was_bleeding or regenerating != _was_regenerating:
		_was_bleeding = bleeding
		_was_regenerating = regenerating
		bleed_changed.emit(bleeding, regenerating)
	if bleeding and controller != null and controller.effects != null:
		_bleed_timer -= delta
		if _bleed_timer <= 0.0:
			var severity := clampf(1.0 - health / maxf(mh, 1.0), 0.15, 1.0)
			var walk := Vector3(velocity.x, 0.0, velocity.z)
			# Moving while wounded drips more often and leaves a smeared trail.
			_bleed_timer = lerpf(0.42, 0.15, severity) / (1.0 + minf(walk.length() * 0.18, 1.2))
			var wound_world := global_position + global_basis * _wound_local
			controller.effects.bleed_drip(wound_world)
			var floor_hit := _raycast(global_position + Vector3.UP * 0.5, global_position + Vector3.DOWN * 1.6, WORLD_MASK)
			if floor_hit:
				controller.effects.blood_bleed_drip(floor_hit.position as Vector3, floor_hit.normal as Vector3, walk, severity)

	var void_y := minf(-10.0, controller.arena.map_bounds.position.y - 12.0) if (controller != null and controller.arena != null) else -10.0
	if global_position.y < void_y:
		take_damage(1000.0, null, false, "Gravity", global_position)


func try_fire(origin: Vector3, direction: Vector3, aiming: bool) -> bool:
	var state := weapon()
	if not alive or state == null:
		return false
	if state.ammo <= 0:
		reload()
		return false
	if not state.can_fire():
		return false
	var rate_mult := 1.15 if haste_left > 0.0 else 1.0
	state.consume_shot(rate_mult)
	protected_until = 0.0
	last_shot_at = clock
	_spray_shots = mini(_spray_shots + 1, 14)
	_spray_decay = 0.0
	var data := state.data
	Sfx.shot(data, origin, self is Player, state.is_suppressed())
	var spread := current_spread(aiming)
	for i in data.pellets:
		_fire_ray(origin, _scatter(direction, spread), data, i < 3)
	shot_fired.emit(data)
	ammo_changed.emit(state.ammo, state.reserve, state.is_reloading())
	return true


func current_spread(aiming: bool) -> float:
	var state := weapon()
	var spread := state.effective_aim_spread() if aiming else state.effective_hip_spread()
	var speed := Vector2(velocity.x, velocity.z).length()
	# Movement costs accuracy on a curve: walking is mild, a full run is bad, and the
	# crouched or aimed shooter loses less of it.
	var run := clampf(speed / PENALTY_SPEED, 0.0, 1.4)
	spread *= 1.0 + pow(run, 1.35) * (0.7 if aiming else 1.6)
	# Counter-strafe: once stopped, the shot tightens over SETTLE_TIME to a sharp first bullet.
	# Spraying keeps it from helping: the bloom below is added on top.
	var settle := clampf(_still_for / SETTLE_TIME, 0.0, 1.0)
	spread *= lerpf(1.0, SETTLED_SPREAD, settle * settle * (3.0 - 2.0 * settle))
	# First 3 shots stay tight; sustained spray blooms up to +50% (gd.html).
	if _spray_shots > 3:
		spread *= 1.0 + minf(float(_spray_shots - 3) * 0.06, 0.5)
	if not is_on_floor():
		# A jump ruins the shot; the longer a hop lasts the worse it gets.
		spread *= 2.2
	if crouching:
		spread *= 0.75
	return spread


func try_melee(origin: Vector3, direction: Vector3) -> bool:
	if not alive or clock < _melee_ready_at:
		return false
	_melee_ready_at = clock + MELEE_COOLDOWN
	protected_until = 0.0
	var hit := _raycast(origin, origin + direction * MELEE_RANGE)
	if hit and hit.collider is Combatant:
		var victim := hit.collider as Combatant
		var hpos: Vector3 = hit.position
		victim._last_hit_impulse = direction * 9.0
		victim._last_hit_zone = &"chest"
		victim._last_hit_bone = &""
		victim._last_hit_blast = false
		victim._wound_local = victim.to_local(hpos)
		Sfx.play_at(&"knife_hit", hpos, 1.0, -2.0)
		_damage_target(victim, 100.0, false, "Knife", hpos)
		controller.effects.blood(hpos, -direction, true)
	elif hit:
		Sfx.play_at(&"knife_swing_0", origin, 1.0, -4.0)
		controller.effects.impact(hit.position, hit.normal, hit.collider.get_meta("surface", Effects.Surface.CONCRETE))
	else:
		Sfx.play_at(&"knife_swing_0", origin, 1.0, -4.0)
	return true


func try_grenade(origin: Vector3, direction: Vector3) -> bool:
	if not alive or grenades <= 0 or clock < _grenade_ready_at:
		return false
	_grenade_ready_at = clock + GRENADE_COOLDOWN
	grenades -= 1
	protected_until = 0.0
	var grenade := Grenade.new()
	grenade.thrower = self
	controller.effects.add_child(grenade)
	# Start no further than the nearest wall so it cannot be thrown through it.
	var start := origin + direction * 0.6
	var blocked := _raycast(origin, start, WORLD_MASK)
	grenade.global_position = origin if blocked else start
	grenade.linear_velocity = direction * 16.0 + Vector3.UP * 3.5 + velocity * 0.4
	return true


func take_damage(amount: float, attacker: Combatant, headshot: bool, weapon_name: String, from: Vector3) -> void:
	if not alive or clock < protected_until or not controller.is_live():
		return
	if attacker != null and attacker != self and not attacker.is_enemy(self):
		return
	if perk == Game.Perk.KEVLAR:
		amount *= 0.85
	if super_soldier_left > 0.0:
		amount *= 0.75
	var dealt := minf(amount, health)
	health -= dealt
	last_hurt_at = clock
	_tag_left = 0.35
	if attacker != null and attacker != self:
		damage_log[attacker] = damage_log.get(attacker, 0.0) + dealt
		last_damage_at[attacker] = clock
	was_hit.emit(amount, from)
	health_changed.emit(health, max_health())
	var killed := health <= 0.0
	if attacker != null and attacker != self:
		attacker.landed_hit.emit(headshot, killed)
	if killed:
		_die(attacker, headshot, weapon_name)


func _die(killer: Combatant, headshot: bool, weapon_name: String) -> void:
	alive = false
	velocity = Vector3.ZERO
	collider.set_deferred("disabled", true)
	died.emit(self, killer, headshot, weapon_name)


func _damage_target(target: Combatant, amount: float, headshot: bool, weapon_name: String, hit_pos: Vector3 = Vector3.ZERO) -> void:
	var was_alive := target.alive
	target.take_damage(amount, self, headshot, weapon_name, global_position)
	if was_alive and hit_pos != Vector3.ZERO:
		damage_dealt.emit(amount, hit_pos, headshot, not target.alive)


## Damage share by body part; the head has its own multiplier per weapon.
const ZONE_DAMAGE := {&"stomach": 1.1, &"arm": 0.85, &"leg": 0.75}
## How hard a weapon's bullet shoves a body, on top of its damage. Shotgun pellets add up.
const WEAPON_KNOCK := {&"longbow": 1.45, &"marshal": 1.3, &"bulwark": 1.15, &"scar_h": 1.1, &"hammer": 1.1, &"breacher": 1.0}
## Upper bound for the shove of one shot (all pellets together), in N*s.
const HIT_IMPULSE_MAX := 24.0


func _fire_ray(origin: Vector3, direction: Vector3, data: WeaponData, show_tracer: bool) -> void:
	var state := weapon()
	var dmg_base := state.effective_damage() if (state != null and state.data == data) else data.damage
	var range_max := state.effective_range() if (state != null and state.data == data) else data.max_range
	var end := origin + direction * range_max
	var hit := _raycast(origin, end)
	var wall_pen_mult := 1.0
	if hit and not (hit.collider is Combatant) and perk == Game.Perk.FMJ:
		# Probe up to 0.65 m behind thin cover for FMJ wall-bang penetration.
		var hit_pos: Vector3 = hit.position
		var hit_norm: Vector3 = hit.normal
		var probe_start: Vector3 = hit_pos + direction * 0.68
		var back := _raycast(probe_start, hit_pos + direction * 0.02, WORLD_MASK)
		if back.is_empty():
			controller.effects.impact(hit_pos, hit_norm, hit.collider.get_meta("surface", Effects.Surface.CONCRETE))
			hit = _raycast(probe_start, end)
			wall_pen_mult = 0.55
	# Bots are tested against their real body parts; a shot that passes between them flies on.
	var body_hit := {}
	if hit and hit.collider is Bot and (hit.collider as Bot).alive and is_instance_valid((hit.collider as Bot).rig):
		body_hit = (hit.collider as Bot).rig.hitbox_ray(origin, direction, origin.distance_to(hit.position) + 1.0)
		if body_hit.is_empty():
			hit = _raycast(origin, end, WORLD_MASK)
	if hit:
		end = hit.position
		if not body_hit.is_empty():
			end = body_hit.point
		if hit.collider is Combatant:
			var target := hit.collider as Combatant
			var zone := &"chest"
			var headshot := false
			if not body_hit.is_empty():
				zone = body_hit.zone
				headshot = zone == &"head"
				target._last_hit_bone = body_hit.bone
			else:
				headshot = end.y - target.global_position.y > target.body_height() - 0.36
				zone = &"head" if headshot else &"chest"
				target._last_hit_bone = &""
			var travelled := origin.distance_to(end) / range_max
			var falloff := remap(clampf(travelled, 0.5, 1.0), 0.5, 1.0, 1.0, 0.6)
			var zone_mult: float = data.headshot_multiplier if headshot else float(ZONE_DAMAGE.get(zone, 1.0))
			var amount := dmg_base * falloff * zone_mult * wall_pen_mult
			var knock: float = WEAPON_KNOCK.get(data.id, 1.0)
			var push := direction * clampf(amount * 0.16 * knock, 4.0 / float(maxi(data.pellets, 1)), HIT_IMPULSE_MAX)
			var frame := Engine.get_physics_frames()
			if target._last_hit_frame == frame and not target._last_hit_blast:
				push += target._last_hit_impulse
			target._last_hit_impulse = push.limit_length(HIT_IMPULSE_MAX)
			target._last_hit_frame = frame
			target._last_hit_blast = false
			target._last_hit_zone = zone
			if headshot:
				target._head_hits += 1
				if target is Bot and is_instance_valid((target as Bot).rig):
					(target as Bot).rig.head_hit(target._head_hits, direction)
			target._wound_local = target.to_local(end)
			_damage_target(target, amount, headshot, data.display_name, end)
			var blood_power := Effects.blood_power(data.id, zone)
			controller.effects.blood(end, -direction, headshot or not target.alive, zone, blood_power)
			if headshot:
				controller.effects.headshot_spark(end, -direction)
			var behind := _raycast(end + direction * 0.15, end + direction * 3.5, WORLD_MASK)
			if behind:
				controller.effects.blood_splatter(behind.position, behind.normal, blood_power, zone)
		else:
			controller.effects.impact(end, hit.normal, hit.collider.get_meta("surface", Effects.Surface.CONCRETE))
	if show_tracer:
		controller.effects.tracer(muzzle_position(), end)


func _emit_weapon_signals() -> void:
	weapon_changed.emit()
	if weapon() != null:
		ammo_changed.emit(weapon().ammo, weapon().reserve, weapon().is_reloading())


func _raycast(from: Vector3, to: Vector3, mask := SHOT_MASK) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query)


func _scatter(direction: Vector3, degrees: float) -> Vector3:
	var side := direction.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = Vector3.RIGHT
	side = side.normalized()
	var radius := tan(deg_to_rad(degrees)) * sqrt(randf())
	var angle := randf() * TAU
	var up := side.cross(direction)
	return (direction + side * cos(angle) * radius + up * sin(angle) * radius).normalized()


func _has_headroom() -> bool:
	var base := global_position + Vector3.UP * (CROUCH_HEIGHT - 0.1)
	return _raycast(base, global_position + Vector3.UP * (STAND_HEIGHT + 0.05), WORLD_MASK).is_empty()
