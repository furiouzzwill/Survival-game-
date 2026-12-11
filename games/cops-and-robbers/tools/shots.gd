extends SceneTree
## Renders review screenshots:
##   xvfb-run godot --path . --rendering-method gl_compatibility -s res://tools/shots.gd --write-movie out/s.png --fixed-fps 10 -- --no-save
const Items = preload("res://scripts/items.gd")
var w
var G
var step := 0
var frame := 0
var cam: Camera3D
const EVERY := 6

func _initialize():
	G = root.get_node("Game")
	G.save_enabled = false
	G.new_game()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	w = load("res://main.tscn").instantiate()
	root.add_child(w)
	cam = Camera3D.new()
	cam.fov = 60
	cam.far = 500
	root.add_child(cam)

func _door_of(b):
	for n in get_nodes_in_group("interact"):
		if n.kind == "door" and n.building == b:
			return n

func _setup(i: int) -> bool:
	var p = w.player
	match i:
		0:  # street, third person from the garage driveway
			p.global_position = Vector3(30, 0.2, 5.0)
			p.yaw.rotation.y = deg_to_rad(80)
			p.pitch.rotation.x = -0.12
			p.masked = true
			p.body.mask_node.visible = true
			p.cam.current = true
		1:  # aerial overview
			cam.position = Vector3(10, 95, 95)
			cam.look_at(Vector3(10, 0, 0))
			cam.current = true
		2:  # casing an alarmed house with someone home
			var b = w.buildings.filter(func(b): return b.kind == "house" and b.alarmed and not b.residents.is_empty() and b.rotation.y == 0.0)[0]
			var d = _door_of(b)
			p.global_position = d.global_position + b.global_basis.z * 2.2 + Vector3(0, 0.2, 0)
			p.yaw.rotation.y = b.rotation.y + deg_to_rad(28)
			p.pitch.rotation.x = -0.05
			p.cam.current = true
		3:  # inside a house
			var b = w.buildings.filter(func(b): return b.kind == "house" and b.rotation.y == 0.0)[1]
			var d = _door_of(b)
			d.set_open(true)
			p.global_position = d.global_position - b.global_basis.z * 1.6 + Vector3(0, 0.2, 0)
			p.yaw.rotation.y = b.rotation.y + deg_to_rad(150)
			p.pitch.rotation.x = -0.25
			p.cam.current = true
		4:  # loot screen
			var dresser = null
			for n in get_nodes_in_group("interact"):
				if n.kind == "safe" and n.building != null and n.building.kind == "house":
					dresser = n
					break
			G.carry.add(Items.make("tv", true))
			G.carry.add(Items.make("laptop", true))
			G.carry.add(Items.make("watch", true))
			G.carry.add(Items.make("cash_roll", true))
			var l = Items.make("gold_chain", true)
			l.locked = true
			G.carry.add(l)
			dresser.cracked = true
			dresser.searched = true
			dresser.fill()
			w.inv_ui.open_loot(dresser)
		5:  # tooltip on the TV
			var r = w.inv_ui._layout().bag
			w.inv_ui.mouse = r.position + Vector2(60, 40)
		6:  # stash
			w.inv_ui.close()
			G.stash.add(Items.make("pistol"))
			G.stash.add(Items.make("vest_light"))
			G.stash.add(Items.make("duffel_large"))
			G.stash.add(Items.make("ammo_9mm"))
			G.stash.add(Items.make("jewelry_box", true))
			w.inv_ui.open_stash()
			w.inv_ui.mouse = Vector2(-100, -100)
		7:  # the phone's Buyers tab: it can't sell, it tells you where to go
			w.inv_ui.close()
			p.global_position = w.spawn_xf.origin
			w.phone.open_phone()
			w.phone.tab = "buyers"
		8:  # jobs tab
			w.phone.tab = "jobs"
		9:  # the chase
			w.phone.close()
			p.global_position = Vector3(-20, 0.2, 2)
			p.yaw.rotation.y = deg_to_rad(-90)
			p.pitch.rotation.x = -0.2
			p.masked = true
			p.body.mask_node.visible = true
			p.cam.current = true
			G.add_heat(3, Vector3(-30, 0, 2), true, "Alarm at the house")
			for k in 3:
				w.police._spawn()
			var c := 0
			for cop in w.police.cops:
				cop.global_position = Vector3(-30 + c * 2.5, 0.2, -1 + c * 2)
				cop.state = "chase"
				c += 1
		_:
			return false
	return true

func _process(_d):
	frame += 1
	if frame % EVERY == 1:
		if not _setup(step):
			quit()
		step += 1
	return false
