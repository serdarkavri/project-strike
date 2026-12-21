class_name SoldierRig
extends Node3D
## Animated third-person soldier with CS2-style PhysicalBoneSimulator3D ragdoll.

const SOLDIER := preload("res://assets/characters/soldier.glb")
const ANIMATIONS := preload("res://assets/characters/soldier_anims.res")
## Preloaded by path so the rig compiles even where the editor has not registered the class yet.
const HelmetCutter := preload("res://scripts/actors/helmet_split.gd")
## Clip order for a direction index: forward, then clockwise seen from above.
const DIRECTIONS: Array[String] = ["F", "FR", "R", "BR", "B", "BL", "L", "FL"]
## Below this the soldier walks, above it runs; the sprint clip starts at SPRINT_FROM.
const RUN_FROM := 2.6
const SPRINT_FROM := 5.6
const STILL_BELOW := 0.4
const RAGDOLL_SLEEP_SECONDS := 3.0
## Safety cap only: a normal fall stays below it.
const RAGDOLL_MAX_SPEED := 9.0
const RAGDOLL_MAX_RISE := 1.5
## Share of the running speed a body keeps when it dies.
const RAGDOLL_CARRY := 0.85
## Fastest whole-body speed a death carries into the ragdoll, m/s (a sprint stays below it).
const RAGDOLL_MAX_CARRY := 6.5
## Bullet shoves are capped so a joint never has to stop more than a few m/s; blasts throw harder.
const RAGDOLL_MAX_IMPULSE := 22.0
const RAGDOLL_MAX_BLAST := 32.0
## Spin a hit gives a body part, rad/s. Above RAGDOLL_SPIN_LIMIT the joints tear open.
const RAGDOLL_MAX_SPIN := 14.0
const RAGDOLL_SPIN_LIMIT := 24.0
## A blast moves the whole body: its push is spread as if over this many kilograms.
const BLAST_MASS := 6.0
const BLAST_MAX_RISE := 5.0
## Per zone: [linear share on the wounded body, linear share on the upper torso,
## spin on the wounded body, upper torso tip (negative folds it towards the shooter), torso twist].
const ZONE_RESPONSE := {
	&"head": [0.55, 0.45, 11.0, 2.5, 1.5],
	&"chest": [1.0, 0.0, 0.0, 4.0, 6.0],
	&"stomach": [1.0, 0.45, 0.0, -5.0, 3.0],
	&"arm": [0.7, 0.35, 8.0, 1.5, 5.0],
	&"limb": [0.7, 0.35, 8.0, 1.5, 5.0],
	&"leg": [0.8, 0.3, -7.0, 1.0, 3.0],
}
## Bodies keep this share of the limb speed the running animation had.
const MOMENTUM_STEP := 0.05
const MOMENTUM_SHARE := 0.7
const MOMENTUM_BONES: Array[String] = ["Hips", "Spine", "Spine1", "Spine2", "Head", "LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot"]
## Wounded bodies pump blood for this long, one pulse every PULSE_EVERY seconds.
const BLEED_SECONDS := 2.6
const PULSE_EVERY := 0.11
const MAX_HELMETS := 6
## [bone, towards, radius, zone, ragdoll body]. The neck counts as head.
const HITBOXES: Array = [
	["Head", "HeadTop_End", 0.115, &"head", &"Head"],
	["Neck", "Head", 0.06, &"head", &"Head"],
	["Spine2", "Neck", 0.15, &"chest", &"Spine2"],
	["Spine1", "Spine2", 0.17, &"chest", &"Spine1"],
	["Spine", "Spine1", 0.155, &"stomach", &"Spine"],
	["Hips", "Spine", 0.155, &"stomach", &"Hips"],
	["LeftArm", "LeftForeArm", 0.055, &"arm", &"LeftArm"],
	["LeftForeArm", "LeftHand", 0.05, &"arm", &"LeftForeArm"],
	["RightArm", "RightForeArm", 0.055, &"arm", &"RightArm"],
	["RightForeArm", "RightHand", 0.05, &"arm", &"RightForeArm"],
	["LeftUpLeg", "LeftLeg", 0.09, &"leg", &"LeftUpLeg"],
	["LeftLeg", "LeftFoot", 0.07, &"leg", &"LeftLeg"],
	["LeftFoot", "LeftToeBase", 0.055, &"leg", &"LeftFoot"],
	["RightUpLeg", "RightLeg", 0.09, &"leg", &"RightUpLeg"],
	["RightLeg", "RightFoot", 0.07, &"leg", &"RightLeg"],
	["RightFoot", "RightToeBase", 0.055, &"leg", &"RightFoot"],
]

static var _helmets: Array[RigidBody3D] = []

