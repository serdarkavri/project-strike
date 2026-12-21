class_name Effects
extends Node3D
## Pooled 240 FPS combat visuals: impacts, wall blood decals, tracers, casings and explosions.

enum Surface { CONCRETE, METAL, WOOD }

const MAX_HOLES := 96
const MAX_BLOOD_DECALS := 80
const MAX_BLOOD_DROPS := 48
const MAX_SPATTER := 64
const MAX_RUNS := 24
## Layered splats one frame may spawn (a shotgun volley is nine rays).
const SPLAT_BUDGET := 10
## Fresh blood is dark cherry and glossy; over 10-15 s it dries to a matte brown-grey.
const WET_TINT := Color(0.4, 0.012, 0.03, 1.0)
const DRY_TINT := Color(0.19, 0.13, 0.11, 0.86)
const RUN_WET_TINT := Color(0.46, 0.015, 0.035, 1.0)
const RUN_DRY_TINT := Color(0.22, 0.15, 0.12, 0.8)
const WET_ROUGHNESS := 0.18
const DRY_ROUGHNESS := 0.9
const DRY_TIME_MIN := 10.0
const DRY_TIME_MAX := 15.0
## How big a hit splashes by zone (head, chest, limb) and by weapon (per pellet for shotguns).
const ZONE_BLOOD := {&"head": 1.35, &"chest": 1.0, &"stomach": 1.0, &"arm": 0.65, &"leg": 0.65}
const WEAPON_BLOOD := {&"longbow": 1.6, &"marshal": 1.35, &"breacher": 1.25, &"bulwark": 1.1, &"scar_h": 1.1, &"hammer": 1.1}
const BURSTS := 14
const CASINGS := 32
const TRACERS := 48
const EXPLOSIONS := 4
const TRACER_SPEED := 260.0
## Procedural blood atlas: 2 x 2 cells of 256 px, painted once in _ready (no imported asset).
## Cells 0-1 are wall/arterial sprays, cells 2-3 are floor pools with ragged edges.
const SPLAT_SIZE := 256
const SPLAT_CELLS := 2

static var _flash: ImageTexture
static var _soft: ImageTexture
static var _hole: ImageTexture
static var _splat_atlas: ImageTexture
static var _run_tex: ImageTexture
static var _streak_tex: ImageTexture
static var _spray_tex: ImageTexture


## One pooled stain: grows from `s0` to `s1` over `grow` seconds and keeps darkening until `dry`.
class Stain extends RefCounted:
	var view: MeshInstance3D
	var mat: StandardMaterial3D
	var wet := Color.WHITE
	var dried := Color.WHITE
	var age := 99.0
	var grow := 0.1
	var dry := 10.0
	var s0 := Vector3.ONE
	var s1 := Vector3.ONE

