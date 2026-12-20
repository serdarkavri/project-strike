class_name SoldierRig
extends Node3D
## Animated third-person soldier with CS2-style PhysicalBoneSimulator3D ragdoll.

const SOLDIER := preload("res://assets/characters/soldier.glb")
const ANIMATIONS := preload("res://assets/characters/soldier_anims.res")
const JOG_SPEED := 3.6
const SPRINT_SPEED := 6.2
const CROUCH_SPEED := 1.7
const RAGDOLL_SLEEP_SECONDS := 4.5

class _RagdollScaleFix extends SkeletonModifier3D:
	var ragdoll: PhysicalBoneSimulator3D
	var simulated_bones: Dictionary[int, bool] = {}
	var bone_order: PackedInt32Array = PackedInt32Array()

	func _process_modification_with_delta(_delta: float) -> void:
		if ragdoll == null or not ragdoll.active:
			return
		var skel := get_skeleton()
		if skel == null:
			return
		for bone_idx in bone_order:
			if simulated_bones.has(bone_idx):
				var pose := skel.get_bone_global_pose(bone_idx)
				pose.basis = pose.basis.orthonormalized()
				skel.set_bone_global_pose(bone_idx, pose)
			else:
				var local_pose := skel.get_bone_pose(bone_idx)
				local_pose.basis = local_pose.basis.orthonormalized()
				var parent_idx := skel.get_bone_parent(bone_idx)
				if parent_idx >= 0:
					skel.set_bone_global_pose(bone_idx, skel.get_bone_global_pose(parent_idx) * local_pose)
				else:
					skel.set_bone_global_pose(bone_idx, local_pose)


var gun: WeaponModel

var _model: Node3D
var _skeleton: Skeleton3D
var _animation: AnimationPlayer
var _ik: ArmIK
var _ragdoll: PhysicalBoneSimulator3D
var _scale_fix: _RagdollScaleFix
var _physical_bones: Dictionary[String, PhysicalBone3D] = {}
var _ragdoll_sleep_left := 0.0
var _blood_pool_delay := -1.0
var _pitch := 0.0
var _leg_yaw := 0.0
var _flinch := Vector2.ZERO
var _kick := 0.0
var _dead := false
var _reload_left := 0.0
var _reload_total := 1.0
var _cloth: Array[StandardMaterial3D] = []


func _ready() -> void:
	_model = SOLDIER.instantiate()
	add_child(_model)
	_model.rotation.y = PI
	_animation = AnimationPlayer.new()
	_model.add_child(_animation)
	_animation.root_node = _animation.get_path_to(_model)
	_animation.add_animation_library("", ANIMATIONS)
	_animation.playback_default_blend_time = 0.18
	_animation.play("Idle")
	_skeleton = _model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_ik = ArmIK.new()
	_skeleton.add_child(_ik)
	_ik.setup(_skeleton, ArmIK.HANDS.soldier_wrist)
	_ik.place_gun = _place_gun
	_ik.set_fingers(ArmIK.HANDS.soldier_fingers.rest)
	_setup_ragdoll()
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
			if material != null and material.resource_name == "Cloth":
				var copy := material.duplicate() as StandardMaterial3D
				copy.roughness_texture = null
				copy.roughness = 0.92
				copy.metallic = 0.0
				mesh.set_surface_override_material(surface, copy)
				_cloth.append(copy)


func _exit_tree() -> void:
	if _scale_fix != null:
		_scale_fix.active = false
	if _ragdoll != null and _ragdoll.active:
		_ragdoll.physical_bones_stop_simulation()
		_ragdoll.active = false


func set_color(color: Color) -> void:
	for material in _cloth:
		material.albedo_color = color


func set_weapon(data: WeaponData, attach_ids: Dictionary = {}) -> void:
	if is_instance_valid(gun):
		if gun.data == data and gun.attachments == attach_ids and gun.get_parent() == self:
			return
		gun.queue_free()
	gun = WeaponModel.build(data, attach_ids)
	add_child(gun)
	_ik.set_fingers(ArmIK.HANDS.soldier_fingers["grip" if data.is_pistol() else "rest"])
	_reload_left = 0.0


