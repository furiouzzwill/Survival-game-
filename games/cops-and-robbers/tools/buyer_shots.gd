extends SceneTree
## Review screenshots of the buyers on Route 9: Route 9 Pawn & Loan, Nico in motel room 206,
## Dale in Elm Court's storage room, the deal screen and the phone's Buyers tab.
##   xvfb-run -a godot --path . --rendering-method gl_compatibility -s res://tools/buyer_shots.gd -- <out_dir> [shot names] --no-save
const Items = preload("res://scripts/items.gd")
var out := "/tmp/cr/buyers"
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
	for i in 5:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)

func _look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at)
	cam.current = true

func _player(p, pos: Vector3, toward: Vector3, pitch := -0.1) -> void:
	var d := toward - pos
	p.global_position = pos
	p.yaw.rotation.y = atan2(-d.x, -d.z)
	p.body.rotation.y = p.yaw.rotation.y
	p.pitch.rotation.x = pitch
	p.cam.current = true

func _run() -> void:
	G = root.get_node("Game")
	G.save_enabled = false
	G.new_game()
	w = load("res://main.tscn").instantiate()
	root.add_child(w)
	cam = Camera3D.new()
	cam.fov = 62
	cam.far = 900
	root.add_child(cam)
	for i in 20:
		await process_frame
	var p = w.player
	p.input_locked = true
	var pawn = w.buyers["pawn"]
	var shop = pawn.building if pawn.building != null else null
	for b in w.buildings:
		if b.kind == "pawn":
			shop = b
	# the pawn shop from Route 9, as you walk up
	_player(p, Vector3(119, 0.2, 1.5), Vector3(115, 1.5, -10))
	await _shot("pawn_street", true)
	_look(Vector3(99, 5.0, 7), Vector3(116, 2.4, -13))
	await _shot("pawn_wide")
	# inside: the counter, Marty, the camera
	for n in get_nodes_in_group("interact"):
		if n.kind == "door" and n.building == shop and not n.locked:
			n.set_open(true)
	_look(shop.to_global(Vector3(-4.4, 2.3, -0.9)), shop.to_global(Vector3(1.6, 1.1, -6.6)))
	await _shot("pawn_inside")
	# at the counter with the prompt up
	for n in get_nodes_in_group("interact"):
		if n.kind == "door" and n.building == shop and not n.locked:
			n.set_open(false)
	for i in 30:
		await process_frame
	_player(p, shop.to_global(Vector3(0.4, 0.15, -3.9)), pawn.global_position)
	await _shot("pawn_counter", true)
	# the deal screen
	for id in ["laptop", "tablet", "console", "watch", "cigarettes", "phone"]:
		G.carry.add(Items.make(id, true))
	pawn.finish(p, "deal")
	w.phone.mouse = Vector2(-50, -50)
	w.phone.click({"id": "all"})
	await _shot("pawn_deal")
	w.phone.click({"id": "sell"})
	await _shot("pawn_paid", true)
	w.phone.close()
	# the phone's Buyers tab
	w.phone.open_phone()
	w.phone.mouse = Vector2(-50, -50)
	w.phone.tab = "buyers"
	await _shot("phone_buyers")
	w.phone.close()
	# Nico: room 206, upstairs at the motel, WE BUY GOLD in the window
	var d206
	for n in get_nodes_in_group("interact"):
		if n.kind == "door" and n.special == "business":
			d206 = n
	var dx: Transform3D = d206.global_transform
	_look(dx * Vector3(-3.4, 1.7, 3.2), dx * Vector3(1.0, 1.4, 0.0))
	await _shot("nico_walkway")
	d206.set_open(true)
	for i in 30:
		await process_frame
	_look(dx * Vector3(-0.4, 1.65, -0.5), w.buyers["nico"].global_position + Vector3(0, 0.6, 0))
	await _shot("nico_room")
	# Dale: Elm Court, 2nd floor storage room
	var dale = w.buyers["dale"]
	var sd
	for n in get_nodes_in_group("interact"):
		if n.kind == "door" and n.building != null and n.building.kind == "apartments":
			if sd == null or n.global_position.distance_to(dale.global_position) < sd.global_position.distance_to(dale.global_position):
				sd = n
	sd.set_open(true)
	for i in 30:
		await process_frame
	var sx: Transform3D = sd.global_transform
	_look(sx * Vector3(2.6, 1.7, -0.45), dale.global_position + Vector3(0, 0.4, 0))
	await _shot("dale_storage")
	quit()