class _RagdollScaleFix extends SkeletonModifier3D:
	var ragdoll: PhysicalBoneSimulator3D
	var simulated_bones: Dictionary[int, PhysicalBone3D] = {}
	var bone_order: PackedInt32Array = PackedInt32Array()

	func _process_modification_with_delta(_delta: float) -> void:
		if ragdoll == null or not ragdoll.active:
			return
		var skel := get_skeleton()
		if skel == null:
			return
		# Read every pose from its body. Reading it back from the skeleton after a parent
		# was rescaled pulls each bone onto its parent and crumples the soldier into a ball.
		var to_skeleton := skel.global_transform.affine_inverse()
		for bone_idx in bone_order:
			if simulated_bones.has(bone_idx):
				var pb := simulated_bones[bone_idx]
				var pose := to_skeleton * pb.global_transform * pb.body_offset.affine_inverse()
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
## Highest upward speed a body may keep while the ragdoll is awake.
var _max_rise := RAGDOLL_MAX_RISE * 2.0
## Joint specs from _setup_ragdoll; the joints only exist while simulating.
var _joint_specs: Array[Dictionary] = []
var _joints: Array[RID] = []
var _exceptions: Array[Array] = []
## Body pairs that are not allowed to collide, keyed by `_pair_key`.
var _excepted := {}
var _blood_pool_delay := -1.0
var _pitch := 0.0
var _direction := 0
var _crouching := false
var _death_carry := Vector3.ZERO
var _helmet: MeshInstance3D
var _helmet_parts: Dictionary = {}
var _wound_bone := &"Spine2"
var _wound_push := Vector3.BACK
var _bleed_left := 0.0
var _pulse_wait := 0.0
var _pools_left := 0
var _pool_scale := 1.0
var _wound_head := false
var _clip_speeds: Dictionary = ANIMATIONS.get_meta("speeds", {})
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
	_split_helmet()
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
	_free_joints()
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
	_max_rise = RAGDOLL_MAX_RISE * 2.0
	_blood_pool_delay = -1.0
	if _scale_fix != null:
		_scale_fix.active = false
	_free_joints()
	if _ragdoll != null:
		_ragdoll.physical_bones_stop_simulation()
		_ragdoll.active = false
	_ik.active = true
	_ik.weight = 1.0
	_model.rotation = Vector3(0, PI, 0)
	_direction = 0
	_crouching = false
	_bleed_left = 0.0
	_pools_left = 0
	_pool_scale = 1.0
	_wound_head = false
	if _helmet != null:
		_helmet.visible = true
	_animation.speed_scale = 1.0
	_animation.play("Idle", 0.0)


func start_reload(seconds: float) -> void:
	_reload_left = seconds
	_reload_total = seconds


func fire() -> void:
	_kick = 1.0
	if is_instance_valid(gun):
		gun.fire_flash(true)
		var actor := get_parent() as Combatant
		if actor != null and actor.controller != null and actor.controller.effects != null and is_inside_tree():
			var side := gun.global_basis.x.normalized()
			actor.controller.effects.eject_casing(gun.to_global(gun.ejector_point), side, actor.velocity * 0.5)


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


## Every death is a physical ragdoll that starts from the pose and the limb momentum of the
## animation, shoved at the body part that was hit. With ragdolls switched off a clip plays.
func die(from: Vector3, hit_impulse := Vector3.ZERO, hit_zone := &"chest", carry_velocity := Vector3.ZERO, blast := false, hit_bone := &"") -> void:
	_dead = true
	_death_carry = carry_velocity
	_reload_left = 0.0
	_blood_pool_delay = 0.42
	_ik.twist = 0.0
	var armed := is_instance_valid(gun)
	if armed:
		_drop_gun()
	if hit_zone == &"head":
		pop_helmet(hit_impulse)
	_wound_bone = hit_bone if _physical_bones.has(hit_bone) else _zone_bone(hit_zone)
	_wound_push = hit_impulse.normalized() if hit_impulse.length() > 0.1 else (global_position - from).normalized()
	_bleed_left = BLEED_SECONDS
	_pulse_wait = 0.0
	_pools_left = 2
	# Bigger weapons and head wounds leave larger pools and a stronger jet.
	_pool_scale = clampf(0.85 + hit_impulse.length() / 28.0, 0.85, 1.45) * (1.15 if hit_zone == &"head" else 1.0)
	_wound_head = hit_zone == &"head"
	var use_ragdoll := _ragdoll != null and Settings.ragdoll_enabled and is_inside_tree()
	if use_ragdoll:
		# Bake the aiming arms into the pose so the fall starts from what was on screen.
		if armed:
			_ik.apply()
		_ik.weight = 0.0
		_ik.active = false
		var before := _bone_body_transforms()
		# One step of the animation tells how fast every limb was moving.
		_animation.advance(MOMENTUM_STEP)
		_skeleton.force_update_all_bone_transforms()
		var start := _bone_body_transforms()
		_animation.pause()
		var momentum: Dictionary[String, Vector3] = {}
		for bone in MOMENTUM_BONES:
			if start.has(bone):
				var speed := (start[bone].origin - before[bone].origin) / MOMENTUM_STEP * MOMENTUM_SHARE
				momentum[bone] = speed.limit_length(5.0)
		_ragdoll.active = true
		_ragdoll.physical_bones_start_simulation()
		_place_bodies(start, carry_velocity, momentum)
		_make_joints()
		_add_collision_exceptions(start)
		if _scale_fix != null:
			_scale_fix.active = true
		_ragdoll_sleep_left = RAGDOLL_SLEEP_SECONDS
		_apply_ragdoll_impulse(from, hit_impulse, hit_zone, blast)
		return
	_animation.speed_scale = 1.0
	_animation.play(_death_clip(from, hit_zone), 0.08)


