class_name Effects
extends Node3D
## Pooled 240 FPS combat visuals: impacts, wall blood decals, tracers, casings and explosions.

enum Surface { CONCRETE, METAL, WOOD }

const MAX_HOLES := 96
const MAX_BLOOD_DECALS := 64
const MAX_BLOOD_DROPS := 64
const BURSTS := 14
const CASINGS := 32
const TRACERS := 48
const EXPLOSIONS := 4
const TRACER_SPEED := 260.0
## Blood splat atlas (4 x 4 cells), Gilla Blood Splatter VFX.
## Loaded at run time: a copy of the project that has not imported the atlas yet falls back
## to the painted single splat instead of failing to compile.
const SPLATS_PATH := "res://assets/textures/blood_splats.png"
const SPLAT_CELLS := 4

static var _flash: ImageTexture
static var _soft: ImageTexture
static var _hole: ImageTexture
static var _blood_decal: ImageTexture

var _pools: Dictionary[StringName, Array] = {}
var _next: Dictionary[StringName, int] = {}
var _holes: Array[MeshInstance3D] = []
var _next_hole := 0
var _blood_decals: Array[MeshInstance3D] = []
var _next_blood := 0
var _blood_drops: Array[MeshInstance3D] = []
var _splat_meshes: Array[Mesh] = []
var _casing_sound_wait := 0.0
var _next_drop := 0

var _casings: Array[MeshInstance3D] = []
var _casing_speed: Array[Vector3] = []
var _casing_floor: Array[float] = []
var _casing_age: Array[float] = []
var _next_casing := 0

var _tracers: Array[MeshInstance3D] = []
var _tracer_from: Array[Vector3] = []
var _tracer_to: Array[Vector3] = []
var _tracer_t: Array[float] = []
var _tracer_dur: Array[float] = []
var _next_tracer := 0

var _explosion_lights: Array[OmniLight3D] = []
var _explosion_fire: Array[CPUParticles3D] = []
var _explosion_smoke: Array[CPUParticles3D] = []
var _explosion_debris: Array[CPUParticles3D] = []
var _explosion_age: Array[float] = []
var _next_explosion := 0


