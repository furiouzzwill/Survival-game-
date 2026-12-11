extends SceneTree
## Review screenshots of driving: your car on the main street, Route 9, a cruiser chase,
## and getting out.
##   xvfb-run -a godot --path . --rendering-method gl_compatibility -s res://tools/drive_shots.gd -- <out_dir> [shot names] --no-save
var out := "/tmp/cr/drive"
var only: Array = []
var w
var G

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not args[0].begins_with("--"):
		out = args[0]
	for a in args.slice(1):
		if not a.begins_with("--"):
			only.append(a)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()

func _shot(name: String, hud := true) -> void:
	if not only.is_empty() and not name in only:
		return
	w.hud.visible = hud
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)

func _key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _run() -> void:
	G = root.get_node("Game")
	G.save_enabled = false
	G.new_game()
	w = load("res://main.tscn").instantiate()
	root.add_child(w)
	for i in 20:
		await process_frame
	var p = w.player
	var car = w.my_car
	# outside the garage, before getting in
	p.global_position = Vector3(31.5, 0.2, 6.0)
	p.yaw.rotation.y = deg_to_rad(150)
	p.pitch.rotation.x = -0.15
	p.cam.current = true
	await _frames(30)
	await _shot("your_car")
	# driving east up the main street
	car.spot.finish(p, "drive")
	car.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-20, 0, 1.2))
	await _frames(5)
	_key(KEY_W, true)
	await _frames(100)
	await _shot("drive_street")
	# Route 9 past the pawn shop toward the motel
	car.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(92, 0, 1.0))
	car.speed = 18.0
	await _frames(70)
	await _shot("drive_route9")
	_key(KEY_W, false)
	# a cruiser on your tail
	car.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-40, 0, 1.0))
	car.speed = 0.0
	G.add_heat(2, car.global_position, false, "Shots fired")
	await _frames(60 * 6)
	_key(KEY_W, true)
	await _frames(60)
	await _shot("drive_chase")
	_key(KEY_W, false)
	# the same chase from above: where the cruisers are
	var cam := Camera3D.new()
	cam.fov = 60
	cam.far = 600
	root.add_child(cam)
	var cr = null
	for c in w.police.cruisers:
		if cr == null or c.global_position.distance_to(car.global_position) < cr.global_position.distance_to(car.global_position):
			cr = c
	if cr != null:
		var mid: Vector3 = (car.global_position + cr.global_position) * 0.5
		cam.global_position = mid + Vector3(-14, 16, 14)
		cam.look_at(mid)
		cam.current = true
		await _shot("drive_chase_wide", false)
		print("CRUISER %.1f m behind, mode %s" % [cr.global_position.distance_to(car.global_position), cr.mode])
		p.cam.current = true
	_key(KEY_S, true)
	await _frames(90)
	_key(KEY_S, false)
	# out of the car
	G.heat = 0
	w.police.clear_all()
	car.speed = 0.0
	p.exit_vehicle()
	p.yaw.rotation.y = car.rotation.y + 2.4
	await _frames(20)
	await _shot("drive_exit")
	quit()