func _zone_bone(zone: StringName) -> StringName:
	match zone:
		&"head":
			return &"Head"
		&"stomach":
			return &"Spine"
		&"arm", &"limb":
			return &"LeftArm" if randf() < 0.5 else &"RightArm"
		&"leg":
			return &"LeftUpLeg" if randf() < 0.5 else &"RightUpLeg"
	return &"Spine2"


## Ray against the soldier's real body parts, in the pose the skeleton has now.
## Returns {zone, bone, point, distance}, or an empty dictionary when the ray misses them all.
func hitbox_ray(origin: Vector3, direction: Vector3, max_distance: float) -> Dictionary:
	if _skeleton == null:
		return {}
	var best := INF
	var found := {}
	for box: Array in HITBOXES:
		var from_idx := _skeleton.find_bone(box[0] as String)
		var to_idx := _skeleton.find_bone(box[1] as String)
		if from_idx < 0 or to_idx < 0:
			continue
		var a := _skeleton.global_transform * _skeleton.get_bone_global_pose(from_idx).origin
		var b := _skeleton.global_transform * _skeleton.get_bone_global_pose(to_idx).origin
		var t := _ray_capsule(origin, direction, a, b, box[2] as float)
		if t >= 0.0 and t <= max_distance:
			# The head wins over the shoulders and neck it sits in front of.
			var wins: bool = t < best or (box[3] == &"head" and found.get("zone", &"") != &"head" and t < best + 0.14)
			if wins:
				best = minf(t, best)
				found = {"zone": box[3], "bone": box[4], "point": origin + direction * t, "distance": t}
	return found


## Distance along the ray to the capsule from `a` to `b`, or INF.
static func _ray_capsule(origin: Vector3, direction: Vector3, a: Vector3, b: Vector3, radius: float) -> float:
	var ba := b - a
	var oa := origin - a
	var baba := ba.dot(ba)
	var bard := ba.dot(direction)
	var baoa := ba.dot(oa)
	var rdoa := direction.dot(oa)
	var oaoa := oa.dot(oa)
	var quad := baba - bard * bard
	var half := baba * rdoa - baoa * bard
	var c := baba * oaoa - baoa * baoa - radius * radius * baba
	var h := half * half - quad * c
	if quad > 1e-9 and h >= 0.0:
		var t := (-half - sqrt(h)) / quad
		var along := baoa + t * bard
		if t >= 0.0 and along > 0.0 and along < baba:
			return t
	var best := INF
	for centre: Vector3 in [a, b]:
		var oc := origin - centre
		var bb := direction.dot(oc)
		var cc := oc.dot(oc) - radius * radius
		var disc := bb * bb - cc
		if disc >= 0.0:
			var t := -bb - sqrt(disc)
			if t >= 0.0:
				best = minf(best, t)
	return best


## A hit on the head. The helmet comes off on the second one.
func head_hit(count: int, direction: Vector3) -> void:
	if _helmet != null and _helmet.visible:
		var effects := _effects()
		if effects != null:
			effects.headshot_spark(_head_position(), -direction)
		Sfx.play_at(&"hit_helmet", _head_position(), randf_range(0.95, 1.05), -2.0)
		if count >= 2:
			pop_helmet(direction * 6.0)


func _head_position() -> Vector3:
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone("Head")).origin


func _effects() -> Effects:
	var actor := get_parent() as Combatant
	if actor == null or actor.controller == null or not is_inside_tree():
		return null
	return actor.controller.effects