func reset() -> void:
	_dead = false
	_flinch = Vector2.ZERO
	_ragdoll_sleep_left = 0.0
	_blood_pool_delay = -1.0
	if _scale_fix != null:
		_scale_fix.active = false
	if _ragdoll != null:
		_ragdoll.physical_bones_stop_simulation()
		_ragdoll.active = false
	_ik.active = true
	_ik.weight = 1.0
	_model.rotation = Vector3(0, PI, 0)
	_leg_yaw = 0.0
	_animation.speed_scale = 1.0
	_animation.play("Idle", 0.0)


func start_reload(seconds: float) -> void:
	_reload_left = seconds
	_reload_total = seconds


func fire() -> void:
	_kick = 1.0
	if is_instance_valid(gun):
		gun.fire_flash(true)


## `from` is the world position the hit came from.
func flinch(from: Vector3, amount: float) -> void:
	var local := to_local(from).normalized()
	var strength := clampf(amount / 40.0, 0.35, 1.0)
	_flinch += Vector2(-local.z * -0.55, local.x * -0.45) * strength
	_flinch = _flinch.limit_length(0.9)


func hit_zone_for_point(world_point: Vector3) -> StringName:
	if _skeleton == null:
		return &"chest"
	var head_idx := _skeleton.find_bone("Head")
	if head_idx >= 0:
		var head_pos := _skeleton.global_transform * _skeleton.get_bone_global_pose(head_idx).origin
		if world_point.y >= head_pos.y - 0.06 or world_point.distance_to(head_pos) < 0.2:
			return &"head"
	var hips_idx := _skeleton.find_bone("Hips")
	if hips_idx >= 0:
		var hips_pos := _skeleton.global_transform * _skeleton.get_bone_global_pose(hips_idx).origin
		if world_point.y < hips_pos.y - 0.08:
			return &"limb"
		if world_point.y < hips_pos.y + 0.16:
			return &"stomach"
	return &"chest"


func die(from: Vector3, hit_impulse := Vector3.ZERO, hit_zone := &"chest", carry_velocity := Vector3.ZERO) -> void:
	_dead = true
	_reload_left = 0.0
	_blood_pool_delay = 0.42
	_ik.twist = 0.0
	if is_instance_valid(gun):
		_drop_gun()
	var use_ragdoll := _ragdoll != null and Settings.ragdoll_enabled and is_inside_tree()
	if use_ragdoll:
		_ik.weight = 0.0
		_ik.active = false
		_animation.play("Death01", 0.05, 0.0)
		_ragdoll.active = true
		_ragdoll.physical_bones_start_simulation()
		if _scale_fix != null:
			_scale_fix.active = true
		_ragdoll_sleep_left = RAGDOLL_SLEEP_SECONDS
		_apply_ragdoll_impulse(from, hit_impulse, hit_zone, carry_velocity)
		return
	var away := from - global_position
	if Vector2(away.x, away.z).length() > 0.2:
		_model.global_rotation.y = atan2(away.x, away.z)
	_animation.speed_scale = 1.0
	_animation.play("Death01", 0.08, 1.7)


