class_name WeaponModel
extends Node3D
## A held gun. Origin = centre of the pistol grip, barrel along -Z.
## Supports modular optic, barrel, rail laser and camo attachments.

var data: WeaponData
var attachments: Dictionary = {}
var is_suppressed := false
var is_first_person := false

## Local points used by the arm IK, the view model and effects.
var support_point: Vector3
var magazine_point: Vector3
var muzzle_point: Vector3
var ejector_point: Vector3
var sight_point: Vector3

var optic_socket: Marker3D
var barrel_socket: Marker3D
var rail_socket: Marker3D

var _model: Node3D
var _magazine: Node3D
var _bolt: Node3D
var _flash: Node3D
var _light: OmniLight3D
var _flash_left := 0.0
var _smoke: Array[CPUParticles3D] = []
var _next_smoke := 0
var _heat := 0.0
var _barrel := 0.0
var _since_shot := 99.0
var _wisp_wait := 0.0
var _wisps: Array[CPUParticles3D] = []
var _next_wisp := 0
var _laser_beam: MeshInstance3D
var _laser_dot: MeshInstance3D
var _laser_color := Color(0, 0, 0, 0)
var _fp_materials: Array[BaseMaterial3D] = []

static var _flash_material: StandardMaterial3D

## Shots in quick succession before the barrel starts to smoke; heat drains per second.
const SMOKE_HEAT := 4.0
const HEAT_MAX := 12.0
const HEAT_COOL := 5.0
const SMOKE_PUFFS := 8
## The barrel heats one unit per shot and cools slowly. Once a spray stops on a hot barrel,
## thin smoke curls up from the muzzle, thicker and longer the hotter the barrel got.
const BARREL_MAX := 24.0
const BARREL_COOL := 2.2
const BARREL_SMOKE_FROM := 5.0
const WISP_PUFFS := 14
const WISP_AFTER_SHOT := 0.14


static func build(weapon: WeaponData, attach_ids: Dictionary = {}) -> WeaponModel:
	var gun := WeaponModel.new()
	gun._setup(weapon, attach_ids)
	return gun


func _setup(weapon: WeaponData, attach_ids: Dictionary = {}) -> void:
	data = weapon
	attachments = attach_ids.duplicate()
	name = "Gun"
	_model = weapon.model.instantiate() as Node3D
	_model.scale = Vector3.ONE * weapon.model_scale
	_model.position = Vector3(0, -weapon.grip.y, weapon.grip.x) * weapon.model_scale
	add_child(_model)
	_magazine = _model.get_node_or_null("Mag")
	_bolt = _model.get_node_or_null("Bolt")
	support_point = _point(weapon.support)
	magazine_point = _point(weapon.magazine_point)
	muzzle_point = _point(weapon.muzzle)
	ejector_point = _point(weapon.ejector) + Vector3(0.025, 0, 0) * weapon.model_scale
	sight_point = _point(Vector2(weapon.sight_back, weapon.sight_height)) + Vector3(weapon.sight_side * weapon.model_scale, 0, 0)
	_create_sockets()
	if not attachments.is_empty():
		_apply_attachments()
	var optic_id: StringName = attachments.get("optic", &"iron") as StringName
	if optic_id == &"iron" and not weapon.has_scope and not weapon.builtin_front_sight:
		_build_iron_pip()
	_build_flash()


func _create_sockets() -> void:
	optic_socket = Marker3D.new()
	optic_socket.name = "OpticSocket"
	optic_socket.position = Vector3(sight_point.x, sight_point.y - 0.024, clampf(magazine_point.z * 0.45, -0.12, -0.02))
	add_child(optic_socket)

	barrel_socket = Marker3D.new()
	barrel_socket.name = "BarrelSocket"
	barrel_socket.position = muzzle_point
	add_child(barrel_socket)

	rail_socket = Marker3D.new()
	rail_socket.name = "RailSocket"
	rail_socket.position = support_point + Vector3(0.026, 0.008, -0.04)
	add_child(rail_socket)


func _apply_attachments() -> void:
	var mods := AttachmentData.compute_modifiers(attachments)
	var camo_tint: Color = mods.camo_tint
	if camo_tint != Color.WHITE:
		_apply_camo_tint(camo_tint)

	var optic: AttachmentData = mods.optic
	if optic.id != &"iron" and not data.has_scope and not data.is_pistol():
		_build_optic_mesh(optic)
		sight_point.y += optic.optic_height

	var barrel: AttachmentData = mods.barrel
	is_suppressed = barrel.suppresses_radar
	if barrel.id != &"barrel_none":
		var ext := _build_barrel_mesh(barrel)
		muzzle_point.z -= ext

	var rail: AttachmentData = mods.rail
	_laser_color = rail.laser_color
	if _laser_color.a > 0.0:
		_build_laser_module(_laser_color)


