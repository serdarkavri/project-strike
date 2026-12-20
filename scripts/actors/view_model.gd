class_name ViewModel
extends Node3D
## First-person arms and gun: sway, bob, recoil springs, aiming, reload,
## weapon swap, knife, grenade throws and custom viewmodel offsets.

const ARMS := preload("res://assets/characters/arms.glb")
const KNIFE := preload("res://assets/weapons/knife.glb")
const GRENADE := preload("res://assets/weapons/grenade.glb")
const HIP := Vector3(0.085, -0.19, -0.19)
const HIP_PISTOL := Vector3(0.08, -0.155, -0.29)
const SWAP_TIME := 0.38
const MELEE_TIME := 0.45
const THROW_TIME := 0.5
const PUMP_TIME := 0.42
const SHELL_CYCLES := 4
## Sleeve tubes: bone, next bone, span along the bone, radii as shares of its length.
const SLEEVES := [
	["ForeArm", "Hand", -0.12, 0.72, 0.275, 0.215],
	["Arm", "ForeArm", 0.25, 1.08, 0.27, 0.265],
]

var gun: WeaponModel
var aim_blend := 0.0

var _arms: Node3D
var _ik: ArmIK
var _skeleton: Skeleton3D
var _knife: Node3D
var _grenade: Node3D
# Damped springs: gun offset (metres) and gun rotation (radians).
var _offset := Vector3.ZERO
var _offset_speed := Vector3.ZERO
var _tilt := Vector3.ZERO
var _tilt_speed := Vector3.ZERO
var _roll_side := 1.0
var _sway := Vector2.ZERO
var _bob := 0.0
var _sprint_blend := 0.0
var _reload_left := 0.0
var _reload_total := 1.0
var _swap_left := 0.0
var _melee_left := 0.0
var _throw_left := 0.0
var _pending: WeaponData
var _pending_attach: Dictionary = {}
var _pump_left := 0.0
var _reload_clip := {}
var _bolt_open := false
var _ads_speed := 1.0
var _arms_materials: Array[BaseMaterial3D] = []
var _prop_materials: Array[BaseMaterial3D] = []
var _current_fov := 75.0


func _ready() -> void:
	_arms = ARMS.instantiate()
	add_child(_arms)
	_arms.transform = ArmIK.HANDS.arms_root
	_skeleton = _arms.find_children("*", "Skeleton3D", true, false)[0]
	_ik = ArmIK.new()
	_ik.active = false
	_skeleton.add_child(_ik)
	_ik.setup(_skeleton)
	_ik.elbows_from_pose = true
	_current_fov = Settings.viewmodel_fov
	_build_sleeves()
	_arms_materials = WeaponModel.prepare_first_person(_arms, _current_fov)
	for mat in _arms_materials:
		if mat.resource_name == "Sleeve":
			mat.metallic = 0.0
			continue
		mat.albedo_color = Color(0.8, 0.75, 0.72)
		mat.metallic = 0.45
		mat.roughness = 0.78
		if mat.normal_enabled:
			mat.normal_scale = 1.45
	_knife = _prop(KNIFE, Vector3(0, 0, 0.065))
	_grenade = _prop(GRENADE, Vector3(0, 0, 0.033))


## Combat shirt sleeves from past the elbow to just above the glove. They also hide
## the open end of the arm mesh.
func _build_sleeves() -> void:
	var cloth := StandardMaterial3D.new()
	cloth.resource_name = "Sleeve"
	cloth.albedo_color = Color(0.17, 0.19, 0.16)
	cloth.roughness = 0.95
	for side: String in ["Left", "Right"]:
		for part: Array in SLEEVES:
			var bone: String = side + (part[0] as String)
			var from := _skeleton.get_bone_global_rest(_skeleton.find_bone(bone))
			var to := _skeleton.get_bone_global_rest(_skeleton.find_bone(side + (part[1] as String)))
			var along := from.affine_inverse() * to.origin
			var view := MeshInstance3D.new()
			view.name = "Sleeve"
			view.mesh = _sleeve_mesh(along.length(), part[2], part[3], part[4], part[5])
			view.mesh.surface_set_material(0, cloth)
			view.transform = Transform3D(Basis(Quaternion(Vector3.UP, along.normalized())), Vector3.ZERO)
			var holder := BoneAttachment3D.new()
			holder.name = bone + "Sleeve"
			holder.bone_name = bone
			_skeleton.add_child(holder)
			holder.add_child(view)