func _ready() -> void:
	_make_pool(&"dust", _particles(10, 0.55, Color(0.72, 0.69, 0.64, 0.5), 0.2, 1.6, -0.6, false, soft_texture()))
	_make_pool(&"chips", _particles(9, 0.5, Color(0.5, 0.48, 0.44), 0.03, 4.0, -11.0, false, null))
	_make_pool(&"sparks", _particles(12, 0.28, Color(1.0, 0.75, 0.35), 0.022, 6.5, -9.0, true, null))
	_make_pool(&"headshot_sparks", _particles(16, 0.32, Color(1.0, 0.9, 0.48), 0.032, 7.5, -9.5, true, null))
	_make_pool(&"splinters", _particles(9, 0.5, Color(0.5, 0.33, 0.18), 0.035, 3.6, -10.0, false, null))
	_make_pool(&"blood", _particles(20, 0.48, Color(0.54, 0.02, 0.02, 0.96), 0.085, 3.8, -8.5, false, soft_texture()))
	_make_pool(&"blood_gush", _particles(26, 0.58, Color(0.45, 0.01, 0.01, 0.98), 0.11, 5.4, -10.5, false, soft_texture()))
	_make_pool(&"blood_drip", _particles(6, 0.52, Color(0.48, 0.01, 0.01, 0.95), 0.048, 0.95, -13.5, false, soft_texture()))
	_make_pool(&"mist", _particles(8, 0.42, Color(0.55, 0.03, 0.03, 0.52), 0.30, 1.2, -1.0, false, soft_texture()))

	var hole_quad := QuadMesh.new()
	hole_quad.size = Vector2(0.11, 0.11)
	var hole_mat := StandardMaterial3D.new()
	hole_mat.albedo_texture = _hole_texture()
	hole_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hole_mat.roughness = 1.0
	hole_quad.material = hole_mat
	for i in MAX_HOLES:
		_holes.append(_hidden_mesh(hole_quad))

	var blood_mat := StandardMaterial3D.new()
	var cells := SPLAT_CELLS
	if ResourceLoader.exists(SPLATS_PATH):
		blood_mat.albedo_texture = load(SPLATS_PATH) as Texture2D
	if blood_mat.albedo_texture == null:
		blood_mat.albedo_texture = _blood_decal_texture()
		blood_mat.albedo_color = Color.WHITE
		cells = 1
	blood_mat.albedo_color = Color(0.82, 0.55, 0.55)
	blood_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	blood_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	blood_mat.roughness = 0.2
	blood_mat.metallic = 0.05
	for cell in cells * cells:
		_splat_meshes.append(_splat_mesh(cell, cells, blood_mat))
	var blood_quad := _splat_meshes[0]
	for i in MAX_BLOOD_DECALS:
		_blood_decals.append(_hidden_mesh(blood_quad))

	for i in MAX_BLOOD_DROPS:
		_blood_drops.append(_hidden_mesh(blood_quad))

	var shell := CylinderMesh.new()
	shell.top_radius = 0.0027
	shell.bottom_radius = 0.0033
	shell.height = 0.018
	shell.radial_segments = 6
	shell.rings = 1
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.85, 0.62, 0.25)
	brass.metallic = 0.8
	brass.roughness = 0.35
	shell.material = brass
	for i in CASINGS:
		_casings.append(_hidden_mesh(shell))
		_casing_speed.append(Vector3.ZERO)
		_casing_floor.append(0.0)
		_casing_age.append(99.0)

	var tracer_mesh := BoxMesh.new()
	tracer_mesh.size = Vector3(0.014, 0.014, 1.0)
	tracer_mesh.material = _tracer_material()
	for i in TRACERS:
		_tracers.append(_hidden_mesh(tracer_mesh))
		_tracer_from.append(Vector3.ZERO)
		_tracer_to.append(Vector3.ZERO)
		_tracer_t.append(1.0)
		_tracer_dur.append(0.0)

	for i in EXPLOSIONS:
		var fire := _particles(26, 0.55, Color(1.0, 0.55, 0.18, 0.95), 1.5, 8.0, 1.0, true, soft_texture())
		var smoke := _particles(22, 2.2, Color(0.2, 0.19, 0.18, 0.75), 2.2, 4.0, 1.4, false, soft_texture())
		var debris := _particles(26, 1.1, Color(0.2, 0.18, 0.16), 0.07, 13.0, -16.0, false, null)
		for burst: CPUParticles3D in [fire, smoke, debris]:
			burst.spread = 85.0
			add_child(burst)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.65, 0.3)
		light.light_energy = 0.0
		light.visible = false
		add_child(light)
		_explosion_fire.append(fire)
		_explosion_smoke.append(smoke)
		_explosion_debris.append(debris)
		_explosion_lights.append(light)
		_explosion_age.append(99.0)


func _process(delta: float) -> void:
	_casing_sound_wait = maxf(_casing_sound_wait - delta, 0.0)
	for i in CASINGS:
		if _casing_age[i] > 2.5:
			_casings[i].visible = false
			continue
		_casing_age[i] += delta
		_casing_speed[i].y -= 9.8 * delta
		var casing := _casings[i]
		casing.position += _casing_speed[i] * delta
		casing.rotate_object_local(Vector3.RIGHT, _casing_speed[i].length() * 6.0 * delta)
		if casing.position.y < _casing_floor[i] and _casing_speed[i].y < 0.0:
			casing.position.y = _casing_floor[i]
			if _casing_speed[i].y < -1.4 and _casing_sound_wait <= 0.0 and casing.global_position.distance_to(get_viewport().get_camera_3d().global_position if get_viewport().get_camera_3d() != null else casing.global_position) < 14.0:
				Sfx.play_at(&"casing", casing.global_position, randf_range(0.9, 1.15), -13.0)
				_casing_sound_wait = 0.07
			_casing_speed[i] = Vector3(_casing_speed[i].x * 0.4, _casing_speed[i].y * -0.35, _casing_speed[i].z * 0.4)

	for i in TRACERS:
		if _tracer_dur[i] <= 0.0:
			continue
		_tracer_t[i] += delta
		if _tracer_t[i] >= _tracer_dur[i]:
			_tracer_dur[i] = 0.0
			_tracers[i].visible = false
		else:
			var frac := _tracer_t[i] / _tracer_dur[i]
			_tracers[i].global_position = _tracer_from[i].lerp(_tracer_to[i], frac)

	for i in EXPLOSIONS:
		if _explosion_age[i] >= 0.4:
			if _explosion_lights[i].visible:
				_explosion_lights[i].visible = false
			continue
		_explosion_age[i] += delta
		_explosion_lights[i].light_energy = maxf(9.0 * (1.0 - _explosion_age[i] / 0.35), 0.0)