func _apply_camo_tint(tint: Color) -> void:
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(surface) as BaseMaterial3D
			if source == null:
				continue
			var mat := source.duplicate() as BaseMaterial3D
			mat.albedo_color = mat.albedo_color * tint
			mesh.set_surface_override_material(surface, mat)


func _build_optic_mesh(optic: AttachmentData) -> void:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.11, 0.12, 0.14)
	dark.metallic = 0.65
	dark.roughness = 0.35

	var depth := 0.044 if optic.id == &"acog" else 0.028
	var cy := (sight_point.y + optic.optic_height) - optic_socket.position.y
	var win_h := 0.018
	var win_bottom := cy - win_h * 0.5
	var win_top := cy + win_h * 0.5
	var half_w := 0.0125

	# Two-tier Picatinny rail clamp + recessed upper stem connecting seamlessly to win_bottom.
	var riser_bottom := -0.012
	var clamp_top := minf(win_bottom, 0.004)
	var clamp_h := maxf(clamp_top - riser_bottom, 0.006)
	var clamp_box := BoxMesh.new()
	clamp_box.size = Vector3(0.024, clamp_h, depth + 0.008)
	clamp_box.material = dark
	var clamp_mesh := MeshInstance3D.new()
	clamp_mesh.mesh = clamp_box
	clamp_mesh.position = Vector3(0, riser_bottom + clamp_h * 0.5, 0)
	optic_socket.add_child(clamp_mesh)

	if win_bottom > 0.004:
		var stem_h := win_bottom - 0.004
		var stem_box := BoxMesh.new()
		stem_box.size = Vector3(0.018, stem_h, depth * 0.85)
		stem_box.material = dark
		var stem_mesh := MeshInstance3D.new()
		stem_mesh.mesh = stem_box
		stem_mesh.position = Vector3(0, 0.004 + stem_h * 0.5, 0)
		optic_socket.add_child(stem_mesh)

	var base_box := BoxMesh.new()
	base_box.size = Vector3(half_w * 2.0 + 0.003, 0.003, depth)
	base_box.material = dark
	var base := MeshInstance3D.new()
	base.mesh = base_box
	base.position = Vector3(0, win_bottom + 0.0015, 0)
	optic_socket.add_child(base)

	for side_x: float in [-half_w, half_w]:
		var side_box := BoxMesh.new()
		side_box.size = Vector3(0.0024, win_h + 0.0024, depth)
		side_box.material = dark
		var side_mesh := MeshInstance3D.new()
		side_mesh.mesh = side_box
		side_mesh.position = Vector3(side_x, cy, 0)
		optic_socket.add_child(side_mesh)

	var top_box := BoxMesh.new()
	top_box.size = Vector3(half_w * 2.0 + 0.0024, 0.0024, depth)
	top_box.material = dark
	var top_mesh := MeshInstance3D.new()
	top_mesh.mesh = top_box
	top_mesh.position = Vector3(0, win_top + 0.0012, 0)
	optic_socket.add_child(top_mesh)

	var lens_mat := StandardMaterial3D.new()
	lens_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lens_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lens_mat.albedo_color = Color(0.25, 0.65, 0.85, 0.11)
	var lens_quad := QuadMesh.new()
	lens_quad.size = Vector2(half_w * 1.8, win_h * 0.88)
	lens_quad.material = lens_mat
	var lens := MeshInstance3D.new()
	lens.mesh = lens_quad
	lens.position = Vector3(0, cy, -depth * 0.18)
	optic_socket.add_child(lens)

	var dot_mat := StandardMaterial3D.new()
	dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot_mat.albedo_color = Color(0.18, 1.0, 0.55) if optic.id == &"coyote" else Color(1.0, 0.25, 0.22)
	var dot_mesh := QuadMesh.new()
	dot_mesh.size = Vector2(0.0024, 0.0024)
	dot_mesh.material = dot_mat
	var dot := MeshInstance3D.new()
	dot.mesh = dot_mesh
	dot.position = Vector3(0, cy, 0.0)
	optic_socket.add_child(dot)


