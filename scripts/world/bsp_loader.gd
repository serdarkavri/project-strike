class_name BspLoader
extends RefCounted
## Valve Source Engine VBSP (v19/v20/v21) map loader for Counter-Strike: Source .bsp files.
## Parses world geometry, brush entities, displacements, embedded PAK VTF textures,
## CT/T spawns, bomb/hostage sites and sun lighting.

const VBSP_MAGIC := 0x50534256  # "VBSP"
const SCALE := 0.0254           # Source inches -> metres

## Sun and ambient strength stay inside a range that cannot wash the map out.
const SUN_MIN := 0.7
const SUN_MAX := 1.25
const AMBIENT_MIN := 0.45
const AMBIENT_MAX := 0.8

## Folders searched for loose .vmt/.vtf files; filled from the .bsp path on every load.
static var _material_roots: Array[String] = []

const LUMP_ENTITIES := 0
const LUMP_PLANES := 1
const LUMP_TEXDATA := 2
const LUMP_VERTEXES := 3
const LUMP_TEXINFO := 6
const LUMP_FACES := 7
const LUMP_EDGES := 12
const LUMP_SURFEDGES := 13
const LUMP_MODELS := 14
const LUMP_DISPINFO := 26
const LUMP_DISP_VERTS := 33
const LUMP_PAKFILE := 40
const LUMP_TEXDATA_STRING_DATA := 43
const LUMP_TEXDATA_STRING_TABLE := 44
const LUMP_FACES_HDR := 58

const SURF_SKY2D := 0x0002
const SURF_SKY := 0x0004
const SURF_TRIGGER := 0x0040
const SURF_NODRAW := 0x0080
const SURF_HINT := 0x0100
const SURF_SKIP := 0x0200


static func to_godot(v: Vector3) -> Vector3:
	return Vector3(v.x, v.z, -v.y) * SCALE


static func dir_to_godot(v: Vector3) -> Vector3:
	var d := Vector3(v.x, v.z, -v.y)
	return d.normalized() if d.length_squared() > 0.00001 else Vector3.UP


