extends SceneTree
## Rebuilds assets/characters/soldier_anims.res from Mixamo "Pro Rifle Pack" FBX files.
##   godot --headless --path . --script tools/build_anims.gd -- /path/to/folder/with/fbx
## Only the bones the third-person rig animates get tracks. The arms hold the gun through ArmIK.
## Rotations keep the bone direction of the source clip (the soldier rests in a different pose
## than the Mixamo bot) and only the twist around the bone is taken from the rest pose.

const OUT := "res://assets/characters/soldier_anims.res"
const SOLDIER := "res://assets/characters/soldier.glb"
const SOLDIER_SKELETON := "Sketchfab_model/root/GLTF_SceneRootNode/Armature_100/GLTF_created_0/Skeleton3D"
const STEP := 1.0 / 30.0
## Parents first. Hips is the only bone with a position track.
const BONES: Array[String] = [
	"Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
	"LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
	"RightShoulder", "RightArm", "RightForeArm", "RightHand",
	"LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot",
]
const DIRECTIONS := {
	"F": "forward", "FR": "forward right", "R": "right", "BR": "backward right",
	"B": "backward", "BL": "backward left", "L": "left", "FL": "forward left",
}
const LOOP := 0
const ONCE := 1

var _soldier: Skeleton3D
var _soldier_to_root := Transform3D.IDENTITY
var _speeds := {}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("usage: -- <folder with the Pro Rifle Pack fbx files>")
		quit(1)
		return
	var folder := args[0]
	var scene := (load(SOLDIER) as PackedScene).instantiate()
	_soldier = scene.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_soldier_to_root = _to_root(_soldier)
	var clips := {
		"Idle": ["idle aiming", LOOP],
		"Crouch_Idle": ["idle crouching aiming", LOOP],
		"Jump": ["jump loop", LOOP],
		"Death_Front": ["death from the front", ONCE],
		"Death_FrontHead": ["death from front headshot", ONCE],
		"Death_Back": ["death from the back", ONCE],
		"Death_BackHead": ["death from back headshot", ONCE],
		"Death_Right": ["death from right", ONCE],
		"Death_Crouch": ["death crouching headshot front", ONCE],
	}
	for key: String in DIRECTIONS:
		clips["Walk_" + key] = ["walk " + DIRECTIONS[key], LOOP]
		clips["Run_" + key] = ["zz_rifle_run" if key == "F" else "run " + DIRECTIONS[key], LOOP]
		clips["Sprint_" + key] = ["sprint " + DIRECTIONS[key], LOOP]
		clips["Crouch_" + key] = ["walk crouching " + DIRECTIONS[key], LOOP]
	var library := AnimationLibrary.new()
	var failed := 0
	for clip_name: String in clips:
		var spec: Array = clips[clip_name]
		var path := "%s/%s.fbx" % [folder, spec[0]]
		var built := _convert(path, spec[1] == LOOP, clip_name)
		if built == null:
			failed += 1
			continue
		library.add_animation(clip_name, built)
	library.set_meta("speeds", _speeds)
	print("clips: %d, failed: %d" % [library.get_animation_list().size(), failed])
	if failed == 0:
		print("saved: ", ResourceSaver.save(library, OUT) == OK)
	scene.free()
	quit(failed)


func _to_root(node: Node3D) -> Transform3D:
	var out := Transform3D.IDENTITY
	var cur: Node = node
	while cur is Node3D:
		out = (cur as Node3D).transform * out
		cur = cur.get_parent()
	return out


func _bone_name(raw: String) -> String:
	var at := raw.rfind("mixamorig")
	return raw.substr(at + 10) if at >= 0 else raw


func _global_rest(skeleton: Skeleton3D, bone: int) -> Transform3D:
	return skeleton.get_bone_global_rest(bone)


func _twist_about_y(q: Quaternion) -> Quaternion:
	var twist := Quaternion(0.0, q.y, 0.0, q.w)
	return twist.normalized() if twist.length_squared() > 1e-8 else Quaternion.IDENTITY