var _pools: Dictionary[StringName, Array] = {}
var _next: Dictionary[StringName, int] = {}
var _holes: Array[MeshInstance3D] = []
var _next_hole := 0
var _stains: Array[Stain] = []
var _next_blood := 0
var _drops: Array[Stain] = []
var _next_drop := 0
var _spatter: Array[Stain] = []
var _next_spatter := 0
var _runs: Array[Stain] = []
var _next_run := 0
var _splat_budget := SPLAT_BUDGET
var _splat_meshes: Array[Mesh] = []
var _pool_meshes: Array[Mesh] = []
var _casing_sound_wait := 0.0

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
	# Airborne blood: thin ragged streaks stretched along their velocity, plus a fine speckled spray.
	_make_pool(&"blood", _streaks(20, 0.48, Color(0.42, 0.012, 0.03, 0.96), 0.2, 0.02, 3.8, -8.5))
	_make_pool(&"blood_gush", _streaks(26, 0.58, Color(0.36, 0.01, 0.025, 0.98), 0.3, 0.028, 5.4, -10.5))
	_make_pool(&"blood_drip", _streaks(6, 0.52, Color(0.38, 0.01, 0.025, 0.95), 0.11, 0.014, 0.95, -13.5))
	_make_pool(&"mist", _particles(14, 0.42, Color(0.45, 0.02, 0.04, 0.55), 0.2, 1.4, -1.0, false, spray_texture()))
	# Head shot: a tight directional jet and a thin lingering spray.
	var jet := _streaks(30, 0.5, Color(0.4, 0.01, 0.025, 0.98), 0.36, 0.02, 8.5, -12.0)
	jet.spread = 11.0
	jet.initial_velocity_min = 4.5
	jet.damping_min = 0.5
	jet.damping_max = 1.8
	_make_pool(&"blood_jet", jet)
	var fine := _particles(22, 1.0, Color(0.45, 0.02, 0.04, 0.34), 0.3, 0.9, -0.35, false, spray_texture())
	fine.spread = 70.0
	fine.damping_min = 0.3
	fine.damping_max = 0.7
	_make_pool(&"mist_fine", fine)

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
	blood_mat.albedo_texture = splat_atlas()
	blood_mat.albedo_color = WET_TINT
	blood_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	blood_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	blood_mat.roughness = WET_ROUGHNESS
	blood_mat.metallic = 0.05
	blood_mat.metallic_specular = 0.9
	for cell in cells * cells:
		_splat_meshes.append(_splat_mesh(cell, cells, blood_mat))
	_pool_meshes = [_splat_meshes[2], _splat_meshes[3]]
	var blood_quad := _splat_meshes[0]
	for i in MAX_BLOOD_DECALS:
		_stains.append(_make_stain(blood_quad, blood_mat, WET_TINT, DRY_TINT))
	for i in MAX_BLOOD_DROPS:
		_drops.append(_make_stain(blood_quad, blood_mat, WET_TINT, DRY_TINT))
	for i in MAX_SPATTER:
		_spatter.append(_make_stain(blood_quad, blood_mat, WET_TINT, DRY_TINT))
	# Streaks that creep down walls: a quad hanging from its top edge.
	var run_mat := blood_mat.duplicate() as StandardMaterial3D
	run_mat.albedo_texture = _run_texture()
	run_mat.albedo_color = RUN_WET_TINT
	var run_mesh := _run_mesh(run_mat)
	for i in MAX_RUNS:
		_runs.append(_make_stain(run_mesh, run_mat, RUN_WET_TINT, RUN_DRY_TINT))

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
	_splat_budget = SPLAT_BUDGET
	_tick_stains(_stains, delta)
	_tick_stains(_drops, delta)
	_tick_stains(_spatter, delta)
	_tick_stains(_runs, delta)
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


## Blood off a hit. `zone` and `power` (weapon strength) scale the burst; a head hit adds a
## directional jet and a fine mist.
func blood(at: Vector3, direction: Vector3, lethal: bool = false, zone: StringName = &"", power: float = 1.0) -> void:
	_emit(&"blood", at, direction)
	_emit(&"mist", at, direction)
	if lethal or power > 1.3:
		_emit(&"blood_gush", at, direction)
	if zone == &"head":
		_emit(&"blood_jet", at, direction)
		_emit(&"mist_fine", at, direction)
		if lethal:
			_emit(&"blood_jet", at, direction + Vector3.UP * 0.35)
	Sfx.play_at(&"hit_flesh", at, 1.0, -4.0)


## Strength of a wound's splash: weapon x zone.
static func blood_power(weapon_id: StringName, zone: StringName) -> float:
	return float(WEAPON_BLOOD.get(weapon_id, 1.0)) * float(ZONE_BLOOD.get(zone, 0.65 if zone != &"" else 1.0))


func bleed_drip(at: Vector3) -> void:
	_emit(&"blood_drip", at, Vector3.DOWN)


## A drop of a wounded actor's blood on the floor. Moving smears it along the way walked.
func blood_bleed_drip(at: Vector3, normal: Vector3, move: Vector3, severity: float) -> void:
	if not Settings.decals_enabled:
		return
	var speed := move.length()
	var stain := _drops[_next_drop]
	_next_drop = (_next_drop + 1) % _drops.size()
	stain.view.mesh = _splat_meshes.pick_random()
	var size := randf_range(0.1, 0.18) * lerpf(0.8, 1.5, severity)
	var stretch := 1.0 + minf(speed * 0.35, 1.6)
	var start := Vector3(size * 0.4, size * 0.4 * stretch, 1.0)
	var end := Vector3(size, size * stretch, 1.0)
	_place_stain(stain, at + normal * 0.011, normal, start, end, 0.6, randf_range(DRY_TIME_MIN, DRY_TIME_MAX))
	if speed > 0.4:
		var along := (move - normal * move.dot(normal)).normalized()
		var side := along.cross(normal)
		stain.view.global_basis = Basis(side, along, normal)
		stain.view.scale = start
	else:
		stain.view.rotate_object_local(Vector3.BACK, randf() * TAU)
		stain.view.scale = start


