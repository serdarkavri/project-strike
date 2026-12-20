class_name Arena
extends NavigationRegion3D
## "Depot": an original 60 x 60 m map. HALF_* lists describe one half; the other
## half is the same layout rotated 180 degrees, so both teams get equal ground.

const HALF_SIZE := 30.0
const WALL_HEIGHT := 5.0
const TILE_METRES := 2.4
const SURFACES: Dictionary = {
	"floor": Effects.Surface.CONCRETE, "asphalt": Effects.Surface.CONCRETE,
	"concrete": Effects.Surface.CONCRETE, "brick": Effects.Surface.CONCRETE, "plaster": Effects.Surface.CONCRETE,
	"container": Effects.Surface.METAL, "metal": Effects.Surface.METAL, "roof": Effects.Surface.METAL,
	"wood": Effects.Surface.WOOD, "barrel": Effects.Surface.METAL,
	"sand": Effects.Surface.CONCRETE, "stone": Effects.Surface.CONCRETE, "dirt": Effects.Surface.CONCRETE,
	"gas_can": Effects.Surface.METAL, "ammo_box": Effects.Surface.METAL,
}

## [centre, size, tint, material name]
const HALF_BOXES: Array = [
	[Vector3(8, 1.25, -6), Vector3(6, 2.5, 2.4), Color(0.95, 0.33, 0.2), "container"],
	[Vector3(9.5, 3.75, -6), Vector3(6, 2.5, 2.4), Color(0.25, 0.5, 0.85), "container"],
	[Vector3(14, 1.25, 3), Vector3(2.4, 2.5, 6), Color(0.3, 0.65, 0.42), "container"],
	[Vector3(4, 0.6, -13), Vector3(1.2, 1.2, 1.2), Color(1, 1, 1), "wood"],
	[Vector3(5.3, 0.6, -13.2), Vector3(1.2, 1.2, 1.2), Color(1, 1, 1), "wood"],
	[Vector3(4.6, 1.8, -13.1), Vector3(1.2, 1.2, 1.2), Color(1, 1, 1), "wood"],
	[Vector3(-3, 0.55, -8), Vector3(5, 1.1, 0.5), Color(1, 1, 1), "concrete"],
	[Vector3(4.5, 1.6, 2.5), Vector3(0.9, 3.2, 0.9), Color(1, 1, 1), "concrete"],
	[Vector3(24, 0.6, -5), Vector3(1.2, 1.2, 4), Color(1, 1, 1), "concrete"],
	[Vector3(0, 1.25, -19), Vector3(6, 2.5, 2.4), Color(0.98, 0.74, 0.22), "container"],
	[Vector3(-9, 0.55, -21), Vector3(0.5, 1.1, 4), Color(1, 1, 1), "concrete"],
	[Vector3(-24, 0.6, -5), Vector3(1.2, 1.2, 1.2), Color(1, 1, 1), "wood"],
	[Vector3(20, 1, -18), Vector3(8, 2, 8), Color(1, 1, 1), "metal"],
	[Vector3(23.8, 2.5, -18), Vector3(0.4, 1, 8), Color(1, 1, 1), "concrete"],
]
## Oil drums, standing on the floor.
const HALF_BARRELS: Array[Vector3] = [Vector3(11.8, 0, -4.3), Vector3(12.5, 0, -4.6), Vector3(-3.6, 0, -19.6),
	Vector3(-22.9, 0, -5.2), Vector3(-13.2, 0, -8.6), Vector3(15.6, 0, 5.4)]
const CONTAINER := preload("res://assets/props/container.glb")
const CRATE := preload("res://assets/props/crate.glb")
const BARREL := preload("res://assets/props/barrel.glb")
const GAS_CAN := preload("res://assets/props/gas_can.glb")
const AMMO_BOX := preload("res://assets/props/ammo_box.glb")
const BARRIERS: Array[PackedScene] = [preload("res://assets/props/barrier.glb"), preload("res://assets/props/barrier_y.glb")]
const HALF_GAS_CANS: Array[Vector3] = [Vector3(6.2, 0, -13.0), Vector3(11.1, 0, -4.5), Vector3(-23.3, 0, -4.6)]
const HALF_AMMO_BOXES: Array[Vector3] = [Vector3(3.2, 0, -13.1), Vector3(-13.5, 0, -11.5), Vector3(19.5, 2.0, -17.5)]
## [low end centre, horizontal run along +X, rise, width]
const HALF_RAMPS: Array = [[Vector3(9.5, 0, -18), 6.5, 2.0, 3.0]]
const HALF_BUILDINGS: Array = [Vector3(-16, 0, -14)]
const HALF_SPAWNS: Array[Vector3] = [Vector3(0, 0, -26), Vector3(-5, 0, -27), Vector3(5, 0, -26),
	Vector3(-12, 0, -26), Vector3(12, 0, -26), Vector3(-25, 0, -25), Vector3(26, 0, -26), Vector3(-26, 0, -10),
	Vector3(27, 0, -10)]
