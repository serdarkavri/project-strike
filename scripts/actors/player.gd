class_name Player
extends Combatant
## First-person controller with CS2 aim punch, follow-recoil, FOV settings and pickups.

const WALK_SPEED := 5.0
const SPRINT_SPEED := 7.6
const CROUCH_SPEED := 2.6
const JUMP_VELOCITY := 7.0
const GROUND_ACCEL := 55.0
const AIR_ACCEL := 11.0
const MOUSE_SENSITIVITY := 0.0022
const TOUCH_SENSITIVITY := 0.0042

## Set every frame by TouchControls; zero on desktop.
var touch_move := Vector2.ZERO
var aiming := false
## True while the crosshair rests on a living enemy (phone helpers only).
var on_target := false
## Aim assist keeps this share of the look speed over an enemy.
const ASSIST_SLOWDOWN := 0.55
var sprinting := false
var nearby_pickup: DroppedWeapon = null

var _pitch := 0.0
var _recoil := 0.0
var _recoil_yaw := 0.0
var _recoil_pending := Vector2.ZERO
var _aim_punch := Vector2.ZERO
## Pitch the recoil has pushed the real aim up by. It flows back after the trigger is released,
## and a pull-down by the player pays it off first, as in CS.
var _climb := 0.0
## Recovery speed (1/s) once the spray has stopped for RECOVER_AFTER seconds.
const RECOVER_RATE := 5.5
const RECOVER_AFTER := 0.12
var _step_distance := 0.0
var _semi_auto_ready := true
var _look_input := Vector2.ZERO
var _trauma := 0.0
var _roll := 0.0
var _fall_speed := 0.0
var _was_on_floor := true
var _shake_time := 0.0
var _death_time := 0.0
var _hurt_from := Vector3.ZERO
var _aim_toggled := false
var _last_vm_speed := 0.0
var _last_vm_on_floor := true
var _vm_fov := 75.0

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera
@onready var view_model: ViewModel = $Head/Camera/ViewModel


func _ready() -> void:
	super()
	view_model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_vm_fov = Settings.viewmodel_fov
	view_model.set_fov_override(_vm_fov)
	weapon_changed.connect(_on_weapon_changed)
	reload_started.connect(func(seconds: float) -> void:
		if weapon() != null:
			view_model.reload(seconds, weapon().ammo == 0))
	shot_fired.connect(_on_shot_fired)
	was_hit.connect(_on_hurt)
	landed_hit.connect(_on_landed_hit)


func _exit_tree() -> void:
	super()


func _on_weapon_changed() -> void:
	var state := weapon()
	if state == null:
		return
	view_model.set_weapon(
		state.data,
		state.reload_left <= 0.0 and not view_model.visible,
		state.attachments,
		state.effective_ads_speed()
	)


func spawn_at(point: Transform3D, loadout: Array[WeaponData], attach_maps: Array = []) -> void:
	super(point, loadout, attach_maps)
	_pitch = 0.0
	_recoil = 0.0
	_recoil_yaw = 0.0
	_climb = 0.0
	_aim_punch = Vector2.ZERO
	aiming = false
	_aim_toggled = false
	head.position.y = STAND_HEIGHT - 0.15
	head.rotation = Vector3.ZERO
	_trauma = 0.0
	_death_time = 0.0
	_recoil_pending = Vector2.ZERO
	nearby_pickup = null
	view_model.visible = true
	camera.fov = Settings.fov
	camera.make_current()
	_vm_fov = Settings.viewmodel_fov
	view_model.set_fov_override(_vm_fov)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.screen_relative * MOUSE_SENSITIVITY)


