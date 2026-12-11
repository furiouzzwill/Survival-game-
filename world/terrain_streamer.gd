class_name TerrainStreamer
extends Node3D
## Loads terrain chunks around "focus" points (the local camera on clients,
## every player on the server) and unloads the ones nobody is near.
## UE5: World Partition streaming sources.

const CHUNK_SIZE := 64.0
const RESOLUTION := 32           # quads per chunk side -> 2 m terrain resolution

var generator: WorldGenerator
var visuals := true
var build_budget_per_frame := 2
var unload_margin := 2

## Each focus: { "pos": Vector3, "radius": int (chunks) }
var focus_points: Array[Dictionary] = []

var _chunks: Dictionary = {}     # Vector2i -> TerrainChunk
var _queue: Array[Vector2i] = []


func setup(gen: WorldGenerator, with_visuals: bool) -> void:
	clear()
	generator = gen
	visuals = with_visuals


func clear() -> void:
	for c: TerrainChunk in _chunks.values():
		c.queue_free()
	_chunks.clear()
	_queue.clear()
	generator = null


static func chunk_of(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / CHUNK_SIZE), floori(pos.z / CHUNK_SIZE))


func is_loaded(c: Vector2i) -> bool:
	return _chunks.has(c)


func loaded_count() -> int:
	return _chunks.size()


## Synchronously builds chunks around a point (used before spawning a player).
func ensure_area_loaded(pos: Vector3, radius_chunks: int) -> void:
	if generator == null:
		return
	var center := chunk_of(pos)
	for dz in range(-radius_chunks, radius_chunks + 1):
		for dx in range(-radius_chunks, radius_chunks + 1):
			var c := center + Vector2i(dx, dz)
			if not _chunks.has(c) and _in_world(c):
				_build_chunk(c)


func _process(_delta: float) -> void:
	if generator == null or focus_points.is_empty():
		return
	var wanted := {}
	for f in focus_points:
		var center := chunk_of(f.pos)
		var r := int(f.radius)
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if dx * dx + dz * dz > r * r + 1:
					continue
				var c := center + Vector2i(dx, dz)
				if _in_world(c):
					var d := dx * dx + dz * dz
					wanted[c] = mini(int(wanted.get(c, 1 << 30)), d)
	# Queue missing chunks, nearest first.
	_queue.clear()
	for c: Vector2i in wanted:
		if not _chunks.has(c):
			_queue.append(c)
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return int(wanted[a]) < int(wanted[b]))
	var built := 0
	while built < build_budget_per_frame and not _queue.is_empty():
		_build_chunk(_queue.pop_front())
		built += 1
	# Unload chunks far from every focus.
	for c: Vector2i in _chunks.keys():
		if wanted.has(c):
			continue
		var keep := false
		for f in focus_points:
			var center := chunk_of(f.pos)
			var r := int(f.radius) + unload_margin
			if absi(c.x - center.x) <= r and absi(c.y - center.y) <= r:
				keep = true
				break
		if not keep:
			_chunks[c].queue_free()
			_chunks.erase(c)


func _in_world(c: Vector2i) -> bool:
	var half_chunks := int(ceil(generator.half / CHUNK_SIZE))
	return c.x >= -half_chunks and c.y >= -half_chunks and c.x < half_chunks and c.y < half_chunks


func _build_chunk(c: Vector2i) -> void:
	var chunk := TerrainChunk.new()
	chunk.build(generator, c, CHUNK_SIZE, RESOLUTION, visuals)
	add_child(chunk)
	_chunks[c] = chunk