static func load_into(arena: Arena, path: String) -> Dictionary:
	_material_roots = _find_material_roots(path)
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "error": "Cannot open BSP: " + path}
	var bytes := file.get_buffer(file.get_length())
	file.close()
	if bytes.size() < 1036:
		return {"ok": false, "error": "BSP too small"}
	if bytes.decode_u32(0) != VBSP_MAGIC:
		return {"ok": false, "error": "Invalid VBSP magic"}
	var version := bytes.decode_s32(4)
	if version < 19 or version > 21:
		return {"ok": false, "error": "Unsupported VBSP version: %d" % version}

	var lumps: Array[Dictionary] = []
	for i in 64:
		var base := 8 + i * 16
		lumps.append({
			"ofs": bytes.decode_s32(base),
			"len": bytes.decode_s32(base + 4),
			"ver": bytes.decode_s32(base + 8),
			"fourcc": bytes.decode_u32(base + 12),
		})

	var entities := _parse_entities(_read_lump(bytes, lumps[LUMP_ENTITIES]))
	var planes := _parse_planes(_read_lump(bytes, lumps[LUMP_PLANES]))
	var verts := _parse_vertices(_read_lump(bytes, lumps[LUMP_VERTEXES]))
	var edges := _parse_edges(_read_lump(bytes, lumps[LUMP_EDGES]))
	var surfedges := _parse_surfedges(_read_lump(bytes, lumps[LUMP_SURFEDGES]))
	var tex_names := _parse_tex_names(
		_read_lump(bytes, lumps[LUMP_TEXDATA_STRING_DATA]),
		_read_lump(bytes, lumps[LUMP_TEXDATA_STRING_TABLE])
	)
	var texdata := _parse_texdata(_read_lump(bytes, lumps[LUMP_TEXDATA]), tex_names)
	var texinfo := _parse_texinfo(_read_lump(bytes, lumps[LUMP_TEXINFO]))
	var models := _parse_models(_read_lump(bytes, lumps[LUMP_MODELS]))
	var face_bytes := _read_lump(bytes, lumps[LUMP_FACES])
	if face_bytes.is_empty():
		face_bytes = _read_lump(bytes, LUMP_FACES_HDR if false else lumps[LUMP_FACES_HDR])
	var faces := _parse_faces(face_bytes)
	var dispinfos := _parse_dispinfos(_read_lump(bytes, lumps[LUMP_DISPINFO]))
	var dispverts := _parse_dispverts(_read_lump(bytes, lumps[LUMP_DISP_VERTS]))
	var pak := _parse_pak(_read_lump(bytes, lumps[LUMP_PAKFILE]))

	if models.is_empty() or faces.is_empty() or verts.is_empty():
		return {"ok": false, "error": "BSP missing geometry"}

	# Determine which brush models to include and their entity origins.
	var model_jobs: Array[Dictionary] = [{"model_idx": 0, "offset": Vector3.ZERO}]
	var objective_points: Array[Vector3] = []
	for ent in entities:
		var cls: String = ent.get("classname", "")
		var model_str: String = ent.get("model", "")
		if cls in ["func_bomb_target", "func_hostage_rescue"] and model_str.begins_with("*"):
			var midx := model_str.substr(1).to_int()
			if midx > 0 and midx < models.size():
				var origin_off := _parse_vec(ent.get("origin", "0 0 0"))
				var c := to_godot(models[midx].center + origin_off)
				objective_points.append(c)
			continue
		if not model_str.begins_with("*"):
			continue
		if _is_non_solid_brush_entity(cls):
			continue
		var idx := model_str.substr(1).to_int()
		if idx > 0 and idx < models.size():
			model_jobs.append({"model_idx": idx, "offset": _parse_vec(ent.get("origin", "0 0 0"))})

	var render_buckets: Dictionary[String, SurfaceTool] = {}
	var render_mats: Dictionary[String, StandardMaterial3D] = {}
	var col_buckets: Dictionary[int, PackedVector3Array] = {
		Effects.Surface.CONCRETE: PackedVector3Array(),
		Effects.Surface.METAL: PackedVector3Array(),
		Effects.Surface.WOOD: PackedVector3Array(),
	}
	var vtf_textures: Dictionary[String, ImageTexture] = {}

	var min_pt := Vector3(INF, INF, INF)
	var max_pt := Vector3(-INF, -INF, -INF)
	var disp_count := 0
	var face_count := 0
	arena.footprints.clear()

	for job in model_jobs:
		var mdl: Dictionary = models[job.model_idx]
		var first_face: int = mdl.firstface
		var num_faces: int = mdl.numfaces
		var ent_offset := to_godot(job.offset as Vector3)

		for fi in range(first_face, mini(first_face + num_faces, faces.size())):
			var face: Dictionary = faces[fi]
			var ti_idx: int = face.texinfo
			if ti_idx < 0 or ti_idx >= texinfo.size():
				continue
			var ti: Dictionary = texinfo[ti_idx]
			var flags: int = ti.flags
			if (flags & (SURF_SKY | SURF_SKY2D | SURF_NODRAW | SURF_HINT | SURF_SKIP | SURF_TRIGGER)) != 0:
				continue
			var td_idx: int = ti.texdata
			if td_idx < 0 or td_idx >= texdata.size():
				continue
			var td: Dictionary = texdata[td_idx]
			var mat_name: String = (td.name as String).to_lower()
			var clip_only := _is_clip_material(mat_name)
			if not clip_only and _is_tool_invisible(mat_name):
				continue

			var plane_n := Vector3.UP
			if face.planenum >= 0 and face.planenum < planes.size():
				plane_n = dir_to_godot(planes[face.planenum].normal as Vector3)
			if face.side != 0:
				plane_n = -plane_n

			var poly := _collect_face_vertices(face, verts, edges, surfedges)
			if poly.size() < 3:
				continue
			for p_i in poly.size():
				poly[p_i] = poly[p_i] + ent_offset
				min_pt = min_pt.min(poly[p_i])
				max_pt = max_pt.max(poly[p_i])

			var surf_kind := _classify_surface(mat_name)
			var st: SurfaceTool = null
			if not clip_only:
				var mat_key := mat_name
				if not render_buckets.has(mat_key):
					var tool := SurfaceTool.new()
					tool.begin(Mesh.PRIMITIVE_TRIANGLES)
					render_buckets[mat_key] = tool
					render_mats[mat_key] = _resolve_material(arena, mat_name, td.reflectivity as Color, pak, vtf_textures)
				st = render_buckets[mat_key]

			if face.dispinfo >= 0 and face.dispinfo < dispinfos.size() and poly.size() == 4:
				disp_count += 1
				_emit_displacement(
					dispinfos[face.dispinfo], dispverts, poly, ent_offset, plane_n,
					ti, td.width, td.height, st, col_buckets[surf_kind]
				)
				face_count += 1
				continue

			_emit_planar_face(poly, plane_n, ti, td.width, td.height, st, col_buckets[surf_kind])
			face_count += 1

			# Add vertical wall footprints for the minimap (ignore tiny slivers).
			if not clip_only and absf(plane_n.y) < 0.35:
				var fmin := Vector3(INF, INF, INF)
				var fmax := Vector3(-INF, -INF, -INF)
				for p in poly:
					fmin = fmin.min(p)
					fmax = fmax.max(p)
				if fmax.y - fmin.y > 0.6:
					var w := maxf(fmax.x - fmin.x, 0.28)
					var d := maxf(fmax.z - fmin.z, 0.28)
					if w < 50.0 and d < 50.0:
						arena.footprints.append(Rect2(fmin.x, fmin.z, w, d))

	var bsp_root := Node3D.new()
	bsp_root.name = "BspWorld"
	arena.add_child(bsp_root)

	for mat_key: String in render_buckets:
		var st: SurfaceTool = render_buckets[mat_key]
		st.generate_tangents()
		var mesh_inst := MeshInstance3D.new()
		mesh_inst.mesh = st.commit()
		mesh_inst.material_override = render_mats[mat_key]
		bsp_root.add_child(mesh_inst)

	for surf_key: int in col_buckets:
		var tri_pts: PackedVector3Array = col_buckets[surf_key]
		if tri_pts.is_empty():
			continue
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.set_meta("surface", surf_key)
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(tri_pts)
		var col := CollisionShape3D.new()
		col.shape = shape
		body.add_child(col)
		bsp_root.add_child(body)

	if min_pt.x < INF:
		arena.map_bounds = AABB(min_pt, max_pt - min_pt)
	_extract_spawns_and_lighting(arena, entities, objective_points)

	return {
		"ok": true,
		"version": version,
		"faces": face_count,
		"displacements": disp_count,
		"vtf_count": vtf_textures.size(),
		"spawns": [arena.spawns[0].size(), arena.spawns[1].size()],
	}


