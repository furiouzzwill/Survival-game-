extends SceneTree
## Scripted trailer shots, one per run. Drives the real game with key presses.
##   xvfb-run godot --path . -s res://tools/trailer.gd --write-movie out/f.png --fixed-fps 30 --resolution 1280x720 -- --no-save <shot>
## Shots: aerial leave case loot spotted chase shake stash fence (the pawn shop) end
const Items = preload("res://scripts/items.gd")

var G
var w
var p
var cam: Camera3D
var cine: Callable
var shot := ""
var t := 0.0
var title: Label
var sub: Label
var hero

func _initialize() -> void:
	shot = OS.get_cmdline_user_args()[-1]
	G = root.get_node("Game")
	G.save_enabled = false
	G.new_game()
	w = load("res://main.tscn").instantiate()
	root.add_child(w)
	cam = Camera3D.new()
	cam.fov = 55
	cam.far = 600
	root.add_child(cam)
	var layer := CanvasLayer.new()
	layer.layer = 10
	root.add_child(layer)
	title = _label(layer, 76, 0.36)
	sub = _label(layer, 26, 0.36 + 0.155)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_run.call_deferred()

func _label(layer: CanvasLayer, size: int, y: float) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.outline_size = maxi(4, size / 8)
	ls.outline_color = Color(0, 0, 0, 0.8)
	ls.shadow_size = 6
	ls.shadow_color = Color(0, 0, 0, 0.35)
	l.label_settings = ls
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.anchor_right = 1.0
	l.anchor_top = y
	l.anchor_bottom = y
	l.modulate.a = 0.0
	layer.add_child(l)
	return l

func _process(delta: float) -> bool:
	t += delta
	if cine.is_valid():
		cine.call()
	return false

func frames(n: int) -> void:
	for i in n:
		await process_frame

func secs(s: float) -> void:
	await frames(int(round(s * 30.0)))

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)

func tap(k: Key) -> void:
	key(k, true)
	await frames(1)
	key(k, false)

func walk(target: Vector3, sprint := false, max_s := 8.0) -> void:
	key(KEY_W, true)
	if sprint:
		key(KEY_SHIFT, true)
	var n := 0
	while n < int(max_s * 30):
		var d: Vector3 = target - p.global_position
		d.y = 0.0
		if d.length() < 0.45:
			break
		p.yaw.rotation.y = lerp_angle(p.yaw.rotation.y, atan2(-d.x, -d.z), 0.2)
		await frames(1)
		n += 1
	key(KEY_W, false)
	key(KEY_SHIFT, false)

func turn_to(yaw: float, s: float) -> void:
	var n := int(s * 30)
	var a: float = p.yaw.rotation.y
	for i in n:
		p.yaw.rotation.y = lerp_angle(a, yaw, smoothstep(0.0, 1.0, float(i + 1) / n))
		await frames(1)

func put(pos: Vector3, yaw: float, pitch := -0.16) -> void:
	p.global_position = pos + Vector3(0, 0.15, 0)
	p.velocity = Vector3.ZERO
	p.yaw.rotation.y = yaw
	p.body.rotation.y = yaw
	p.pitch.rotation.x = pitch
	p.yaw.global_position = p.global_position + Vector3(0, 1.55, 0)
	p.cam.current = true

func fade(l: Label, text: String, a: float, s: float) -> void:
	l.text = text
	var tw := create_tween()
	tw.tween_property(l, "modulate:a", a, s)

func spot(kind: String, b, table := ""):
	for n in get_nodes_in_group("interact"):
		if n.kind == kind and n.building == b and (table == "" or n.table == table):
			return n
	return null

func _pick_hero():
	for b in w.buildings:
		if b.kind == "house" and b.alarmed and not b.residents.is_empty() and absf(b.global_position.z) < 20.0:
			return b
	for b in w.buildings:
		if b.kind == "house" and not b.residents.is_empty() and absf(b.global_position.z) < 20.0:
			return b

func _quiet_residents() -> void:
	for n in get_nodes_in_group("witnesses"):
		n.set_physics_process(false)

func _run() -> void:
	p = w.player
	hero = _pick_hero()
	await frames(3)
	w.hud.msgs.clear()
	print("SHOT_START ", Engine.get_frames_drawn(), " hero ", hero.label, " at ", hero.global_position, " alarmed ", hero.alarmed)
	match shot:
		"aerial": await _aerial()
		"leave": await _leave()
		"case": await _case()
		"loot": await _loot()
		"spotted": await _spotted()
		"chase": await _chase()
		"shake": await _shake()
		"stash": await _stash()
		"fence": await _fence()
		"end": await _end()
	print("SHOT_END ", Engine.get_frames_drawn(), " heat ", G.heat)
	quit()

# ---- shots -------------------------------------------------------------------------