## Local velocity: x = right, z = back. `pitch` is the aim angle in radians.
func update_motion(local_velocity: Vector3, pitch: float, crouching: bool, on_floor: bool, delta: float) -> void:
	_flinch = _flinch.lerp(Vector2.ZERO, 1.0 - exp(-9.0 * delta))
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-18.0 * delta))
	if _dead:
		_ik.weight = move_toward(_ik.weight, 0.0, delta * 7.0)
		if _blood_pool_delay > 0.0:
			_blood_pool_delay -= delta
			if _blood_pool_delay <= 0.0:
				_spawn_ragdoll_blood_pool()
		if _ragdoll_sleep_left > 0.0:
			_ragdoll_sleep_left -= delta
			if _ragdoll_sleep_left <= 0.0:
				_set_ragdoll_sleeping(true)
		return
	_reload_left = maxf(_reload_left - delta, 0.0)
	_pitch = pitch
	var speed := Vector2(local_velocity.x, local_velocity.z).length()
	var yaw := 0.0
	var backwards := false
	if speed > 0.4:
		yaw = atan2(-local_velocity.x, -local_velocity.z)
		if absf(yaw) > 1.75:
			backwards = true
			yaw = wrapf(yaw + PI, -PI, PI)
	_leg_yaw = lerp_angle(_leg_yaw, yaw, 1.0 - exp(-10.0 * delta))
	_model.rotation.y = PI + _leg_yaw
	var clip := "Idle"
	var rate := 1.0
	if not on_floor:
		clip = "Jump"
	elif crouching:
		clip = "Crouch_Fwd" if speed > 0.4 else "Crouch_Idle"
		rate = speed / CROUCH_SPEED if speed > 0.4 else 1.0
	elif speed > 5.6:
		clip = "Sprint"
		rate = speed / SPRINT_SPEED
	elif speed > 0.4:
		clip = "Jog_Fwd"
		rate = speed / JOG_SPEED
	if _animation.current_animation != clip:
		_animation.play(clip)
	_animation.speed_scale = clampf(rate, 0.6, 1.8) * (-1.0 if backwards else 1.0)
	_ik.aim_pitch = pitch
	_ik.twist = -_leg_yaw
	_ik.flinch = _flinch


func _place_gun() -> void:
	if _dead or not is_instance_valid(gun):
		return
	var aim := global_basis.orthonormalized() * Basis(Vector3.RIGHT, _pitch)
	var hold := Vector3(-0.04, -0.06, -0.25) if not gun.data.is_pistol() else Vector3(-0.12, 0.02, -0.34)
	hold.z += _kick * 0.05
	var dip := 0.0
	var reload := 0.0
	if _reload_left > 0.0:
		reload = sin(PI * (1.0 - _reload_left / _reload_total))
		dip = reload * 0.35
	gun.global_transform = Transform3D(aim * Basis(Vector3.RIGHT, _kick * 0.06 - dip), _ik.shoulder_position() + aim * hold)
	_ik.right_hand = gun.global_transform * ArmIK.grip_pose(gun)
	var left := ArmIK.support_pose(gun)
	if reload > 0.0:
		left = left.interpolate_with(ArmIK.magazine_pose(gun), minf(reload * 1.6, 1.0))
	_ik.left_hand = gun.global_transform * left