func impact(at: Vector3, normal: Vector3, surface: Surface) -> void:
	var sound := &"hit_concrete"
	match surface:
		Surface.METAL:
			_emit(&"sparks", at, normal)
			sound = &"hit_metal"
		Surface.WOOD:
			_emit(&"splinters", at, normal)
			_emit(&"dust", at, normal)
			sound = &"hit_wood"
		_:
			_emit(&"chips", at, normal)
			_emit(&"dust", at, normal)
	Sfx.play_at(sound, at, 1.0, -11.0)
	if not Settings.decals_enabled:
		return
	var hole := _holes[_next_hole]
	_next_hole = (_next_hole + 1) % MAX_HOLES
	hole.visible = true
	hole.global_position = at + normal * 0.008
	_face(hole, normal)
	hole.rotate_object_local(Vector3.BACK, randf() * TAU)
	hole.scale = Vector3.ONE * randf_range(0.75, 1.2)


func blood(at: Vector3, direction: Vector3, lethal: bool = false) -> void:
	_emit(&"blood", at, direction)
	_emit(&"mist", at, direction)
	if lethal:
		_emit(&"blood_gush", at, direction)
	Sfx.play_at(&"hit_flesh", at, 1.0, -4.0)


func bleed_drip(at: Vector3) -> void:
	_emit(&"blood_drip", at, Vector3.DOWN)


func blood_drop_floor(at: Vector3, normal: Vector3) -> void:
	if not Settings.decals_enabled:
		return
	var drop := _blood_drops[_next_drop]
	_next_drop = (_next_drop + 1) % MAX_BLOOD_DROPS
	drop.mesh = _splat_meshes.pick_random()
	drop.visible = true
	drop.global_position = at + normal * 0.011
	_face(drop, normal)
	drop.rotate_object_local(Vector3.BACK, randf() * TAU)
	drop.scale = Vector3.ONE * randf_range(0.16, 0.3)


func blood_pool(at: Vector3, normal: Vector3, scale_min := 0.9, scale_max := 1.3) -> void:
	if not Settings.decals_enabled:
		return
	var decal := _blood_decals[_next_blood]
	_next_blood = (_next_blood + 1) % MAX_BLOOD_DECALS
	decal.mesh = _splat_meshes.pick_random()
	decal.visible = true
	decal.global_position = at + normal * 0.013
	_face(decal, normal)
	decal.rotate_object_local(Vector3.BACK, randf() * TAU)
	decal.scale = Vector3.ONE * randf_range(scale_min, scale_max)