## A pool under a body. It spreads over `grow` seconds while it darkens and loses its sheen.
func blood_pool(at: Vector3, normal: Vector3, scale_min := 0.9, scale_max := 1.3, grow := 2.8) -> void:
	if not Settings.decals_enabled:
		return
	var stain := _stains[_next_blood]
	_next_blood = (_next_blood + 1) % _stains.size()
	stain.view.mesh = _pool_meshes.pick_random()
	var final := randf_range(scale_min, scale_max)
	_place_stain(stain, at + normal * 0.013, normal, Vector3.ONE * final * 0.12, Vector3.ONE * final, grow, randf_range(DRY_TIME_MIN, DRY_TIME_MAX))
	stain.view.rotate_object_local(Vector3.BACK, randf() * TAU)


## One pulse of blood from a wound on a dead body, with a splat where it lands.
func blood_spurt(at: Vector3, direction: Vector3, strong := false) -> void:
	_emit(&"blood", at, direction)
	_emit(&"blood_gush", at, direction)
	if strong:
		_emit(&"blood_jet", at, direction)
	if not Settings.decals_enabled:
		return
	var query := PhysicsRayQueryParameters3D.create(at, at + direction.normalized() * 2.6, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit and randf() < 0.55:
		blood_splatter(hit.position as Vector3, hit.normal as Vector3, 1.15 if strong else 0.8, &"chest")


## The hit helmet's sparks and, for a dead head, a burst of blood.
func headshot_spark(at: Vector3, direction: Vector3) -> void:
	_emit(&"headshot_sparks", at, direction)


## Layered wet splat on a surface: a main splat, satellite droplets and, on walls, streaks
## that creep downward. `power` comes from blood_power().
func blood_splatter(at: Vector3, normal: Vector3, power := 1.0, zone: StringName = &"chest") -> void:
	if not Settings.decals_enabled or _splat_budget <= 0:
		return
	_splat_budget -= 1
	var zone_scale := float(ZONE_BLOOD.get(zone, 1.0))
	var size := randf_range(0.4, 0.85) * clampf(power, 0.5, 2.2) * minf(zone_scale, 1.2)
	var main := _stains[_next_blood]
	_next_blood = (_next_blood + 1) % _stains.size()
	main.view.mesh = _splat_meshes.pick_random()
	_place_stain(main, at + normal * 0.012, normal, Vector3.ONE * size * 0.45, Vector3.ONE * size, 0.2, randf_range(DRY_TIME_MIN, DRY_TIME_MAX))
	main.view.rotate_object_local(Vector3.BACK, randf() * TAU)

	var up := Vector3.RIGHT if absf(normal.y) > 0.99 else Vector3.UP
	var across := up.cross(normal).normalized()
	var rise := normal.cross(across).normalized()
	var droplets := clampi(int(1.0 + power * 2.5), 1, 6)
	for i in droplets:
		var spot := _spatter[_next_spatter]
		_next_spatter = (_next_spatter + 1) % _spatter.size()
		spot.view.mesh = _splat_meshes.pick_random()
		var angle := randf() * TAU
		var offset := (across * cos(angle) + rise * sin(angle)) * randf_range(0.12, 0.2 + 0.32 * power)
		var tiny := randf_range(0.04, 0.12) * clampf(power, 0.6, 1.6)
		_place_stain(spot, at + offset + normal * 0.014, normal, Vector3.ONE * tiny * 0.5, Vector3.ONE * tiny, 0.12, randf_range(DRY_TIME_MIN, DRY_TIME_MAX))
		spot.view.rotate_object_local(Vector3.BACK, randf() * TAU)

	if absf(normal.y) < 0.55:
		var streaks := 1 + int(power > 1.15) + int(zone == &"head")
		for i in streaks:
			var run := _runs[_next_run]
			_next_run = (_next_run + 1) % _runs.size()
			var width := randf_range(0.022, 0.04) * clampf(power, 0.7, 1.5)
			var length := randf_range(0.3, 0.7) * clampf(power, 0.6, 1.8)
			var top := at + across * randf_range(-0.14, 0.14) * power + rise * 0.04
			# Local Y points down the wall; the quad hangs below its top edge.
			var down := (Vector3.DOWN - normal * Vector3.DOWN.dot(normal)).normalized()
			run.view.visible = true
			run.view.global_position = top + normal * 0.016
			run.view.global_basis = Basis((-down).cross(normal).normalized(), -down, normal)
			run.s0 = Vector3(width, 0.04, 1.0)
			run.s1 = Vector3(width, length, 1.0)
			run.grow = randf_range(4.0, 7.0)
			run.dry = randf_range(DRY_TIME_MIN, DRY_TIME_MAX)
			run.age = 0.0
			run.view.scale = run.s0
			run.mat.albedo_color = run.wet
			run.mat.roughness = WET_ROUGHNESS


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


func _make_stain(mesh: Mesh, material: StandardMaterial3D, wet: Color, dried: Color) -> Stain:
	var stain := Stain.new()
	stain.view = _hidden_mesh(mesh)
	stain.mat = material.duplicate() as StandardMaterial3D
	stain.view.material_override = stain.mat
	stain.wet = wet
	stain.dried = dried
	return stain


## Puts a pooled stain on a surface and starts its growth.
func _place_stain(stain: Stain, at: Vector3, normal: Vector3, from: Vector3, to: Vector3, grow: float, dry: float) -> void:
	stain.view.visible = true
	stain.view.global_position = at
	_face(stain.view, normal)
	stain.s0 = from
	stain.s1 = to
	stain.grow = maxf(grow, 0.01)
	stain.dry = maxf(dry, grow)
	stain.age = 0.0
	stain.view.scale = from
	stain.mat.albedo_color = stain.wet
	stain.mat.roughness = WET_ROUGHNESS


func _tick_stains(pool: Array[Stain], delta: float) -> void:
	for stain in pool:
		if stain.age >= stain.dry:
			continue
		stain.age = minf(stain.age + delta, stain.dry)
		var spread := ease(clampf(stain.age / stain.grow, 0.0, 1.0), 0.4)
		stain.view.scale = stain.s0.lerp(stain.s1, spread)
		var dried := smoothstep(0.1, 1.0, stain.age / stain.dry)
		stain.mat.albedo_color = stain.wet.lerp(stain.dried, dried)
		stain.mat.roughness = lerpf(WET_ROUGHNESS, DRY_ROUGHNESS, dried)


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


## Thin ragged blood streak that stretches along its own velocity (Y aligned to motion).
func _streaks(amount: int, life: float, color: Color, length: float, width: float, speed: float, gravity: float) -> CPUParticles3D:
	var burst := _particles(amount, life, color, 1.0, speed, gravity, false, streak_texture())
	(burst.mesh as QuadMesh).size = Vector2(width, length)
	burst.particle_flag_align_y = true
	burst.angle_min = 0.0
	burst.angle_max = 0.0
	burst.scale_amount_min = 0.45
	burst.scale_amount_max = 1.5
	burst.damping_min = speed * 0.08
	burst.damping_max = speed * 0.3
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


## A streak: thin body, rounded heavy drop at the bottom end.
static func _run_texture() -> ImageTexture:
	if _run_tex == null:
		var image := Image.create(16, 64, false, Image.FORMAT_RGBA8)
		for py in 64:
			var v := py / 63.0
			var half := lerpf(0.5, 0.3, v) * (1.0 + 0.3 * sin(v * 29.0) + 0.15 * sin(v * 61.0 + 2.0))
			for px in 16:
				var x := absf((px - 7.5) / 8.0)
				var alpha := clampf((half - x) * 8.0, 0.0, 1.0)
				if v > 0.88:
					# Small teardrop at the tip, pointed rather than round.
					var tip := Vector2(x * 1.6, (v - 0.92) * 3.2).length()
					alpha = clampf((0.7 - tip) * 6.0, 0.0, 1.0)
				alpha *= clampf(v * 12.0, 0.0, 1.0) * lerpf(0.75, 1.0, v)
				image.set_pixel(px, py, Color(1, 1, 1, alpha))
		_run_tex = ImageTexture.create_from_image(image)
	return _run_tex


static func _run_mesh(material: Material) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, -1, 0), Vector3(0.5, -1, 0), Vector3(0.5, 0, 0), Vector3(-0.5, 0, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


static func splat_atlas() -> ImageTexture:
	if _splat_atlas == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 20261221
		var size := SPLAT_SIZE * SPLAT_CELLS
		var atlas := Image.create(size, size, false, Image.FORMAT_RGBA8)
		for cell in SPLAT_CELLS * SPLAT_CELLS:
			var tile := _paint_splat(rng, cell)
			atlas.blit_rect(tile, Rect2i(0, 0, SPLAT_SIZE, SPLAT_SIZE), Vector2i((cell % SPLAT_CELLS) * SPLAT_SIZE, (cell / SPLAT_CELLS) * SPLAT_SIZE))
		atlas.generate_mipmaps()
		_splat_atlas = ImageTexture.create_from_image(atlas)
	return _splat_atlas


## One 256 px splat. Variants 0-1: thin arterial arms with detached satellite droplets.
## Variants 2-3: a ragged floor pool. Coverage is thresholded so every edge stays sharp.
static func _paint_splat(rng: RandomNumberGenerator, variant: int) -> Image:
	var n := SPLAT_SIZE
	var c := n * 0.5
	var mass := PackedFloat32Array()
	mass.resize(n * n)
	var core_r: float = [24.0, 18.0, 50.0, 42.0][variant]
	var arms: int = [16, 22, 9, 12][variant]
	var arm_min: float = [40.0, 62.0, 30.0, 34.0][variant]
	var arm_max: float = [118.0, 122.0, 80.0, 92.0][variant]
	var specks: int = [26, 32, 16, 22][variant]
	var pool := variant >= 2
	# Ragged rim: low harmonics plus a few pseudopod bumps.
	var harmonic := [2, 3, 5, 7, 11]
	var amp := PackedFloat32Array()
	var phase := PackedFloat32Array()
	for k in harmonic.size():
		amp.append(rng.randf_range(0.05, 0.2 if pool else 0.12) / (1.0 + 0.25 * k))
		phase.append(rng.randf() * TAU)
	var bump_at := PackedFloat32Array()
	var bump_h := PackedFloat32Array()
	for i in (6 if pool else 3):
		bump_at.append(rng.randf() * TAU)
		bump_h.append(rng.randf_range(0.2, 0.55 if pool else 0.35))
	var reach := core_r * 2.0
	var lo := maxi(int(c - reach), 0)
	var hi := mini(int(c + reach), n - 1)
	for py in range(lo, hi + 1):
		for px in range(lo, hi + 1):
			var dx := px + 0.5 - c
			var dy := py + 0.5 - c
			var dist := sqrt(dx * dx + dy * dy)
			if dist > reach:
				continue
			var ang := atan2(dy, dx)
			var rim := 1.0
			for k in harmonic.size():
				rim += amp[k] * sin(float(harmonic[k]) * ang + phase[k])
			for b in bump_at.size():
				var d_ang := absf(wrapf(ang - bump_at[b], -PI, PI))
				rim += bump_h[b] * exp(-d_ang * d_ang * 18.0)
			var cover := clampf(core_r * rim - dist + 0.5, 0.0, 1.0)
			if cover > mass[py * n + px]:
				mass[py * n + px] = cover
	# Arterial arms: tapering, slightly curved, wobbling in width, then a detached droplet.
	for i in arms:
		var heading := TAU * (i + rng.randf_range(-0.3, 0.3)) / arms
		var length := rng.randf_range(arm_min, arm_max)
		var width := rng.randf_range(1.6, 2.6) if pool else rng.randf_range(2.2, 4.2)
		var bend := rng.randf_range(-0.006, 0.006)
		var wob := rng.randf() * TAU
		var pos := Vector2(c, c) + Vector2.from_angle(heading) * core_r * 0.7
		var steps := int(length)
		for s in steps:
			var t := float(s) / steps
			var w := lerpf(width, 0.65, pow(t, 0.8)) * (1.0 + 0.25 * sin(t * 17.0 + wob))
			_stamp(mass, n, pos.x, pos.y, w)
			heading += bend + rng.randf_range(-0.012, 0.012)
			pos += Vector2.from_angle(heading)
		if rng.randf() < 0.7:
			var gap := rng.randf_range(5.0, 16.0)
			var drop := pos + Vector2.from_angle(heading) * gap
			_comet(mass, n, drop, heading, rng.randf_range(1.4, 2.6))
	# Satellite droplets thrown further out.
	for i in specks:
		var heading := rng.randf() * TAU
		var dist := rng.randf_range(core_r * 1.3, c - 8.0)
		var r := 0.9 + 2.4 * pow(rng.randf(), 2.2)
		_comet(mass, n, Vector2(c, c) + Vector2.from_angle(heading) * dist, heading, r)
	var bytes := PackedByteArray()
	bytes.resize(n * n * 4)
	for py in n:
		for px in n:
			var idx := py * n + px
			var alpha := smoothstep(0.35, 0.65, mass[idx])
			var dx := px + 0.5 - c
			var dy := py + 0.5 - c
			# Thick centre reads darker, thin fringes lighter: the tint multiplies this grey.
			var shade := lerpf(0.78, 1.0, clampf(sqrt(dx * dx + dy * dy) / (core_r * 1.8), 0.0, 1.0))
			bytes[idx * 4] = int(shade * 255.0)
			bytes[idx * 4 + 1] = int(shade * 255.0)
			bytes[idx * 4 + 2] = int(shade * 255.0)
			bytes[idx * 4 + 3] = int(alpha * 255.0)
	return Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, bytes)