func _drop_gun() -> void:
	var owner_actor := get_parent()
	if owner_actor is Combatant:
		var combatant := owner_actor as Combatant
		if combatant.controller != null and combatant.weapon() != null:
			var start := gun.global_transform
			gun.queue_free()
			gun = null
			var toss := combatant.velocity * 0.4 + Vector3(randf_range(-1.0, 1.0), 1.8, randf_range(-1.0, 1.0))
			combatant.controller.spawn_dropped_weapon(combatant.weapon(), start, toss)
			return
	var dropped := gun
	var start := dropped.global_transform
	remove_child(dropped)
	get_parent().get_parent().add_child(dropped)
	dropped.global_transform = start
	gun = null
	var ground := global_position + Vector3.UP * 0.05 - global_basis.z * 0.6
	var tween := dropped.create_tween()
	tween.tween_property(dropped, "global_position", ground, 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(dropped, "rotation", Vector3(0, start.basis.get_euler().y + 0.8, PI * 0.5), 0.4)
	tween.tween_interval(8.0)
	tween.tween_callback(dropped.queue_free)


func _setup_ragdoll() -> void:
	_ragdoll = PhysicalBoneSimulator3D.new()
	_ragdoll.name = "Ragdoll"
	_ragdoll.active = false
	_skeleton.add_child(_ragdoll)

	# Skeleton resides under an Armature with 0.01 node scale; PhysicalBone3D bodies
	# simulate in 1.0 metre space, so convert bone rest offsets into real metres.
	var skel_scale := 1.0
	var cur: Node3D = _skeleton
	while cur != null and cur != self:
		skel_scale *= cur.scale.x
		cur = cur.get_parent() as Node3D

	# [bone_name, child_target_bone, radius, length, mass, joint_type, swing_deg]
	var specs: Array = [
		["Hips", "Spine", 0.13, 0.14, 14.0, PhysicalBone3D.JOINT_TYPE_NONE, 0.0],
		["Spine", "Spine1", 0.12, 0.13, 8.0, PhysicalBone3D.JOINT_TYPE_CONE, 22.0],
		["Spine1", "Spine2", 0.12, 0.14, 8.0, PhysicalBone3D.JOINT_TYPE_CONE, 22.0],
		["Spine2", "Neck", 0.13, 0.18, 10.0, PhysicalBone3D.JOINT_TYPE_CONE, 24.0],
		["Head", "HeadTop_End", 0.10, 0.20, 4.5, PhysicalBone3D.JOINT_TYPE_CONE, 32.0],
		["LeftUpLeg", "LeftLeg", 0.075, 0.38, 7.5, PhysicalBone3D.JOINT_TYPE_CONE, 45.0],
		["LeftLeg", "LeftFoot", 0.055, 0.38, 5.0, PhysicalBone3D.JOINT_TYPE_CONE, 40.0],
		["RightUpLeg", "RightLeg", 0.075, 0.38, 7.5, PhysicalBone3D.JOINT_TYPE_CONE, 45.0],
		["RightLeg", "RightLeg_end", 0.055, 0.38, 5.0, PhysicalBone3D.JOINT_TYPE_CONE, 40.0],
		["LeftArm", "LeftForeArm", 0.052, 0.24, 3.0, PhysicalBone3D.JOINT_TYPE_CONE, 55.0],
		["LeftForeArm", "LeftHand", 0.044, 0.22, 2.0, PhysicalBone3D.JOINT_TYPE_CONE, 45.0],
		["RightArm", "RightForeArm", 0.052, 0.24, 3.0, PhysicalBone3D.JOINT_TYPE_CONE, 55.0],
		["RightForeArm", "RightHand", 0.044, 0.22, 2.0, PhysicalBone3D.JOINT_TYPE_CONE, 45.0],
	]

	var sim_bones: Dictionary[int, bool] = {}
	for spec: Array in specs:
		var bone_name: String = spec[0]
		var child_name: String = "RightFoot" if spec[1] == "RightLeg_end" else spec[1]
		var bone_idx := _skeleton.find_bone(bone_name)
		if bone_idx < 0:
			continue
		sim_bones[bone_idx] = true
		var pb := PhysicalBone3D.new()
		pb.name = "PB_" + bone_name
		pb.bone_name = bone_name
		pb.collision_layer = 8  # layer 4: ragdoll
		pb.collision_mask = 1   # world
		pb.mass = spec[4]
		pb.linear_damp = 1.2
		pb.angular_damp = 2.4
		pb.bounce = 0.02
		pb.friction = 0.95
		pb.joint_type = spec[5]
		if pb.joint_type == PhysicalBone3D.JOINT_TYPE_CONE:
			pb.set("joint_constraints/swing_span", spec[6])
			pb.set("joint_constraints/twist_span", minf((spec[6] as float) * 0.45, 22.0))
			pb.set("joint_constraints/bias", 0.2)
			pb.set("joint_constraints/softness", 0.8)
			pb.set("joint_constraints/relaxation", 1.0)

		var col := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = spec[2]
		capsule.height = maxf(spec[3], spec[2] * 2.2)
		col.shape = capsule

		var child_idx := _skeleton.find_bone(child_name)
		if child_idx >= 0:
			var bone_rest := _skeleton.get_bone_global_rest(bone_idx)
			var child_rest := _skeleton.get_bone_global_rest(child_idx)
			var local_dir := (bone_rest.basis.inverse() * (child_rest.origin - bone_rest.origin)) * skel_scale
			var dist := local_dir.length()
			if dist > 0.04:
				capsule.height = clampf(dist * 0.85, capsule.radius * 2.1, 0.48)
				var dir_n := local_dir / dist
				var quat := Quaternion(Vector3.UP, dir_n)
				pb.body_offset = Transform3D(Basis(quat), local_dir * 0.5)
		pb.add_child(col)
		_ragdoll.add_child(pb)
		_physical_bones[bone_name] = pb

	_scale_fix = _RagdollScaleFix.new()
	_scale_fix.name = "RagdollScaleFix"
	_scale_fix.ragdoll = _ragdoll
	_scale_fix.simulated_bones = sim_bones
	_scale_fix.active = false
	var order := PackedInt32Array()
	var queue: Array[int] = []
	for i in _skeleton.get_bone_count():
		if _skeleton.get_bone_parent(i) < 0:
			queue.append(i)
	var head := 0
	while head < queue.size():
		var cur_bone := queue[head]
		head += 1
		order.append(cur_bone)
		for child_b in _skeleton.get_bone_children(cur_bone):
			queue.append(child_b)
	_scale_fix.bone_order = order
	_skeleton.add_child(_scale_fix)


func _apply_ragdoll_impulse(from: Vector3, hit_impulse: Vector3, hit_zone: StringName, carry_velocity: Vector3) -> void:
	var carry := carry_velocity.limit_length(6.0)
	for pb: PhysicalBone3D in _physical_bones.values():
		PhysicsServer3D.body_set_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING, false)
		if carry.length_squared() > 0.01:
			pb.apply_central_impulse(carry * pb.mass * 0.45)
	var impulse := hit_impulse.limit_length(7.5)
	if impulse.length_squared() < 0.01:
		var dir := (global_position - from)
		dir.y = 0.25
		impulse = dir.normalized() * 5.0
	var target_bone := "Spine2"
	match hit_zone:
		&"head":
			target_bone = "Head"
		&"stomach":
			target_bone = "Hips"
		&"limb":
			target_bone = "LeftUpLeg" if randf() < 0.5 else "RightUpLeg"
	if _physical_bones.has(target_bone):
		var bone := _physical_bones[target_bone]
		var mult := 1.25 if hit_zone == &"head" else 1.0
		bone.apply_impulse(impulse * mult + Vector3.UP * 1.2, Vector3(0, 0.03, 0))
	if hit_zone == &"head" and _physical_bones.has("Spine2"):
		_physical_bones["Spine2"].apply_central_impulse(impulse * 0.45)


func _set_ragdoll_sleeping(value: bool) -> void:
	for pb: PhysicalBone3D in _physical_bones.values():
		PhysicsServer3D.body_set_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING, value)


func _spawn_ragdoll_blood_pool() -> void:
	var owner_actor := get_parent()
	if not (owner_actor is Combatant):
		return
	var combatant := owner_actor as Combatant
	if combatant.controller == null or combatant.controller.effects == null or not is_inside_tree():
		return
	var origin := global_position + Vector3.UP * 0.6
	if _ragdoll != null and _ragdoll.active and _physical_bones.has("Hips"):
		origin = _physical_bones["Hips"].global_position + Vector3.UP * 0.25
	var world := get_world_3d()
	if world == null:
		return
	var query := PhysicsRayQueryParameters3D.create(origin, origin + Vector3.DOWN * 2.5, 1)
	var hit := world.direct_space_state.intersect_ray(query)
	if hit:
		combatant.controller.effects.blood_pool(hit.position as Vector3, hit.normal as Vector3)