# --- Geometry emitters --------------------------------------------------------

static func _emit_planar_face(
	poly: Array[Vector3],
	normal: Vector3,
	ti: Dictionary,
	tex_w: int,
	tex_h: int,
	st: SurfaceTool,
	col_tris: PackedVector3Array
) -> void:
	var p0 := poly[0]
	for i in range(1, poly.size() - 1):
		var p1 := poly[i]
		var p2 := poly[i + 1]
		# Godot front-faces are clockwise: (p1 - p0).cross(p2 - p0) points along -normal.
		if (p1 - p0).cross(p2 - p0).dot(normal) > 0.0:
			var tmp := p1
			p1 = p2
			p2 = tmp
		col_tris.append(p0)
		col_tris.append(p1)
		col_tris.append(p2)
		if st != null:
			st.set_normal(normal)
			for p: Vector3 in [p0, p1, p2]:
				st.set_uv(_compute_uv(p, ti, tex_w, tex_h))
				st.add_vertex(p)


static func _emit_displacement(
	disp: Dictionary,
	dispverts: Array[Dictionary],
	corners: Array[Vector3],
	ent_offset: Vector3,
	face_normal: Vector3,
	ti: Dictionary,
	tex_w: int,
	tex_h: int,
	st: SurfaceTool,
	col_tris: PackedVector3Array
) -> void:
	var power: int = disp.power
	if power < 2 or power > 4:
		return
	var side := (1 << power) + 1
	var v_start: int = disp.disp_vert_start
	if v_start < 0 or v_start + side * side > dispverts.size():
		return

	var start_pos := to_godot(disp.start_pos as Vector3) + ent_offset
	var c0_idx := 0
	var best_d := INF
	for i in 4:
		var d := corners[i].distance_to(start_pos)
		if d < best_d:
			best_d = d
			c0_idx = i
	var c0 := corners[c0_idx]
	var c1 := corners[(c0_idx + 1) % 4]
	var c2 := corners[(c0_idx + 2) % 4]
	var c3 := corners[(c0_idx + 3) % 4]

	var grid: Array[Vector3] = []
	grid.resize(side * side)
	for r in side:
		var vf := float(r) / float(side - 1)
		for c in side:
			var uf := float(c) / float(side - 1)
			var base := c0.lerp(c1, uf).lerp(c3.lerp(c2, uf), vf)
			var dv: Dictionary = dispverts[v_start + r * side + c]
			var offset := dir_to_godot(dv.vec as Vector3) * ((dv.dist as float) * SCALE)
			grid[r * side + c] = base + offset

	var norms: Array[Vector3] = []
	norms.resize(side * side)
	for i in side * side:
		norms[i] = Vector3.ZERO

	var tris: Array[Vector3i] = []
	for r in side - 1:
		for c in side - 1:
			var i00 := r * side + c
			var i10 := r * side + (c + 1)
			var i11 := (r + 1) * side + (c + 1)
			var i01 := (r + 1) * side + c
			for tri: Vector3i in [Vector3i(i00, i10, i11), Vector3i(i00, i11, i01)]:
				var a := grid[tri.x]
				var b := grid[tri.y]
				var d := grid[tri.z]
				if (b - a).cross(d - a).dot(face_normal) > 0.0:
					tri = Vector3i(tri.x, tri.z, tri.y)
				var fn := -(grid[tri.y] - grid[tri.x]).cross(grid[tri.z] - grid[tri.x]).normalized()
				norms[tri.x] += fn
				norms[tri.y] += fn
				norms[tri.z] += fn
				tris.append(tri)

	for i in side * side:
		norms[i] = norms[i].normalized() if norms[i].length_squared() > 0.0001 else face_normal

	for tri: Vector3i in tris:
		var pts := [grid[tri.x], grid[tri.y], grid[tri.z]]
		var nrms := [norms[tri.x], norms[tri.y], norms[tri.z]]
		for k in 3:
			col_tris.append(pts[k])
			if st != null:
				st.set_normal(nrms[k])
				st.set_uv(_compute_uv(pts[k], ti, tex_w, tex_h))
				st.add_vertex(pts[k])


