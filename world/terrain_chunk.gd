class_name TerrainChunk
extends StaticBody3D
## One square of terrain: mesh with biome vertex colors, trimesh collision,
## trees/rocks/bushes (MultiMesh for rendering, simple shapes for collision)
## and the town buildings whose origin falls inside it.
## UE5: replaced by Landscape + World Partition streaming; foliage via PCG/Foliage instancing.

const TREE_TRUNK_RADIUS := 0.35
const TREE_TRUNK_HEIGHT := 5.0

static var _terrain_material: StandardMaterial3D

var coord := Vector2i.ZERO


static func terrain_material() -> StandardMaterial3D:
	if _terrain_material == null:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 0.95
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_terrain_material = m
	return _terrain_material


## Builds everything for this chunk. visuals=false on a dedicated server (collision only).
func build(gen: WorldGenerator, p_coord: Vector2i, chunk_size: float, resolution: int, visuals: bool) -> void:
	coord = p_coord
	name = "Chunk_%d_%d" % [coord.x, coord.y]
	collision_layer = 1
	collision_mask = 0
	var origin := Vector3(coord.x * chunk_size, 0.0, coord.y * chunk_size)
	position = origin
	var mesh := _build_terrain_mesh(gen, origin, chunk_size, resolution)
	if visuals:
		var mi := MeshInstance3D.new()
		mi.name = "Terrain"
		mi.mesh = mesh
		mi.material_override = terrain_material()
		add_child(mi)
	var col := CollisionShape3D.new()
	col.name = "TerrainCollision"
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(mesh.get_faces())
	col.shape = shape
	add_child(col)
	_build_scatter(gen, origin, chunk_size, visuals)
	_build_buildings(gen, origin, chunk_size, visuals)


func _build_terrain_mesh(gen: WorldGenerator, origin: Vector3, chunk_size: float, res: int) -> ArrayMesh:
	var step := chunk_size / res
	var w := res + 3   # one extra ring on each side for seamless normals
	var heights := PackedFloat32Array()
	heights.resize(w * w)
	for j in w:
		for i in w:
			heights[j * w + i] = gen.height_at(origin.x + (i - 1) * step, origin.z + (j - 1) * step)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var n := res + 1
	verts.resize(n * n)
	normals.resize(n * n)
	colors.resize(n * n)
	var biome_colors := {}
	for j in n:
		for i in n:
			var h := heights[(j + 1) * w + (i + 1)]
			var hl := heights[(j + 1) * w + i]
			var hr := heights[(j + 1) * w + (i + 2)]
			var hd := heights[j * w + (i + 1)]
			var hu := heights[(j + 2) * w + (i + 1)]
			var nrm := Vector3(hl - hr, 2.0 * step, hd - hu).normalized()
			var lx := i * step
			var lz := j * step
			var idx := j * n + i
			verts[idx] = Vector3(lx, h, lz)
			normals[idx] = nrm
			colors[idx] = _ground_color(gen, origin.x + lx, origin.z + lz, h, nrm, biome_colors)
	var indices := PackedInt32Array()
	for j in res:
		for i in res:
			var a := j * n + i
			var b := a + 1
			var c := a + n
			var d := c + 1
			indices.append_array([a, b, c, b, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _ground_color(gen: WorldGenerator, x: float, z: float, h: float, nrm: Vector3, cache: Dictionary) -> Color:
	var biome := gen.classify(x, z, h)
	if not cache.has(biome):
		var row := gen.biome_row(biome)
		cache[biome] = [Color.html(String(row.get("GroundColor", "#556b2f"))), Color.html(String(row.get("GroundColorAlt", "#4a5f28")))]
	var pair: Array = cache[biome]
	var variation := clampf(sin(x * 0.11) * cos(z * 0.13) * 0.5 + 0.5, 0.0, 1.0)
	var col: Color = (pair[0] as Color).lerp(pair[1], variation * 0.6)
	var slope := 1.0 - nrm.y
	var rock := Color(0.42, 0.41, 0.38)
	if biome == "Mountain":
		col = (pair[0] as Color).lerp(pair[1], smoothstep(0.12, 0.3, slope))
	elif slope > 0.18:
		col = col.lerp(rock, smoothstep(0.18, 0.4, slope))
	if biome == "Beach" and h < 0.8:
		col = col.darkened(0.25)
	return col


func _build_scatter(gen: WorldGenerator, origin: Vector3, chunk_size: float, visuals: bool) -> void:
	var items := gen.scatter_for_chunk(coord, chunk_size)
	if items.is_empty():
		return
	var by_model := {}
	for it in items:
		var local_pos: Vector3 = it.pos - origin
		var basis := Basis(Vector3.UP, it.yaw).scaled(Vector3.ONE * float(it.scale))
		var xform := Transform3D(basis, local_pos)
		if visuals:
			if not by_model.has(it.model):
				by_model[it.model] = []
			by_model[it.model].append(xform)
		match String(it.kind):
			"tree":
				var cs := CollisionShape3D.new()
				var cyl := CylinderShape3D.new()
				cyl.radius = TREE_TRUNK_RADIUS * float(it.scale)
				cyl.height = TREE_TRUNK_HEIGHT * float(it.scale)
				cs.shape = cyl
				cs.position = local_pos + Vector3(0, cyl.height * 0.5, 0)
				add_child(cs)
			"rock":
				if float(it.scale) > 0.9:
					var cs := CollisionShape3D.new()
					var sph := SphereShape3D.new()
					sph.radius = 0.75 * float(it.scale)
					cs.shape = sph
					cs.position = local_pos + Vector3(0, sph.radius * 0.35, 0)
					add_child(cs)
	if not visuals:
		return
	for model: String in by_model:
		var xforms: Array = by_model[model]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = AssetLibrary.mesh(model)
		mm.instance_count = xforms.size()
		for k in xforms.size():
			mm.set_instance_transform(k, xforms[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "MM_" + model
		mmi.multimesh = mm
		mmi.visibility_range_end = 420.0 if model.begins_with("SM_Tree") else 160.0
		add_child(mmi)


func _build_buildings(gen: WorldGenerator, origin: Vector3, chunk_size: float, _visuals: bool) -> void:
	var rect := Rect2(origin.x, origin.z, chunk_size, chunk_size)
	for town in gen.towns_overlapping(rect):
		var placed: Array = []
		placed.append_array(town.buildings)
		placed.append_array(town.props)
		for b: Dictionary in placed:
			var p: Vector3 = b.pos
			if not rect.has_point(Vector2(p.x, p.z)):
				continue
			var node := AssetLibrary.instantiate(String(b.model))
			node.position = p - origin
			node.rotation.y = float(b.yaw)
			add_child(node)
