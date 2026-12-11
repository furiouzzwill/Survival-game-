extends SceneTree
## Review screenshots of home add-ons: the upgrades laptop, crypto racks in unit 3B, the
## Coin ATM in the pawn shop, and the grow tent from seedlings to harvest.
##   xvfb-run -a godot --path . --rendering-method gl_compatibility -s res://tools/addon_shots.gd -- <out_dir> [shot names] --no-save
const Items = preload("res://scripts/items.gd")
var out := "/tmp/cr/addons"
var only: Array = []
var w
var G
var cam: Camera3D

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not args[0].begins_with("--"):
		out = args[0]
	for a in args.slice(1):
		if not a.begins_with("--"):
			only.append(a)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()

func _shot(name: String, hud := false) -> void:
	if not only.is_empty() and not name in only:
		return
	w.hud.visible = hud
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)

func _look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at)
	cam.current = true

func _first(kind: String):
	for n in get_nodes_in_group("interact"):
		if n.kind == kind:
			return n
	return null

func _run() -> void:
	G = root.get_node("Game")
	G.save_enabled = false
	G.new_game()
	w = load("res://main.tscn").instantiate()
	root.add_child(w)
	cam = Camera3D.new()
	cam.fov = 66
	cam.far = 500
	root.add_child(cam)
	for i in 20:
		await process_frame
	var p = w.player
	p.input_locked = true
	G.money = 12000
	G.take_home("elm_court", false)
	G.buy_addon("elm_court", "crypto_rack")
	G.buy_addon("elm_court", "crypto_rack")
	G._process(600.0)
	G.addons("elm_court")[1].gpus[2] = 0.0
	G.addons("elm_court")[1].quiet = true
	for i in 40:
		await process_frame
	# the racks in 3B's bedroom
	var r1 = null
	var r2 = null
	for n in get_nodes_in_group("interact"):
		if n.kind == "rack":
			if n.slot == 1:
				r1 = n
			else:
				r2 = n
	var mid: Vector3 = (r1.global_position + r2.global_position) * 0.5
	var face: Vector3 = r1.global_basis.z
	_look(mid + face * 2.6 + Vector3(0, 0.5, 0) + r1.global_basis.x * 0.4, mid + Vector3(0, -0.1, 0))
	await _shot("racks")
	# standing at a rack with the prompt up
	var at: Vector3 = r1.global_position + face * 1.1
	p.global_position = Vector3(at.x, r1.global_position.y - 0.9 + 0.1, at.z)
	p.yaw.rotation.y = atan2(face.x, face.z)
	p.body.rotation.y = p.yaw.rotation.y
	p.pitch.rotation.x = -0.25
	p.cam.current = true
	for i in 20:
		await physics_frame
	await _shot("rack_prompt", true)
	# the laptop
	var lap = null
	for n in get_nodes_in_group("interact"):
		if n.kind == "upgrades" and n.label == "laptop":
			lap = n
	lap.finish(p, "upgrades")
	w.phone.mouse = Vector2(-50, -50)
	await _shot("upgrades_laptop", true)
	w.phone.close()
	# the Coin ATM
	var atm = _first("coin_atm")
	var af: Vector3 = atm.global_basis.z
	_look(atm.global_position + af * 2.4 + Vector3(0, 0.6, 0) + atm.global_basis.x * 1.2, atm.global_position + Vector3(0, 0.2, 0))
	await _shot("coin_atm")
	# two grow tables under 3B's living room windows
	G.money = 20000
	G.buy_addon("elm_court", "grow_table")
	G.buy_addon("elm_court", "grow_table")
	G.buy_upgrade("elm_court", "grow_lights")
	G.buy_upgrade("elm_court", "drip")
	for i in 10:
		await process_frame
	var tabs: Array = []
	for n in get_nodes_in_group("interact"):
		if n.kind == "grow":
			tabs.append(n)
	tabs.sort_custom(func(x, y): return x.slot < y.slot)
	for t in tabs:
		G.carry.add(Items.make("seeds"))
		t.finish(p, "plant")
	var tt = tabs[0]
	var a1: Dictionary = G._addon("elm_court", "grow_table", 1)
	var a2: Dictionary = G._addon("elm_court", "grow_table", 2)
	var tf: Vector3 = tt.global_basis.z
	var tmid: Vector3 = (tabs[0].global_position + tabs[1].global_position) * 0.5 - tf * 0.9
	for stage in [["table_seedlings", 0.08, 0.3], ["table_flowering", 0.8, 0.45], ["table_ready", 1.0, 0.9]]:
		for pl in a1.plants:
			pl.g = stage[1]
		for pl in a2.plants:
			pl.g = stage[2]
		a1.water = 0.7
		a2.water = 0.7
		w._update_addon_lights()
		for i in 3:
			await process_frame
		_look(tmid + tf * 3.2 + Vector3(0, 0.95, 0), tmid + Vector3(0, 0.2, 0))
		await _shot(stage[0])
	# at a table with the harvest prompt up
	var tat: Vector3 = tt.global_position + tf * 1.0
	p.global_position = Vector3(tat.x, tt.global_position.y - 0.8, tat.z)
	p.yaw.rotation.y = atan2(tf.x, tf.z)
	p.body.rotation.y = p.yaw.rotation.y
	p.pitch.rotation.x = -0.2
	p.cam.current = true
	for i in 20:
		await physics_frame
	await _shot("table_prompt", true)
	# the home panel on the wall by the door, and the menu it opens
	var panel = null
	for n in get_nodes_in_group("interact"):
		if n.kind == "upgrades" and n.label == "home panel" and n.home_id == "elm_court":
			panel = n
	var pf: Vector3 = panel.global_basis.z
	_look(panel.global_position + pf * 1.9 + Vector3(0, 0.45, 0) - panel.global_basis.x * 0.9, panel.global_position + Vector3(0, 0.15, 0))
	await _shot("panel_wall")
	panel.finish(p, "upgrades")
	w.phone.mouse = Vector2(-50, -50)
	await _shot("panel_menu", true)
	w.phone.close()
	# Dale's deal screen with a harvest in the bag
	tt.finish(p, "harvest")
	var dale = w.buyers["dale"]
	dale.finish(p, "deal")
	w.phone.mouse = Vector2(-50, -50)
	w.phone.click({"id": "all"})
	await _shot("weed_deal", true)
	w.phone.close()
	quit()
