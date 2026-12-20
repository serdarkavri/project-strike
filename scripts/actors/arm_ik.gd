class_name ArmIK
extends SkeletonModifier3D
## Puts both hands of a Mixamo-style skeleton on a gun and bends the spine so
## the upper body aims while the legs run in another direction.

const HANDS := preload("res://assets/characters/hand_motion.res")
const SUPPORT_POINT := Vector3(0.0, 0.082, -0.282)
const MAGAZINE_POINT := Vector3(0.0, -0.025, -0.157)

## Wrist targets in world space, in the arms rig's bone axes.
var right_hand := Transform3D.IDENTITY
var left_hand := Transform3D.IDENTITY
var weight := 1.0
## World-space spine corrections, in radians.
var aim_pitch := 0.0
var twist := 0.0
var flinch := Vector2.ZERO
## Called after the spine is bent and before the arms are solved, so the owner
## can place the gun relative to the shoulders.
var place_gun := Callable()
## First-person arms keep the elbow direction of their authored rest pose.
var elbows_from_pose := false

var _skeleton: Skeleton3D
var _sides: Array[Dictionary] = []
var _spine: Array[int] = []


func setup(skeleton: Skeleton3D, wrist_fix: Dictionary = {}) -> void:
	_skeleton = skeleton
	for bone: String in ["Spine", "Spine1", "Spine2"]:
		if skeleton.find_bone(bone) >= 0:
			_spine.append(skeleton.find_bone(bone))
	for side: String in ["Right", "Left"]:
		_sides.append({
			"upper": skeleton.find_bone(side + "Arm"),
			"lower": skeleton.find_bone(side + "ForeArm"),
			"hand": skeleton.find_bone(side + "Hand"),
			"fix": wrist_fix.get(side[0], Basis.IDENTITY),
			"outward": 1.0 if side == "Right" else -1.0,
		})


func set_fingers(pose: Dictionary) -> void:
	for bone: String in pose:
		_skeleton.set_bone_pose_rotation(_skeleton.find_bone(bone), pose[bone])


func _process_modification_with_delta(_delta: float) -> void:
	apply()


## Also called directly for the first-person arms, which play no animation.
func apply() -> void:
	if _skeleton == null or weight <= 0.0:
		return
	_bend_spine()
	if place_gun.is_valid():
		place_gun.call()
	_solve(_sides[0], right_hand)
	_solve(_sides[1], left_hand)


func shoulder_position() -> Vector3:
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(_sides[0].upper).origin


## Largest distance between a wrist and its target, for tests.
func error() -> float:
	var worst := 0.0
	for pair: Array in [[_sides[0], right_hand], [_sides[1], left_hand]]:
		var at := _skeleton.global_transform * _skeleton.get_bone_global_pose(pair[0].hand).origin
		worst = maxf(worst, at.distance_to((pair[1] as Transform3D).origin))
	return worst


func _bend_spine() -> void:
	if is_zero_approx(aim_pitch) and is_zero_approx(twist) and flinch.is_zero_approx():
		return
	var to_local := _skeleton.global_transform.basis.orthonormalized().inverse()
	var owner_basis := (_skeleton.owner as Node3D).get_parent_node_3d().global_basis.orthonormalized()
	var up := (to_local * Vector3.UP).normalized()
	var right := (to_local * owner_basis.x).normalized()
	var ahead := (to_local * -owner_basis.z).normalized()
	var share := weight / _spine.size()
	var turn := Quaternion(up, twist * share) * Quaternion(right, (aim_pitch * 0.7 + flinch.x) * share) \
			* Quaternion(ahead, flinch.y * share)
	for bone in _spine:
		var pose := _skeleton.get_bone_global_pose(bone)
		pose.basis = Basis(turn) * pose.basis
		_skeleton.set_bone_global_pose(bone, pose)


func _solve(side: Dictionary, target_world: Transform3D) -> void:
	var to_local := _skeleton.global_transform.affine_inverse()
	var turn := to_local.basis.orthonormalized()
	var target := to_local * target_world.origin
	var upper := _skeleton.get_bone_global_pose(side.upper)
	var lower := _skeleton.get_bone_global_pose(side.lower)
	var hand := _skeleton.get_bone_global_pose(side.hand)
	target = hand.origin.lerp(target, weight)
	var l1 := upper.origin.distance_to(lower.origin)
	var l2 := lower.origin.distance_to(hand.origin)
	var old_elbow := lower.origin
	var offset := target - upper.origin
	var reach := (l1 + l2) * 0.985
	if offset.length() > reach:
		# Let the shoulder follow instead of letting go of the gun.
		var shift := offset.normalized() * (offset.length() - reach)
		upper.origin += shift
		old_elbow += shift
		offset = target - upper.origin
	var distance := maxf(offset.length(), absf(l1 - l2) * 1.05)
	var direction := offset.normalized()
	var pole := old_elbow - upper.origin
	if not elbows_from_pose:
		var frame := (_skeleton.owner as Node3D).get_parent_node_3d().global_basis.orthonormalized()
		pole = turn * (frame * Vector3(0.55 * side.outward, -1.0, 0.25))
	pole = pole - direction * pole.dot(direction)
	if pole.length_squared() < 1e-6:
		pole = Vector3(0.55 * side.outward, -1.0, 0.25)
		pole = pole - direction * pole.dot(direction)
	pole = pole.normalized()
	var cosine := clampf((l1 * l1 + distance * distance - l2 * l2) / (2.0 * l1 * distance), -1.0, 1.0)
	var elbow := upper.origin + direction * l1 * cosine + pole * l1 * sqrt(1.0 - cosine * cosine)
	upper.basis = (Basis(Quaternion((old_elbow - upper.origin).normalized(), (elbow - upper.origin).normalized())) * upper.basis).orthonormalized()
	_skeleton.set_bone_global_pose(side.upper, upper)
	lower = _skeleton.get_bone_global_pose(side.lower)
	var wrist := _skeleton.get_bone_global_pose(side.hand).origin
	lower.basis = (Basis(Quaternion((wrist - lower.origin).normalized(), (target - lower.origin).normalized())) * lower.basis).orthonormalized()
	_skeleton.set_bone_global_pose(side.lower, lower)
	var final := _skeleton.get_bone_global_pose(side.hand)
	var wanted := (turn * target_world.basis.orthonormalized()) * (side.fix as Basis)
	final.basis = final.basis.orthonormalized().slerp(wanted.orthonormalized(), weight).orthonormalized()
	_skeleton.set_bone_global_pose(side.hand, final)


## Wrists for a gun held normally, in the gun's local space.
static func grip_pose(gun: WeaponModel) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(gun.data.grip_tilt)), Vector3.ZERO) * HANDS.right_hand


static func support_pose(gun: WeaponModel) -> Transform3D:
	if gun.data.is_pistol():
		return HANDS.left_on_grip.translated(Vector3(0.004, -0.022, -0.024))
	return (HANDS.clips.reload.left[0] as Transform3D).translated(gun.support_point - SUPPORT_POINT)


static func magazine_pose(gun: WeaponModel) -> Transform3D:
	return (HANDS.clips.reload.left[63] as Transform3D).translated(gun.magazine_point - MAGAZINE_POINT)