## Cuts the helmet out of the body mesh so it can come off.
func _split_helmet() -> void:
	for view: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var parts: Dictionary = HelmetCutter.split(view.mesh as ArrayMesh, view.skin)
		if parts.is_empty():
			continue
		view.mesh = parts.body
		_helmet_parts = parts
		_helmet = MeshInstance3D.new()
		_helmet.name = "Helmet"
		_helmet.mesh = parts.helmet
		_helmet.skin = view.skin
		view.get_parent().add_child(_helmet)
		_helmet.skeleton = view.skeleton
		return


## The helmet leaves the head as a loose body that bounces on the floor.
func pop_helmet(push: Vector3) -> void:
	if _helmet == null or not _helmet.visible or not is_inside_tree():
		return
	var head := _skeleton.find_bone("Head")
	var xf: Transform3D = _skeleton.global_transform * _skeleton.get_bone_global_pose(head) * (_helmet_parts.bind as Transform3D)
	var scale_fix := xf.basis.get_scale().x
	var centre: Vector3 = _helmet_parts.center
	_helmet.visible = false
	var parent: Node = _effects() if _effects() != null else get_parent()
	var body := RigidBody3D.new()
	body.collision_layer = 8
	body.collision_mask = 1
	body.mass = 0.9
	var material := PhysicsMaterial.new()
	material.bounce = 0.35
	material.friction = 0.7
	body.physics_material_override = material
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = float(_helmet_parts.radius)
	shape.shape = sphere
	body.add_child(shape)
	var view := MeshInstance3D.new()
	view.mesh = _helmet_parts.helmet
	view.position = -centre * scale_fix
	view.scale = Vector3.ONE * scale_fix
	body.add_child(view)
	parent.add_child(body)
	body.global_transform = Transform3D(xf.basis.orthonormalized(), xf * centre)
	var away := push.normalized() if push.length() > 0.1 else -global_basis.z
	body.linear_velocity = away * randf_range(2.5, 4.5) + Vector3.UP * randf_range(2.8, 4.2) + _death_carry * 0.3
	body.angular_velocity = Vector3(randf_range(-14.0, 14.0), randf_range(-14.0, 14.0), randf_range(-14.0, 14.0))
	for i in range(_helmets.size() - 1, -1, -1):
		if not is_instance_valid(_helmets[i]):
			_helmets.remove_at(i)
	_helmets.append(body)
	while _helmets.size() > MAX_HELMETS:
		var old: RigidBody3D = _helmets.pop_front()
		old.queue_free()
	# The timer lives on the helmet, so it goes away with the match.
	var life := Timer.new()
	life.wait_time = 14.0
	life.one_shot = true
	life.autostart = true
	life.timeout.connect(body.queue_free)
	body.add_child(life)


## The authored fall that matches where the bullet came from.
func _death_clip(from: Vector3, hit_zone: StringName) -> String:
	if _crouching:
		return "Death_Crouch"
	var local := global_basis.inverse() * (from - global_position)
	var ahead := -local.z
	var head := hit_zone == &"head"
	if local.x > absf(ahead) * 1.2:
		return "Death_Right"
	if ahead >= 0.0:
		return "Death_FrontHead" if head else "Death_Front"
	return "Death_BackHead" if head else "Death_Back"


## Local velocity: x = right, z = back. `pitch` is the aim angle in radians.
func update_motion(local_velocity: Vector3, pitch: float, crouching: bool, on_floor: bool, delta: float) -> void:
	_flinch = _flinch.lerp(Vector2.ZERO, 1.0 - exp(-9.0 * delta))
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-18.0 * delta))
	if _dead:
		_ik.weight = move_toward(_ik.weight, 0.0, delta * 7.0)
		_bleed(delta)
		if _blood_pool_delay > 0.0:
			_blood_pool_delay -= delta
			if _blood_pool_delay <= 0.0:
				_spawn_ragdoll_blood_pool()
				if _pools_left > 0:
					_pools_left -= 1
					_blood_pool_delay = 1.1
		if _ragdoll_sleep_left > 0.0:
			_ragdoll_sleep_left -= delta
			if _ragdoll_sleep_left <= 0.0:
				_set_ragdoll_sleeping(true)
		return
	_reload_left = maxf(_reload_left - delta, 0.0)
	_pitch = pitch
	_crouching = crouching
	var speed := Vector2(local_velocity.x, local_velocity.z).length()
	var clip := "Idle"
	var rate := 1.0
	if not on_floor:
		clip = "Jump"
	elif speed <= STILL_BELOW:
		clip = "Crouch_Idle" if crouching else "Idle"
	else:
		_direction = _pick_direction(local_velocity, _direction)
		var key := DIRECTIONS[_direction]
		if crouching:
			clip = "Crouch_" + key
		elif speed > SPRINT_FROM:
			clip = "Sprint_" + key
		elif speed > RUN_FROM:
			clip = "Run_" + key
		else:
			clip = "Walk_" + key
		rate = speed / maxf(float(_clip_speeds.get(clip, 1.0)), 0.1)
	if _animation.current_animation != clip:
		_animation.play(clip)
	_animation.speed_scale = clampf(rate, 0.6, 1.2)
	# The legs follow the clip for the direction, so the body always faces the aim.
	_model.rotation.y = PI
	_ik.aim_pitch = pitch
	_ik.twist = 0.0
	_ik.flinch = _flinch