func _aerial() -> void:
	w.hud.visible = false
	_quiet_residents()
	var a := Vector3(-30, 70, 85)
	var b := Vector3(40, 16, 34)
	var t0 := t
	cine = func():
		var k := smoothstep(0.0, 1.0, clampf((t - t0) / 4.2, 0.0, 1.0))
		cam.position = a.lerp(b, k)
		cam.look_at(Vector3(10, 0, 0).lerp(Vector3(30, 1.5, 8), k))
	cam.current = true
	await secs(0.4)
	fade(title, "COPS & ROBBERS", 1.0, 0.6)
	await secs(0.3)
	fade(sub, "Loot it. Get home. Stash it. Or lose it all.", 1.0, 0.6)
	await secs(2.6)
	fade(title, title.text, 0.0, 0.5)
	fade(sub, sub.text, 0.0, 0.5)
	await secs(0.9)

func _leave() -> void:
	_quiet_residents()
	var roll = null
	for n in get_nodes_in_group("interact"):
		if n.kind == "garage_door":
			roll = n
	put(w.spawn_xf.origin, 0.0, -0.12)
	cam.position = Vector3(34.6, 1.6, 1.2)
	cam.look_at(Vector3(30.2, 1.3, 7.5))
	cam.fov = 50
	cam.current = true
	await secs(0.4)
	roll.set_open(true)
	await secs(0.8)
	await walk(Vector3(31.0, 0, 5.0), false, 2.0)
	await turn_to(deg_to_rad(-60), 0.3)
	await tap(KEY_M)
	await secs(0.5)
	await walk(Vector3(40.0, 0, 5.2), false, 1.3)
	cam.fov = 55

func _case() -> void:
	_quiet_residents()
	var door = spot("door", hero)
	if door.global_position.z < hero.global_position.z - 1.0 or door.global_position.z > hero.global_position.z + 1.0:
		for n in get_nodes_in_group("interact"):
			if n.kind == "door" and n.building == hero and absf(n.global_position.z - hero.global_position.z) < 1.0:
				door = n
	door.locked = true
	var out: Vector3 = hero.global_basis.z
	put(door.global_position + out * 6.0 - hero.global_basis.x * 1.2, hero.rotation.y + deg_to_rad(15), -0.1)
	p.masked = true
	p.body.mask_node.visible = true
	await secs(0.4)
	await walk(door.global_position + out * 1.3, false, 3.0)
	await turn_to(hero.rotation.y, 0.25)
	print("before E p ", p.global_position, " focus ", p.focus)
	key(KEY_E, true)
	await secs(3.15)
	key(KEY_E, false)
	await secs(1.0)
	print("door open ", door.is_open, " door ", door.global_position, " p ", p.global_position, " focus ", p.focus, " is door ", p.focus == door, " locked ", door.locked, " quick ", G.quick[0])

func _loot() -> void:
	_quiet_residents()
	var d = spot("loot", hero, "dresser")
	var stand: Vector3 = d.global_position + hero.global_basis.z * 1.0
	stand.y = 0.1
	put(stand, hero.rotation.y + deg_to_rad(-12), -0.35)
	p.body.rotation.y = hero.rotation.y
	var f: float = signf(hero.to_local(d.global_position).x)
	cam.position = hero.to_global(Vector3(4.0 * f, 2.3, -1.3))
	cam.look_at(hero.to_global(Vector3(1.9 * f, 0.9, -4.4)))
	cam.fov = 62
	cam.current = true
	p.masked = true
	p.body.mask_node.visible = true
	G.carry.add(Items.make("watch", true))
	await secs(0.3)
	key(KEY_E, true)
	await secs(1.45)
	key(KEY_E, false)
	await secs(1.0)
	w.inv_ui.mouse = Vector2(-50, -50)
	w.inv_ui.take_all()
	await secs(0.5)
	var tv := Items.make("laptop", true)
	G.carry.add(tv)
	await secs(1.0)
	w.inv_ui.close()
	await secs(0.5)

func _spotted() -> void:
	var npc = hero.residents[0]
	for n in get_nodes_in_group("witnesses"):
		if n != npc:
			n.set_physics_process(false)
	var f: float = signf(hero.to_local(npc.global_position).x) * -1.0
	var np: Vector3 = hero.to_local(npc.global_position)
	var from: Vector3 = hero.to_global(Vector3(np.x - 2.6 * f, 0.1, np.z + 1.4))
	var dir: Vector3 = npc.global_position - from
	put(from, atan2(-dir.x, -dir.z), -0.1)
	p.body.rotation.y = atan2(-dir.x, -dir.z)
	npc.rotation.y = atan2(dir.x, dir.z) + 1.6
	cam.position = hero.to_global(Vector3(np.x + 2.2 * f, 2.2, -0.7))
	cam.look_at((from + npc.global_position) * 0.5 + Vector3(0, 1.1, 0))
	cam.fov = 62
	cam.current = true
	p.masked = true
	p.body.mask_node.visible = true
	p.crime_act = 1.0
	await secs(0.6)
	npc.state = "alert"
	npc.call_t = 1.5
	npc.seen_masked = true
	Game_msg("Someone inside spotted you!")
	await secs(2.6)

