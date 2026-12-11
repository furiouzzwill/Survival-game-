class_name WorldGenerator
extends RefCounted
## Deterministic world: terrain height, biomes, towns and vegetation from a seed.
##
## Server and clients build the same world from the same seed, so terrain never
## has to be sent over the network. Layout (Godot axes, -Z = north):
##   north edge  -> mountain range (snow, pine forest)
##   middle      -> forest, farmland, swamps, and "The Burn" (firebombed zones, military loot)
##   south + east edges -> coastline and ocean (fresh spawns land here, like DayZ)
## For Unreal, tools/bake_world_for_unreal.gd writes this out as a Landscape
## heightmap + biome map, so the port uses the identical map.
## UE5: Landscape (imported heightmap) + PCG graphs for foliage/towns.

const SEA_LEVEL := 0.0
const TOWN_CELL := 750.0
const SCATTER_CELL := 8.0

const TOWN_PREFIX: Array[String] = ["Ash", "Black", "Cold", "Elk", "Grey", "Iron", "Mill", "North", "Pine", "Raven", "Red", "Stone", "Willow", "Wolf", "Cedar", "Hollow", "Fox", "Bitter"]
const TOWN_SUFFIX: Array[String] = ["brook", "field", "ford", "ridge", "ton", "vale", "wood", "creek", "haven", "moor", "crossing", "bury"]

var seed_value: int
var size_m: float
var half: float

var _continent := FastNoiseLite.new()
var _hills := FastNoiseLite.new()
var _ridges := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _moisture := FastNoiseLite.new()
var _burn := FastNoiseLite.new()
var _coast_wobble := FastNoiseLite.new()
var _clumps := FastNoiseLite.new()
var _data: DataRegistry
var _town_cache: Dictionary = {}   # Vector2i -> town Dictionary (empty = no town)


func _init(p_seed: int = 1337, p_size: float = 8192.0, data: DataRegistry = null) -> void:
	seed_value = p_seed
	size_m = p_size
	half = size_m * 0.5
	_data = data if data != null else DataRegistry.shared()
	_setup(_continent, 1, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 1.0 / 2200.0, 4, FastNoiseLite.FRACTAL_FBM)
	_setup(_hills, 2, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 1.0 / 520.0, 4, FastNoiseLite.FRACTAL_FBM)
	_setup(_ridges, 3, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 1.0 / 1400.0, 5, FastNoiseLite.FRACTAL_RIDGED)
	_setup(_detail, 4, FastNoiseLite.TYPE_SIMPLEX, 1.0 / 70.0, 2, FastNoiseLite.FRACTAL_FBM)
	_setup(_moisture, 5, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 1.0 / 1600.0, 3, FastNoiseLite.FRACTAL_FBM)
	_setup(_burn, 6, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 1.0 / 2000.0, 2, FastNoiseLite.FRACTAL_FBM)
	_setup(_coast_wobble, 7, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 1.0 / 900.0, 3, FastNoiseLite.FRACTAL_FBM)
	_setup(_clumps, 8, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 1.0 / 180.0, 2, FastNoiseLite.FRACTAL_FBM)


func _setup(n: FastNoiseLite, salt: int, type: FastNoiseLite.NoiseType, freq: float,
		octaves: int, fractal: FastNoiseLite.FractalType) -> void:
	n.seed = seed_value * 31 + salt
	n.noise_type = type
	n.frequency = freq
	n.fractal_type = fractal
	n.fractal_octaves = octaves


# --- Terrain -----------------------------------------------------------------

## 1 at the north edge, fading to 0 by the middle of the map.
func north_factor(z: float) -> float:
	var v := (z + half) / size_m
	return 1.0 - smoothstep(0.0, 0.5, v)


## 0 inland -> 1 open ocean (south and east coasts).
func coast_factor(x: float, z: float) -> float:
	var u := (x + half) / size_m
	var v := (z + half) / size_m
	var wob := _coast_wobble.get_noise_2d(x, z) * 0.05
	var south := smoothstep(0.80, 0.93, v + wob)
	var east := smoothstep(0.84, 0.96, u + wob)
	return clampf(maxf(south, east), 0.0, 1.0)