## A tapered tube along +Y with a few soft folds and a closed-in cuff.
func _sleeve_mesh(length: float, start: float, end: float, wide: float, narrow: float) -> ArrayMesh:
	const RINGS := 22
	const SIDES := 18
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in RINGS + 1:
		var t := float(ring) / RINGS
		for step in SIDES + 1:
			var angle := TAU * step / SIDES
			var fold := sin(t * 31.0 + sin(angle * 2.0) * 1.4) * 0.03 * (1.0 - t * 0.6)
			var radius := lerpf(wide, narrow, t) * (1.0 + fold) * length
			if ring == RINGS:
				radius *= 0.85
			tool.set_uv(Vector2(float(step) / SIDES, t))
			tool.add_vertex(Vector3(cos(angle) * radius, lerpf(start, end, t) * length, sin(angle) * radius))
	for ring in RINGS:
		for step in SIDES:
			var a := ring * (SIDES + 1) + step
			var b := a + SIDES + 1
			for index: int in [a, a + 1, b, a + 1, b + 1, b]:
				tool.add_index(index)
	tool.generate_normals()
	return tool.commit()


func _prop(scene: PackedScene, offset: Vector3) -> Node3D:
	var holder := Node3D.new()
	var model := scene.instantiate() as Node3D
	model.position = offset
	holder.add_child(model)
	add_child(holder)
	_prop_materials.append_array(WeaponModel.prepare_first_person(holder, _current_fov))
	holder.visible = false
	return holder


func set_weapon(data: WeaponData, instant := false, attach_ids: Dictionary = {}, ads_speed := 1.0) -> void:
	_reload_left = 0.0
	_ads_speed = ads_speed
	if is_instance_valid(gun) and gun.data == data and gun.attachments == attach_ids:
		return
	if instant or not is_instance_valid(gun):
		_show_gun(data, attach_ids)
		_swap_left = 0.0 if instant else SWAP_TIME * 0.5
	else:
		_pending = data
		_pending_attach = attach_ids.duplicate()
		_swap_left = SWAP_TIME


## `spray` is how many shots into the burst this is: the barrel climbs and rolls harder as it goes.
func fire(data: WeaponData, recoil_scale := 1.0, spray := 1) -> void:
	var strength := data.recoil * recoil_scale
	var damp := lerpf(1.0, 0.55, aim_blend)
	var build := lerpf(0.8, 1.25, clampf(float(spray - 1) / 8.0, 0.0, 1.0))
	# The stock punches back into the shoulder, the muzzle flips up, and the gun rolls a little
	# to alternating sides so a spray does not twitch the same way every shot.
	_roll_side = -_roll_side if randf() < 0.7 else _roll_side
	_offset_speed += Vector3(randf_range(-0.1, 0.1), 0.14 + strength * 0.05, 1.25 + strength * 0.6) * damp * build
	_tilt_speed += Vector3(1.9 + strength * 1.9, randf_range(-0.7, 0.7), _roll_side * (1.0 + strength * 0.8) + randf_range(-0.4, 0.4)) * damp * build
	gun.fire_flash(true)
	if data.pump_action:
		_pump_left = PUMP_TIME


## A landed shot nudges the gun forward a touch, a kill a bit more: the hit is felt in the hands.
func hit_feedback(headshot: bool, killed: bool) -> void:
	var weight := 1.0 + (0.5 if headshot else 0.0) + (0.8 if killed else 0.0)
	_offset_speed += Vector3(0.0, -0.05, -0.16) * weight * lerpf(1.0, 0.5, aim_blend)
	_tilt_speed += Vector3(-0.5, 0.0, 0.0) * weight


## `empty` plays the longer version that also closes the bolt.
func reload(seconds: float, empty := false) -> void:
	_reload_clip = ArmIK.HANDS.clips["reload_empty" if empty else "reload"]
	_bolt_open = empty
	_reload_left = seconds
	_reload_total = seconds


func cancel_reload() -> void:
	_reload_left = 0.0


func melee() -> void:
	_melee_left = MELEE_TIME


func throw_grenade() -> void:
	_throw_left = THROW_TIME


func land(speed: float) -> void:
	_offset_speed.y -= clampf(speed * 0.14, 0.0, 1.4)
	_tilt_speed.x -= clampf(speed * 0.2, 0.0, 2.0)


func muzzle_position() -> Vector3:
	return gun.to_global(gun.muzzle_point)


func ejector_position() -> Vector3:
	return gun.to_global(gun.ejector_point)


