class_name Grenade
extends RigidBody3D
## Frag grenade: bounces, then explodes after its fuse.

const FUSE := 2.6
const RADIUS := 6.5
const DAMAGE := 130.0

var thrower: Combatant
var _fuse_left := FUSE


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	mass = 0.4
	continuous_cd = true
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.bounce = 0.35
	physics_material_override.friction = 0.8
	angular_damp = 3.0
	var sphere := SphereShape3D.new()
	sphere.radius = 0.09
	var shape := CollisionShape3D.new()
	shape.shape = sphere
	add_child(shape)
	var view := (preload("res://assets/weapons/grenade.glb") as PackedScene).instantiate() as Node3D
	view.position.z = 0.033
	add_child(view)
	angular_velocity = Vector3(randf_range(-9, 9), randf_range(-4, 4), randf_range(-9, 9))


func _physics_process(delta: float) -> void:
	_fuse_left -= delta
	if _fuse_left <= 0.0:
		explode(get_parent() as Effects, global_position, RADIUS, DAMAGE, thrower, "Grenade")
		queue_free()


## Radial damage with wall occlusion. Also used by the airstrike.
static func explode(root: Effects, at: Vector3, radius: float, damage: float, owner_: Combatant, label: String) -> void:
	root.explosion(at, radius)
	Sfx.play_at(&"explosion", at, 1.0, 6.0)
	var space := root.get_world_3d().direct_space_state
	for node in root.get_tree().get_nodes_in_group("combatants"):
		var target := node as Combatant
		var distance := at.distance_to(target.chest_position())
		if target is Player:
			(target as Player).shake(clampf(1.4 - distance / (radius * 3.0), 0.0, 1.0))
		if not target.alive or distance > radius:
			continue
		var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.15, target.chest_position(), 1)
		if space.intersect_ray(query).is_empty():
			var blast_dir := (target.chest_position() - at).normalized()
			target._last_hit_impulse = (blast_dir + Vector3.UP * 0.45).normalized() * 14.0
			target._last_hit_zone = &"chest"
			target._last_hit_blast = true
			target.take_damage(damage * (1.0 - 0.75 * distance / radius), owner_, false, label, at)