const CONQUEST_POINTS: Array[Vector3] = [Vector3(-16, 0, -14), Vector3(0, 0, 0), Vector3(16, 0, 14)]

## Spawn transforms per side (index 0 = -Z side, index 1 = +Z side).
var spawns: Array = [[], []]
## Top-down footprints for the minimap.
var footprints: Array[Rect2] = []
var conquest_points: Array[Vector3] = CONQUEST_POINTS.duplicate()
var map_bounds := AABB(Vector3(-32, -2, -32), Vector3(64, 16, 64))
var bsp_info: Dictionary = {}

var _materials: Dictionary[String, StandardMaterial3D] = {}
var _environment: Environment
var _sun: DirectionalLight3D


func _ready() -> void:
	_build_lighting()
	var loaded_bsp := false
	if Game.map_id != "depot" and FileAccess.file_exists(Game.map_id):
		bsp_info = BspLoader.load_into(self, Game.map_id)
		loaded_bsp = bsp_info.get("ok", false)
		if not loaded_bsp:
			push_warning("BSP load failed (%s): %s — falling back to Depot" % [Game.map_id, bsp_info.get("error", "")])
	if not loaded_bsp:
		_build_depot()
	_bake_navigation()
	Settings.applied.connect(_apply_graphics_settings)
	_apply_graphics_settings()


func _build_depot() -> void:
	conquest_points = CONQUEST_POINTS.duplicate()
	map_bounds = AABB(Vector3(-32, -2, -32), Vector3(64, 16, 64))
	_box(Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 0)), Vector3(64, 1, 64), Color(0.66, 0.63, 0.59), "floor", false)
	for side in 2:
		var turn := Transform3D(Basis(Vector3.UP, PI * side), Vector3.ZERO)
		_build_half(turn, side)


func _exit_tree() -> void:
	if Settings.applied.is_connected(_apply_graphics_settings):
		Settings.applied.disconnect(_apply_graphics_settings)


func _apply_graphics_settings() -> void:
	if _environment != null:
		_environment.fog_enabled = Settings.fog_enabled
		_environment.adjustment_enabled = not is_equal_approx(Settings.brightness, 1.0)
		_environment.adjustment_brightness = Settings.brightness
	if _sun != null:
		_sun.shadow_enabled = Settings.shadows_enabled
		var shadow_dists := [30.0, 60.0, 90.0]
		_sun.directional_shadow_max_distance = shadow_dists[clampi(Settings.shadow_quality, 0, 2)]


func random_point() -> Vector3:
	var side: Array = spawns[randi() % 2]
	if randf() < 0.45 and not conquest_points.is_empty():
		return conquest_points[randi() % conquest_points.size()]
	return (side[randi() % side.size()] as Transform3D).origin


func _build_half(turn: Transform3D, side: int) -> void:
	var edge := HALF_SIZE + 0.5
	_box(turn * Transform3D(Basis.IDENTITY, Vector3(0, WALL_HEIGHT * 0.5, -edge)), Vector3(62, WALL_HEIGHT, 1), Color(0.78, 0.79, 0.8), "concrete")
	_box(turn * Transform3D(Basis.IDENTITY, Vector3(-edge, WALL_HEIGHT * 0.5, 0)), Vector3(1, WALL_HEIGHT, 62), Color(0.78, 0.79, 0.8), "concrete")
	for item: Array in HALF_BOXES:
		_box(turn * Transform3D(Basis.IDENTITY, item[0]), item[1], item[2], item[3])
	for spot in HALF_BARRELS:
		_box(turn * Transform3D(Basis.IDENTITY, spot + Vector3.UP * 0.5), Vector3(0.62, 1.0, 0.62), Color(1, 1, 1), "barrel", false)
	for spot in HALF_GAS_CANS:
		_box(turn * Transform3D(Basis.IDENTITY, spot + Vector3.UP * 0.24), Vector3(0.32, 0.48, 0.22), Color(1, 1, 1), "gas_can", false)
	for spot in HALF_AMMO_BOXES:
		_box(turn * Transform3D(Basis.IDENTITY, spot + Vector3.UP * 0.16), Vector3(0.46, 0.32, 0.32), Color(1, 1, 1), "ammo_box", false)
	for item: Array in HALF_RAMPS:
		_ramp(turn, item[0], item[1], item[2], item[3])
	for centre: Vector3 in HALF_BUILDINGS:
		_building(turn, centre)
	for point in HALF_SPAWNS:
		var at := turn * point
		var facing := Basis.looking_at(Vector3(-at.x * 0.4, 0, -at.z).normalized())
		spawns[side].append(Transform3D(facing, at + Vector3.UP * 0.05))