func _build_iron_pip() -> void:
	var pip_mat := StandardMaterial3D.new()
	pip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pip_mat.albedo_color = Color(0.22, 1.0, 0.55)
	var pip_mesh := BoxMesh.new()
	pip_mesh.size = Vector3(0.0018, 0.0022, 0.0025)
	pip_mesh.material = pip_mat
	var pip := MeshInstance3D.new()
	pip.name = "IronPip"
	pip.mesh = pip_mesh
	var front_z := muzzle_point.z * (0.78 if data.is_pistol() else 0.72)
	pip.position = Vector3(sight_point.x, sight_point.y - 0.001, front_z)
	add_child(pip)


func _build_barrel_mesh(barrel: AttachmentData) -> float:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.1, 0.11, 0.13)
	metal.metallic = 0.75
	metal.roughness = 0.35
	var length := 0.16 if barrel.id == &"suppressor" else 0.045
	var radius := 0.017 if barrel.id == &"suppressor" else 0.013
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = length
	cyl.radial_segments = 12
	cyl.material = metal
	var mesh := MeshInstance3D.new()
	mesh.mesh = cyl
	mesh.rotation.x = PI * 0.5
	mesh.position = Vector3(0, 0, -length * 0.5)
	barrel_socket.add_child(mesh)
	return length


func _build_laser_module(color: Color) -> void:
	var housing := StandardMaterial3D.new()
	housing.albedo_color = Color(0.12, 0.13, 0.15)
	housing.metallic = 0.5
	housing.roughness = 0.45
	var box := BoxMesh.new()
	box.size = Vector3(0.018, 0.018, 0.048)
	box.material = housing
	var body := MeshInstance3D.new()
	body.mesh = box
	rail_socket.add_child(body)

	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.albedo_color = Color(color.r, color.g, color.b, 0.32)

	var beam_cyl := CylinderMesh.new()
	beam_cyl.top_radius = 0.0014
	beam_cyl.bottom_radius = 0.0014
	beam_cyl.height = 1.0
	beam_cyl.radial_segments = 6
	beam_cyl.material = beam_mat
	_laser_beam = MeshInstance3D.new()
	_laser_beam.mesh = beam_cyl
	_laser_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rail_socket.add_child(_laser_beam)

	var dot_mat := StandardMaterial3D.new()
	dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dot_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dot_mat.albedo_color = Color(color.r, color.g, color.b, 0.95)
	var sphere := SphereMesh.new()
	sphere.radius = 0.018
	sphere.height = 0.036
	sphere.radial_segments = 8
	sphere.rings = 4
	sphere.material = dot_mat
	_laser_dot = MeshInstance3D.new()
	_laser_dot.name = "LaserDot"
	_laser_dot.mesh = sphere
	_laser_dot.layers = 1
	_laser_dot.top_level = true
	_laser_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rail_socket.add_child(_laser_dot)


func _point(along: Vector2) -> Vector3:
	return Vector3(0, along.y - data.grip.y, data.grip.x - along.x) * data.model_scale


## `motion` is how far the magazine has moved from its seat, as a transform in
## the space of the gun the animation was recorded on.
func set_magazine(motion: Transform3D) -> void:
	if _magazine == null:
		return
	var seat := magazine_point - ArmIK.MAGAZINE_POINT + Vector3(0, data.grip.y, -data.grip.x)
	_magazine.transform = Transform3D(Basis.IDENTITY, seat) * motion * Transform3D(Basis.IDENTITY, -seat)


## Revolvers: swings the cylinder out to the left.
func open_cylinder(amount: float) -> void:
	if _magazine == null:
		return
	var hinge := Vector3(-0.004, data.magazine_point.y - 0.022, 0)
	_magazine.transform = Transform3D(Basis.IDENTITY, hinge) * Transform3D(Basis(Vector3.BACK, amount * 1.5)) \
			* Transform3D(Basis.IDENTITY, -hinge)


## 0 = closed, 1 = fully back.
func set_bolt(amount: float) -> void:
	if _bolt != null:
		_bolt.position.z = amount * data.bolt_travel


func fire_flash(with_light: bool) -> void:
	_heat = minf(_heat + 1.0, HEAT_MAX)
	_barrel = minf(_barrel + 1.0, BARREL_MAX)
	_since_shot = 0.0
	if _heat >= SMOKE_HEAT:
		_puff()
	if is_suppressed:
		_flash.scale = Vector3.ONE * 0.25
		_flash.visible = true
		_light.visible = false
		_flash_left = 0.025
		return
	_flash.rotation.z = randf() * TAU
	_flash.scale = Vector3.ONE * randf_range(0.8, 1.25)
	_flash.visible = true
	var allow_light := with_light and Settings.graphics_preset != 0 and Settings.graphics_preset != 4
	_light.visible = allow_light
	_flash_left = 0.045