static func _compute_uv(godot_pos: Vector3, ti: Dictionary, tex_w: int, tex_h: int) -> Vector2:
	# Convert Godot point back to Source inches for exact Valve texture-axis projection.
	var src_pos := Vector3(godot_pos.x, -godot_pos.z, godot_pos.y) / SCALE
	var sv: Vector4 = ti.s_vec
	var tv: Vector4 = ti.t_vec
	var u := (src_pos.x * sv.x + src_pos.y * sv.y + src_pos.z * sv.z + sv.w) / float(maxi(tex_w, 1))
	var v := (src_pos.x * tv.x + src_pos.y * tv.y + src_pos.z * tv.z + tv.w) / float(maxi(tex_h, 1))
	return Vector2(u, v)


static func _collect_face_vertices(
	face: Dictionary,
	verts: PackedVector3Array,
	edges: Array[Vector2i],
	surfedges: PackedInt32Array
) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var first: int = face.firstedge
	var count: int = face.numedges
	if first < 0 or first + count > surfedges.size():
		return result
	for i in count:
		var se := surfedges[first + i]
		var eidx := absi(se)
		if eidx >= edges.size():
			continue
		var edge := edges[eidx]
		var vidx := edge.x if se >= 0 else edge.y
		if vidx >= 0 and vidx < verts.size():
			var pt := verts[vidx]
			if result.is_empty() or result[-1].distance_squared_to(pt) > 0.000001:
				result.append(pt)
	return result


# --- Spawns, Objectives & Sun -------------------------------------------------

