extends Node
## Headless checks for models, hand placement, attachments, ragdoll, sound and cleanup.
## godot --headless --path . --fixed-fps 60 res://tests/asset_test.tscn

var _failures := 0


func _ready() -> void:
	Game.save_enabled = false
	Settings.save_enabled = false
	Settings.reset_defaults()
	seed(7)
	await _test_soldier()
	await _test_view_model()
	_test_attachments()
	_test_sounds()
	await _test_front_end()
	await _test_cleanup()
	print("RESULT: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(1 if _failures else 0)


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["ok  " if condition else "FAIL", text])
	if not condition:
		_failures += 1


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _test_soldier() -> void:
	print("soldier")
	var parent := Node3D.new()
	add_child(parent)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var floor_col := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(30, 1, 30)
	floor_col.shape = floor_box
	floor_body.add_child(floor_col)
	floor_body.position = Vector3(0, -0.5, 0)
	parent.add_child(floor_body)
	var holder := Node3D.new()
	parent.add_child(holder)
	var rig := SoldierRig.new()
	holder.add_child(rig)
	for data in Game.WEAPONS:
		rig.set_weapon(data)
		var worst := 0.0
		for motion: Array in [[Vector3.ZERO, false], [Vector3(0, 0, -4), false], [Vector3(4, 0, 0), false], [Vector3.ZERO, true]]:
			for i in 12:
				rig.update_motion(motion[0], 0.2, motion[1], true, 1.0 / 60.0)
				await get_tree().process_frame
			rig._ik.apply()
			worst = maxf(worst, rig._ik.error())
		_check(worst < 0.03, "%s: both hands on the gun (off by %.1f cm)" % [data.id, worst * 100.0])
	_check(rig._ragdoll != null and rig._physical_bones.size() >= 10, "CS2 physical bone ragdoll built (%d bones)" % rig._physical_bones.size())
	# Mixamo rifle pack clips: eight directions for every gait, plus the authored falls.
	var clips := SoldierRig.ANIMATIONS
	var missing: Array[String] = []
	for gait: String in ["Walk_", "Run_", "Sprint_", "Crouch_"]:
		for key: String in SoldierRig.DIRECTIONS:
			if not clips.has_animation(gait + key):
				missing.append(gait + key)
	for name: String in ["Idle", "Crouch_Idle", "Jump", "Death_Front", "Death_FrontHead", "Death_Back", "Death_BackHead", "Death_Right", "Death_Crouch"]:
		if not clips.has_animation(name):
			missing.append(name)
	_check(missing.is_empty(), "rifle pack clips present (missing: %s)" % ", ".join(missing))
	var speeds: Dictionary = clips.get_meta("speeds", {})
	_check(float(speeds.get("Run_F", 0.0)) > 3.0 and float(speeds.get("Walk_F", 0.0)) > 1.0, "clips know their travel speed (run %.1f m/s)" % float(speeds.get("Run_F", 0.0)))
	for case: Array in [[Vector3(0, 1, 5), &"chest"], [Vector3(0, 1, -5), &"head"], [Vector3(5, 1, 0), &"leg"]]:
		# Every bullet death is a physical ragdoll, whichever way the shot came from.
		rig.reset()
		rig.set_weapon(Game.WEAPONS[0])
		rig.die(case[0], Vector3(0, 0, -8), case[1], Vector3.ZERO, false, &"")
		_check(rig.gun == null and rig._dead and rig._ragdoll.active,
			"bullet death from %s (%s) starts the ragdoll" % [case[0], case[1]])
	# Hitboxes follow the body parts.
	rig.reset()
	rig.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 0, 0))
	rig._animation.play("Idle", 0.0)
	rig._animation.advance(0.01)
	rig._skeleton.force_update_all_bone_transforms()
	var head_at := rig._head_position()
	var head_hit := rig.hitbox_ray(head_at + Vector3(0, 0.08, 4), Vector3(0, 0, -1), 8.0)
	_check(not head_hit.is_empty() and head_hit.zone == &"head", "ray at the head hits the head box (%s)" % str(head_hit.get("zone", "miss")))
	var chest_hit := rig.hitbox_ray(Vector3(0, head_at.y - 0.4, 4), Vector3(0, 0, -1), 8.0)
	_check(not chest_hit.is_empty() and chest_hit.zone in [&"chest", &"stomach"], "ray at the torso hits the torso (%s)" % str(chest_hit.get("zone", "miss")))
	var leg_hit := rig.hitbox_ray(Vector3(0, 0.45, 4), Vector3(0, 0, -1), 8.0)
	_check(not leg_hit.is_empty() and leg_hit.zone == &"leg", "ray at the thigh hits a leg (%s)" % str(leg_hit.get("zone", "miss")))
	_check(rig.hitbox_ray(Vector3(1.2, 1.0, 4), Vector3(0, 0, -1), 8.0).is_empty(), "a ray beside the body misses every box")
	# The helmet comes off the head.
	_check(rig._helmet != null and rig._helmet.visible, "soldier has a separate helmet piece")
	rig.pop_helmet(Vector3(0, 0, -5))
	_check(not rig._helmet.visible and not SoldierRig._helmets.is_empty(), "helmet leaves the head as a loose body")
	rig.reset()
	rig.set_weapon(Game.WEAPONS[0])
	rig.update_motion(Vector3(0, 0, -4), 0.0, false, true, 1.0 / 60.0)
	_check(rig._animation.current_animation == "Run_F", "moving forward plays Run_F (got %s)" % rig._animation.current_animation)
	rig.update_motion(Vector3(-4, 0, 0), 0.0, false, true, 1.0 / 60.0)
	_check(rig._animation.current_animation == "Run_L", "moving left plays Run_L (got %s)" % rig._animation.current_animation)
	rig.update_motion(Vector3(0, 0, 3.5), 0.0, true, true, 1.0 / 60.0)
	_check(rig._animation.current_animation == "Crouch_B", "crouching backwards plays Crouch_B (got %s)" % rig._animation.current_animation)
	rig.reset()
	rig.set_weapon(Game.WEAPONS[0])
	rig.die(Vector3(0, 1, 5), Vector3(0, 6, -8), &"chest", Vector3.ZERO, true)
	_check(rig.gun == null and rig._dead, "death drops the gun and activates death state")
	_check(rig._ragdoll.active, "blast death starts the ragdoll simulation")
	for i in 90:
		await get_tree().physics_frame
	var hips := (rig._physical_bones["Hips"] as PhysicalBone3D).global_position
	var max_bone_spread := 0.0
	for pb: PhysicalBone3D in rig._physical_bones.values():
		max_bone_spread = maxf(max_bone_spread, pb.global_position.distance_to(hips))
	_check(max_bone_spread < 2.2 and hips.distance_to(rig.global_position) < 3.5,
		"ragdoll bones stay intact on floor (spread=%.2fm, drift=%.2fm)" % [max_bone_spread, hips.distance_to(rig.global_position)])
	rig._skeleton.force_update_all_bone_transforms()
	var max_scale_err := 0.0
	var max_skel_spread := 0.0
	for bone_idx in rig._skeleton.get_bone_count():
		var pose := rig._skeleton.get_bone_global_pose(bone_idx)
		max_scale_err = maxf(max_scale_err, pose.basis.get_scale().distance_to(Vector3.ONE))
		var world_p := rig._skeleton.global_transform * pose.origin
		max_skel_spread = maxf(max_skel_spread, world_p.distance_to(hips))
	_check(max_scale_err < 0.05 and max_skel_spread < 2.2,
		"ragdoll skeleton skinning unstretched (scale_err=%.4f, skel_spread=%.2fm)" % [max_scale_err, max_skel_spread])
	# The drawn soldier has to lie where the bodies lie, with every joint closed.
	# Modifier results only exist while skeleton_updated is emitted.
	var drawn_off: Array[float] = []
	var measure := func() -> void:
		var worst := 0.0
		for bone: String in rig._physical_bones:
			var body := rig._physical_bones[bone] as PhysicalBone3D
			var drawn := rig._skeleton.global_transform * rig._skeleton.get_bone_global_pose(rig._skeleton.find_bone(bone)).origin
			worst = maxf(worst, drawn.distance_to((body.global_transform * body.body_offset.affine_inverse()).origin))
		drawn_off.append(worst)
	rig._skeleton.skeleton_updated.connect(measure)
	await _frames(3)
	rig._skeleton.skeleton_updated.disconnect(measure)
	var max_drawn_off: float = drawn_off.max() if not drawn_off.is_empty() else INF
	var max_gap := 0.0
	for spec: Dictionary in rig._joint_specs:
		var socket := (rig._physical_bones[spec.parent] as PhysicalBone3D).global_transform * (spec.frame_a as Transform3D)
		var ball := (rig._physical_bones[spec.child] as PhysicalBone3D).global_transform * (spec.frame_b as Transform3D)
		max_gap = maxf(max_gap, socket.origin.distance_to(ball.origin))
	# Limbs may not pass through each other once the body has come to rest.
	var worst_overlap := 0.0
	var worst_pair := ""
	var joined := {}
	for spec: Dictionary in rig._joint_specs:
		joined[rig._pair_key(spec.parent, spec.child)] = true
	var names: Array = rig._physical_bones.keys()
	for i in names.size():
		for j in range(i + 1, names.size()):
			var a: String = names[i]
			var b: String = names[j]
			if rig._excepted.has(rig._pair_key(a, b)):
				continue
			# A bent joint folds its two neighbours into each other; only other pairs count.
			if joined.has(rig._pair_key(a, b)):
				continue
			var ea := rig._capsule_ends(a, (rig._physical_bones[a] as PhysicalBone3D).global_transform)
			var eb := rig._capsule_ends(b, (rig._physical_bones[b] as PhysicalBone3D).global_transform)
			var overlap := rig._capsule_radius(a) + rig._capsule_radius(b) - SoldierRig._segment_distance(ea[0], ea[1], eb[0], eb[1])
			if overlap > worst_overlap:
				worst_overlap = overlap
				worst_pair = "%s/%s" % [a, b]
	_check(worst_overlap < 0.03, "ragdoll limbs do not intersect (worst %.3f m %s)" % [worst_overlap, worst_pair])
	_check(max_drawn_off < 0.05 and max_gap < 0.06,
		"ragdoll drawn on its bodies with closed joints (off=%.3fm, gap=%.3fm)" % [max_drawn_off, max_gap])
	_check(hips.y < rig.global_position.y + 0.35, "body lies on the floor after 1.5 s (hips %.2fm)" % (hips.y - rig.global_position.y))
	# Worst case: a sprinting soldier takes an oversized head shot. Caps keep the joints shut.
	rig.reset()
	rig.set_weapon(Game.WEAPONS[0])
	rig.die(Vector3(0, 1, 5), Vector3(0, 40, -400), &"head", Vector3(0, 0, -30), false, &"Head")
	var fastest := 0.0
	var worst_gap := 0.0
	for i in 45:
		await get_tree().physics_frame
		for pb: PhysicalBone3D in rig._physical_bones.values():
			fastest = maxf(fastest, (PhysicsServer3D.body_get_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY) as Vector3).length())
		# The first frames still show the pose before the solver has closed the sockets.
		if i < 3:
			continue
		for spec: Dictionary in rig._joint_specs:
			var socket := (rig._physical_bones[spec.parent] as PhysicalBone3D).global_transform * (spec.frame_a as Transform3D)
			var ball := (rig._physical_bones[spec.child] as PhysicalBone3D).global_transform * (spec.frame_b as Transform3D)
			worst_gap = maxf(worst_gap, socket.origin.distance_to(ball.origin))
	_check(fastest < SoldierRig.RAGDOLL_MAX_SPEED * 1.6 and worst_gap < 0.1,
		"capped head-shot shove keeps joints shut (speed=%.1f m/s, gap=%.3fm)" % [fastest, worst_gap])
	rig.reset()
	_check(not rig._ragdoll.active, "ragdoll stops cleanly on respawn reset")
	parent.queue_free()
	await _frames(2)

	print("arena props")
	Game.map_id = "depot"
	var arena := Arena.new()
	add_child(arena)
	await _frames(2)
	var max_prop := 0.0
	for m: MeshInstance3D in arena.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or m.get_parent() is StaticBody3D:
			continue
		var aabb := m.global_transform * m.mesh.get_aabb()
		max_prop = maxf(max_prop, maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z)))
	_check(max_prop > 0.5 and max_prop < 7.5, "Depot GLB props scaled in real metres (max=%.2fm)" % max_prop)
	arena.queue_free()
	await _frames(2)


