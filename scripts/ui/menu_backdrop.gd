extends SubViewportContainer
## Lobby scene behind the main menu: both team soldiers stand under a dusk sky holding the
## selected loadout, and the camera drifts slowly, as in the Bullet Force and CS2 lobbies.
## Loaded by path from main_menu.gd, so it needs no class registration in the editor.

const TEAM_COLORS: Array[Color] = [Color(0.3, 0.3, 0.3), Color(0.4, 0.62, 0.3)]
const LOOK_AT := Vector3(0.15, 1.15, 0.0)

var _viewport: SubViewport
var _camera: Camera3D
var _rigs: Array[SoldierRig] = []
var _time := 0.0


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)
	_build_world()
	for i in 2:
		var rig := SoldierRig.new()
		_viewport.add_child(rig)
		rig.position = Vector3(-0.55 + 1.25 * i, 0.0, -0.4 * i)
		# Rigs face -Z; turn them round to face the camera.
		rig.rotation.y = PI + deg_to_rad(28.0 - 52.0 * i)
		rig.reset()
		rig.set_color(TEAM_COLORS[i])
		_rigs.append(rig)
	show_loadout(Game.weapon(Game.primary), Game.primary_attachments, Game.weapon(Game.secondary), Game.secondary_attachments)


## The front soldier holds the primary, the one behind the secondary.
func show_loadout(primary: WeaponData, primary_mods: Dictionary, secondary: WeaponData, secondary_mods: Dictionary) -> void:
	if _rigs.size() < 2:
		return
	_rigs[0].set_weapon(primary, primary_mods)
	_rigs[1].set_weapon(secondary, secondary_mods)


func _process(delta: float) -> void:
	_time += delta
	for rig in _rigs:
		rig.update_motion(Vector3.ZERO, 0.0, false, true, delta)
	var sway := Vector3(sin(_time * 0.21) * 0.35, sin(_time * 0.33) * 0.06, cos(_time * 0.17) * 0.15)
	_camera.position = Vector3(1.2, 1.45, 3.4) + sway
	_camera.look_at(LOOK_AT, Vector3.UP)


func _build_world() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.16, 0.22, 0.32)
	sky_material.sky_horizon_color = Color(0.72, 0.52, 0.38)
	sky_material.ground_horizon_color = Color(0.3, 0.26, 0.24)
	sky_material.ground_bottom_color = Color(0.08, 0.08, 0.09)
	sky_material.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 1.1
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.5, 0.42, 0.36)
	environment.fog_density = 0.02
	var world := WorldEnvironment.new()
	world.environment = environment
	_viewport.add_child(world)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.86, 0.7)
	sun.light_energy = 1.7
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 20.0
	sun.rotation = Vector3(deg_to_rad(-32.0), deg_to_rad(-140.0), 0.0)
	_viewport.add_child(sun)
	# Cold rim light from behind picks the soldiers out of the dusk.
	var rim := OmniLight3D.new()
	rim.light_color = Color(0.45, 0.7, 1.0)
	rim.light_energy = 2.2
	rim.omni_range = 6.0
	rim.position = Vector3(-1.2, 2.2, -2.2)
	_viewport.add_child(rim)

	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.2, 0.2, 0.21)
	floor_material.roughness = 0.92
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(60, 60)
	floor_mesh.material = floor_material
	var ground := MeshInstance3D.new()
	ground.mesh = floor_mesh
	_viewport.add_child(ground)
	# A few crates and a wall give the eye something behind the soldiers.
	var crate_material := StandardMaterial3D.new()
	crate_material.albedo_color = Color(0.42, 0.33, 0.22)
	crate_material.roughness = 0.85
	var wall_material := StandardMaterial3D.new()
	wall_material.albedo_color = Color(0.36, 0.34, 0.32)
	wall_material.roughness = 0.95
	for spec: Array in [[Vector3(-2.6, 0.6, -2.2), Vector3(1.2, 1.2, 1.2), crate_material],
			[Vector3(-2.3, 1.75, -2.4), Vector3(0.9, 1.1, 0.9), crate_material],
			[Vector3(2.8, 0.5, -1.8), Vector3(1.0, 1.0, 1.4), crate_material],
			[Vector3(0.0, 2.0, -5.5), Vector3(14.0, 4.0, 0.4), wall_material]]:
		var box := BoxMesh.new()
		box.size = spec[1] as Vector3
		box.material = spec[2] as Material
		var view := MeshInstance3D.new()
		view.mesh = box
		view.position = spec[0] as Vector3
		_viewport.add_child(view)

	_camera = Camera3D.new()
	_camera.fov = 42.0
	_camera.current = true
	_viewport.add_child(_camera)
	_camera.position = Vector3(1.2, 1.45, 3.4)
	_camera.look_at(LOOK_AT, Vector3.UP)