## Rotates the view. `amount` is radians before user sensitivity and zoom.
func look(amount: Vector2, is_touch: bool = false) -> void:
	if not alive:
		return
	var base_fov := maxf(Settings.fov, 1.0)
	var zoom := camera.fov / base_fov
	var sens := Settings.touch_sensitivity if is_touch else Settings.sensitivity
	if aiming:
		sens *= Settings.ads_sensitivity
	if is_touch and on_target and Settings.aim_assist:
		sens *= ASSIST_SLOWDOWN
	var y_sign := -1.0 if Settings.invert_y else 1.0
	rotation.y -= amount.x * sens * zoom
	var pitch_change := -amount.y * sens * zoom * y_sign
	_pitch = clampf(_pitch + pitch_change, -1.5, 1.5)
	# Pulling the view down against the climb pays it off, so it does not also spring back.
	if pitch_change < 0.0 and _climb > 0.0:
		_climb = maxf(_climb + pitch_change, 0.0)
	_look_input += amount


func muzzle_position() -> Vector3:
	if not is_scoped():
		return view_model.muzzle_position()
	return camera.global_position + _forward() * 1.2


## Camera shake, 0..1. Repeated calls add up.
func shake(amount: float) -> void:
	_trauma = minf(_trauma + amount * Settings.camera_shake, 1.0)


## Current recoil screen offset for CS2 Follow Recoil crosshair.
func current_recoil_offset() -> Vector2:
	if not Settings.crosshair_recoil_follow or is_scoped():
		return Vector2.ZERO
	var viewport_size := get_viewport().get_visible_rect().size
	var half_fov := deg_to_rad(camera.fov) * 0.5
	var focal := (viewport_size.y * 0.5) / maxf(tan(half_fov), 0.01)
	var pitch_off := (_recoil + _aim_punch.y) * focal
	var yaw_off := (_recoil_yaw + _aim_punch.x) * focal
	return Vector2(-yaw_off, -pitch_off)


func _physics_process(delta: float) -> void:
	var can_act := alive and controller != null and controller.is_live()
	_check_target(can_act)
	_gyro_look(delta, can_act)
	var trigger := can_act and (Input.is_action_pressed("fire") or _auto_trigger())
	tick(delta, trigger)
	if not alive:
		nearby_pickup = null
		_update_death_view(delta)
		return
	if can_act:
		_scan_pickup()
		_handle_actions()
	_move(delta, can_act)
	_update_view(delta)
	if can_act:
		_handle_fire(trigger)


## Phone helpers look along the crosshair for a living enemy.
func _check_target(can_act: bool) -> void:
	on_target = false
	if not can_act or not Game.uses_touch() or not (Settings.auto_fire or Settings.aim_assist) or weapon() == null:
		return
	var origin := camera.global_position
	var hit := _raycast(origin, origin + _forward() * weapon().effective_range())
	if hit and hit.collider is Combatant:
		var target := hit.collider as Combatant
		on_target = target.alive and is_enemy(target)


## Auto fire pulls the trigger on target; semi-automatic guns get a fresh pull every other tick.
func _auto_trigger() -> bool:
	if not Settings.auto_fire or not on_target or weapon() == null or weapon().is_reloading():
		return false
	return weapon().data.automatic or Engine.get_physics_frames() % 2 == 0


## Tilting the phone turns the view: around the screen's up axis for yaw, its side axis for pitch.
func _gyro_look(delta: float, can_act: bool) -> void:
	if not can_act or Settings.gyro_mode == 0 or not Game.uses_touch():
		return
	if Settings.gyro_mode == 1 and not aiming:
		return
	var rate := Input.get_gyroscope()
	if rate.length_squared() < 0.0004:
		return
	var zoom := camera.fov / maxf(Settings.fov, 1.0)
	var y_sign := -1.0 if Settings.invert_y else 1.0
	rotation.y += rate.y * delta * Settings.gyro_sensitivity * zoom
	_pitch = clampf(_pitch + rate.x * delta * Settings.gyro_sensitivity * zoom * y_sign, -1.5, 1.5)