func moisture01(x: float, z: float) -> float:
	return clampf(_moisture.get_noise_2d(x, z) * 0.6 + 0.5, 0.0, 1.0)


func burn01(x: float, z: float) -> float:
	return clampf(_burn.get_noise_2d(x, z) * 0.6 + 0.5, 0.0, 1.0)


## Rough annual mean temperature (°C), used to pick biomes. Weather has its own temperature.
func climate_temp(z: float, h: float) -> float:
	return 16.0 - north_factor(z) * 10.0 - maxf(h, 0.0) * 0.0065 * 6.0


## Final terrain height, including the flat pads under town buildings.
func height_at(x: float, z: float) -> float:
	var h := raw_height_at(x, z)
	var town := town_in_cell(Vector2i(floori(x / TOWN_CELL), floori(z / TOWN_CELL)))
	if town.is_empty():
		return h
	var c: Vector3 = town.center
	if Vector2(x - c.x, z - c.z).length() > float(town.radius) + 16.0:
		return h
	var best_w := 0.0
	var target := h
	for b: Dictionary in town.buildings:
		var p: Vector3 = b.pos
		var d := Vector2(x - p.x, z - p.z).length()
		var inner := 4.5 if bool(town.military) else 6.5
		var w := 1.0 - smoothstep(inner, inner + 6.0, d)
		if w > best_w:
			best_w = w
			target = p.y - 0.05
	return lerpf(h, target, best_w)


## Terrain from noise only (no building pads). Towns are planned on this.
func raw_height_at(x: float, z: float) -> float:
	var north := north_factor(z)
	var c := _continent.get_noise_2d(x, z)
	var h := 45.0 + c * 40.0
	h += _hills.get_noise_2d(x, z) * 22.0
	var ridge := clampf(_ridges.get_noise_2d(x, z) * 0.5 + 0.5, 0.0, 1.0)
	var mountain_mask := clampf(north * 1.25 + (c - 0.25) * 0.5, 0.0, 1.0)
	h += pow(ridge, 2.2) * 430.0 * mountain_mask
	var detail := _detail.get_noise_2d(x, z)
	# Swamps: wet lowlands get flattened down near sea level.
	var swamp := smoothstep(0.60, 0.74, moisture01(x, z)) * (1.0 - smoothstep(30.0, 70.0, h)) * (1.0 - north)
	h = lerpf(h, 2.2 + detail * 1.2, swamp * 0.85)
	h += detail * 1.2
	# Coast: drop into the sea along the south and east.
	h = lerpf(h, -30.0, coast_factor(x, z))
	return h


func normal_at(x: float, z: float, step: float = 2.0) -> Vector3:
	var hl := height_at(x - step, z)
	var hr := height_at(x + step, z)
	var hd := height_at(x, z - step)
	var hu := height_at(x, z + step)
	return Vector3(hl - hr, 2.0 * step, hd - hu).normalized()


# --- Biomes ------------------------------------------------------------------

func biome_at(x: float, z: float) -> String:
	return classify(x, z, height_at(x, z))


## Biome from position and an already-known height (cheaper inside chunk builds).
func classify(x: float, z: float, h: float) -> String:
	if h < SEA_LEVEL - 0.3:
		return "Ocean"
	if h < 4.5 and coast_factor(x, z) > 0.08:
		return "Beach"
	var t := climate_temp(z, h)
	if h > 240.0 or t < 2.0:
		return "Mountain"
	if burn01(x, z) * (1.0 - smoothstep(0.12, 0.35, north_factor(z))) > 0.74 and h < 170.0:
		return "TheBurn"
	if h > 135.0 or t < 7.0:
		return "PineForest"
	var m := moisture01(x, z)
	if m > 0.58 and h < 16.0:
		return "Swamp"
	if m > 0.5:
		return "Forest"
	return "Farmland"


func biome_row(biome: String) -> Dictionary:
	return _data.row("biomes", biome)


# --- Towns -------------------------------------------------------------------