## Local velocity has x = right, z = back. A little hysteresis keeps the clip from flickering at a border.
static func _pick_direction(local_velocity: Vector3, current: int) -> int:
	var sector := atan2(local_velocity.x, -local_velocity.z) / (PI / 4.0)
	var best := posmod(roundi(sector), 8)
	var off := absf(wrapf(sector - float(current), -4.0, 4.0))
	return current if off < 0.62 else best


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
			var toss := _death_carry * 0.5 - global_basis.z * 1.4 + Vector3(randf_range(-0.7, 0.7), 1.6, randf_range(-0.7, 0.7))
			var tumble := Vector3(randf_range(-4.0, 4.0), randf_range(-3.0, 3.0), randf_range(-4.0, 4.0))
			combatant.controller.spawn_dropped_weapon(combatant.weapon(), start, toss, true, tumble)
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

	# [bone_name, child_target_bone, radius, length, mass]
	var specs: Array = [
		["Hips", "Spine", 0.13, 0.14, 14.0],
		["Spine", "Spine1", 0.12, 0.13, 8.0],
		["Spine1", "Spine2", 0.12, 0.14, 8.0],
		["Spine2", "Neck", 0.13, 0.18, 10.0],
		["Head", "HeadTop_End", 0.10, 0.20, 4.5],
		["LeftUpLeg", "LeftLeg", 0.075, 0.38, 7.5],
		["LeftLeg", "LeftFoot", 0.055, 0.38, 4.0],
		["LeftFoot", "LeftToeBase", 0.04, 0.12, 1.5],
		["RightUpLeg", "RightLeg", 0.075, 0.38, 7.5],
		["RightLeg", "RightFoot", 0.055, 0.38, 4.0],
		["RightFoot", "RightToeBase", 0.04, 0.12, 1.5],
		["LeftArm", "LeftForeArm", 0.052, 0.24, 3.0],
		["LeftForeArm", "LeftHand", 0.044, 0.22, 2.0],
		["RightArm", "RightForeArm", 0.052, 0.24, 3.0],
		["RightForeArm", "RightHand", 0.044, 0.22, 2.0],
	]

	var sim_bones: Dictionary[int, PhysicalBone3D] = {}
	for spec: Array in specs:
		var bone_name: String = spec[0]
		var child_name: String = spec[1]
		var bone_idx := _skeleton.find_bone(bone_name)
		if bone_idx < 0:
			continue
		var pb := PhysicalBone3D.new()
		pb.name = "PB_" + bone_name
		pb.bone_name = bone_name
		pb.collision_layer = 8  # layer 4: ragdoll
		pb.collision_mask = 1 | 8   # world and other ragdoll bodies
		pb.mass = spec[4]
		# Same gravity as the living, otherwise bodies drift down like balloons.
		pb.gravity_scale = Combatant.GRAVITY / 9.8
		pb.linear_damp = 0.1
		pb.angular_damp = 1.5
		pb.bounce = 0.0
		pb.friction = 0.9
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE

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
		sim_bones[bone_idx] = pb

	_setup_joint_specs()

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


## Rest position of a bone in rig space, in metres. The character faces -Z.
func _rest_in_rig(bone_name: String) -> Transform3D:
	var rest := global_transform.affine_inverse() * _skeleton.global_transform \
			* _skeleton.get_bone_global_rest(_skeleton.find_bone(bone_name))
	return rest.orthonormalized()


## PhysicalBone3D's own joints sit in the middle of the capsule, so limbs fold up
## like an accordion. These sit on the real pivots with limits a body can reach.
func _setup_joint_specs() -> void:
	_add_cone("Hips", "Spine", "Spine", "Spine1", 0.0, 16.0, 10.0)
	_add_cone("Spine", "Spine1", "Spine1", "Spine2", 0.0, 16.0, 10.0)
	_add_cone("Spine1", "Spine2", "Spine2", "Neck", 0.0, 16.0, 10.0)
	_add_cone("Spine2", "Head", "Neck", "Head", 0.0, 38.0, 35.0)
	for side: String in ["Left", "Right"]:
		_add_cone("Spine2", side + "Arm", side + "Arm", side + "ForeArm", 35.0, 75.0, 40.0)
		_add_hinge(side + "Arm", side + "ForeArm", side + "Hand", Vector3.FORWARD, 135.0)
		_add_cone("Hips", side + "UpLeg", side + "UpLeg", side + "Leg", 35.0, 50.0, 20.0)
		_add_hinge(side + "UpLeg", side + "Leg", side + "Foot", Vector3.BACK, 135.0)
		_add_cone(side + "Leg", side + "Foot", side + "Foot", side + "ToeBase", 0.0, 25.0, 10.0)