func _process(delta: float) -> void:
	if _heat > 0.0:
		_heat = maxf(_heat - delta * HEAT_COOL, 0.0)
	_since_shot += delta
	if _barrel > 0.0:
		_barrel = maxf(_barrel - delta * BARREL_COOL, 0.0)
		_barrel_smoke(delta)
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_flash.visible = false
			_light.visible = false
	if _laser_beam != null and is_inside_tree():
		_update_laser()


func _update_laser() -> void:
	if not is_visible_in_tree():
		_laser_beam.visible = false
		_laser_dot.visible = false
		return
	var world := get_world_3d()
	if world == null:
		return
	var from := rail_socket.global_position
	var dir := -rail_socket.global_basis.z.normalized()
	var max_dist := 35.0 if is_first_person else 18.0
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * max_dist, 1 | 2)
	var hit := world.direct_space_state.intersect_ray(query)
	var dist := from.distance_to(hit.position) if hit else max_dist
	var beam_dist := minf(dist, 3.5) if is_first_person else dist
	_laser_beam.visible = beam_dist > 0.05
	_laser_beam.scale = Vector3(1.0, beam_dist, 1.0)
	_laser_beam.rotation = Vector3(PI * 0.5, 0, 0)
	_laser_beam.position = Vector3(0, 0, -beam_dist * 0.5)
	_laser_dot.visible = not hit.is_empty()
	if hit:
		_laser_dot.global_position = hit.position + hit.normal * 0.012


## First-person copies render directly on the main camera using z_clip_scale and
## fov_override so they match full world lighting/tonemapping without clipping into walls.
func make_first_person(fov := 75.0) -> void:
	is_first_person = true
	_fp_materials = prepare_first_person(self, fov)
	_build_smoke()
	_build_wisps()


func set_fov_override(fov: float) -> void:
	for mat in _fp_materials:
		if is_instance_valid(mat):
			mat.fov_override = fov


static func prepare_first_person(root: Node, fov := 75.0) -> Array[BaseMaterial3D]:
	var materials: Array[BaseMaterial3D] = []
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mesh.name == "LaserDot":
			mesh.layers = 1
			continue
		mesh.layers = 1
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(surface) as BaseMaterial3D
			if source == null:
				continue
			var material := source.duplicate() as BaseMaterial3D
			material.use_z_clip_scale = true
			material.z_clip_scale = 0.35
			material.use_fov_override = true
			material.fov_override = fov
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			# Full metal mirrors the blue sky too strongly this close.
			if material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
				material.metallic = 0.45
			if material.normal_enabled:
				material.normal_scale = maxf(material.normal_scale, 1.15)
			mesh.set_surface_override_material(surface, material)
			materials.append(material)
	return materials


func _build_flash() -> void:
	if _flash_material == null:
		_flash_material = StandardMaterial3D.new()
		_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_flash_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_flash_material.albedo_texture = Effects.flash_texture()
		_flash_material.albedo_color = Color(1.0, 0.82, 0.5)
	var size := 0.2 if data.is_pistol() else 0.3
	_flash = Node3D.new()
	_flash.position = muzzle_point + Vector3(0, 0, -0.03)
	add_child(_flash)
	# One star facing the shooter and two blades along the barrel.
	for index in 3:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * size if index == 0 else Vector2(size * 1.7, size * 0.6)
		quad.material = _flash_material
		var view := MeshInstance3D.new()
		view.mesh = quad
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if index > 0:
			view.rotation = Vector3(0, PI * 0.5, 0)
			view.position.z = -size * 0.6
			view.basis = Basis(Vector3.BACK, PI * 0.5 * index) * view.basis
		_flash.add_child(view)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.7, 0.35)
	_light.light_energy = 3.0
	_light.omni_range = 7.0
	_light.position = muzzle_point + Vector3(0, 0.05, -0.15)
	add_child(_light)
	_flash.visible = false
	_light.visible = false