## Town for a 900 m grid cell, or {} if the cell has none. Cached and deterministic.
func town_in_cell(cell: Vector2i) -> Dictionary:
	if _town_cache.has(cell):
		return _town_cache[cell]
	var town := _generate_town(cell)
	_town_cache[cell] = town
	return town


func towns_overlapping(rect: Rect2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var grown := rect.grow(TOWN_CELL * 0.5)
	var c0 := Vector2i(floori(grown.position.x / TOWN_CELL), floori(grown.position.y / TOWN_CELL))
	var c1 := Vector2i(floori(grown.end.x / TOWN_CELL), floori(grown.end.y / TOWN_CELL))
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var t := town_in_cell(Vector2i(cx, cz))
			if not t.is_empty():
				out.append(t)
	return out


func all_towns() -> Array[Dictionary]:
	return towns_overlapping(Rect2(-half, -half, size_m, size_m))


func _generate_town(cell: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = LootRoller.hash_seed([seed_value, cell.x, cell.y, 77])
	var cx := (cell.x + rng.randf_range(0.25, 0.75)) * TOWN_CELL
	var cz := (cell.y + rng.randf_range(0.25, 0.75)) * TOWN_CELL
	if absf(cx) > half - 250.0 or absf(cz) > half - 250.0:
		return {}
	var h := raw_height_at(cx, cz)
	if h < 1.5:
		return {}
	var biome := classify(cx, cz, h)
	var chance := float(biome_row(biome).get("TownChance", 0.0))
	if rng.randf() > chance:
		return {}
	var military := biome == "TheBurn"
	var count := rng.randi_range(3, 6) if military else rng.randi_range(4, 10)
	var model := "SM_Tent_Military" if military else "SM_Cabin"
	var buildings: Array[Dictionary] = []
	var radius := 30.0 + count * 7.0
	for i in count:
		for _attempt in 12:
			var ang := rng.randf() * TAU
			var dist := rng.randf_range(10.0, radius)
			var px := cx + cos(ang) * dist
			var pz := cz + sin(ang) * dist
			var ok := true
			for b in buildings:
				if Vector2(px, pz).distance_to(Vector2(b.pos.x, b.pos.z)) < 16.0:
					ok = false
					break
			if not ok:
				continue
			# Sample the footprint on the raw terrain. height_at() later flattens a
			# pad at base_y under every building, so floors are always level.
			var samples: Array[float] = []
			for sx in [-5.0, 0.0, 5.0]:
				for sz in [-5.0, 0.0, 5.0]:
					samples.append(raw_height_at(px + sx, pz + sz))
			var lo: float = samples.min()
			var hi: float = samples.max()
			if hi - lo > 5.0 or lo < 1.0:
				continue
			var base_y := (hi + lo) * 0.5
			var yaw := snappedf(rng.randf() * TAU, PI * 0.5) + rng.randf_range(-0.15, 0.15)
			buildings.append({"pos": Vector3(px, base_y, pz), "yaw": yaw, "model": model,
				"id": "%d_%d_%d" % [cell.x, cell.y, i]})
			break
	if buildings.size() < 2:
		return {}
	var props: Array[Dictionary] = []
	for i in rng.randi_range(1, 3):
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(8.0, radius)
		var px := cx + cos(ang) * dist
		var pz := cz + sin(ang) * dist
		var far_enough := true
		for b in buildings:
			if Vector2(px, pz).distance_to(Vector2(b.pos.x, b.pos.z)) < 14.0:
				far_enough = false
		if far_enough:
			props.append({"pos": Vector3(px, raw_height_at(px, pz), pz), "yaw": rng.randf() * TAU,
				"model": "SM_Car_Wreck", "id": "%d_%d_car%d" % [cell.x, cell.y, i]})
	var town_name := TOWN_PREFIX[rng.randi() % TOWN_PREFIX.size()] + TOWN_SUFFIX[rng.randi() % TOWN_SUFFIX.size()]
	if military:
		town_name = "%s Checkpoint" % TOWN_PREFIX[rng.randi() % TOWN_PREFIX.size()]
	return {
		"id": "T_%d_%d" % [cell.x, cell.y],
		"name": town_name,
		"center": Vector3(cx, h, cz),
		"radius": radius + 20.0,
		"biome": biome,
		"military": military,
		"loot_table": "Military" if military else String(biome_row(biome).get("LootTable", "Residential")),
		"buildings": buildings,
		"props": props,
	}


# --- Vegetation & props --------------------------------------------------------

## Trees, rocks and bushes for one terrain chunk. Same output on every machine.
## Returns [{ "model": String, "pos": Vector3, "yaw": float, "scale": float, "kind": "tree"|"rock"|"bush" }]
func scatter_for_chunk(coord: Vector2i, chunk_size: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = LootRoller.hash_seed([seed_value, coord.x, coord.y, 5])
	var ox := coord.x * chunk_size
	var oz := coord.y * chunk_size
	var footprints: Array[Vector2] = []
	for t in towns_overlapping(Rect2(ox, oz, chunk_size, chunk_size)):
		for b: Dictionary in t.buildings:
			footprints.append(Vector2(b.pos.x, b.pos.z))
		for p: Dictionary in t.props:
			footprints.append(Vector2(p.pos.x, p.pos.z))
	var cells := int(chunk_size / SCATTER_CELL)
	for j in cells:
		for i in cells:
			var x := ox + (i + rng.randf()) * SCATTER_CELL
			var z := oz + (j + rng.randf()) * SCATTER_CELL
			var roll := rng.randf()
			var yaw := rng.randf() * TAU
			var size_roll := rng.randf()
			var h := height_at(x, z)
			if h < SEA_LEVEL + 0.4:
				continue
			var blocked := false
			for f in footprints:
				if f.distance_squared_to(Vector2(x, z)) < 121.0:
					blocked = true
					break
			if blocked:
				continue
			var biome := classify(x, z, h)
			var b := biome_row(biome)
			var clump := clampf(_clumps.get_noise_2d(x, z) * 0.9 + 0.6, 0.05, 1.4)
			var p_tree := clampf(float(b.get("TreeDensity", 0.0)) * 0.22 * clump, 0.0, 0.85)
			var p_rock := clampf(float(b.get("RockDensity", 0.0)) * 0.035, 0.0, 0.4)
			var p_bush := clampf(float(b.get("BushDensity", 0.0)) * 0.1 * clump, 0.0, 0.5)
			var tree_models: Array = b.get("TreeModels", [])
			if roll < p_tree and not tree_models.is_empty():
				var model := String(tree_models[int(size_roll * 1000.0) % tree_models.size()])
				out.append({"model": model, "pos": Vector3(x, h - 0.1, z), "yaw": yaw,
					"scale": lerpf(0.8, 1.35, size_roll), "kind": "tree"})
			elif roll < p_tree + p_rock:
				var rock_model := "SM_Rock_%02d" % (1 + int(size_roll * 3.0) % 3)
				out.append({"model": rock_model, "pos": Vector3(x, h - 0.3, z), "yaw": yaw,
					"scale": lerpf(0.6, 2.4, size_roll * size_roll), "kind": "rock"})
			elif roll < p_tree + p_rock + p_bush:
				out.append({"model": "SM_Bush", "pos": Vector3(x, h - 0.05, z), "yaw": yaw,
					"scale": lerpf(0.7, 1.3, size_roll), "kind": "bush"})
	return out


# --- Spawns ------------------------------------------------------------------

## A fresh-spawn point on the south coast (DayZ style: new characters wash up on the shore).
func coast_spawn_point(rng: RandomNumberGenerator) -> Vector3:
	for _attempt in 40:
		var x := rng.randf_range(-half * 0.8, half * 0.55)
		var z := half * 0.97
		while z > -half * 0.2:
			var h := height_at(x, z)
			if h > 1.2:
				var land_z := z - 30.0
				var land_h := height_at(x, land_z)
				if land_h > 0.8:
					return Vector3(x, land_h + 1.0, land_z)
				break
			z -= 12.0
	return Vector3(0.0, height_at(0.0, 0.0) + 2.0, 0.0)
