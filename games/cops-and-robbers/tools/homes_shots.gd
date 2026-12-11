extends SceneTree
## Review screenshots of the homes update: the Sunset Motel and Elm Court out on Route 9,
## their real rooms, stairwell and hallways, Oak Ave's houses and Pine County. Also walks the motel stairs for real.
##   xvfb-run -a godot --path . --rendering-method gl_compatibility -s res://tools/homes_shots.gd -- <out_dir> --no-save
var out := "/tmp/cr/homes"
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

var only: Array = []

func _shot(name: String, hud := false) -> void:
	if not only.is_empty() and not name in only:
		return
	w.hud.visible = hud
	for i in 5:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)

func _door_home(id: String):
	for n in get_nodes_in_group("interact"):
		if n.kind == "door" and n.home_id == id:
			return n

func _look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at)
	cam.current = true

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
	# the motel from the lot, with the player and the HUD
	p.global_position = Vector3(146, 0.2, -6.5)
	p.yaw.rotation.y = deg_to_rad(-12)
	p.pitch.rotation.x = -0.08
	p.cam.current = true
	await _shot("motel_player", true)
	_look(Vector3(124, 5.5, 3), Vector3(152, 2.5, -18))
	await _shot("motel_wide")
	# walk up the motel stairs: they're steps on the outside, a ramp underneath
	p.input_locked = false
	p.global_position = Vector3(170.5, 0.2, -25.6)
	p.yaw.rotation.y = PI
	p.pitch.rotation.x = -0.1
	p.cam.current = true
	await physics_frame
	var ev := InputEventKey.new()
	ev.keycode = KEY_W
	ev.physical_keycode = KEY_W
	ev.pressed = true
	Input.parse_input_event(ev)
	for i in 150:
		await physics_frame
	ev = ev.duplicate()
	ev.pressed = false
	Input.parse_input_event(ev)
	print("STAIRS top y=%.2f at %s" % [p.global_position.y, p.global_position])
	p.input_locked = true
	_look(Vector3(178.5, 3.2, -21.5), Vector3(170.5, 1.6, -19.0))
	await _shot("motel_stairs")
	p.global_position = Vector3(162, 3.25, -15.0)
	p.yaw.rotation.y = PI * 0.5
	p.pitch.rotation.x = -0.12
	await _shot("motel_walkway")
	# the office
	_look(Vector3(132.0, 2.4, -15.4), Vector3(136.5, 1.0, -20.5))
	await _shot("motel_office")
	# rent room 104, open the door and walk in: a real room behind a real door
	G.take_home("motel", false)
	var room = _door_home("motel")
	room.set_open(true)
	await process_frame
	_look(Vector3(154.2, 1.9, -11.8), Vector3(156.3, 1.3, -17.0))
	await _shot("motel_room_door")
	p.global_position = Vector3(156.2, 0.2, -20.6)
	p.yaw.rotation.y = PI * 0.5
	p.body.rotation.y = PI * 0.5
	_look(Vector3(158.9, 2.1, -16.6), Vector3(156.0, 0.7, -20.4))
	await _shot("motel_room")
	# Elm Court: outside, Route 9, the lobby, the stairwell, a hallway, your apartment
	_look(Vector3(165, 3.5, -1), Vector3(150, 5.0, 21))
	await _shot("elm_court")
	_look(Vector3(118, 6.5, 1.5), Vector3(152, 3.0, 2.0))
	await _shot("route9_homes")
	_look(Vector3(153.6, 2.5, 16.7), Vector3(148.5, 0.9, 23.5))
	await _shot("elm_court_lobby")
	_look(Vector3(146.0, 2.5, 25.3), Vector3(152.4, 1.4, 27.0))
	await _shot("elm_court_stairs")
	_look(Vector3(162.5, 8.1, 24.15), Vector3(145.0, 7.4, 24.15))
	await _shot("elm_court_hallway")
	G.money = 1000
	G.take_home("elm_court", false)
	var unit = _door_home("elm_court")
	unit.set_open(true)
	p.global_position = Vector3(149.0, 6.5, 19.6)
	p.yaw.rotation.y = 0.0
	p.body.rotation.y = PI
	_look(Vector3(146.4, 8.3, 22.7), Vector3(152.2, 6.9, 17.4))
	await _shot("apartment")
	_look(Vector3(137.4, 8.0, 25.6), Vector3(143.5, 6.8, 27.6))
	await _shot("elm_court_laundry")
	# Oak Ave, where Elm Court used to stand: houses to rob again
	_look(Vector3(40, 3.0, 50), Vector3(57, 2.0, 33))
	await _shot("oak_ave_houses")
	# Pine County
	_look(Vector3(174, 2.3, 2.5), Vector3(190, 2.2, 9))
	await _shot("county_sign")
	_look(Vector3(195, 3.0, -1.0), Vector3(205, 2.2, -15))
	await _shot("land_office")
	_look(Vector3(262, 13, -8), Vector3(236, 1.5, -34))
	await _shot("plot_farmstead")
	_look(Vector3(274, 4.5, -18), Vector3(284, 1.5, -37))
	await _shot("plot_trailer")
	_look(Vector3(257, 6, 24), Vector3(236, 1.5, 38))
	await _shot("plot_cabin")
	_look(Vector3(261, 4.0, 24), Vector3(282, 0.5, 31))
	await _shot("plot_for_sale")
	_look(Vector3(262, 120, 70), Vector3(262, 0, -18))
	await _shot("county_aerial")
	_look(Vector3(110, 260, 170), Vector3(120, 0, -5))
	await _shot("map_aerial")
	quit()