## Faint smoke off the muzzle during sustained fire, one small burst per shot.
## A steady emitter draws its unborn particles as a black ball on the muzzle.
## Smoke off a hot barrel: puffs start once the shooting stops and thin out as it cools.
func _barrel_smoke(delta: float) -> void:
	if _wisps.is_empty() or Settings.particles_quality == 0 or _since_shot < WISP_AFTER_SHOT:
		return
	if _barrel < BARREL_SMOKE_FROM or not is_visible_in_tree():
		return
	_wisp_wait -= delta
	if _wisp_wait > 0.0:
		return
	var heat := clampf((_barrel - BARREL_SMOKE_FROM) / (BARREL_MAX - BARREL_SMOKE_FROM), 0.0, 1.0)
	_wisp_wait = lerpf(0.22, 0.07, heat) * randf_range(0.8, 1.25)
	var wisp := _wisps[_next_wisp]
	_next_wisp = (_next_wisp + 1) % _wisps.size()
	var ramp := wisp.color_ramp
	ramp.set_color(0, Color(0.86, 0.86, 0.88, 0.0))
	ramp.set_color(1, Color(0.86, 0.86, 0.88, lerpf(0.12, 0.3, heat)))
	ramp.set_color(2, Color(0.86, 0.86, 0.88, 0.0))
	wisp.visible = true
	wisp.restart()
	wisp.emitting = true


func _build_wisps() -> void:
	var grow := Curve.new()
	grow.max_value = 3.0
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 2.6))
	var material := StandardMaterial3D.new()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = Effects.soft_texture()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.06
	quad.material = material
	for i in WISP_PUFFS:
		# Each wisp has its own ramp so its strength can follow the barrel heat.
		var fade := Gradient.new()
		fade.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
		fade.colors = PackedColorArray([Color(0.86, 0.86, 0.88, 0.0), Color(0.86, 0.86, 0.88, 0.2), Color(0.86, 0.86, 0.88, 0.0)])
		var wisp := CPUParticles3D.new()
		wisp.name = "BarrelWisp%d" % i
		wisp.emitting = false
		wisp.one_shot = true
		wisp.explosiveness = 1.0
		wisp.amount = 4
		wisp.lifetime = 2.2
		wisp.local_coords = false
		# Straight up in the world, whatever way the gun points.
		wisp.particle_flag_align_y = false
		wisp.direction = Vector3.UP
		wisp.spread = 12.0
		wisp.initial_velocity_min = 0.05
		wisp.initial_velocity_max = 0.14
		wisp.gravity = Vector3(randf_range(-0.04, 0.04), 0.22, randf_range(-0.04, 0.04))
		wisp.damping_min = 0.02
		wisp.damping_max = 0.06
		wisp.angle_max = 360.0
		wisp.angular_velocity_min = -40.0
		wisp.angular_velocity_max = 40.0
		wisp.scale_amount_min = 0.7
		wisp.scale_amount_max = 1.1
		wisp.scale_amount_curve = grow
		wisp.color_ramp = fade
		wisp.mesh = quad
		wisp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wisp.position = muzzle_point + Vector3(0, 0.004, 0.012)
		wisp.visible = false
		add_child(wisp)
		_wisps.append(wisp)


func _build_smoke() -> void:
	var grow := Curve.new()
	grow.max_value = 2.0
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(1.0, 2.0))
	var fade := Gradient.new()
	fade.set_color(0, Color(0.8, 0.8, 0.82, 0.16))
	fade.set_color(1, Color(0.8, 0.8, 0.82, 0.0))
	var material := StandardMaterial3D.new()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = Effects.soft_texture()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.1
	quad.material = material
	for i in SMOKE_PUFFS:
		var puff := CPUParticles3D.new()
		puff.name = "MuzzleSmoke%d" % i
		puff.emitting = false
		puff.one_shot = true
		puff.explosiveness = 1.0
		puff.amount = 3
		puff.lifetime = 0.8
		puff.local_coords = false
		puff.direction = Vector3(0, 0.3, -1.0)
		puff.spread = 16.0
		puff.initial_velocity_min = 0.2
		puff.initial_velocity_max = 0.6
		puff.gravity = Vector3(0, 0.35, 0)
		puff.angle_max = 360.0
		puff.scale_amount_min = 0.6
		puff.scale_amount_max = 1.0
		puff.scale_amount_curve = grow
		puff.color_ramp = fade
		puff.mesh = quad
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puff.position = muzzle_point + Vector3(0, 0, -0.02)
		puff.visible = false
		add_child(puff)
		_smoke.append(puff)


func _puff() -> void:
	if _smoke.is_empty() or Settings.particles_quality == 0:
		return
	var puff := _smoke[_next_smoke]
	_next_smoke = (_next_smoke + 1) % _smoke.size()
	puff.visible = true
	puff.restart()
	puff.emitting = true