func _convert(path: String, loops: bool, clip_name: String) -> Animation:
	var document := FBXDocument.new()
	var state := FBXState.new()
	if document.append_from_file(path, state) != OK:
		push_error("cannot read " + path)
		return null
	var scene := document.generate_scene(state)
	var source := scene.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var player := scene.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var clip: Animation = null
	for n in player.get_animation_list():
		var candidate := player.get_animation(n)
		if n != "RESET" and (clip == null or candidate.length > clip.length or candidate.get_track_count() > clip.get_track_count()):
			if candidate.get_track_count() > 40 and (clip == null or candidate.length < 100.0):
				clip = candidate if clip == null or candidate.get_track_count() >= clip.get_track_count() else clip
	if clip == null:
		push_error("no animation in " + path)
		return null
	# Prefer the take that has more than a single key.
	for n in player.get_animation_list():
		var candidate := player.get_animation(n)
		if candidate.get_track_count() > 40 and candidate.track_get_key_count(1) > 2:
			clip = candidate
	var source_to_root := _to_root(source)
	var rot_track := {}
	var pos_track := {}
	for i in clip.get_track_count():
		var bone := _bone_name(String(clip.track_get_path(i)).get_slice(":", 1))
		if clip.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			rot_track[bone] = i
		elif clip.track_get_type(i) == Animation.TYPE_POSITION_3D:
			pos_track[bone] = i

	var source_index := {}
	for i in source.get_bone_count():
		source_index[_bone_name(source.get_bone_name(i))] = i

	# Twist between the two rest poses, per bone, in world space.
	var twist := {}
	for bone in BONES:
		var rs := (source_to_root.basis * _global_rest(source, source_index[bone]).basis).orthonormalized()
		var rt := (_soldier_to_root.basis * _global_rest(_soldier, _soldier.find_bone(bone)).basis).orthonormalized()
		twist[bone] = _twist_about_y((rs.inverse() * rt).get_rotation_quaternion())
	var hips_s := source_to_root * _global_rest(source, source_index["Hips"])
	var hips_t := _soldier_to_root * _global_rest(_soldier, _soldier.find_bone("Hips"))
	var height_ratio := hips_t.origin.y / hips_s.origin.y
	var root_t := _global_rest(_soldier, _soldier.get_bone_parent(_soldier.find_bone("Hips")))

	var out := Animation.new()
	out.length = clip.length
	out.loop_mode = Animation.LOOP_LINEAR if loops else Animation.LOOP_NONE
	var tracks := {}
	for bone in BONES:
		var t := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(t, NodePath("%s:%s" % [SOLDIER_SKELETON, bone]))
		tracks[bone] = t
	var hips_track := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(hips_track, NodePath("%s:Hips" % SOLDIER_SKELETON))

	var times: Array[float] = []
	var at := 0.0
	while at < clip.length - 0.0001:
		times.append(at)
		at += STEP
	times.append(clip.length)

	var start_xz := Vector2.ZERO
	var end_xz := Vector2.ZERO
	var hips_world: Array[Vector3] = []
	for time in times:
		var world := {}
		for bone in BONES:
			world[bone] = Basis.IDENTITY
		# Source world orientation of each animated bone.
		var source_global := {}
		for i in source.get_bone_count():
			var name := _bone_name(source.get_bone_name(i))
			var rest := source.get_bone_rest(i)
			var rotation := rest.basis.get_rotation_quaternion()
			var origin := rest.origin
			if rot_track.has(name):
				rotation = clip.rotation_track_interpolate(rot_track[name], time)
			if pos_track.has(name):
				origin = clip.position_track_interpolate(pos_track[name], time)
			var local := Transform3D(Basis(rotation), origin)
			var parent := source.get_bone_parent(i)
			source_global[i] = (source_global[parent] * local) if parent >= 0 else local
		var target_world := {}
		for bone in BONES:
			var g: Transform3D = source_global[source_index[bone]]
			var basis := (source_to_root.basis * g.basis).orthonormalized() * Basis(twist[bone] as Quaternion)
			target_world[bone] = basis
		# Local rotations from the wanted world orientations.
		var soldier_root_basis := (_soldier_to_root.basis * root_t.basis).orthonormalized()
		for bone in BONES:
			var parent_name := _bone_name(_soldier.get_bone_name(_soldier.get_bone_parent(_soldier.find_bone(bone))))
			var parent_basis: Basis = soldier_root_basis if bone == "Hips" else target_world[parent_name]
			var local_basis := parent_basis.inverse() * (target_world[bone] as Basis)
			out.rotation_track_insert_key(tracks[bone], time, local_basis.get_rotation_quaternion())
		var g_hips: Transform3D = source_global[source_index["Hips"]]
		hips_world.append((source_to_root * g_hips).origin * height_ratio)
	# Root motion: keep the height and the bob, drop the travel of loops.
	var first := hips_world[0]
	var last := hips_world[hips_world.size() - 1]
	start_xz = Vector2(first.x, first.z)
	end_xz = Vector2(last.x, last.z)
	var drift := end_xz - start_xz
	_speeds[clip_name] = drift.length() / clip.length
	for k in times.size():
		var p := hips_world[k]
		var xz := Vector2(p.x, p.z) - start_xz
		if loops:
			xz -= drift * (times[k] / clip.length)
		var world_pos := Vector3(hips_t.origin.x + xz.x, p.y, hips_t.origin.z + xz.y)
		var local_pos := root_t.affine_inverse() * (_soldier_to_root.affine_inverse() * world_pos)
		out.position_track_insert_key(hips_track, times[k], local_pos)
	scene.free()
	print("%-16s %5.2fs speed %.2f m/s hips y %.2f..%.2f" % [clip_name, clip.length, _speeds[clip_name] , _min_y(hips_world), _max_y(hips_world)])
	return out


func _min_y(points: Array[Vector3]) -> float:
	var low := INF
	for p in points:
		low = minf(low, p.y)
	return low


func _max_y(points: Array[Vector3]) -> float:
	var high := -INF
	for p in points:
		high = maxf(high, p.y)
	return high
