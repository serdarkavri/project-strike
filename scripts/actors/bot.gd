class_name Bot
extends Combatant
## Navmesh-driven opponent: patrols or takes objectives, engages what it sees.

## Per difficulty: reaction seconds, aim error in metres at 20 m, turn speed.
const SKILL: Array[Vector3] = [
	Vector3(1.0, 2.6, 3.5),   # Easy
	Vector3(0.65, 1.6, 5.5),  # Normal
	Vector3(0.35, 0.8, 9.0),  # Hard
	Vector3(0.22, 0.45, 12.0) # Pro
]
const RUN_SPEED := 4.3
## Chance per decision that a bot in a fight crouches, and how much slower it moves doing so.
const CROUCH_CHANCE := 0.35
const CROUCH_SLOWDOWN := 0.55
const SIGHT_RANGE := 60.0
const FOV_DOT := 0.25  # about 150 degrees in total

var target: Combatant

var _think_left := 0.0
var _reaction_left := 0.0
var _burst_left := 0.0
var _pause_left := 0.0
var _aim_yaw := 0.0
var _aim_pitch := 0.0
var _aim_error := Vector3.ZERO
var _strafe := 1.0
var _last_seen := Vector3.INF
var _stuck_time := 0.0
var _hurt_from := Vector3.ZERO
var _step_distance := 0.0

@onready var agent: NavigationAgent3D = $Agent
@onready var rig: SoldierRig = $Rig


func _ready() -> void:
	super()
	weapon_changed.connect(_on_weapon_changed)
	reload_started.connect(rig.start_reload)
	was_hit.connect(_on_hurt)
	shot_fired.connect(func(_data: WeaponData) -> void: rig.fire())


func _on_weapon_changed() -> void:
	if weapon() != null:
		rig.set_weapon(weapon().data, weapon().attachments)


func set_body_color(color: Color) -> void:
	rig.set_color(color)


func spawn_at(point: Transform3D, loadout: Array[WeaponData], attach_maps: Array = []) -> void:
	super(point, loadout, attach_maps)
	rig.reset()
	target = null
	_last_seen = Vector3.INF
	_aim_yaw = global_rotation.y
	_aim_pitch = 0.0
	_think_left = randf() * 0.3
	agent.target_position = global_position


func muzzle_position() -> Vector3:
	return rig.gun.to_global(rig.gun.muzzle_point) if is_instance_valid(rig.gun) else eye_position()


func _physics_process(delta: float) -> void:
	var engaged := alive and _has_valid_target() and _burst_left > 0.0
	tick(delta, engaged)
	if not alive:
		rig.update_motion(Vector3.ZERO, 0.0, false, true, delta)
		return
	if controller.is_live():
		_think_left -= delta
		if _think_left <= 0.0:
			_think_left = randf_range(0.15, 0.3)
			_think()
		_aim(delta)
		_shoot(delta)
	_move(delta)
	rig.update_motion(global_basis.inverse() * velocity, _aim_pitch, crouching, is_on_floor(), delta)


func _think() -> void:
	var diff := clampi(Game.difficulty, 0, SKILL.size() - 1)
	var previous := target
	target = _find_target()
	if target != null:
		_last_seen = target.global_position
		if target != previous:
			_reaction_left = SKILL[diff].x * randf_range(0.8, 1.3)
		var distance := global_position.distance_to(target.global_position)
		var error := SKILL[diff].y * clampf(distance / 20.0, 0.35, 2.0)
		_aim_error = Vector3(randf_range(-error, error), randf_range(-error, error) * 0.6, randf_range(-error, error))
		if randf() < 0.15:
			_strafe = -_strafe
		# Duck behind the sights in a fight; stand again when it is over or the target is close.
		set_crouching(randf() < CROUCH_CHANCE and distance > 7.0)
		if previous == null and distance > 8.0 and distance < 22.0 and grenades > 0 and randf() < 0.12:
			var lob := (target.global_position - eye_position()).normalized() + Vector3.UP * distance * 0.012
			try_grenade(eye_position(), lob.normalized())
	else:
		set_crouching(false)
		if weapon() != null and weapon().ammo < weapon().max_magazine() * 0.4:
			reload()
	_pick_destination()


func _find_target() -> Combatant:
	var best: Combatant = null
	var best_distance := SIGHT_RANGE
	var forward := -global_basis.z
	for other in controller.combatants:
		if not other.alive or not is_enemy(other):
			continue
		var offset := other.global_position - global_position
		var distance := offset.length()
		if distance >= best_distance:
			continue
		var noticed := distance < 6.0 or other == target or clock - last_hurt_at < 1.0 \
				or forward.dot(offset / maxf(distance, 0.01)) > FOV_DOT
		if noticed and _can_see(other):
			best = other
			best_distance = distance
	return best