func _scan_pickup() -> void:
	nearby_pickup = null
	var space := get_world_3d().direct_space_state
	var origin := camera.global_position
	var end := origin + _forward() * 3.2
	var query := PhysicsRayQueryParameters3D.create(origin, end, 16, [get_rid()])
	var hit := space.intersect_ray(query)
	if hit and hit.collider is DroppedWeapon:
		nearby_pickup = hit.collider as DroppedWeapon
		return
	# Fallback proximity check within 1.8m around feet.
	var best_dist := 1.8
	for node in get_tree().get_nodes_in_group("dropped_weapons"):
		var dw := node as DroppedWeapon
		if not is_instance_valid(dw):
			continue
		var dist := global_position.distance_to(dw.global_position)
		if dist < best_dist:
			best_dist = dist
			nearby_pickup = dw


func _handle_actions() -> void:
	if weapon() == null:
		return
	if Settings.toggle_ads and not Game.uses_touch():
		if Input.is_action_just_pressed("aim"):
			_aim_toggled = not _aim_toggled
		if weapon().is_reloading():
			_aim_toggled = false
		aiming = _aim_toggled and not weapon().is_reloading()
	else:
		aiming = Input.is_action_pressed("aim") and not weapon().is_reloading()
	if Input.is_action_just_pressed("reload"):
		reload()
	if Input.is_action_just_pressed("switch_weapon"):
		switch_weapon()
	if Input.is_action_just_pressed("slot_primary"):
		select_weapon_slot(0)
	if Input.is_action_just_pressed("slot_secondary"):
		select_weapon_slot(1)
	if Input.is_action_just_pressed("pickup") and is_instance_valid(nearby_pickup):
		equip_dropped_weapon(nearby_pickup)
		nearby_pickup = null
	if Input.is_action_just_pressed("crouch"):
		if Settings.toggle_crouch:
			set_crouching(not crouching)
		else:
			set_crouching(true)
	elif not Settings.toggle_crouch and Input.is_action_just_released("crouch"):
		set_crouching(false)
	if Input.is_action_just_pressed("melee") and try_melee(camera.global_position, _forward()):
		view_model.melee()
		shake(0.12)
	if Input.is_action_just_pressed("grenade") and try_grenade(camera.global_position, _forward()):
		view_model.throw_grenade()
	if Input.is_action_just_pressed("killstreak"):
		controller.use_killstreak(self)


func _handle_fire(trigger: bool) -> void:
	if weapon() == null:
		return
	if not trigger:
		_semi_auto_ready = true
		return
	if not weapon().data.automatic and not _semi_auto_ready:
		return
	if weapon().ammo == 0 and _semi_auto_ready:
		Sfx.play(&"dry", 1.0, -6.0)
	var fired := try_fire(camera.global_position, _forward(), aiming)
	if fired or weapon().ammo == 0:
		_semi_auto_ready = false