func Game_msg(s: String) -> void:
	G.message.emit(s, "bad")

func _chase() -> void:
	_quiet_residents()
	put(Vector3(74, 0, 5.4), PI * 0.5, -0.1)
	p.masked = true
	p.body.mask_node.visible = true
	G.carry.add(Items.make("laptop", true))
	G.carry.add(Items.make("jewelry_box", true))
	G.add_heat(3, Vector3(80, 0, 5), true, "A resident called the cops")
	for i in 3:
		w.police._spawn()
	var k := 0
	for c in w.police.cops:
		c.global_position = Vector3(79 + k * 2.0, 0.2, 4.6 + k * 0.9)
		c.state = "chase"
		k += 1
	for car in w.police.cars:
		car.global_position = Vector3(90 + randf() * 6, 0, 1.5 + randf() * 2)
	cine = func():
		var pp: Vector3 = p.global_position
		var want := pp + Vector3(-7.5, 2.4, -2.8)
		cam.position = cam.position.lerp(want, 0.12) if cam.position.length() > 1.0 else want
		cam.look_at(pp + Vector3(4.0, 1.0, 0.6))
	cam.current = true
	await secs(0.3)
	await walk(Vector3(30, 0, 5.4), true, 5.8)
	await secs(0.2)

func _shake() -> void:
	_quiet_residents()
	var b = w.buildings.filter(func(x): return x.kind == "house" and x.rotation.y == 0.0 and absf(x.global_position.z + 11) < 1)[1]
	var bd: float = b.get_meta("markers")["door_back"].position.x
	var back: Vector3 = b.global_transform * Vector3(-bd * 0.5, 0, -10.4)
	put(back, b.rotation.y + PI + 0.5, -0.12)
	p.masked = true
	p.body.mask_node.visible = true
	G.add_heat(2, Vector3(0, 0, 0), true, "A resident called the cops")
	G.unseen = 9.0
	key(KEY_C, true)
	await secs(1.1)
	key(KEY_C, false)
	await secs(0.3)
	await tap(KEY_M)
	await secs(1.0)
	await turn_to(p.yaw.rotation.y - 0.9, 0.8)
	await secs(0.6)

func _stash() -> void:
	_quiet_residents()
	var s = null
	for n in get_nodes_in_group("interact"):
		if n.kind == "stash":
			s = n
	put(s.global_position + w.safehouse.global_basis.z * 1.2 + Vector3(0, -1.0, 0), w.safehouse.rotation.y, -0.2)
	for id in ["laptop", "jewelry_box", "watch", "gold_chain", "cash_bundle", "cash_roll", "tablet"]:
		G.carry.add(Items.make(id, true))
	await secs(0.4)
	w.inv_ui.open_stash()
	w.inv_ui.mouse = Vector2(-50, -50)
	await secs(0.5)
	for it in G.carry.items.duplicate():
		if G.stash.add(it):
			G.carry.remove(it)
		await secs(0.28)
	await secs(0.5)
	w.inv_ui.close()
	await secs(1.2)

## Selling face to face: at Route 9 Pawn & Loan's counter.
func _fence() -> void:
	_quiet_residents()
	var pawn = w.buyers["pawn"]
	var shop = null
	for b in w.buildings:
		if b.kind == "pawn":
			shop = b
	var at: Vector3 = shop.to_global(Vector3(0.4, 0.0, -3.9))
	var d: Vector3 = pawn.global_position - at
	put(at, atan2(-d.x, -d.z), -0.2)
	for id in ["laptop", "tablet", "console", "phone"]:
		G.carry.add(Items.make(id, true))
	var locked := Items.make("tablet", true)
	locked.locked = true
	G.carry.add(locked)
	await secs(0.8)
	pawn.finish(p, "deal")
	w.phone.mouse = Vector2(-50, -50)
	await secs(0.8)
	w.phone.click({"id": "all"})
	await secs(1.0)
	w.phone.click({"id": "sell"})
	await secs(1.2)

func _end() -> void:
	w.hud.visible = false
	_quiet_residents()
	var t0 := t
	cine = func():
		var a := (t - t0) * 0.09 + 0.6
		cam.position = Vector3(12 + cos(a) * 95, 55, sin(a) * 95)
		cam.look_at(Vector3(12, 0, 0))
	cam.current = true
	await secs(0.3)
	fade(title, "COPS & ROBBERS", 1.0, 0.6)
	await secs(0.3)
	fade(sub, "Phase 1 prototype  ·  Godot 4.7  ·  buildings made in Blender", 1.0, 0.6)
	await secs(2.8)