## `raise` tips the middle of the cone forward from the rest pose, in degrees.
func _add_cone(parent: String, child: String, pivot: String, towards: String, raise: float, swing: float, twist: float) -> void:
	if not (_physical_bones.has(parent) and _physical_bones.has(child)):
		return
	var at := _rest_in_rig(pivot).origin
	var along := (_rest_in_rig(towards).origin - at).normalized()
	var side := Vector3.RIGHT.slide(along).normalized()
	# Godot's cone twists around X.
	var frame := Basis(along, side, along.cross(side))
	_add_joint(parent, child, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(raise)) * frame, at), Transform3D(frame, at),
			{"swing": deg_to_rad(swing), "twist": deg_to_rad(twist)})


## `bends_to` is where the far end moves when the joint flexes.
func _add_hinge(parent: String, child: String, towards: String, bends_to: Vector3, flex: float) -> void:
	if not (_physical_bones.has(parent) and _physical_bones.has(child)):
		return
	var at := _rest_in_rig(child).origin
	var along := (at - _rest_in_rig(parent).origin).normalized()
	var axis := along.cross(bends_to).normalized()
	var start := Basis(along, axis.cross(along), axis)
	var lower := (_rest_in_rig(towards).origin - at).slide(axis).normalized()
	var end := Basis(lower, axis.cross(lower), axis)
	_add_joint(parent, child, Transform3D(start, at), Transform3D(end, at), {"flex": deg_to_rad(flex)})


func _add_joint(parent: String, child: String, parent_frame: Transform3D, child_frame: Transform3D, limits: Dictionary) -> void:
	var body_a := _rest_in_rig(parent) * _physical_bones[parent].body_offset
	var body_b := _rest_in_rig(child) * _physical_bones[child].body_offset
	var spec := {
		"a": _physical_bones[parent].get_rid(), "b": _physical_bones[child].get_rid(),
		"frame_a": body_a.affine_inverse() * parent_frame, "frame_b": body_b.affine_inverse() * child_frame,
		"parent": parent, "child": child,
	}
	spec.merge(limits)
	_joint_specs.append(spec)


func _make_joints() -> void:
	_free_joints()
	for spec: Dictionary in _joint_specs:
		var joint := PhysicsServer3D.joint_create()
		_joints.append(joint)
		if spec.has("flex"):
			PhysicsServer3D.joint_make_hinge(joint, spec.a, spec.frame_a, spec.b, spec.frame_b)
			PhysicsServer3D.hinge_joint_set_flag(joint, PhysicsServer3D.HINGE_JOINT_FLAG_USE_LIMIT, true)
			PhysicsServer3D.hinge_joint_set_param(joint, PhysicsServer3D.HINGE_JOINT_LIMIT_LOWER, -float(spec.flex))
			PhysicsServer3D.hinge_joint_set_param(joint, PhysicsServer3D.HINGE_JOINT_LIMIT_UPPER, 0.03)
		else:
			PhysicsServer3D.joint_make_cone_twist(joint, spec.a, spec.frame_a, spec.b, spec.frame_b)
			PhysicsServer3D.cone_twist_joint_set_param(joint, PhysicsServer3D.CONE_TWIST_JOINT_SWING_SPAN, spec.swing)
			PhysicsServer3D.cone_twist_joint_set_param(joint, PhysicsServer3D.CONE_TWIST_JOINT_TWIST_SPAN, spec.twist)
		PhysicsServer3D.joint_disable_collisions_between_bodies(joint, true)


func _free_joints() -> void:
	for joint in _joints:
		PhysicsServer3D.free_rid(joint)
	_joints.clear()
	for pair: Array in _exceptions:
		PhysicsServer3D.body_remove_collision_exception(pair[0], pair[1])
	_exceptions.clear()
	_excepted.clear()