func _move(delta: float, can_act: bool) -> void:
	var input := Vector2.ZERO
	if can_act:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if touch_move != Vector2.ZERO:
			input = touch_move
	var wants_sprint := Input.is_action_pressed("sprint") or touch_move.y < -0.92
	# Crouching ends a sprint: the player walks low instead of sliding.
	sprinting = wants_sprint and input.y < -0.5 and not aiming and not crouching and not Input.is_action_pressed("fire")
	var speed := WALK_SPEED
	if crouching:
		speed = CROUCH_SPEED
	elif sprinting:
		speed = SPRINT_SPEED
	if aiming:
		speed *= 0.6
	var target := (basis * Vector3(input.x, 0, input.y)) * speed * move_factor()
	var accel := GROUND_ACCEL if is_on_floor() else AIR_ACCEL
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(target, accel * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif can_act and Input.is_action_just_pressed("jump"):
		if crouching:
			set_crouching(false)
		else:
			velocity.y = JUMP_VELOCITY
	_fall_speed = maxf(-velocity.y, 0.0)
	move_and_slide()
	if is_on_floor() and not _was_on_floor and _fall_speed > 3.0:
		view_model.land(_fall_speed)
		Sfx.play(&"step", 0.8, -3.0)
	_was_on_floor = is_on_floor()
	if is_on_floor():
		_step_distance += flat.length() * delta
		if _step_distance > 2.3:
			_step_distance = 0.0
			if not crouching:
				Sfx.play(&"step", randf_range(0.9, 1.1), -10.0)


func _update_view(delta: float) -> void:
	head.position.y = lerpf(head.position.y, body_height() - 0.15, 1.0 - exp(-14.0 * delta))
	# Recoil is fed in over a few frames: part of it stays, part springs back.
	var step := _recoil_pending * (1.0 - exp(-32.0 * delta))
	_recoil_pending -= step
	_pitch = clampf(_pitch + step.y * 0.45, -1.5, 1.5)
	_climb += step.y * 0.45
	_recoil += step.y * 0.55
	if _climb > 0.0 and clock - last_shot_at > RECOVER_AFTER:
		# Smooth return to where the gun was first aimed, fast at first and easing out.
		var back := minf(_climb, _climb * (1.0 - exp(-RECOVER_RATE * delta)) + 0.0004)
		_pitch -= back
		_climb -= back
	_recoil_yaw += step.x * 0.5
	rotation.y += step.x
	_recoil = lerpf(_recoil, 0.0, 1.0 - exp(-8.0 * delta))
	_recoil_yaw = lerpf(_recoil_yaw, 0.0, 1.0 - exp(-8.0 * delta))
	_aim_punch = _aim_punch.lerp(Vector2.ZERO, 1.0 - exp(-16.0 * delta))
	var flat := basis.inverse() * velocity
	_roll = lerpf(_roll, -flat.x * 0.0032 * (0.3 if aiming else 1.0), 1.0 - exp(-8.0 * delta))
	head.rotation = Vector3(clampf(_pitch + _recoil + _aim_punch.y, -1.55, 1.55), _aim_punch.x, _roll)
	_apply_shake(delta)
	_last_vm_speed = Vector2(velocity.x, velocity.z).length()
	_last_vm_on_floor = is_on_floor()
	var base_fov := Settings.fov
	var hip_fov := base_fov + (4.0 if sprinting else 0.0)
	var blend := smoothstep(0.0, 1.0, view_model.aim_blend)
	var target_ads_fov := weapon().effective_aim_fov() * Settings.ads_fov_scale if weapon() != null else base_fov * 0.7
	camera.fov = lerpf(camera.fov, lerpf(hip_fov, target_ads_fov, blend), 1.0 - exp(-26.0 * delta))
	# A scoped weapon fills the screen with the HUD scope overlay instead.
	view_model.visible = not is_scoped()


func _process(delta: float) -> void:
	var show_vm := alive and not is_scoped()
	view_model.visible = show_vm
	if show_vm and is_instance_valid(view_model) and view_model.gun != null:
		view_model.update(delta, _look_input, _last_vm_speed, aiming, sprinting, _last_vm_on_floor)
		_look_input = Vector2.ZERO
		var vm_blend := smoothstep(0.0, 1.0, view_model.aim_blend)
		var hip_vm_fov := Settings.viewmodel_fov
		var ads_vm_fov := weapon().effective_aim_fov() * Settings.ads_fov_scale if weapon() != null else 50.0
		ads_vm_fov = minf(ads_vm_fov, hip_vm_fov)
		_vm_fov = lerpf(_vm_fov, lerpf(hip_vm_fov, ads_vm_fov, vm_blend), 1.0 - exp(-24.0 * delta))
		view_model.set_fov_override(_vm_fov)
	else:
		_look_input = Vector2.ZERO


func _apply_shake(delta: float) -> void:
	_trauma = maxf(_trauma - delta * 1.7, 0.0)
	_shake_time += delta
	var power := _trauma * _trauma
	camera.rotation = Vector3(sin(_shake_time * 47.0) * 0.035, sin(_shake_time * 39.0 + 1.3) * 0.03,
		sin(_shake_time * 53.0 + 2.1) * 0.05) * power


func _die(killer: Combatant, headshot: bool, weapon_name: String) -> void:
	_throw_weapon()
	super(killer, headshot, weapon_name)


## The gun leaves the hands in the pose it was held in and tumbles to the floor ahead.
func _throw_weapon() -> void:
	var state := weapon()
	if controller == null or state == null or not is_instance_valid(view_model.gun):
		return
	var forward := -camera.global_basis.z
	var toss := velocity * 0.6 + forward * 1.8 + Vector3.UP * 1.2 + Vector3(randf_range(-0.5, 0.5), 0.0, randf_range(-0.5, 0.5))
	var tumble := Vector3(randf_range(-4.0, 4.0), randf_range(-3.0, 3.0), randf_range(-4.0, 4.0))
	controller.spawn_dropped_weapon(state, view_model.gun.global_transform, toss, true, tumble)


## The camera drops to the ground and turns towards whoever fired.
func _update_death_view(delta: float) -> void:
	view_model.visible = false
	_death_time += delta
	var fall := smoothstep(0.0, 0.55, _death_time)
	head.position.y = lerpf(head.position.y, 0.35, 1.0 - exp(-7.0 * delta))
	head.rotation.x = lerp_angle(head.rotation.x, 0.15, 1.0 - exp(-5.0 * delta))
	head.rotation.z = sin(fall * PI) * 0.12 + fall * 0.05
	var away := _hurt_from - global_position
	if Vector2(away.x, away.z).length() > 0.5:
		rotation.y = lerp_angle(rotation.y, atan2(-away.x, -away.z), 1.0 - exp(-3.0 * delta))
	camera.fov = lerpf(camera.fov, Settings.fov, 1.0 - exp(-8.0 * delta))
	_apply_shake(delta)


func is_scoped() -> bool:
	return alive and weapon() != null and weapon().data.has_scope and view_model.aim_blend > 0.9


func _forward() -> Vector3:
	return -camera.global_basis.z


func _on_shot_fired(data: WeaponData) -> void:
	var damp := 0.72 if crouching else 1.0
	var state := weapon()
	var rec := state.effective_recoil() if state != null else data.recoil
	var spray_sway := sin(float(_spray_shots) * 0.85) * 0.35 if _spray_shots > 4 else randf_range(-0.35, 0.35)
	# Controlled climb: the first bullets kick lightly, the pattern builds over about eight shots.
	var build := lerpf(0.7, 1.15, clampf(float(_spray_shots - 1) / 8.0, 0.0, 1.0))
	_recoil_pending += Vector2(spray_sway, 1.15) * deg_to_rad(rec) * damp * build
	shake(0.07 + rec * 0.05)
	view_model.fire(data, rec / maxf(data.recoil, 0.01), _spray_shots)
	if not is_scoped():
		var side := (camera.global_basis.x - camera.global_basis.z * 0.45).normalized()
		controller.effects.eject_casing(view_model.ejector_position(), side, velocity)


func _on_hurt(amount: float, from: Vector3) -> void:
	_hurt_from = from
	Sfx.play(&"hit_flesh", 0.8, -2.0)
	shake(clampf(amount / 70.0, 0.2, 0.6))
	# CS2-style aim punch reduced when wearing Kevlar.
	var punch_scale := 0.45 if perk == Game.Perk.KEVLAR else 1.0
	_aim_punch += Vector2(randf_range(-0.028, 0.028), randf_range(0.022, 0.048)) * clampf(amount / 30.0, 0.4, 1.5) * punch_scale


func _on_landed_hit(headshot: bool, killed: bool) -> void:
	Sfx.play_hit_confirm(headshot, killed)
	view_model.hit_feedback(headshot, killed)