static func _extract_spawns_and_lighting(arena: Arena, entities: Array[Dictionary], obj_pts: Array[Vector3]) -> void:
	var ct_spawns: Array[Transform3D] = []
	var t_spawns: Array[Transform3D] = []
	var dm_spawns: Array[Transform3D] = []
	var center := arena.map_bounds.get_center()

	for ent in entities:
		var cls: String = ent.get("classname", "")
		if cls == "light_environment" and arena._sun != null:
			var angles := _parse_vec(ent.get("angles", "0 0 0"))
			var pitch := float(ent.get("pitch", str(-angles.x)))
			arena._sun.rotation_degrees = Vector3(clampf(pitch, -80.0, -15.0), angles.y - 90.0, 0.0)
			# Hammer light values run into the hundreds; used raw they burn the map white.
			arena._sun.light_color = _soften(_parse_light_color(ent.get("_light", "255 240 214 200")), 0.3)
			arena._sun.light_energy = clampf(_parse_light_level(ent.get("_light", "")) / 400.0, SUN_MIN, SUN_MAX)
			if arena._environment != null and ent.has("_ambient"):
				arena._environment.ambient_light_color = _soften(_parse_light_color(ent["_ambient"]), 0.45)
				arena._environment.ambient_light_energy = clampf(_parse_light_level(ent["_ambient"]) / 800.0, AMBIENT_MIN, AMBIENT_MAX)
		elif cls in ["info_player_counterterrorist", "info_player_terrorist", "info_player_start", "info_player_deathmatch"]:
			var origin := to_godot(_parse_vec(ent.get("origin", "0 0 0"))) + Vector3.UP * 0.08
			var angles := _parse_vec(ent.get("angles", "0 0 0"))
			var yaw_rad := deg_to_rad(angles.y - 90.0)
			var tf := Transform3D(Basis(Vector3.UP, yaw_rad), origin)
			if cls == "info_player_counterterrorist":
				ct_spawns.append(tf)
			elif cls == "info_player_terrorist":
				t_spawns.append(tf)
			else:
				dm_spawns.append(tf)

	if ct_spawns.is_empty() and not dm_spawns.is_empty():
		for i in dm_spawns.size():
			if i % 2 == 0:
				ct_spawns.append(dm_spawns[i])
			else:
				t_spawns.append(dm_spawns[i])
	if ct_spawns.is_empty():
		ct_spawns.append(Transform3D(Basis.IDENTITY, Vector3(center.x, arena.map_bounds.position.y + 0.15, center.z - 6.0)))
	if t_spawns.is_empty():
		t_spawns.append(Transform3D(Basis(Vector3.UP, PI), Vector3(center.x, arena.map_bounds.position.y + 0.15, center.z + 6.0)))

	arena.spawns = [_pad_spawns(ct_spawns), _pad_spawns(t_spawns)]

	# Build 3 floor-snapped Conquest points from bomb/hostage sites + map midpoint.
	var pts: Array[Vector3] = []
	for p in obj_pts:
		if pts.size() < 2:
			pts.append(Vector3(p.x, arena.map_bounds.position.y, p.z))
	if pts.is_empty():
		pts.append(ct_spawns[0].origin.lerp(t_spawns[0].origin, 0.25))
	if pts.size() == 1:
		pts.append(ct_spawns[0].origin.lerp(t_spawns[0].origin, 0.75))
	if pts.size() == 2:
		pts.append(pts[0].lerp(pts[1], 0.5))
	arena.conquest_points = pts


static func _pad_spawns(base: Array[Transform3D]) -> Array[Transform3D]:
	var out: Array[Transform3D] = base.duplicate()
	var offsets: Array[Vector3] = [Vector3(1.4, 0, 0), Vector3(-1.4, 0, 0), Vector3(0, 0, 1.4), Vector3(0, 0, -1.4)]
	var idx := 0
	while out.size() < 4:
		var seed_tf := base[idx % base.size()]
		out.append(Transform3D(seed_tf.basis, seed_tf.origin + offsets[idx % offsets.size()]))
		idx += 1
	return out


# --- Materials & Pakfile ------------------------------------------------------

static func _resolve_material(
	arena: Arena,
	mat_name: String,
	reflectivity: Color,
	pak: Dictionary,
	vtf_cache: Dictionary[String, ImageTexture]
) -> StandardMaterial3D:
	var clean_name := mat_name.strip_edges().to_lower().replace("\\", "/")
	var vtf_path := _find_vtf_for_material(clean_name, pak)
	if vtf_path == "":
		var loose := _find_loose_vtf(clean_name)
		if loose != "":
			var loose_key := "file:" + loose
			if not vtf_cache.has(loose_key):
				var tex := VtfLoader.load_from_buffer(FileAccess.get_file_as_bytes(loose))
				if tex != null:
					vtf_cache[loose_key] = tex
			if vtf_cache.has(loose_key):
				return _texture_material(vtf_cache[loose_key])
	if vtf_path != "":
		if not vtf_cache.has(vtf_path):
			var tex := VtfLoader.load_from_buffer(pak[vtf_path] as PackedByteArray)
			if tex != null:
				vtf_cache[vtf_path] = tex
		if vtf_cache.has(vtf_path):
			return _texture_material(vtf_cache[vtf_path])

	# No texture anywhere: a Poly Haven PBR set that suits the name, never plain white or grey.
	var kind := _classify_arena_material(clean_name)
	var tint := Color(
		clampf(pow(maxf(reflectivity.r, 0.05), 0.45), 0.6, 0.92),
		clampf(pow(maxf(reflectivity.g, 0.05), 0.45), 0.6, 0.92),
		clampf(pow(maxf(reflectivity.b, 0.05), 0.45), 0.6, 0.92)
	)
	return arena._material(kind, tint)


static func _texture_material(texture: ImageTexture) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = texture
	mat.roughness = 0.85
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


## Folders that can hold a `materials/` tree for the map: beside the .bsp, one level up
## (ClientMod keeps `maps/` and `materials/` side by side) and the shared strike_maps folder.
static func _find_material_roots(bsp_path: String) -> Array[String]:
	var roots: Array[String] = []
	var dir := bsp_path.get_base_dir()
	for base: String in [dir, dir.get_base_dir(), "user://maps", "/storage/emulated/0/Download/strike_maps"]:
		for candidate: String in [base.path_join("materials"), base]:
			if not roots.has(candidate) and (candidate.ends_with("materials") or candidate == dir):
				roots.append(candidate)
	return roots