func _building(turn: Transform3D, centre: Vector3) -> void:
	var color := Color(1.0, 0.93, 0.82)
	var width := 11.0
	var depth := 9.0
	var height := 3.4
	var door := 2.4
	for sign_: float in [-1.0, 1.0]:
		# Long walls with a centred doorway.
		var part := (width - door) * 0.5
		for half: float in [-1.0, 1.0]:
			var x := half * (door + part) * 0.5
			_box(turn * Transform3D(Basis.IDENTITY, centre + Vector3(x, height * 0.5, sign_ * depth * 0.5)), Vector3(part, height, 0.4), color, "plaster")
		_box(turn * Transform3D(Basis.IDENTITY, centre + Vector3(0, height - 0.4, sign_ * depth * 0.5)), Vector3(door, 0.8, 0.4), color, "plaster", false)
		# Side walls with a window gap.
		var wall_x := sign_ * width * 0.5
		_box(turn * Transform3D(Basis.IDENTITY, centre + Vector3(wall_x, 0.55, 0)), Vector3(0.4, 1.1, depth), color, "plaster")
		_box(turn * Transform3D(Basis.IDENTITY, centre + Vector3(wall_x, height - 0.5, 0)), Vector3(0.4, 1.0, depth), color, "plaster", false)
		for z: float in [-1.0, 1.0]:
			_box(turn * Transform3D(Basis.IDENTITY, centre + Vector3(wall_x, height * 0.5, z * 3.2)), Vector3(0.4, height, 2.6), color, "plaster", false)
	_box(turn * Transform3D(Basis.IDENTITY, centre + Vector3(0, height + 0.15, 0)), Vector3(width + 0.6, 0.3, depth + 0.6), Color(0.75, 0.75, 0.78), "roof", false)
	_box(turn * Transform3D(Basis.IDENTITY, centre + Vector3(3.4, 0.5, 2.4)), Vector3(2, 1, 1), Color(1, 1, 1), "wood", false)


func _ramp(turn: Transform3D, low: Vector3, run: float, rise: float, width: float) -> void:
	var angle := atan2(rise, run)
	var thickness := 0.3
	var length := Vector2(run, rise).length()
	var tilt := Basis(Vector3.BACK, angle)
	var centre := low + Vector3(run * 0.5, rise * 0.5, 0) - tilt.y * thickness * 0.5
	_box(turn * Transform3D(tilt, centre), Vector3(length, thickness, width), Color(0.9, 0.9, 0.92), "metal", false)


func _box(at: Transform3D, size: Vector3, tint: Color, kind: String, on_minimap := true) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.transform = at
	body.set_meta("surface", SURFACES[kind])
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	if not _add_model(body, size, tint, kind):
		var view := MeshInstance3D.new()
		view.mesh = _box_mesh(size)
		view.material_override = _material(kind, tint)
		body.add_child(view)
	add_child(body)
	if on_minimap:
		footprints.append(Rect2(at.origin.x - size.x * 0.5, at.origin.z - size.z * 0.5, size.x, size.z))


