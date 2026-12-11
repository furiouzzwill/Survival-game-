extends SceneTree
## Bakes the procedural world into files Unreal imports directly, so the UE5
## port gets the *same* map:
##   Heightmap_<res>.r16        16-bit raw heightmap -> Landscape > Import from File
##   Weight_<Biome>.png         8-bit layer weight maps (one per biome) -> Landscape paint layers
##   BiomeMap.png               color preview of the biomes (Unreal orientation)
##   landscape_import.json      the Location / Scale values to type into the import dialog
##   towns.json                 every town & building in Unreal coordinates (cm, yaw deg)
## and a north-up preview for the docs (docs/images/world_map.png).
##
## Run:  godot --headless --path . -s tools/bake_world_for_unreal.gd -- --seed=1337 --res=2017
## (res should be an Unreal-recommended landscape size: 1009, 2017, 4033, 8129)

const Z_SCALE := 200.0   # Unreal Landscape Z scale. Covers -512 m .. +512 m.


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "true"
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://config/server_config.json"))
	var seed_value := int(args.get("seed", cfg.get("WorldSeed", 1337)))
	var size_m := float(args.get("size", cfg.get("WorldSizeMeters", 8192.0)))
	var res := int(args.get("res", 2017))
	var out_dir := ProjectSettings.globalize_path(String(args.get("out", "res://export/unreal")))
	DirAccess.make_dir_recursive_absolute(out_dir)

	var t0 := Time.get_ticks_msec()
	var gen := WorldGenerator.new(seed_value, size_m)
	var data := DataRegistry.shared()
	var biome_names := data.row_names("biomes")
	var half := size_m * 0.5
	var step := size_m / float(res - 1)

	# --- Heightmap + biomes, in Unreal orientation:
	# image column i -> UE +X (north), row j -> UE +Y (east). UE X = -Godot Z, UE Y = Godot X.
	var raw := PackedByteArray()
	raw.resize(res * res * 2)
	var weights: Array[Image] = []
	for b in biome_names:
		weights.append(Image.create(res, res, false, Image.FORMAT_L8))
	var color_map := Image.create(res, res, false, Image.FORMAT_RGB8)
	var colors: Array[Color] = []
	for b in biome_names:
		colors.append(Color.html(String(data.row("biomes", b).get("MapColor", "#000000"))))
	var h_min := INF
	var h_max := -INF
	for j in res:
		var gx := -half + j * step
		for i in res:
			var gz := half - i * step
			var h := gen.height_at(gx, gz)
			h_min = minf(h_min, h)
			h_max = maxf(h_max, h)
			var v := clampi(int(round(h * 100.0 * 128.0 / Z_SCALE)) + 32768, 0, 65535)
			raw.encode_u16((j * res + i) * 2, v)
			var bi := biome_names.find(gen.classify(gx, gz, h))
			weights[bi].set_pixel(i, j, Color(1, 1, 1))
			color_map.set_pixel(i, j, colors[bi])
		if j % 256 == 0:
			print("  row %d / %d" % [j, res])
	var f := FileAccess.open(out_dir.path_join("Heightmap_%d.r16" % res), FileAccess.WRITE)
	f.store_buffer(raw)
	f.close()
	for k in biome_names.size():
		weights[k].save_png(out_dir.path_join("Weight_%s.png" % biome_names[k]))
	color_map.save_png(out_dir.path_join("BiomeMap.png"))

	# --- Import settings
	var scale_xy := step * 100.0
	var import_info := {
		"Heightmap": "Heightmap_%d.r16" % res,
		"Resolution": res,
		"Location_cm": {"X": -half * 100.0, "Y": -half * 100.0, "Z": 0.0},
		"Scale": {"X": scale_xy, "Y": scale_xy, "Z": Z_SCALE},
		"WorldSize_m": size_m,
		"Seed": seed_value,
		"HeightRange_m": [h_min, h_max],
		"SeaLevel_cm": WorldGenerator.SEA_LEVEL * 100.0,
		"LayerWeightMaps": biome_names.map(func(b: String) -> String: return "Weight_%s.png" % b),
		"Notes": "Landscape Mode > New > Import from File. Set Location and Scale exactly as above. North = +X. Put a water plane (or Water plugin Ocean) at SeaLevel.",
	}
	_write_json(out_dir.path_join("landscape_import.json"), import_info)

	# --- Towns in Unreal coordinates
	var towns_out: Array = []
	for t in gen.all_towns():
		var bs: Array = []
		for b: Dictionary in t.buildings + t.props:
			var ue := Units.godot_to_unreal_position(b.pos)
			bs.append({"Mesh": b.model, "Location_cm": [ue.x, ue.y, ue.z], "Yaw_deg": Units.godot_yaw_to_unreal_yaw(b.yaw)})
		var c := Units.godot_to_unreal_position(t.center)
		towns_out.append({"Name": t.name, "Biome": t.biome, "Military": t.military, "LootTable": t.loot_table,
			"Center_cm": [c.x, c.y, c.z], "Radius_cm": float(t.radius) * 100.0, "Placements": bs})
	_write_json(out_dir.path_join("towns.json"), towns_out)

	# --- North-up preview for docs (Godot orientation: up = -Z = north, right = +X = east)
	var prev_res := 1024
	var preview := Image.create(prev_res, prev_res, false, Image.FORMAT_RGB8)
	var ps := size_m / prev_res
	for py in prev_res:
		for px in prev_res:
			var x := -half + (px + 0.5) * ps
			var z := -half + (py + 0.5) * ps
			var h := gen.height_at(x, z)
			var col := colors[biome_names.find(gen.classify(x, z, h))]
			var shade := clampf(gen.normal_at(x, z, 8.0).dot(Vector3(-0.5, 0.75, -0.45).normalized()), 0.4, 1.0)
			preview.set_pixel(px, py, col * (0.55 + 0.45 * shade))
	for t in gen.all_towns():
		var p: Vector3 = t.center
		var cx := int((p.x + half) / ps)
		var cy := int((p.z + half) / ps)
		preview.fill_rect(Rect2i(cx - 4, cy - 4, 9, 9), Color(0.85, 0.15, 0.1) if t.military else Color(1, 1, 1))
		preview.fill_rect(Rect2i(cx - 2, cy - 2, 5, 5), Color(0.1, 0.1, 0.1))
	preview.save_png(ProjectSettings.globalize_path("res://docs/images/world_map.png"))
	print("Baked %dx%d heightmap (%.0f..%.0f m) to %s in %.1f s" % [res, res, h_min, h_max, out_dir, (Time.get_ticks_msec() - t0) / 1000.0])
	quit()


func _write_json(path: String, value: Variant) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(value, "  "))
	f.close()