## A thrown droplet: round head with a tail narrowing back along the flight line.
static func _comet(mass: PackedFloat32Array, n: int, at: Vector2, heading: float, radius: float) -> void:
	var back := -Vector2.from_angle(heading)
	_stamp(mass, n, at.x, at.y, radius)
	_stamp(mass, n, at.x + back.x * radius * 1.1, at.y + back.y * radius * 1.1, radius * 0.7)
	_stamp(mass, n, at.x + back.x * radius * 2.0, at.y + back.y * radius * 2.0, radius * 0.42)


## Max-blends a hard disc into a coverage buffer.
static func _stamp(mass: PackedFloat32Array, n: int, x: float, y: float, radius: float) -> void:
	var x0 := maxi(int(x - radius - 1.0), 0)
	var x1 := mini(int(x + radius + 1.0), n - 1)
	var y0 := maxi(int(y - radius - 1.0), 0)
	var y1 := mini(int(y + radius + 1.0), n - 1)
	for py in range(y0, y1 + 1):
		for px in range(x0, x1 + 1):
			var dx := px + 0.5 - x
			var dy := py + 0.5 - y
			var cover := clampf(radius - sqrt(dx * dx + dy * dy) + 0.5, 0.0, 1.0)
			if cover > mass[py * n + px]:
				mass[py * n + px] = cover