## Finds `<root>/<name>.vtf`, or reads `$basetexture` from `<root>/<name>.vmt`.
static func _find_loose_vtf(mat_name: String) -> String:
	for root in _material_roots:
		var direct := root.path_join(mat_name + ".vtf")
		if FileAccess.file_exists(direct):
			return direct
		var vmt := root.path_join(mat_name + ".vmt")
		if not FileAccess.file_exists(vmt):
			continue
		var re := RegEx.new()
		re.compile("(?i)\\$basetexture\\s+\"?([^\"\\r\\n\\}]+)\"?")
		var found := re.search(FileAccess.get_file_as_string(vmt))
		if found == null:
			continue
		var base := found.get_string(1).strip_edges().replace("\\", "/").to_lower().trim_prefix("materials/")
		for tex_root in _material_roots:
			var path := tex_root.path_join(base + ".vtf")
			if FileAccess.file_exists(path):
				return path
	return ""


static func _find_vtf_for_material(mat_name: String, pak: Dictionary) -> String:
	if pak.is_empty():
		return ""
	var direct := "materials/" + mat_name + ".vtf"
	if pak.has(direct):
		return direct
	var vmt_key := "materials/" + mat_name + ".vmt"
	if pak.has(vmt_key):
		var vmt_txt := (pak[vmt_key] as PackedByteArray).get_string_from_utf8()
		var re := RegEx.new()
		re.compile("(?i)\\$basetexture\\s+\"?([^\"\\r\\n\\}]+)\"?")
		var m := re.search(vmt_txt)
		if m != null:
			var base_path := "materials/" + m.get_string(1).replace("\\", "/").to_lower().trim_prefix("materials/") + ".vtf"
			if pak.has(base_path):
				return base_path
	return ""


## Name fragments -> Poly Haven set. The first group with a match wins, so more specific
## words come first. Anything unknown becomes concrete, so nothing is left white.
const MATERIAL_KINDS: Array = [
	["asphalt", ["asphalt", "road", "street", "tarmac", "pavement", "blacktop"]],
	["roof", ["roof", "corrugated", "shingle"]],
	["metal", ["metal", "steel", "iron", "container", "door", "trim", "pipe", "vent", "grate", "rail", "fence", "truck", "tank", "chrome"]],
	["wood", ["wood", "plank", "crate", "plywood", "board", "beam", "pallet", "barrel", "bridge", "furniture", "cabinet", "shelf"]],
	["brick", ["brick", "cobble", "tile", "paver", "flagstone", "marble", "ceramic"]],
	["stone", ["stone", "rock", "cliff", "boulder", "granite", "slate", "limestone", "rubble"]],
	["sand", ["sand", "dust", "desert", "gravel", "beach", "arid"]],
	["dirt", ["dirt", "grass", "mud", "soil", "ground", "terrain", "blend", "leaves", "field"]],
	["plaster", ["plaster", "stucco", "paint", "wall", "ceiling", "cement", "adobe"]],
	["floor", ["floor", "carpet", "linoleum", "lino"]],
]


static func _classify_arena_material(mat_name: String) -> String:
	for entry: Array in MATERIAL_KINDS:
		for word: String in entry[1]:
			if word in mat_name:
				return entry[0] as String
	if mat_name.begins_with("dev/") or "dev_" in mat_name or "orange" in mat_name or "grid" in mat_name:
		return "concrete"
	return "concrete"


static func _classify_surface(mat_name: String) -> Effects.Surface:
	if "metal" in mat_name or "steel" in mat_name or "iron" in mat_name or "container" in mat_name or "roof" in mat_name:
		return Effects.Surface.METAL
	if _classify_arena_material(mat_name) == "wood":
		return Effects.Surface.WOOD
	return Effects.Surface.CONCRETE


static func _is_clip_material(mat_name: String) -> bool:
	return "toolsclip" in mat_name or "toolsplayerclip" in mat_name or "toolsnpcclip" in mat_name


static func _is_tool_invisible(mat_name: String) -> bool:
	for tag: String in ["toolsnodraw", "toolsskybox", "toolstrigger", "toolshint", "toolsskip",
			"toolsoccluder", "toolsblocklight", "toolsinvisible", "toolsareaportal"]:
		if tag in mat_name:
			return true
	return false