## Limbs must not pass through each other, but the pairs that already overlap in the pose
## the soldier dies in (shoulder against chest, thigh against hips) would push apart
## violently. Those pairs never collide; every other pair does.
func _add_collision_exceptions(start: Dictionary[String, Transform3D]) -> void:
	var names: Array = _physical_bones.keys()
	for i in names.size():
		for j in range(i + 1, names.size()):
			var a: String = names[i]
			var b: String = names[j]
			var ends_a := _capsule_ends(a, start[a])
			var ends_b := _capsule_ends(b, start[b])
			var gap := _segment_distance(ends_a[0], ends_a[1], ends_b[0], ends_b[1]) - _capsule_radius(a) - _capsule_radius(b)
			if gap < 0.02:
				PhysicsServer3D.body_add_collision_exception(_physical_bones[a].get_rid(), _physical_bones[b].get_rid())
				_exceptions.append([_physical_bones[a].get_rid(), _physical_bones[b].get_rid()])
				_excepted[_pair_key(a, b)] = true


func _pair_key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


func _capsule_radius(bone: String) -> float:
	return ((_physical_bones[bone].get_child(0) as CollisionShape3D).shape as CapsuleShape3D).radius


## End points of the capsule's core line for a body placed at `body`.
func _capsule_ends(bone: String, body: Transform3D) -> Array[Vector3]:
	var capsule := (_physical_bones[bone].get_child(0) as CollisionShape3D).shape as CapsuleShape3D
	var half := maxf(capsule.height * 0.5 - capsule.radius, 0.0)
	var axis := body.basis.y.normalized() * half
	return [body.origin - axis, body.origin + axis]


static func _segment_distance(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> float:
	var d1 := q1 - p1
	var d2 := q2 - p2
	var r := p1 - p2
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var s := 0.0
	var t := 0.0
	if a <= 1e-9 and e <= 1e-9:
		return r.length()
	if a <= 1e-9:
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if e <= 1e-9:
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var b := d1.dot(d2)
			var denom := a * e - b * b
			s = clampf((b * f - c * e) / denom, 0.0, 1.0) if denom > 1e-9 else 0.0
			t = (b * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((b - c) / a, 0.0, 1.0)
	return (p1 + d1 * s).distance_to(p2 + d2 * t)


## Where every ragdoll body belongs for the pose the skeleton has right now.
func _bone_body_transforms() -> Dictionary[String, Transform3D]:
	var out: Dictionary[String, Transform3D] = {}
	for bone: String in _physical_bones:
		var pose := _skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone(bone))
		out[bone] = pose.orthonormalized() * _physical_bones[bone].body_offset
	return out


func _place_bodies(start: Dictionary[String, Transform3D], carry_velocity: Vector3, momentum: Dictionary[String, Vector3] = {}) -> void:
	var carry := Vector3(carry_velocity.x, clampf(carry_velocity.y, -6.0, RAGDOLL_MAX_RISE), carry_velocity.z)
	carry = Vector3(carry.x * RAGDOLL_CARRY, carry.y, carry.z * RAGDOLL_CARRY).limit_length(RAGDOLL_MAX_CARRY)
	# The gun hold can pull a shoulder off its socket. Close the gaps first, or the
	# joints snap shut and throw the body. Specs are ordered parent first.
	for spec: Dictionary in _joint_specs:
		var socket := start[spec.parent as String] * (spec.frame_a as Transform3D)
		var ball := start[spec.child as String] * (spec.frame_b as Transform3D)
		start[spec.child as String].origin += socket.origin - ball.origin
	for bone: String in start:
		var pb := _physical_bones[bone]
		pb.global_transform = start[bone]
		var body := pb.get_rid()
		PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, start[bone])
		PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, carry + momentum.get(bone, Vector3.ZERO))
		PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_SLEEPING, false)


