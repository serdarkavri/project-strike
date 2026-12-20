class_name DroppedWeapon
extends RigidBody3D
## Ground pickup spawned when a combatant dies or swaps weapons.

var weapon_data: WeaponData
var ammo := 0
var reserve := 0
var attachments: Dictionary = {}
var lifetime := 25.0

var _ring: MeshInstance3D
var _age := 0.0


static func create(state: WeaponState, at: Transform3D, throw_vel: Vector3, spin := Vector3.ZERO) -> DroppedWeapon:
	var pickup := DroppedWeapon.new()
	pickup.weapon_data = state.data
	pickup.ammo = state.ammo
	pickup.reserve = state.reserve
	pickup.attachments = state.attachments.duplicate()
	pickup.global_transform = at
	pickup.linear_velocity = throw_vel
	pickup.angular_velocity = spin
	return pickup


func _ready() -> void:
	collision_layer = 16  # layer 5: pickups
	collision_mask = 1    # world
	mass = 2.5
	linear_damp = 1.2
	angular_damp = 3.0
	# The model lies on its side (rolled a quarter turn), origin at the grip, muzzle towards -Z.
	var box := BoxShape3D.new()
	var shape := CollisionShape3D.new()
	var length := 0.6
	var centre := 0.0
	if weapon_data != null:
		var scale := weapon_data.model_scale
		length = (weapon_data.muzzle.x + 0.06) * scale
		centre = (weapon_data.grip.x - weapon_data.muzzle.x * 0.5) * scale
	box.size = Vector3(0.26 * (weapon_data.model_scale if weapon_data != null else 1.0), 0.08, length)
	shape.shape = box
	shape.position = Vector3(0.02, 0.0, centre)
	add_child(shape)

	if weapon_data != null:
		var model := WeaponModel.build(weapon_data, attachments)
		model.rotation.z = PI * 0.5
		add_child(model)

	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 0.42
	ring_mesh.bottom_radius = 0.42
	ring_mesh.height = 0.02
	ring_mesh.radial_segments = 16
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.18, 0.9, 0.62, 0.35)
	ring_mesh.material = mat
	_ring = MeshInstance3D.new()
	_ring.mesh = ring_mesh
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)


func _process(delta: float) -> void:
	_age += delta
	if _ring != null:
		var pulse := 0.85 + 0.15 * sin(_age * 5.0)
		_ring.global_position = global_position + Vector3(0, -0.05, 0)
		_ring.global_rotation = Vector3.ZERO
		_ring.scale = Vector3(pulse, 1.0, pulse)
	if _age >= lifetime:
		queue_free()