## Dresses a collision box with a real model, repeated along its long side.
func _add_model(body: StaticBody3D, size: Vector3, tint: Color, kind: String) -> bool:
	var scene: PackedScene
	var unit := 1.0
	match kind:
		"container":
			scene = CONTAINER
			unit = 6.0
		"wood":
			scene = CRATE
			unit = minf(size.x, size.z)
		"barrel":
			scene = BARREL
			unit = 0.62
		"gas_can":
			scene = GAS_CAN
			unit = 0.32
		"ammo_box":
			scene = AMMO_BOX
			unit = 0.46
		"concrete":
			if size.y > 1.15 or minf(size.x, size.z) > 0.55:
				return false
			scene = BARRIERS[randi() % 2]
			unit = 2.2
	if scene == null:
		return false
	var along_x := size.x > size.z
	var length := maxf(size.x, size.z)
	var count := maxi(roundi(length / unit), 1)
	for i in count:
		var holder := Node3D.new()
		var model := scene.instantiate() as Node3D
		var mesh := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var rel := Transform3D.IDENTITY
		var cur: Node3D = mesh
		while cur != null and cur != model:
			rel = cur.transform * rel
			cur = cur.get_parent() as Node3D
		var bounds := rel * mesh.mesh.get_aabb()
		var part := Vector3(minf(size.x, size.z), size.y, length / count)
		model.position = -bounds.get_center()
		holder.add_child(model)
		holder.basis = Basis(Vector3.UP, PI * 0.5 if along_x else 0.0) * Basis.from_scale(part / bounds.size)
		var offset := (i + 0.5) * part.z - length * 0.5
		holder.position = Vector3(offset, 0, 0) if along_x else Vector3(0, 0, offset)
		if kind == "container":
			mesh.material_override = _tinted(mesh.mesh.surface_get_material(0), tint)
		body.add_child(holder)
	return true


func _tinted(source: Material, tint: Color) -> StandardMaterial3D:
	var key := "container" + tint.to_html()
	if not _materials.has(key):
		var copy := source.duplicate() as StandardMaterial3D
		copy.albedo_color = tint
		_materials[key] = copy
	return _materials[key]


## A box whose UVs are in metres, so textures keep their real scale on any
## size.
func _box_mesh(size: Vector3) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in 3:
		for direction: float in [-1.0, 1.0]:
			var normal := Vector3.ZERO
			normal[axis] = direction
			var up := Vector3.UP if axis != 1 else Vector3.FORWARD
			var side := up.cross(normal)
			var half_side := absf(side.dot(size)) * 0.5
			var half_up := absf(up.dot(size)) * 0.5
			tool.set_normal(normal)
			for corner: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				tool.set_uv(Vector2((corner.x + 1.0) * half_side / TILE_METRES, (1.0 - corner.y) * half_up / TILE_METRES))
				tool.add_vertex(normal * absf(normal.dot(size)) * 0.5 + side * corner.x * half_side + up * corner.y * half_up)
	tool.generate_tangents()
	return tool.commit()


func _bake_navigation() -> void:
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	mesh.cell_size = 0.25
	mesh.cell_height = 0.25
	mesh.agent_radius = 0.5
	mesh.agent_height = 1.75
	mesh.agent_max_climb = 0.25
	mesh.agent_max_slope = 40.0
	navigation_mesh = mesh
	bake_navigation_mesh(false)


func _build_lighting() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.27, 0.44, 0.68)
	sky_material.sky_horizon_color = Color(0.83, 0.79, 0.72)
	sky_material.ground_horizon_color = Color(0.7, 0.66, 0.6)
	sky_material.ground_bottom_color = Color(0.3, 0.28, 0.26)
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	_environment = environment
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.78, 0.8, 0.86)
	environment.ambient_light_energy = 0.75
	environment.fog_enabled = Settings.fog_enabled
	environment.fog_light_color = Color(0.78, 0.78, 0.76)
	environment.fog_density = 0.0035
	environment.fog_sky_affect = 0.0
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var holder := WorldEnvironment.new()
	holder.environment = environment
	add_child(holder)
	var sun := DirectionalLight3D.new()
	_sun = sun
	sun.rotation_degrees = Vector3(-52, 38, 0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.0
	sun.shadow_enabled = Settings.shadows_enabled
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 0.9
	sun.shadow_blur = 1.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)


func _material(kind: String, tint: Color) -> StandardMaterial3D:
	var key := kind + tint.to_html()
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = tint
		material.albedo_texture = load("res://assets/textures/%s_color.jpg" % kind)
		material.normal_enabled = true
		material.normal_texture = load("res://assets/textures/%s_normal.jpg" % kind)
		# Packed map: red = occlusion, green = roughness, blue = metal.
		var packed: Texture2D = load("res://assets/textures/%s_orm.jpg" % kind)
		material.ao_enabled = true
		material.ao_texture = packed
		material.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		material.roughness_texture = packed
		material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		material.metallic = 0.2 if SURFACES[kind] == Effects.Surface.METAL else 0.0
		material.metallic_specular = 0.35 if SURFACES[kind] == Effects.Surface.METAL else 0.12
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_materials[key] = material
	return _materials[key]
