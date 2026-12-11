extends SceneTree
## Review screenshots of Pine County land and the chop garage: the land office screen, the
## garage on Lot 4, driving a contract car in, the bay, and the contracts board.
##   xvfb-run -a godot --path . --rendering-method gl_compatibility -s res://tools/chop_shots.gd -- <out_dir> [shot names] --no-save
const Items = preload("res://scripts/items.gd")
var out := "/tmp/cr/chop"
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

func _first(kind: String, home := ""):
	for n in get_nodes_in_group("interact"):
		if n.kind == kind and (home == "" or n.home_id == home):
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
	for i in 10:
		await process_frame
	var p = w.player
	p.input_locked = true
	G.money = 75000
	# the land office screen
	var desk = _first("desk", "land")
	desk.finish(p, "listings")
	w.phone.mouse = Vector2(-50, -50)
	await _shot("land_office", true)
	G.take_home("lot4", true)
	G.buy_addon("lot4", "chop_garage")
	for i in 5:
		await process_frame
	w.phone.mouse = Vector2(-50, -50)
	await _shot("land_owned", true)
	w.phone.close()
	var ch: Dictionary = w.chop["lot4"]
	var bay: Vector3 = ch.bay
	var door = ch.door
	door.set_open(true)
	# the garage from the gate
	_look(Vector3(267.5, 2.2, 33.5), Vector3(285, 1.6, 28.5))
	for i in 30:
		await process_frame
	await _shot("garage_gate")
	# a contract car coming up the drive
	var c: Dictionary = w.contracts[0]
	w.contract_target = c.car
	var car = c.car
	car.spot.finish(p, "hotwire")
	car.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(273.5, 0, 29))
	car.speed = 0.0
	for i in 30:
		await physics_frame
	await _shot("drive_in", true)
	# parked in the bay, you at the bay with the prompt up
	car.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), bay + Vector3(0.6, 0.3, 0))
	for i in 10:
		await physics_frame
	p.exit_vehicle(false)
	var use = _first("bay", "lot4")
	var to: Vector3 = (bay - use.global_position).normalized()
	p.global_position = use.global_position - to * 1.1 + Vector3(0, -0.8, 0)
	p.yaw.rotation.y = atan2(-to.x, -to.z)
	p.body.rotation.y = p.yaw.rotation.y
	p.pitch.rotation.x = -0.2
	p.cam.current = true
	for i in 30:
		await physics_frame
	await _shot("bay_prompt", true)
	# inside: the lift, the car, the shelves
	var b = ch.b
	_look(b.to_global(Vector3(-3.6, 2.6, -1.2)), b.to_global(Vector3(1.0, 0.8, -6.5)))
	await _shot("garage_inside")
	# the contracts board
	var board = _first("board", "lot4")
	board.finish(p, "contracts")
	w.phone.mouse = Vector2(-50, -50)
	await _shot("contracts", true)
	w.phone.close()
	quit()
