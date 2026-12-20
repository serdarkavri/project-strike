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
	rig.die(Vector3(0, 1, 5), Vector3(0, 0, -8), &"head", Vector3.ZERO)
	_check(rig.gun == null and rig._animation.current_animation == "Death01", "death drops the gun and activates death state")
	_check(rig._ragdoll.active, "ragdoll simulation starts on death")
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