## `look` is the view rotation this frame in radians, `speed` in m/s.
func update(delta: float, look: Vector2, speed: float, aiming: bool, sprinting: bool, on_floor: bool) -> void:
	_advance_timers(delta)
	var busy := _reload_left > 0.0 or _swap_left > 0.0
	var ads_rate := 8.5 * _ads_speed
	if aiming and not busy:
		aim_blend = move_toward(aim_blend, 1.0, delta * ads_rate)
	else:
		aim_blend = move_toward(aim_blend, 0.0, delta * 7.5)
	_sprint_blend = move_toward(_sprint_blend, 1.0 if sprinting and not busy else 0.0, delta * 5.0)
	var aim := smoothstep(0.0, 1.0, aim_blend)
	_step_springs(delta)
	_sway = _sway.lerp((look / maxf(delta, 0.001) * 0.012).limit_length(0.06), 1.0 - exp(-10.0 * delta))
	if on_floor:
		_bob += speed * delta * 1.75
	# Suppress bobbing by 80% during ADS (gd.html) and apply Settings.viewmodel_bob.
	var stride := minf(speed / 5.0, 1.5) * (1.0 - aim * 0.80) * Settings.viewmodel_bob
	var breathe := Time.get_ticks_msec() * 0.0014
	var bob := Vector3(cos(_bob) * 0.011, -absf(sin(_bob)) * 0.013, 0) * stride \
			+ Vector3(0, sin(breathe) * 0.0016, 0) * (1.0 - aim * 0.7) * Settings.viewmodel_bob

	var pistol := gun.data.is_pistol()
	var custom_hip := Vector3(Settings.viewmodel_offset_x, Settings.viewmodel_offset_y, Settings.viewmodel_offset_z)
	var hip := (HIP_PISTOL if pistol else HIP) + gun.data.hip_offset + custom_hip
	var ads_basis := Basis(Vector3.RIGHT, deg_to_rad(gun.data.aim_pitch_deg))
	var sights := Vector3(0.0, 0.0, -gun.data.aim_distance) - ads_basis * gun.sight_point
	var at := hip.lerp(sights, aim)
	var turn := Vector3(deg_to_rad(gun.data.aim_pitch_deg) * aim, deg_to_rad(1.5) * (1.0 - aim), 0.0)
	_arms.transform = Transform3D(Basis.IDENTITY, custom_hip * 0.45 * (1.0 - aim)) * ArmIK.HANDS.arms_root.translated(Vector3(0, -gun.data.arms_drop, 0))
	at += bob + _offset + Vector3(_sway.x, -_sway.y, 0) * (0.5 - aim * 0.4)
	turn += _tilt + Vector3(_sway.y * -1.0, _sway.x * 1.1, _sway.x * 1.6 + cos(_bob) * 0.012 * stride) * (1.0 - aim * 0.75)
	# Sprinting carries the gun low and across the chest.
	var run := smoothstep(0.0, 1.0, _sprint_blend)
	at += Vector3(-0.03, -0.045, 0.03) * run
	turn += Vector3(-0.3, 0.62, 0.22) * run
	if _swap_left > 0.0:
		var swap := sin(PI * clampf(_swap_left / SWAP_TIME, 0.0, 1.0))
		at += Vector3(0.02, -0.3, 0.06) * swap
		turn += Vector3(-0.8, 0.1, 0.3) * swap
	var offhand := 0.0
	if _melee_left > 0.0:
		offhand = sin(PI * (1.0 - _melee_left / MELEE_TIME))
	elif _throw_left > 0.0:
		offhand = sin(PI * (1.0 - _throw_left / THROW_TIME))
	at += Vector3(0.05, -0.1, 0.03) * offhand
	turn += Vector3(-0.35, -0.15, -0.3) * offhand
	if _melee_left > 0.0:
		# The gun drops out of the way so the knife hand is the only thing on screen.
		at += Vector3(-0.04, -0.16, 0.0) * offhand

	var gun_at := Transform3D(Basis.from_euler(turn), at)
	var left := ArmIK.support_pose(gun)
	var fingers: Dictionary = ArmIK.HANDS.left_on_grip_fingers if pistol else ArmIK.HANDS.clips.reload.fingers[0]
	var pump := 0.0
	if _pump_left > 0.0:
		pump = sin(PI * clampf(1.0 - _pump_left / PUMP_TIME, 0.0, 1.0) ** 1.6)
		gun_at = gun_at * Transform3D(Basis(Vector3.RIGHT, 0.07 * pump), Vector3(0, -0.006, 0.01) * pump)
	if _reload_left > 0.0:
		var progress := 1.0 - _reload_left / _reload_total
		match gun.data.reload_style:
			WeaponData.Reload.SHELLS:
				gun_at = gun_at * _reload_tilt(smoothstep(0.0, 0.1, progress) * (1.0 - smoothstep(0.9, 1.0, progress)), 0.7)
				left = _shell_hand(progress, left)
				pump = _pulse(progress, 0.91, 0.06)
			WeaponData.Reload.CYLINDER:
				gun_at = gun_at * _reload_tilt(smoothstep(0.0, 0.12, progress) * (1.0 - smoothstep(0.88, 1.0, progress)), 1.0)
				gun.open_cylinder(smoothstep(0.08, 0.18, progress) * (1.0 - smoothstep(0.8, 0.87, progress)))
				var reach := smoothstep(0.1, 0.25, progress) * (1.0 - smoothstep(0.84, 0.97, progress))
				var fetch := _pulse(progress, 0.42, 0.14)
				left = left.interpolate_with(ArmIK.magazine_pose(gun).translated(Vector3(-0.045, -0.01, 0) + Vector3(-0.06, -0.3, 0.12) * fetch), reach)
				fingers = _blend_fingers(fingers, ArmIK.HANDS.clips.reload.fingers[63], reach)
			_:
				var pose := _magazine_reload(progress, left, fingers)
				gun_at = gun_at * (pose[0] as Transform3D)
				left = pose[1]
				fingers = pose[2]
	elif gun.data.reload_style == WeaponData.Reload.MAGAZINE:
		gun.set_magazine(Transform3D.IDENTITY)
		gun.set_bolt(0.0)
	if gun.data.pump_action:
		gun.set_bolt(pump)
		left.origin.z += pump * gun.data.bolt_travel
	gun.transform = gun_at
	for bone: String in ArmIK.HANDS.arms_rest:
		var index := _skeleton.find_bone(bone)
		var rest: Transform3D = ArmIK.HANDS.arms_rest[bone]
		_skeleton.set_bone_pose_position(index, rest.origin)
		_skeleton.set_bone_pose_rotation(index, rest.basis.get_rotation_quaternion())
		_skeleton.set_bone_pose_scale(index, Vector3.ONE)
	_ik.set_fingers(fingers)
	var right_pose := gun_at * ArmIK.grip_pose(gun)
	_knife.visible = false
	if _melee_left > 0.0:
		right_pose = _knife_hand(right_pose)
	_ik.right_hand = global_transform * right_pose
	_ik.left_hand = global_transform * _offhand_pose(gun_at * left)
	_ik.apply()