## Airborne streak: heavy head at the top (direction of travel), ragged tail tapering off.
static func streak_texture() -> ImageTexture:
	if _streak_tex == null:
		var image := Image.create(16, 64, false, Image.FORMAT_RGBA8)
		for py in 64:
			var v := py / 63.0
			var half := lerpf(0.5, 0.07, pow(v, 0.7)) * (1.0 + 0.28 * sin(v * 23.0 + 1.3) + 0.12 * sin(v * 51.0))
			for px in 16:
				var x := absf((px - 7.5) / 8.0)
				var alpha := clampf((half - x) * 8.0, 0.0, 1.0)
				alpha *= clampf(v * 18.0, 0.0, 1.0) * lerpf(1.0, 0.55, v)
				image.set_pixel(px, py, Color(1, 1, 1, alpha))
		_streak_tex = ImageTexture.create_from_image(image)
	return _streak_tex


## Fine spray: scattered sharp micro-droplets instead of a soft round puff.
static func spray_texture() -> ImageTexture:
	if _spray_tex == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 77123
		var n := 64
		var mass := PackedFloat32Array()
		mass.resize(n * n)
		for i in 46:
			var heading := rng.randf() * TAU
			var dist := 29.0 * sqrt(rng.randf())
			var at := Vector2(31.5, 31.5) + Vector2.from_angle(heading) * dist
			_stamp(mass, n, at.x, at.y, 0.7 + 1.5 * pow(rng.randf(), 2.0))
		var image := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for py in n:
			for px in n:
				image.set_pixel(px, py, Color(1, 1, 1, smoothstep(0.35, 0.65, mass[py * n + px])))
		_spray_tex = ImageTexture.create_from_image(image)
	return _spray_tex


static func _paint(size: int, alpha: Callable) -> ImageTexture:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := (size - 1) * 0.5
	for y in size:
		for x in size:
			image.set_pixel(x, y, Color(1, 1, 1, clampf(alpha.call((x - half) / half, (y - half) / half), 0.0, 1.0)))
	return ImageTexture.create_from_image(image)