static func _is_non_solid_brush_entity(cls: String) -> bool:
	for prefix: String in ["trigger_", "func_areaportal", "func_occluder", "func_buyzone",
			"func_bomb_target", "func_hostage_rescue", "func_clip_vphysics", "func_dust", "func_smokevolume", "env_"]:
		if cls.begins_with(prefix):
			return true
	return false


# --- Binary lump decoders -----------------------------------------------------

static func _read_lump(bytes: PackedByteArray, entry: Dictionary) -> PackedByteArray:
	var ofs: int = entry.ofs
	var length: int = entry.len
	if length <= 0 or ofs < 0 or ofs + length > bytes.size():
		return PackedByteArray()
	var chunk := bytes.slice(ofs, ofs + length)
	# Skip LZMA-compressed lumps safely if present.
	if chunk.size() >= 4 and chunk[0] == 0x4C and chunk[1] == 0x5A and chunk[2] == 0x4D and chunk[3] == 0x41:
		return PackedByteArray()
	return chunk


static func _parse_entities(chunk: PackedByteArray) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if chunk.is_empty():
		return result
	var txt := chunk.get_string_from_utf8()
	var current: Dictionary = {}
	var inside := false
	for line in txt.split("\n"):
		var s := line.strip_edges()
		if s == "{":
			current = {}
			inside = true
		elif s == "}":
			if inside and not current.is_empty():
				result.append(current)
			inside = false
		elif inside and s.begins_with("\""):
			var parts := s.split("\"", false)
			if parts.size() >= 2:
				var k := parts[0]
				var v := parts[2] if parts.size() >= 3 else ""
				current[k] = v
	return result