func _test_view_model() -> void:
	print("first person")
	var camera := Camera3D.new()
	add_child(camera)
	var view := ViewModel.new()
	camera.add_child(view)
	for data in Game.WEAPONS:
		view.set_weapon(data, true)
		for i in 30:
			view.update(1.0 / 60.0, Vector2.ZERO, 0.0, true, false, true)
		var sight := view.gun.position + view.gun.basis * view.gun.sight_point
		var error := view._ik.error()
		_check(error < 0.02 and absf(sight.x) < 0.004 and absf(sight.y) < 0.004,
			"%s: hands %.1f cm, sight line %.1f mm" % [data.id, error * 100.0, Vector2(sight.x, sight.y).length() * 1000.0])
	# Sustained 600-frame motion + look + sprint + ADS + reload + recoil + 120 FOV stability check.
	Settings.fov = 120.0
	view.set_weapon(Game.weapon(&"ranger"), true)
	var worst_drift := 0.0
	for frame in 600:
		camera.position = Vector3(sin(frame * 0.03) * 4.0, 1.65, -frame * 0.04)
		camera.rotation = Vector3(sin(frame * 0.025) * 0.7, frame * 0.03, 0.0)
		var is_aim := (frame % 150) > 70 and (frame % 150) < 120
		var is_sprint := (frame % 150) < 40
		if frame == 85 or frame == 380:
			view.fire(view.gun.data)
		if frame == 200:
			view.reload(2.1, true)
		view.update(1.0 / 60.0, Vector2(0.015, -0.01), 5.0, is_aim, is_sprint, true)
		worst_drift = maxf(worst_drift, view._ik.error())
	Settings.reset_defaults()
	_check(worst_drift < 0.015, "600-frame viewmodel IK stays locked (max drift %.2f cm)" % (worst_drift * 100.0))
	camera.queue_free()
	await _frames(2)

	print("textures")
	var missing_mips := 0
	var dir := DirAccess.open("res://assets/textures")
	if dir != null:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if fname.ends_with(".jpg.import"):
				var txt := FileAccess.get_file_as_string("res://assets/textures/" + fname)
				if not txt.contains("mipmaps/generate=true"):
					missing_mips += 1
			fname = dir.get_next()
		dir.list_dir_end()
	_check(missing_mips == 0, "all arena texture imports have mipmaps enabled (missing=%d)" % missing_mips)


