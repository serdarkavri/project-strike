class_name HelmetSplit
extends RefCounted
## Cuts the helmet out of the soldier's gear surface so it can be shot off the head.
## The helmet is the head-weighted piece of the gear mesh that is a wide, shell-shaped dome.

const GEAR_SURFACE := 0
## Size window of the helmet shell in metres, and the triangle budget of the pieces to cut.
const SHELL_MIN := Vector3(0.18, 0.15, 0.2)
const SHELL_MAX := Vector3(0.26, 0.24, 0.32)

static var _cache: Dictionary = {}


## Returns {"body": ArrayMesh, "helmet": ArrayMesh, "bind": Transform3D} or an empty dictionary.
## `bind` maps mesh space into the head bone's space.
static func split(mesh: ArrayMesh, skin: Skin) -> Dictionary:
	if _cache.has(mesh):
		return _cache[mesh]
	var out := _build(mesh, skin)
	_cache[mesh] = out
	return out


static func _find(par: PackedInt32Array, x: int) -> int:
	while par[x] != x:
		par[x] = par[par[x]]
		x = par[x]
	return x


static func _build(mesh: ArrayMesh, skin: Skin) -> Dictionary:
	if mesh == null or skin == null or mesh.get_surface_count() <= GEAR_SURFACE:
		return {}
	var head_bind := -1
	for b in skin.get_bind_count():
		if str(skin.get_bind_name(b)) == "Head":
			head_bind = b
	if head_bind < 0:
		return {}
	var arrays := mesh.surface_get_arrays(GEAR_SURFACE)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	if bones.size() != verts.size() * 4:
		return {}
	var on_head := PackedByteArray()
	on_head.resize(verts.size())
	for i in verts.size():
		var share := 0.0
		for k in 4:
			if bones[i * 4 + k] == head_bind:
				share += weights[i * 4 + k]
		on_head[i] = 1 if share > 0.5 else 0
	# Connected pieces; vertices on the same spot belong together.
	var parent := PackedInt32Array()
	parent.resize(verts.size())
	for i in verts.size():
		parent[i] = i
	var seen := {}
	for i in verts.size():
		var key := Vector3i((verts[i] * 2000.0).round())
		if seen.has(key):
			parent[_find(parent, i)] = _find(parent, seen[key])
		else:
			seen[key] = i
	for t in range(0, index.size(), 3):
		parent[_find(parent, index[t + 1])] = _find(parent, index[t])
		parent[_find(parent, index[t + 2])] = _find(parent, index[t])
	var boxes := {}
	for t in range(0, index.size(), 3):
		if on_head[index[t]] == 0 or on_head[index[t + 1]] == 0 or on_head[index[t + 2]] == 0:
			continue
		var root := _find(parent, index[t])
		var box: AABB = boxes.get(root, AABB(verts[index[t]], Vector3.ZERO))
		for k in 3:
			box = box.expand(verts[index[t + k]])
		boxes[root] = box
	var cut := {}
	for root: int in boxes:
		var size: Vector3 = (boxes[root] as AABB).size
		if size.x >= SHELL_MIN.x and size.y >= SHELL_MIN.y and size.z >= SHELL_MIN.z \
				and size.x <= SHELL_MAX.x and size.y <= SHELL_MAX.y and size.z <= SHELL_MAX.z:
			cut[root] = true
	if cut.is_empty():
		return {}
	var body_index := PackedInt32Array()
	var helmet_index := PackedInt32Array()
	for t in range(0, index.size(), 3):
		var target := helmet_index if cut.has(_find(parent, index[t])) and on_head[index[t]] == 1 else body_index
		target.append(index[t])
		target.append(index[t + 1])
		target.append(index[t + 2])
	var material := mesh.surface_get_material(GEAR_SURFACE)
	var result := {}
	var body := ArrayMesh.new()
	var helmet := ArrayMesh.new()
	for pair: Array in [[body, body_index], [helmet, helmet_index]]:
		var part := arrays.duplicate()
		part[Mesh.ARRAY_INDEX] = pair[1]
		(pair[0] as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part)
		(pair[0] as ArrayMesh).surface_set_material(0, material)
	# Keep the other surfaces on the body mesh.
	for surface in mesh.get_surface_count():
		if surface == GEAR_SURFACE:
			continue
		body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(surface))
		body.surface_set_material(body.get_surface_count() - 1, mesh.surface_get_material(surface))
	result["body"] = body
	result["helmet"] = helmet
	result["bind"] = skin.get_bind_pose(head_bind)
	var box := AABB(verts[helmet_index[0]], Vector3.ZERO)
	for i in helmet_index:
		box = box.expand(verts[i])
	result["center"] = box.get_center()
	result["radius"] = box.size.length() * 0.3
	return result