func _can_see(other: Combatant) -> bool:
	return _raycast(eye_position(), other.eye_position(), WORLD_MASK).is_empty() \
			or _raycast(eye_position(), other.chest_position(), WORLD_MASK).is_empty()


func _has_valid_target() -> bool:
	return is_instance_valid(target) and target.alive


func _pick_destination() -> void:
	var objective := controller.objective_for(self)
	if _has_valid_target() and objective == Vector3.INF and weapon() != null:
		var distance := global_position.distance_to(target.global_position)
		var ideal := weapon().effective_range() * 0.25
		if distance > ideal:
			agent.target_position = target.global_position
		return
	if objective != Vector3.INF:
		if agent.target_position.distance_to(objective) > 5.0:
			agent.target_position = objective + Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5))
		return
	if _last_seen != Vector3.INF:
		agent.target_position = _last_seen
		if global_position.distance_to(_last_seen) < 2.5:
			_last_seen = Vector3.INF
		return
	if agent.is_navigation_finished() or _stuck_time > 1.0:
		_stuck_time = 0.0
		agent.target_position = controller.arena.random_point()


func _aim(delta: float) -> void:
	var diff := clampi(Game.difficulty, 0, SKILL.size() - 1)
	var yaw := _aim_yaw
	var pitch := 0.0
	if _has_valid_target():
		var offset := target.chest_position() + _aim_error - eye_position()
		yaw = atan2(-offset.x, -offset.z)
		pitch = atan2(offset.y, Vector2(offset.x, offset.z).length())
	elif Vector2(velocity.x, velocity.z).length() > 0.5:
		yaw = atan2(-velocity.x, -velocity.z)
	var weight := 1.0 - exp(-SKILL[diff].z * delta)
	_aim_yaw = lerp_angle(_aim_yaw, yaw, weight)
	_aim_pitch = lerpf(_aim_pitch, pitch, weight)
	global_rotation = Vector3(0, _aim_yaw, 0)


func _shoot(delta: float) -> void:
	if not _has_valid_target():
		_burst_left = 0.0
		return
	if _reaction_left > 0.0:
		_reaction_left -= delta
		return
	if _pause_left > 0.0:
		_pause_left -= delta
		if _pause_left <= 0.0:
			_burst_left = randf_range(0.25, 0.8)
		return
	if _burst_left <= 0.0:
		_pause_left = randf_range(0.15, 0.5)
		return
	_burst_left -= delta
	var direction := Basis.from_euler(Vector3(_aim_pitch, _aim_yaw, 0)) * Vector3.FORWARD
	var to_target := (target.chest_position() - eye_position()).normalized()
	if global_position.distance_to(target.global_position) < 1.8:
		try_melee(eye_position(), to_target)
	elif direction.dot(to_target) > 0.96 and _has_line_of_fire():
		try_fire(eye_position(), direction, true)


func _has_line_of_fire() -> bool:
	var hit := _raycast(eye_position(), target.chest_position())
	return hit.is_empty() or not (hit.collider is Combatant) or is_enemy(hit.collider)


func _move(delta: float) -> void:
	var wish := Vector3.ZERO
	if controller.is_live():
		if not agent.is_navigation_finished():
			wish = agent.get_next_path_position() - global_position
			wish.y = 0.0
			wish = wish.normalized()
		if _has_valid_target():
			var side := global_basis.x * _strafe
			wish = (wish * 0.5 + side * 0.8).limit_length(1.0)
	var speed := RUN_SPEED * move_factor() * (0.7 if _has_valid_target() else 1.0) * (CROUCH_SLOWDOWN if crouching else 1.0)
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(wish * speed, 30.0 * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta
	var before := global_position
	move_and_slide()
	_step_distance += before.distance_to(global_position)
	if _step_distance > 2.4 and is_on_floor():
		_step_distance = 0.0
		Sfx.play_at(&"step", global_position, 1.0, -7.0)
	if wish.length() > 0.2 and before.distance_to(global_position) < speed * delta * 0.2:
		_stuck_time += delta
		if _stuck_time > 0.4 and is_on_floor():
			velocity.y = 6.0
			_strafe = -_strafe
	else:
		_stuck_time = maxf(_stuck_time - delta, 0.0)


func _die(killer: Combatant, headshot: bool, weapon_name: String) -> void:
	var carry := velocity
	super(killer, headshot, weapon_name)
	rig.die(_hurt_from, _last_hit_impulse, _last_hit_zone, carry, _last_hit_blast, _last_hit_bone)


func _on_hurt(amount: float, from: Vector3) -> void:
	_hurt_from = from
	rig.flinch(from, amount)
	if not _has_valid_target():
		_last_seen = from
		_think_left = minf(_think_left, 0.1)