func _test_attachments() -> void:
	print("attachments")
	var attach := {"optic": &"coyote", "barrel": &"suppressor", "rail": &"laser_green", "camo": &"camo_slate"}
	var gun := WeaponModel.build(Game.weapon(&"ranger"), attach)
	add_child(gun)
	_check(gun.optic_socket != null and gun.barrel_socket != null and gun.rail_socket != null, "attachment sockets present")
	_check(gun.is_suppressed and gun._laser_beam != null, "suppressor and tactical laser mount cleanly")
	gun.queue_free()


func _test_sounds() -> void:
	print("sound")
	var missing: Array[String] = []
	for file in Sfx.NAMES:
		var stream := load(Sfx.FOLDER + file + ".ogg") as AudioStream
		if stream == null or stream.get_length() < 0.02:
			missing.append(file)
	_check(missing.is_empty(), "%d sound files load %s" % [Sfx.NAMES.size(), missing])
	_check(Sfx._streams.has(&"cs2_headshot_dink") and Sfx._streams.has(&"cs2_kill_confirm"), "procedural CS2 hit audio ready")


func _test_front_end() -> void:
	print("front end")
	# Every gun has its own recorded shot, not a copy of another gun's.
	var sizes := {}
	for data in Game.WEAPONS:
		var path := Sfx.FOLDER + "shot_%s_0.ogg" % data.id
		var stream := load(path) as AudioStream
		sizes[data.id] = stream.get_length() if stream != null else 0.0
	_check(not sizes.values().has(0.0), "every weapon has a shot sound %s" % sizes)
	# The lobby scene shows both team soldiers holding the loadout.
	var backdrop: Node = load("res://scripts/ui/menu_backdrop.gd").new()
	add_child(backdrop)
	await _frames(3)
	var rigs: Array = backdrop.get("_rigs")
	_check(rigs.size() == 2 and (rigs[0] as SoldierRig).gun != null and (rigs[1] as SoldierRig).gun != null,
		"menu lobby shows two armed soldiers")
	backdrop.queue_free()
	# The second fire button pulls the same trigger.
	var touch := TouchControls.new()
	_check(touch._action_of("fire_left") == "fire" and touch._action_of("reload") == "reload", "left fire button fires")
	touch.free()
	_check(Settings.GYRO_MODES.size() == 3 and Settings._KEYS.has(&"auto_fire") and Settings._KEYS.has(&"brightness"),
		"phone aim helpers and brightness are saved settings")
	# Source maps never end up plain white: unknown names fall back to a real PBR set.
	var cases := {"de_dust/dustwall_a": "sand", "cs_italy/stone_wall_a_01": "stone", "props/crate_01": "wood",
			"dev/dev_measuregeneric01": "concrete", "metal/metaldoor01": "metal", "nature/grass_blend": "dirt"}
	var wrong: Array[String] = []
	for mat: String in cases:
		var kind := BspLoader._classify_arena_material(mat)
		if kind != cases[mat] or not FileAccess.file_exists("res://assets/textures/%s_color.jpg" % kind):
			wrong.append("%s=%s" % [mat, kind])
	_check(wrong.is_empty(), "map material names map to existing PBR sets %s" % [wrong])
	var glare := BspLoader._soften(Color(1, 1, 1), 0.3)
	_check(glare.r < 0.97 and BspLoader._parse_light_level("250 230 200 520") == 520.0, "map sun colour stays below full white")
	await _frames(2)


func _test_cleanup() -> void:
	print("cleanup")
	Game.map_id = "depot"
	var counts: Array[int] = []
	for i in 4:
		Game.mode = Game.Mode.FREE_FOR_ALL
		Game.bot_count = 5
		var controller: MatchController = load(Game.MATCH_SCENE).instantiate()
		add_child(controller)
		await _frames(500)
		controller.queue_free()
		Sfx.stop_all()
		await get_tree().create_timer(0.06, false).timeout
		await _frames(10)
		counts.append(int(Performance.get_monitor(Performance.OBJECT_COUNT)))
	_check(counts[3] - counts[1] < 40, "matches do not leak objects %s" % [counts])