## Plays the recorded reload. Other guns use the same motion, shifted so the
## hand lands on their own magazine and handguard.
func _magazine_reload(progress: float, rest: Transform3D, rest_fingers: Dictionary) -> Array:
	var frames: int = (_reload_clip.gun as Array).size()
	var at := progress * (frames - 1)
	var index := mini(int(at), frames - 2)
	var blend := at - index
	var tilt: Transform3D = _reload_clip.gun[index].interpolate_with(_reload_clip.gun[index + 1], blend)
	var hand: Transform3D = _reload_clip.left[index].interpolate_with(_reload_clip.left[index + 1], blend)
	var magazine: Transform3D = _reload_clip.magazine[index].interpolate_with(_reload_clip.magazine[index + 1], blend)
	var away := smoothstep(0.0, 0.1, hand.origin.distance_to((_reload_clip.left[0] as Transform3D).origin))
	gun.set_magazine(magazine)
	if _bolt_open:
		gun.set_bolt(1.0 - smoothstep(0.72, 0.75, progress))
	var fingers: Dictionary = _reload_clip.fingers[index]
	return [tilt, rest.interpolate_with(hand.translated(gun.magazine_point - ArmIK.MAGAZINE_POINT), away),
		_blend_fingers(rest_fingers, fingers, away) if gun.data.is_pistol() else fingers]


func _blend_fingers(from: Dictionary, to: Dictionary, amount: float) -> Dictionary:
	var result := {}
	for bone: String in to:
		result[bone] = (from[bone] as Quaternion).slerp(to[bone], amount)
	return result


func _reload_tilt(amount: float, strength: float) -> Transform3D:
	return Transform3D.IDENTITY.interpolate_with(ArmIK.HANDS.clips.reload.gun[63], amount * strength)