## The bullet jerks the part it hit and spins it by where it landed; the legs give way under
## the rest. A blast throws the whole body. `hit_impulse` already carries the weapon's power.
func _apply_ragdoll_impulse(from: Vector3, hit_impulse: Vector3, hit_zone: StringName, blast := false) -> void:
	var push := hit_impulse
	if push.length_squared() < 0.01:
		push = global_position - from
		push.y = 0.0
		push = push.normalized() * 8.0
	push.y = clampf(push.y, -4.0, 12.0 if blast else 2.0)
	push = push.limit_length(RAGDOLL_MAX_BLAST if blast else RAGDOLL_MAX_IMPULSE)
	_max_rise = BLAST_MAX_RISE if blast else RAGDOLL_MAX_RISE * 2.0
	var flat := Vector3(push.x, 0.0, push.z)
	flat = flat.normalized() if flat.length_squared() > 0.0001 else Vector3.ZERO
	# Spinning about this axis tips the top of a body part along the push.
	var tip_axis := Vector3.UP.cross(flat)
	var spins: Dictionary[String, Vector3] = {}
	var target := String(_wound_bone)
	if blast:
		var kick := push.length() / BLAST_MASS
		var along := push.normalized()
		for bone: String in _physical_bones:
			var pb := _physical_bones[bone]
			pb.apply_central_impulse(along * kick * pb.mass * randf_range(0.9, 1.1))
		var tumble := tip_axis * kick * 1.3 + Vector3.UP * randf_range(-1.0, 1.0) * kick * 0.5
		spins["Hips"] = tumble
		spins["Spine2"] = tumble * 0.8
		if _physical_bones.has(target):
			_physical_bones[target].apply_central_impulse(push * 0.3)
	else:
		var response: Array = ZONE_RESPONSE.get(hit_zone, ZONE_RESPONSE[&"chest"])
		var power := clampf(push.length() / RAGDOLL_MAX_IMPULSE, 0.25, 1.0)
		if _physical_bones.has(target):
			_physical_bones[target].apply_central_impulse(push * float(response[0]))
			spins[target] = tip_axis * float(response[2]) * power
		if _physical_bones.has("Spine2"):
			if target != "Spine2":
				_physical_bones["Spine2"].apply_central_impulse(push * float(response[1]))
			# A hit off the body's centre line turns the torso, like a shove on one shoulder.
			var lever := _wound_point() - _physical_bones["Spine2"].global_position
			var turn := clampf(lever.limit_length(0.4).cross(flat).y / 0.15, -1.0, 1.0)
			var torso := tip_axis * float(response[3]) + Vector3.UP * turn * float(response[4])
			var prior: Vector3 = spins.get("Spine2", Vector3.ZERO)
			spins["Spine2"] = prior + torso * power
	for bone: String in spins:
		if _physical_bones.has(bone):
			var body := _physical_bones[bone].get_rid()
			var spin: Vector3 = PhysicsServer3D.body_get_state(body, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY)
			spin = (spin + spins[bone]).limit_length(RAGDOLL_MAX_SPIN)
			PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, spin)
	# The knees give way, which drops the body instead of leaving it to topple stiffly.
	var buckle := -global_basis.z.normalized()
	for side: String in ["Left", "Right"]:
		if _physical_bones.has(side + "Leg"):
			_physical_bones[side + "UpLeg"].apply_central_impulse(buckle * randf_range(1.5, 4.0))
			_physical_bones[side + "Leg"].apply_central_impulse(-buckle * randf_range(0.5, 2.5))


## World point the killing hit landed on, or the wounded body when the actor does not know it.
func _wound_point() -> Vector3:
	var actor := get_parent() as Combatant
	if actor != null:
		return actor.to_global(actor._wound_local)
	var target := String(_wound_bone)
	return _physical_bones[target].global_position if _physical_bones.has(target) else global_position


func _physics_process(_delta: float) -> void:
	if not _dead or _ragdoll_sleep_left <= 0.0:
		return
	for pb: PhysicalBone3D in _physical_bones.values():
		var body := pb.get_rid()
		var v: Vector3 = PhysicsServer3D.body_get_state(body, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
		var limited := Vector3(v.x, minf(v.y, _max_rise), v.z).limit_length(RAGDOLL_MAX_SPEED)
		if not limited.is_equal_approx(v):
			PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, limited)
		var w: Vector3 = PhysicsServer3D.body_get_state(body, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY)
		if w.length_squared() > RAGDOLL_SPIN_LIMIT * RAGDOLL_SPIN_LIMIT:
			PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, w.limit_length(RAGDOLL_SPIN_LIMIT))


func _set_ragdoll_sleeping(value: bool) -> void:
	for pb: PhysicalBone3D in _physical_bones.values():
		PhysicsServer3D.body_set_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING, value)


## Pulses of blood from the wound for the first seconds after death, weaker as time passes.
func _bleed(delta: float) -> void:
	if _bleed_left <= 0.0 or not _physical_bones.has(String(_wound_bone)):
		return
	_bleed_left -= delta
	_pulse_wait -= delta
	if _pulse_wait > 0.0:
		return
	_pulse_wait = PULSE_EVERY + (1.0 - _bleed_left / BLEED_SECONDS) * 0.12
	var effects := _effects()
	if effects == null:
		return
	var at: Vector3 = (_physical_bones[String(_wound_bone)] as PhysicalBone3D).global_position
	var spray := (Vector3.UP * 1.1 + _wound_push * 0.6 + Vector3(randf_range(-0.5, 0.5), 0.0, randf_range(-0.5, 0.5))).normalized()
	effects.blood_spurt(at, spray, _wound_head and _bleed_left > BLEED_SECONDS * 0.5)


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
		combatant.controller.effects.blood_pool(hit.position as Vector3, hit.normal as Vector3, 0.9 * _pool_scale, 1.3 * _pool_scale)
