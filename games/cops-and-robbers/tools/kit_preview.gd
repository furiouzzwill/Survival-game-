extends SceneTree
## Review renders of single kit pieces, outside the game world:
##   xvfb-run -a godot --path . --rendering-method gl_compatibility -s res://tools/kit_preview.gd -- <out_dir> [kit names...]
## Each kit gets a three-quarter view from the front; interiors also get a cutaway from above
## with the ceiling and roof hidden.
const INTERIORS := ["KIT_elm_court", "KIT_motel", "KIT_land_office", "KIT_pawn_shop", "KIT_chop_garage"]
const CUT := ["_Ceiling", "_Roof", "_Walls", "_Lining", "_Band", "_Escape", "_Canopy"]

var out := "/tmp/cr/kit"
var names: Array = []

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	for i in range(1, args.size()):
		names.append(args[i])
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()

func _env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.22, 0.3, 0.48)
	sm.sky_horizon_color = Color(0.9, 0.66, 0.5)
	sm.ground_horizon_color = Color(0.5, 0.42, 0.38)
	sm.ground_bottom_color = Color(0.16, 0.15, 0.15)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32, -35, 0)
	sun.light_color = Color(1.0, 0.85, 0.7)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	root.add_child(sun)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.3, 0.38, 0.24)
	m.roughness = 0.95
	pm.material = m
	g.mesh = pm
	root.add_child(g)

func _aabb(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for c in n.get_children():
		if c is MeshInstance3D and c.visible:
			var b: AABB = c.transform * c.mesh.get_aabb()
			box = b if first else box.merge(b)
			first = false
	return box

func _shot(path: String) -> void:
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png(path)
	print("SHOT ", path)

func _run() -> void:
	root.size = Vector2i(1280, 800)
	_env()
	var kit: Node3D = (load("res://art/district_kit.glb") as PackedScene).instantiate()
	var cam := Camera3D.new()
	cam.fov = 50
	cam.far = 800
	root.add_child(cam)
	cam.current = true
	if names.is_empty():
		for c in kit.get_children():
			names.append(String(c.name))
	for nm in names:
		var src: Node3D = kit.get_node_or_null(nm)
		if src == null:
			print("MISSING ", nm)
			continue
		var k: Node3D = src.duplicate()
		k.transform = Transform3D.IDENTITY
		root.add_child(k)
		var box := _aabb(k)
		var c := box.get_center()
		var r := box.size.length() * 0.5
		var dist := r / tan(deg_to_rad(cam.fov * 0.5)) * 1.05
		cam.position = c + Vector3(-0.55, 0.42, 0.72).normalized() * dist
		cam.look_at(c)
		await _shot("%s/%s.png" % [out, nm.trim_prefix("KIT_")])
		if nm in INTERIORS:
			for m in k.get_children():
				if m is MeshInstance3D:
					for suffix in CUT:
						if String(m.name).ends_with(suffix) and (suffix in ["_Ceiling", "_Roof"] or nm in ["KIT_elm_court", "KIT_motel", "KIT_chop_garage"]):
							m.visible = false
			var inner := box
			if nm == "KIT_elm_court":
				inner = AABB(Vector3(-14, 0, -12), Vector3(28, 9.6, 12))
			elif nm == "KIT_motel":
				inner = AABB(Vector3(-19, 0, -8), Vector3(40, 6, 8))
			c = inner.get_center()
			r = inner.size.length() * 0.5
			dist = r / tan(deg_to_rad(cam.fov * 0.5)) * 0.95
			cam.position = c + Vector3(-0.25, 1.0, 0.55).normalized() * dist
			cam.look_at(c)
			await _shot("%s/%s_inside.png" % [out, nm.trim_prefix("KIT_")])
		k.queue_free()
		await process_frame
	quit()
