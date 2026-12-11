extends SceneTree
## Renders the UI screens for review:
##   xvfb-run godot --path . -s res://tools/ui_preview.gd --write-movie out/u.png --fixed-fps 10 -- --no-save
const Items = preload("res://scripts/items.gd")
var w
var G
var step := 0
var frame := 0
const EVERY := 5

func _initialize():
	G = root.get_node("Game")
	G.save_enabled = false
	G.new_game()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	w = load("res://main.tscn").instantiate()
	root.add_child(w)

func _safe():
	for n in get_nodes_in_group("interact"):
		if n.kind == "safe" and n.building != null and n.building.kind == "house":
			return n

func _setup(i: int) -> bool:
	var p = w.player
	match i:
		0:  # HUD on the street, with heat
			p.global_position = Vector3(-30, 0.2, 5.4)
			p.yaw.rotation.y = deg_to_rad(-80)
			p.pitch.rotation.x = -0.15
			p.masked = true
			p.body.mask_node.visible = true
			G.carry.add(Items.make("laptop", true))
			G.carry.add(Items.make("watch", true))
			G.add_heat(2, Vector3(-40, 0, 4), true, "A resident called the cops")
			w.police._spawn()
			w.police._spawn()
			G.message.emit("A neighbor heard the noise and called it in", "bad")
			var d = null
			for n in get_nodes_in_group("interact"):
				if n.kind == "door" and n.global_position.distance_to(p.global_position) < 12:
					d = n
		1:  # loot screen + tooltip
			G.carry.clear()
			G.carry.add(Items.make("tv", true))
			G.carry.add(Items.make("laptop", true))
			G.carry.add(Items.make("watch", true))
			G.carry.add(Items.make("cash_roll", true))
			var l = Items.make("gold_chain", true)
			l.locked = true
			G.carry.add(l)
			G.quick[2] = Items.make("ammo_9mm")
			G.set_slot("pouch", Items.make("tool_pouch"))
			G.quick[2] = Items.make("ammo_9mm")
			G.set_slot("weapon", Items.make("pistol"))
			G.set_slot("armor", Items.make("vest_light"))
			var s = _safe()
			s.cracked = true
			s.searched = true
			s.fill()
			s.grid.add(Items.make("jewelry_box", true))
			s.grid.add(Items.make("cash_bundle", true))
			w.inv_ui.open_loot(s)
			w.inv_ui._layout()
			w.inv_ui.mouse = w.inv_ui.zones[1].rect.position + Vector2(90, 70)
		2:  # dragging the laptop over a free spot
			var ui = w.inv_ui
			ui._layout()
			var z = ui.zones[1]
			var wat = null
			for it in G.carry.items:
				if it.id == "watch":
					wat = it
			ui.mouse = z.rect.position + Vector2(wat.x, wat.y) * ui.pitch + Vector2(25, 25)
			ui._begin_drag(wat, z)
			ui.mouse = z.rect.position + Vector2(2, 3) * ui.pitch + Vector2(40, 38)
		3:  # stash
			w.inv_ui._return_drag()
			w.inv_ui.close()
			for id in ["pistol", "vest_heavy", "duffel_large", "ammo_9mm", "jewelry_box", "medkit", "crowbar", "console", "safe_cash"]:
				G.stash.add(Items.make(id, id in ["jewelry_box", "console", "safe_cash"]))
			w.inv_ui.open_stash()
			w.inv_ui.mouse = Vector2(-100, -100)
		4:  # the phone's Buyers tab
			w.inv_ui.close()
			p.global_position = w.spawn_xf.origin
			w.phone.open_phone()
			w.phone.tab = "buyers"
		5:
			w.phone.tab = "shop"
		6:
			w.phone.tab = "jobs"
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