static func _parse_planes(chunk: PackedByteArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in chunk.size() / 20:
		var b := i * 20
		out.append({
			"normal": Vector3(chunk.decode_float(b), chunk.decode_float(b + 4), chunk.decode_float(b + 8)),
			"dist": chunk.decode_float(b + 12),
			"type": chunk.decode_s32(b + 16),
		})
	return out


static func _parse_vertices(chunk: PackedByteArray) -> PackedVector3Array:
	var count := chunk.size() / 12
	var out := PackedVector3Array()
	out.resize(count)
	for i in count:
		var b := i * 12
		out[i] = to_godot(Vector3(chunk.decode_float(b), chunk.decode_float(b + 4), chunk.decode_float(b + 8)))
	return out


static func _parse_edges(chunk: PackedByteArray) -> Array[Vector2i]:
	var count := chunk.size() / 4
	var out: Array[Vector2i] = []
	out.resize(count)
	for i in count:
		var b := i * 4
		out[i] = Vector2i(chunk.decode_u16(b), chunk.decode_u16(b + 2))
	return out


static func _parse_surfedges(chunk: PackedByteArray) -> PackedInt32Array:
	var count := chunk.size() / 4
	var out := PackedInt32Array()
	out.resize(count)
	for i in count:
		out[i] = chunk.decode_s32(i * 4)
	return out


static func _parse_tex_names(str_data: PackedByteArray, str_table: PackedByteArray) -> PackedStringArray:
	var out := PackedStringArray()
	var count := str_table.size() / 4
	for i in count:
		var ofs := str_table.decode_s32(i * 4)
		if ofs < 0 or ofs >= str_data.size():
			out.append("")
			continue
		var end := ofs
		while end < str_data.size() and str_data[end] != 0:
			end += 1
		out.append(str_data.slice(ofs, end).get_string_from_utf8())
	return out


static func _parse_texdata(chunk: PackedByteArray, names: PackedStringArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in chunk.size() / 32:
		var b := i * 32
		var refl := Color(chunk.decode_float(b), chunk.decode_float(b + 4), chunk.decode_float(b + 8))
		var name_idx := chunk.decode_s32(b + 12)
		var name := names[name_idx] if name_idx >= 0 and name_idx < names.size() else ""
		out.append({
			"reflectivity": refl,
			"name": name,
			"width": maxi(chunk.decode_s32(b + 16), 1),
			"height": maxi(chunk.decode_s32(b + 20), 1),
		})
	return out


static func _parse_texinfo(chunk: PackedByteArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in chunk.size() / 72:
		var b := i * 72
		out.append({
			"s_vec": Vector4(chunk.decode_float(b), chunk.decode_float(b + 4), chunk.decode_float(b + 8), chunk.decode_float(b + 12)),
			"t_vec": Vector4(chunk.decode_float(b + 16), chunk.decode_float(b + 20), chunk.decode_float(b + 24), chunk.decode_float(b + 28)),
			"flags": chunk.decode_s32(b + 64),
			"texdata": chunk.decode_s32(b + 68),
		})
	return out


static func _parse_models(chunk: PackedByteArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in chunk.size() / 48:
		var b := i * 48
		var mn := Vector3(chunk.decode_float(b), chunk.decode_float(b + 4), chunk.decode_float(b + 8))
		var mx := Vector3(chunk.decode_float(b + 12), chunk.decode_float(b + 16), chunk.decode_float(b + 20))
		out.append({
			"center": (mn + mx) * 0.5,
			"firstface": chunk.decode_s32(b + 40),
			"numfaces": chunk.decode_s32(b + 44),
		})
	return out


static func _parse_faces(chunk: PackedByteArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in chunk.size() / 56:
		var b := i * 56
		out.append({
			"planenum": chunk.decode_u16(b),
			"side": chunk[b + 2],
			"firstedge": chunk.decode_s32(b + 4),
			"numedges": chunk.decode_s16(b + 8),
			"texinfo": chunk.decode_s16(b + 10),
			"dispinfo": chunk.decode_s16(b + 12),
		})
	return out


static func _parse_dispinfos(chunk: PackedByteArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in chunk.size() / 176:
		var b := i * 176
		out.append({
			"start_pos": Vector3(chunk.decode_float(b), chunk.decode_float(b + 4), chunk.decode_float(b + 8)),
			"disp_vert_start": chunk.decode_s32(b + 12),
			"power": chunk.decode_s32(b + 20),
		})
	return out


static func _parse_dispverts(chunk: PackedByteArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in chunk.size() / 20:
		var b := i * 20
		out.append({
			"vec": Vector3(chunk.decode_float(b), chunk.decode_float(b + 4), chunk.decode_float(b + 8)),
			"dist": chunk.decode_float(b + 12),
		})
	return out


static func _parse_pak(chunk: PackedByteArray) -> Dictionary:
	var files: Dictionary = {}
	if chunk.size() < 30:
		return files
	# First fast pass: uncompressed ZIP local file headers (method 0 = stored).
	var pos := 0
	var need_zip_reader := false
	while pos + 30 <= chunk.size():
		if chunk.decode_u32(pos) != 0x04034B50:
			break
		var method := chunk.decode_u16(pos + 8)
		var comp_sz := chunk.decode_u32(pos + 18)
		var name_len := chunk.decode_u16(pos + 26)
		var extra_len := chunk.decode_u16(pos + 28)
		var data_start := pos + 30 + name_len + extra_len
		if data_start + comp_sz > chunk.size():
			break
		var fname := chunk.slice(pos + 30, pos + 30 + name_len).get_string_from_utf8().replace("\\", "/").to_lower()
		if method == 0:
			if fname.ends_with(".vtf") or fname.ends_with(".vmt"):
				files[fname] = chunk.slice(data_start, data_start + comp_sz)
		else:
			need_zip_reader = true
		pos = data_start + comp_sz

	# Fallback via ZIPReader when compressed/deflated entries exist in the BSP pakfile.
	if need_zip_reader:
		var tmp_path := "user://_bsp_pak_tmp.zip"
		var wf := FileAccess.open(tmp_path, FileAccess.WRITE)
		if wf != null:
			wf.store_buffer(chunk)
			wf.close()
			var zr := ZIPReader.new()
			if zr.open(tmp_path) == OK:
				for zname in zr.get_files():
					var low := zname.replace("\\", "/").to_lower()
					if low.ends_with(".vtf") or low.ends_with(".vmt"):
						files[low] = zr.read_file(zname)
				zr.close()
			DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
	return files


static func _parse_vec(text: String) -> Vector3:
	var parts := text.strip_edges().split(" ", false)
	if parts.size() < 3:
		return Vector3.ZERO
	return Vector3(float(parts[0]), float(parts[1]), float(parts[2]))


## The brightness number after the three colour values of a Hammer `_light` string.
static func _parse_light_level(text: String) -> float:
	var parts := text.strip_edges().split(" ", false)
	return float(parts[3]) if parts.size() >= 4 else 200.0


## Pulls a colour part of the way to white and keeps it below full brightness.
static func _soften(color: Color, amount: float) -> Color:
	var softened := color.lerp(Color.WHITE, amount)
	return Color(minf(softened.r, 0.96), minf(softened.g, 0.96), minf(softened.b, 0.96))


static func _parse_light_color(text: String) -> Color:
	var parts := text.strip_edges().split(" ", false)
	if parts.size() < 3:
		return Color(1.0, 0.94, 0.84)
	return Color(float(parts[0]) / 255.0, float(parts[1]) / 255.0, float(parts[2]) / 255.0)