## One pulse of blood from a wound on a dead body, with a splat where it lands.
func blood_spurt(at: Vector3, direction: Vector3) -> void:
	_emit(&"blood", at, direction)
	_emit(&"blood_gush", at, direction)
	if not Settings.decals_enabled:
		return
	var query := PhysicsRayQueryParameters3D.create(at, at + direction.normalized() * 2.6, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit and randf() < 0.55:
		blood_splatter(hit.position as Vector3, hit.normal as Vector3)


## The hit helmet's sparks and, for a dead head, a burst of blood.
func headshot_spark(at: Vector3, direction: Vector3) -> void:
	_emit(&"headshot_sparks", at, direction)


func blood_splatter(at: Vector3, normal: Vector3) -> void:
	if not Settings.decals_enabled:
		return
	var decal := _blood_decals[_next_blood]
	_next_blood = (_next_blood + 1) % MAX_BLOOD_DECALS
	decal.mesh = _splat_meshes.pick_random()
	decal.visible = true
	decal.global_position = at + normal * 0.012
	_face(decal, normal)
	decal.rotate_object_local(Vector3.BACK, randf() * TAU)
	decal.scale = Vector3.ONE * randf_range(0.4, 0.85)


func tracer(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 4.0:
		return
	var streak := minf(length * 0.4, 5.0)
	var direction := (to - from) / length
	var idx := _next_tracer
	_next_tracer = (_next_tracer + 1) % TRACERS
	var view := _tracers[idx]
	view.scale = Vector3(1.0, 1.0, streak)
	view.visible = true
	var start_pos := from + direction * streak * 0.5
	var end_pos := to - direction * streak * 0.5
	view.global_position = start_pos
	view.look_at(view.global_position + direction, Vector3.RIGHT if absf(direction.y) > 0.99 else Vector3.UP)
	_tracer_from[idx] = start_pos
	_tracer_to[idx] = end_pos
	_tracer_t[idx] = 0.0
	_tracer_dur[idx] = maxf(length / TRACER_SPEED, 0.02)


func eject_casing(at: Vector3, side: Vector3, carried: Vector3) -> void:
	if Settings.particles_quality == 0:
		return
	var index := _next_casing
	_next_casing = (_next_casing + 1) % CASINGS
	_casings[index].visible = true
	_casings[index].global_position = at
	_casings[index].rotation = Vector3(randf() * TAU, randf() * TAU, 0)
	_casing_speed[index] = side * randf_range(1.6, 2.5) + Vector3.UP * randf_range(1.2, 2.0) + carried
	_casing_age[index] = 0.0
	var query := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 8.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	_casing_floor[index] = (hit.position.y if hit else at.y - 8.0) + 0.006


func explosion(at: Vector3, radius: float) -> void:
	var idx := _next_explosion
	_next_explosion = (_next_explosion + 1) % EXPLOSIONS
	for burst: CPUParticles3D in [_explosion_fire[idx], _explosion_smoke[idx], _explosion_debris[idx]]:
		burst.global_position = at
		burst.restart()
		burst.emitting = true
	var light := _explosion_lights[idx]
	light.omni_range = radius * 2.2
	light.global_position = at + Vector3.UP * 0.6
	light.light_energy = 9.0
	light.visible = Settings.graphics_preset != 0 and Settings.graphics_preset != 4
	_explosion_age[idx] = 0.0


func nuke_flash(at: Vector3) -> void:
	explosion(at, 28.0)
	explosion(at + Vector3(8.0, 1.0, -8.0), 28.0)
	explosion(at + Vector3(-8.0, 1.0, 8.0), 28.0)


func _emit(kind: StringName, at: Vector3, direction: Vector3) -> void:
	if Settings.particles_quality == 0 and kind in [&"dust", &"chips", &"splinters"]:
		return
	var pool: Array = _pools[kind]
	var burst: CPUParticles3D = pool[_next[kind]]
	_next[kind] = (_next[kind] + 1) % pool.size()
	burst.global_position = at
	_face(burst, direction)
	burst.restart()
	burst.emitting = true


func _make_pool(kind: StringName, template: CPUParticles3D) -> void:
	var pool := [template]
	add_child(template)
	for i in BURSTS - 1:
		var copy := template.duplicate() as CPUParticles3D
		add_child(copy)
		pool.append(copy)
	_pools[kind] = pool
	_next[kind] = 0


## Particles leave along the node's +Z axis; gravity is in world space.
func _particles(amount: int, life: float, color: Color, size: float, speed: float, gravity: float,
		glow: bool, texture: Texture2D) -> CPUParticles3D:
	var burst := CPUParticles3D.new()
	burst.emitting = false
	burst.one_shot = true
	burst.explosiveness = 0.95
	burst.amount = amount
	burst.lifetime = life
	burst.local_coords = false
	burst.direction = Vector3.BACK
	burst.spread = 42.0
	burst.initial_velocity_min = speed * 0.35
	burst.initial_velocity_max = speed
	burst.gravity = Vector3(0, gravity, 0)
	burst.damping_min = speed * 0.4
	burst.damping_max = speed * 0.8
	burst.scale_amount_min = 0.5
	burst.scale_amount_max = 1.3
	burst.angle_max = 360.0
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fade := Gradient.new()
	fade.set_color(0, color)
	fade.set_color(1, Color(color, 0.0))
	burst.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var material := StandardMaterial3D.new()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = texture
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if glow:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	quad.material = material
	burst.mesh = quad
	return burst


func _hidden_mesh(mesh: Mesh) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visible = false
	add_child(view)
	return view


## Points the node's +Z axis along `direction`.
func _face(node: Node3D, direction: Vector3) -> void:
	var dir := direction.normalized()
	if dir.length_squared() < 0.001:
		dir = Vector3.UP
	var up := Vector3.RIGHT if absf(dir.y) > 0.99 else Vector3.UP
	node.global_basis = Basis.looking_at(-dir, up)


static var _tracer: StandardMaterial3D


static func _tracer_material() -> StandardMaterial3D:
	if _tracer == null:
		_tracer = StandardMaterial3D.new()
		_tracer.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_tracer.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_tracer.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_tracer.albedo_color = Color(1.0, 0.8, 0.45, 0.75)
	return _tracer


static func flash_texture() -> ImageTexture:
	if _flash == null:
		_flash = _paint(96, func(x: float, y: float) -> float:
			var radius := Vector2(x, y).length()
			var angle := atan2(y, x)
			var spikes := 0.35 + 0.65 * pow(absf(cos(angle * 2.5 + sin(angle * 3.0) * 0.4)), 3.0)
			return clampf((1.0 - radius / spikes) * 1.7, 0.0, 1.0) + clampf(1.0 - radius * 3.2, 0.0, 1.0))
	return _flash


static func soft_texture() -> ImageTexture:
	if _soft == null:
		_soft = _paint(48, func(x: float, y: float) -> float:
			return pow(clampf(1.0 - Vector2(x, y).length(), 0.0, 1.0), 1.6))
	return _soft


static func _hole_texture() -> ImageTexture:
	if _hole == null:
		var image := Image.create(48, 48, false, Image.FORMAT_RGBA8)
		for py in 48:
			for px in 48:
				var radius := Vector2(px - 23.5, py - 23.5).length() / 24.0
				var core := clampf((0.34 - radius) * 12.0, 0.0, 1.0)
				var ring := clampf((0.8 - radius) * 1.6, 0.0, 0.6)
				var shade := lerpf(0.42, 0.02, core)
				image.set_pixel(px, py, Color(shade, shade * 0.96, shade * 0.9, maxf(core, ring)))
		_hole = ImageTexture.create_from_image(image)
	return _hole


## A quad showing one cell of the blood atlas.
static func _splat_mesh(cell: int, cells: int, material: Material) -> ArrayMesh:
	var step := 1.0 / cells
	var u := float(cell % cells) * step
	var v := float(cell / cells) * step
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, -0.5, 0), Vector3(0.5, -0.5, 0), Vector3(0.5, 0.5, 0), Vector3(-0.5, 0.5, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(u, v + step), Vector2(u + step, v + step), Vector2(u + step, v), Vector2(u, v)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


static func _blood_decal_texture() -> ImageTexture:
	if _blood_decal == null:
		var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for py in 64:
			for px in 64:
				var x := (px - 31.5) / 31.5
				var y := (py - 31.5) / 31.5
				var r := Vector2(x, y).length()
				var angle := atan2(y, x)
				var lobe := 0.42 + 0.28 * sin(angle * 5.0 + 0.7) + 0.18 * cos(angle * 9.0 - 1.2)
				var alpha := clampf((lobe - r) * 3.8, 0.0, 0.92)
				if r > lobe and r < 0.92:
					var droplet := sin(angle * 13.0) * cos(r * 18.0)
					if droplet > 0.68:
						alpha = maxf(alpha, (droplet - 0.68) * 2.2)
				var shade := lerpf(0.28, 0.08, clampf(r / maxf(lobe, 0.1), 0.0, 1.0))
				image.set_pixel(px, py, Color(shade, 0.01, 0.01, alpha))
		_blood_decal = ImageTexture.create_from_image(image)
	return _blood_decal


static func _paint(size: int, alpha: Callable) -> ImageTexture:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := (size - 1) * 0.5
	for y in size:
		for x in size:
			image.set_pixel(x, y, Color(1, 1, 1, clampf(alpha.call((x - half) / half, (y - half) / half), 0.0, 1.0)))
	return ImageTexture.create_from_image(image)
