class_name Grenade
extends RigidBody3D
## Frag grenade: bounces, then explodes after its fuse.

const FUSE := 2.6
const RADIUS := 6.5
const DAMAGE := 130.0
## Ragdoll shove per point of blast damage, and its bounds in N*s (SoldierRig caps it too).
const BLAST_KNOCK := 0.2
const BLAST_IMPULSE_MIN := 6.0
const BLAST_IMPULSE_MAX := 32.0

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
			# Close blasts throw harder; the push leans upward and never into the floor.
			var away := target.chest_position() - at
			away.y = maxf(away.y, 0.0)
			var blast_dir := (away.normalized() + Vector3.UP * 0.6).normalized()
			var near := 1.0 - distance / radius
			target._last_hit_impulse = blast_dir * clampf(damage * (0.35 + 0.65 * near) * BLAST_KNOCK, BLAST_IMPULSE_MIN, BLAST_IMPULSE_MAX)
			target._last_hit_zone = &"chest"
			target._last_hit_bone = &""
			target._last_hit_blast = true
			target._wound_local = target.to_local(target.chest_position() - away.normalized() * 0.2)
			target.take_damage(damage * (1.0 - 0.75 * distance / radius), owner_, false, label, at)