## One shell at a time: down to the belt, up to the loading port, push.
func _shell_hand(progress: float, rest: Transform3D) -> Transform3D:
	var port := ArmIK.magazine_pose(gun).translated(Vector3(0.012, -0.015, 0.03))
	var belt := port.translated(Vector3(-0.1, -0.28, 0.16))
	var phase := fposmod((progress - 0.1) / 0.72 * SHELL_CYCLES, 1.0)
	var lift := smoothstep(0.15, 0.6, phase) * (1.0 - smoothstep(0.85, 1.0, phase))
	var hand := belt.interpolate_with(port, lift)
	hand.origin.z -= 0.03 * _pulse(phase, 0.75, 0.12)
	var engaged := smoothstep(0.02, 0.12, progress) * (1.0 - smoothstep(0.8, 0.88, progress))
	return rest.interpolate_with(hand, engaged)


func _advance_timers(delta: float) -> void:
	_reload_left = maxf(_reload_left - delta, 0.0)
	_melee_left = maxf(_melee_left - delta, 0.0)
	_throw_left = maxf(_throw_left - delta, 0.0)
	_pump_left = maxf(_pump_left - delta, 0.0)
	if _swap_left > 0.0:
		_swap_left = maxf(_swap_left - delta, 0.0)
		if _pending != null and _swap_left <= SWAP_TIME * 0.5:
			_show_gun(_pending, _pending_attach)
			_pending = null
			_pending_attach.clear()


func set_fov_override(fov: float) -> void:
	_current_fov = fov
	for mat in _arms_materials:
		if is_instance_valid(mat):
			mat.fov_override = fov
	for mat in _prop_materials:
		if is_instance_valid(mat):
			mat.fov_override = fov
	if is_instance_valid(gun):
		gun.set_fov_override(fov)


func _show_gun(data: WeaponData, attach_ids: Dictionary = {}) -> void:
	if is_instance_valid(gun):
		gun.queue_free()
	gun = WeaponModel.build(data, attach_ids)
	add_child(gun)
	gun.make_first_person(_current_fov)
	_arms.transform = ArmIK.HANDS.arms_root.translated(Vector3(0, -data.arms_drop, 0))


func _step_springs(delta: float) -> void:
	# Sub-stepped so the feel does not change with the frame rate.
	var steps := maxi(ceili(delta / 0.008), 1)
	var step := delta / steps
	for i in steps:
		_offset_speed += (-_offset * 420.0 - _offset_speed * 26.0) * step
		_offset += _offset_speed * step
		_tilt_speed += (-_tilt * 330.0 - _tilt_speed * 21.0) * step
		_tilt += _tilt_speed * step


func _pulse(value: float, centre: float, width: float) -> float:
	return maxf(1.0 - absf(value - centre) / width, 0.0)


## Replaces the support hand while throwing a grenade. Camera space.
func _offhand_pose(normal: Transform3D) -> Transform3D:
	_grenade.visible = _throw_left > THROW_TIME * 0.55
	if _throw_left <= 0.0:
		return normal
	# The mirrored pistol hold is a closed fist with its "barrel" along -Z.
	_ik.set_fingers(ArmIK.HANDS.left_on_grip_fingers)
	var progress := 1.0 - _throw_left / THROW_TIME
	var lob := smoothstep(0.1, 0.5, progress)
	var held := Transform3D(Basis.from_euler(Vector3(1.1 - lob * 1.3, 0.1, 0.4)),
		Vector3(-0.24, -0.1, -0.3).lerp(Vector3(-0.08, -0.04, -0.58), lob))
	var blend := smoothstep(0.0, 0.14, progress) * (1.0 - smoothstep(0.6, 1.0, progress))
	_grenade.transform = held.translated_local(Vector3(0, 0.02, -0.02))
	_grenade.visible = _grenade.visible and blend > 0.5
	return normal.interpolate_with(held * ArmIK.HANDS.left_on_grip, blend)


## Right hand holds the knife like a pistol grip, blade forward, and slashes
## from the right side across the screen. Same space as the gun transform.
func _knife_hand(normal: Transform3D) -> Transform3D:
	var progress := 1.0 - _melee_left / MELEE_TIME
	var slash := smoothstep(0.2, 0.55, progress)
	var blend := smoothstep(0.0, 0.15, progress) * (1.0 - smoothstep(0.75, 1.0, progress))
	var held := Transform3D(Basis.from_euler(Vector3(0.5 - slash * 0.75, 0.15 + slash * 0.65, -0.3)),
		Vector3(0.17, -0.17, -0.3).lerp(Vector3(-0.05, -0.2, -0.5), slash))
	var grip: Transform3D = ArmIK.HANDS.right_hand
	var pose := normal.interpolate_with(held * grip, blend)
	_knife.transform = pose * grip.affine_inverse()
	_knife.visible = blend > 0.35
	return pose
