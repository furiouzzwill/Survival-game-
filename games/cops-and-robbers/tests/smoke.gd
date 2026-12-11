extends SceneTree
## Headless checks for the offline prototype. Never touches a real save.
##   godot --headless --path . --fixed-fps 60 -s res://tests/smoke.gd -- --no-save
const Items = preload("res://scripts/items.gd")
const InvGrid = preload("res://scripts/inv_grid.gd")

var fails := 0
var passes := 0
var w
var G

func ok(cond: bool, what: String) -> void:
	print("T%d %s" % [Time.get_ticks_msec(), what])
	if cond:
		passes += 1
	else:
		fails += 1
		print("FAIL ", what)

func _initialize() -> void:
	_run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _run() -> void:
	G = root.get_node("Game")
	G.save_enabled = false
	G.new_game()
	w = load("res://main.tscn").instantiate()
	root.add_child(w)
	await frames(30)
	var p = w.player
	# --- world ---
	ok(w.buildings.size() == 37, "37 buildings (got %d)" % w.buildings.size())
	ok(w.buildings.filter(func(b): return b.kind == "house").size() == 21, "21 houses")
	ok(get_nodes_in_group("interact").filter(func(n): return n.kind == "listing" and n.global_position.x < 104.0).is_empty(), "no house in Elm Hollow is for sale")
	ok(get_nodes_in_group("interact").filter(func(n): return n.kind == "safe" and n.building != null and n.building.kind == "house").size() == 21, "every Elm Hollow house has a safe to crack")
	ok(w.buildings.filter(func(b): return b.kind in ["motel", "apartments", "office", "county"] and b.global_position.x < 104.0).is_empty(), "every home is outside Elm Hollow, the district you rob")
	ok(get_nodes_in_group("interact").size() > 150, "interactables placed")
	ok(w.nav.navigation_mesh.get_polygon_count() > 1000, "navmesh baked")
	ok(p.is_on_floor(), "player standing at the safehouse")
	ok(w.at_safehouse(), "player spawns in the garage")
	# navigation reaches inside a house through its front door
	var house = w.buildings.filter(func(b): return b.kind == "house")[0]
	var fd = _first(func(n): return n.kind == "door" and n.building == house)
	var inside: Vector3 = fd.global_position - house.global_basis.z * 2.0 + Vector3.UP * 0.1
	var map: RID = w.get_world_3d().navigation_map
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map, Vector3(-30, 0.1, 0), inside, true)
	ok(path.size() > 1 and path[path.size() - 1].distance_to(inside) < 1.0, "a path leads into a house")
	# --- real input: walk, then hold E on a locked door ---
	var start: Vector3 = p.global_position
	_key(KEY_W, true)
	await frames(60)
	_key(KEY_W, false)
	ok(p.global_position.distance_to(start) > 1.0, "W walks the robber forward (%.1f m)" % p.global_position.distance_to(start))
	var hb = w.buildings.filter(func(b): return b.kind == "house" and b.rotation.y == 0.0 and b.residents.is_empty())[2]
	var hdoor = _first(func(n): return n.kind == "door" and n.building == hb and n.locked and n.global_position.z > hb.global_position.z - 1.0)
	p.global_position = hdoor.global_position + Vector3(0, 0.2, 1.4)
	p.yaw.rotation.y = 0.0
	await frames(10)
	ok(p.focus == hdoor, "looking at the front door focuses it")
	_key(KEY_E, true)
	await frames(60 * 2)
	ok(p.hold_progress() > 0.4 and not hdoor.is_open, "holding E works the lock")
	await frames(70)
	_key(KEY_E, false)
	ok(hdoor.is_open, "after 3 seconds the door swings open")
	await frames(5)
	# --- grid inventory ---
	var g = InvGrid.new(6, 4, 14.0)
	ok(g.add(Items.make("tv", true)), "TV fits a small duffel")
	ok(not g.add(Items.make("tv", true)), "second TV is too heavy")
	ok(g.add(Items.make("watch", true)), "a watch still fits")
	var big = Items.make("crowbar")
	var g2 = InvGrid.new(6, 4)
	ok(g2.fits(big, 5, 1, false) and not g2.fits(big, 5, 2, false), "crowbar is 1x3")
	ok(g.place(big, 0, 3, true), "rotated crowbar lies flat on the bottom row")
	# --- a quiet break-in ---
	var door = _first(func(n): return n.kind == "door" and n.building == house and n.locked)
	ok(door != null, "house has a locked door")
	if door != null:
		var pr: Dictionary = door.prompt(p)
		ok(pr.e != null and pr.e.action == "pick", "lockpick offered first")
		var uses: int = G.quick[0].uses
		door.finish(p, "pick")
		ok(door.is_open and not door.locked, "door picked open")
		ok(G.quick[0].uses == uses - 1, "lockpick used once")
	var dresser = _first(func(n): return n.kind == "loot" and n.building == house and n.table == "dresser")
	dresser.finish(p, "search")
	ok(w.inv_ui.visible and w.inv_ui.mode == "loot", "search opens the loot screen")
	ok(not dresser.grid.items.is_empty(), "dresser has loot")
	w.inv_ui.take_all()
	ok(not G.carry.items.is_empty() and G.carry.items[0].hot, "loot in the bag, marked hot")
	w.inv_ui.close()
	# --- arrest keeps gear, death loses it ---
	G.arrest()
	ok(G.carry.items.is_empty() and G.equip.mask != null and G.equip.bag != null, "arrest: bag emptied, gear kept")
	G.carry.add(Items.make("watch", true))
	G.stash.add(Items.make("gold_chain", true))
	G.kill()
	ok(G.carry.items.is_empty() and G.equip.mask == null and G.equip.bag == null and G.quick[0] == null, "death: everything carried is gone")
	ok(G.stash.items.any(func(i): return i.id == "gold_chain"), "death: stash untouched")
	# --- banking and the shop (selling is face to face: see _buyers) ---
	var m0: int = G.money
	G.stash.add(Items.make("cash_bundle", true))
	G.bank_cash()
	ok(G.money == m0 + 450, "cash banks at full value")
	ok(G.buy("lockpick") and G.money == m0 + 450 - 120, "shop delivers to the stash")
	# --- the mask trick ---
	G.add_heat(2, Vector3.ZERO, true, "test")
	G.unseen = 10.0
	G.mask_off_unseen()
	ok(G.heat == 0, "mask off out of sight drops masked heat")
	G.add_heat(2, Vector3.ZERO, false, "test")
	G.unseen = 10.0
	G.mask_off_unseen()
	ok(G.heat == 2, "no mask trick once your face is known")
	G.heat = 0
	G.heat_changed.emit(0)
	# --- a forced door on an alarmed house: countdown, alarm, police ---
	G.new_game()
	G.quick[0] = Items.make("crowbar")
	var alarmed = w.buildings.filter(func(b): return b.kind == "house" and b.alarmed and b.residents.is_empty())[0]
	var front = _first(func(n): return n.kind == "door" and n.building == alarmed and not n.is_open)
	p.global_position = front.global_position + alarmed.global_basis.z * 1.5 + Vector3.UP * 0.2
	await frames(5)
	front.locked = true
	front.finish(p, "force")
	ok(alarmed.alarm == "entry", "forced door starts the alarm countdown")
	p.global_position = Vector3(-66, 0.3, -52)
	# a neighbor may call the noise in before the alarm rings: note each cop where it arrives
	var cop = null
	var d0 := 0.0
	var d1 := -1.0
	var lk := Vector3.ZERO
	var waited := 0
	var arrived := 0
	while waited < 60 * 13 or (cop == null and waited < 60 * 23) or (cop != null and d1 < 0.0):
		await frames(1)
		waited += 1
		if cop == null and not w.police.cops.is_empty():
			cop = w.police.cops[0]
			lk = G.last_known
			d0 = cop.global_position.distance_to(lk)
			arrived = waited
		elif cop != null and d1 < 0.0 and waited - arrived >= 60 * 4:
			d1 = cop.global_position.distance_to(lk)
	ok(alarmed.alarm == "ringing" and G.heat >= 2, "alarm rings and raises heat (heat %d)" % G.heat)
	ok(cop != null, "police respond")
	ok(d0 > 20.0, "the first car arrives out of sight, %.0f m away" % d0)
	ok(d1 < d0 - 8.0, "a cop runs to the last known spot (%.1f -> %.1f m in 4 s)" % [d0, d1])
	await frames(60 * 6)
	ok(w.police.cops.size() >= 2, "heat 2 brings a second officer (%d)" % w.police.cops.size())
	# --- getting cuffed ---
	var arrests: int = G.stats.arrests
	p.surrendered = true
	G.heat = 2   # wanted but not lethal, whatever the earlier sightings did
	cop.global_position = p.global_position + Vector3(1.2, 0, 0)
	cop.state = "chase"
	G.spotted(p.global_position)
	await frames(60 * 2)
	ok(p.dead, "a cop at arm's length cuffs a surrendered robber")
	await frames(60 * 3)
	ok(G.stats.arrests == arrests + 1 and G.heat == 0 and w.at_safehouse() and not p.dead, "after the arrest you wake up at the garage, clean")
	ok(w.police.cops.is_empty(), "police cleared after the bust")
	# --- witnesses call it in ---
	var home = w.buildings.filter(func(b): return b.kind == "house" and not b.residents.is_empty())[0]
	var npc = home.residents[0]
	npc.state = "idle"
	p.global_position = npc.global_position - npc.global_basis.z * 3.0 + Vector3.UP * 0.2
	p.masked = true
	await frames(60 * 6)
	ok(G.heat >= 1, "a resident who sees you inside calls the cops")
	ok(G.heat_masked, "they saw a mask, not a face")
	# --- the stash is locked while hot ---
	var stash = _first(func(n): return n.kind == "stash")
	ok(stash.prompt(p).e == null, "can't open the stash with heat")
	G.heat = 0
	ok(stash.prompt(p).e != null, "stash opens when clean")
	await _homes(p)
	await _buyers(p)
	await _driving(p)
	await _crypto(p)
	await _weed(p)
	await _chop(p)
	await _creator(p)
	w.queue_free()
	await process_frame
	print("SMOKE %s  %d passed, %d failed" % ["PASS" if fails == 0 else "FAIL", passes, fails])
	quit(1 if fails else 0)

func _key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)

func _first(f: Callable):
	for n in get_nodes_in_group("interact"):
		if f.call(n):
			return n
	return null

# --- homes: the Sunset Motel and Elm Court, real rooms behind real doors ---
func _hold_w(p, frames_max: int, done: Callable) -> void:
	_key(KEY_W, true)
	for i in frames_max:
		await physics_frame
		if done.call():
			break
	_key(KEY_W, false)
	await physics_frame

func _face(p, dir: Vector3) -> void:
	p.yaw.rotation.y = atan2(-dir.x, -dir.z)
	p.body.rotation.y = p.yaw.rotation.y

func _homes(p) -> void:
	G.new_game()
	var desk = _first(func(n): return n.kind == "desk" and n.home_id == "motel")
	var room = _first(func(n): return n.kind == "door" and n.home_id == "motel")
	var mb = room.building
	var others := get_nodes_in_group("interact").filter(func(n): return n.kind == "door" and n.special == "private" and n.building == mb)
	var biz := get_nodes_in_group("interact").filter(func(n): return n.kind == "door" and n.special == "business" and n.building == mb)
	ok(desk != null and room != null and others.size() == 10 and biz.size() == 1, "the Sunset Motel has twelve real room doors: yours, Nico's and ten others")
	ok(room.prompt(p).e == null and room.prompt(p).f == null, "room 104 stays shut until you rent it")
	ok(others.all(func(d): return d.prompt(p).e == null and d.prompt(p).f == null), "other renters' doors never open, not even with a lockpick")
	var m0: int = G.money
	desk.finish(p, "rent")
	ok(G.has_home("motel") and G.money == m0 - 150, "renting a motel room costs $150")
	ok(desk.prompt(p).e == null, "the desk doesn't rent you a second room")
	G.heat = 1
	ok(room.prompt(p).e == null, "your door won't open with heat on you")
	G.heat = 0
	ok(room.prompt(p).e != null, "your key opens room 104")
	# a cop next to a home's door doesn't open it
	var fake := Node3D.new()
	root.add_child(fake)
	fake.add_to_group("cops")
	fake.global_position = room.global_position
	await frames(30)
	ok(not room.is_open, "police don't open anyone's home")
	fake.queue_free()
	# walk in through the real door
	room.finish(p, "open")
	await frames(30)
	p.global_position = room.global_position + mb.global_basis.z * 1.4 + Vector3(0, 0.2, 0)
	_face(p, -mb.global_basis.z)
	await frames(2)
	await _hold_w(p, 90, func(): return mb.to_local(p.global_position).z < -3.0)
	var lp: Vector3 = mb.to_local(p.global_position)
	ok(lp.z < -2.5 and lp.x > 4.6 and lp.x < 9.4 and absf(lp.y) < 0.3, "you walk through room 104's door into the room (%.1f, %.1f)" % [lp.x, lp.z])
	var hs = _first(func(n): return n.kind == "home_stash" and n.home_id == "motel")
	var hl: Vector3 = mb.to_local(hs.global_position)
	ok(hl.x > 4.6 and hl.x < 9.4 and hl.z < -1.0 and hl.z > -8.0, "the stash is in the closet of room 104")
	hs.finish(p, "home_stash")
	ok(w.inv_ui.visible and w.inv_ui.other == G.home_stash("motel") and G.home_stash("motel").w == 4, "the motel stash is 4x4")
	var roll = Items.make("cash_roll")
	G.home_stash("motel").add(roll)
	var m1: int = G.money
	w.inv_ui.close()
	ok(G.money == m1 + Items.value(roll) and G.home_stash("motel").items.is_empty(), "cash left in the room's stash is banked")
	_first(func(n): return n.kind == "bed" and n.home_id == "motel").finish(p, "sleep")
	ok(G.spawn_home == "motel", "sleeping makes the room your respawn point")
	w.on_player_down("arrested")
	await frames(60 * 3)
	lp = mb.to_local(p.global_position)
	ok(not p.dead and lp.x > 4.6 and lp.x < 9.4 and lp.z < -0.5 and lp.z > -8.0 and absf(lp.y) < 0.5, "after a bust you wake up in room 104")
	# Elm Court: lobby, stairs, hallways, your apartment
	var lease = _first(func(n): return n.kind == "desk" and n.home_id == "elm_court")
	var mine = _first(func(n): return n.kind == "door" and n.home_id == "elm_court")
	var eb = mine.building
	var units := get_nodes_in_group("interact").filter(func(n): return n.kind == "door" and n.building == eb and n.special in ["private", "home"])
	ok(units.size() == 8, "Elm Court has eight apartment doors")
	var shared := get_nodes_in_group("interact").filter(func(n): return n.kind == "door" and n.building == eb and n.special == "" and not n.locked)
	ok(shared.size() == 6, "the lobby, stairwell, storage and laundry doors are open to walk through")
	ok(lease.prompt(p).e != null and lease.prompt(p).f != null, "Elm Court offers to rent or buy unit 3B")
	ok(mine.prompt(p).e == null, "unit 3B is locked until you lease it")
	G.money = 100
	lease.finish(p, "rent")
	ok(not G.has_home("elm_court") and G.money == 100, "no lease without the rent")
	G.money = 500
	lease.finish(p, "rent")
	ok(G.has_home("elm_court") and not G.home_owned("elm_court") and G.money == 100, "leasing unit 3B costs $400")
	ok(mine.prompt(p).e != null and absf(mine.global_position.y - 6.4) < 0.1, "your door is on the third floor and opens")
	# climb the first two flights for real: west up lane A, across the landing, east up lane B
	var at := func(x, y, z): return eb.to_global(Vector3(x, y, -z))
	p.global_position = at.call(2.0, 0.2, 11.2)
	_face(p, at.call(-1.0, 0, 11.2) - at.call(0.0, 0, 11.2))
	await frames(2)
	await _hold_w(p, 150, func(): return eb.to_local(p.global_position).x < -3.5)
	var mid: Vector3 = eb.to_local(p.global_position)
	_face(p, at.call(0, 0, 9.0) - at.call(0, 0, 11.2))
	await _hold_w(p, 25, func(): return -eb.to_local(p.global_position).z < 9.8)
	_face(p, at.call(1.0, 0, 9.8) - at.call(0.0, 0, 9.8))
	await _hold_w(p, 150, func(): return eb.to_local(p.global_position).x > 1.2)
	var top: Vector3 = eb.to_local(p.global_position)
	ok(mid.y > 1.4 and absf(top.y - 3.2) < 0.25, "you walk up the stairwell to the second floor (landing %.2f m, floor %.2f m)" % [mid.y, top.y])
	var map: RID = p.get_world_3d().navigation_map
	var lobby: Vector3 = at.call(0.0, 0.1, 3.0)
	var hall3: Vector3 = at.call(3.1, 6.4, 8.15)
	var path := NavigationServer3D.map_get_path(map, lobby, hall3, true)
	var endp: Vector3 = path[path.size() - 1] if path.size() > 0 else Vector3(9999, 0, 0)
	ok(path.size() > 2 and endp.distance_to(hall3) < 1.0, "there's a walkable path from the lobby up to the third-floor hallway")
	mine.finish(p, "open")
	p.global_position = home_spawn("elm_court").origin
	await frames(10)
	var sb = _first(func(n): return n.kind == "home_stash" and n.home_id == "elm_court")
	ok(p.global_position.distance_to(sb.global_position) < 8.0 and absf(sb.global_position.y - 7.4) < 0.3, "3B's wardrobe stash is in your apartment")
	ok(G.home_stash("elm_court").w == 8, "the apartment stash is 8x8")
	# homes survive a save and load: a throwaway save file, never the real one
	G.home_stash("elm_court").add(Items.make("watch"))
	G.save_path = "user://smoke_homes_test.json"
	G.save_enabled = true
	G.save_game()
	G.homes = {}
	G.spawn_home = ""
	G.load_game()
	G.save_enabled = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://smoke_homes_test.json"))
	ok(G.has_home("motel") and G.has_home("elm_court") and G.spawn_home == "motel" and G.home_stash("elm_court").items.size() == 1, "homes, their stashes and your bed survive a save")
	# Pine County
	ok(get_nodes_in_group("interact").filter(func(n): return n.kind == "listing").size() == 2, "only the two county plots carry FOR SALE listings")
	var land = _first(func(n): return n.kind == "desk" and n.home_id == "land")
	ok(land != null and land.prompt(p).e != null, "the land office desk lists the plots")
	for dest in [["the motel office", desk.global_position], ["the land office", land.global_position], ["a Pine County farmyard", Vector3(240, 0, -30)], ["the Elm Court lobby", lease.global_position]]:
		var pth := NavigationServer3D.map_get_path(map, Vector3(30, 0, 4), dest[1], true)
		var e: Vector3 = pth[pth.size() - 1] if pth.size() > 0 else Vector3(9999, 0, 0)
		ok(pth.size() > 1 and Vector2(e.x, e.z).distance_to(Vector2(dest[1].x, dest[1].z)) < 2.0, "police can path from Elm Hollow to %s" % dest[0])

func home_spawn(id: String) -> Transform3D:
	return w.home_spawns[id]

# --- buyers: face to face, out on Route 9. No van, no phone fence ---
func _buyers(p) -> void:
	G.new_game()
	var map: RID = p.get_world_3d().navigation_map
	ok(w.buyers.size() == 3 and w.buyers.values().all(func(b): return b.global_position.x > 104.0), "three buyers, all out on Route 9, none in Elm Hollow")
	ok(_first(func(n): return n.kind == "fence") == null and not G.has_method("sell"), "no fence van, and nothing sells over the phone")
	w.phone.open_phone()
	w.phone.tab = "buyers"
	await process_frame
	await process_frame
	ok(not w.phone.zones.any(func(z): return z.id in ["sell", "all", "row"]), "the phone's Buyers tab only tells you where to go")
	w.phone.close()
	# who takes what
	var watch = Items.make("watch", true)
	var laptop = Items.make("laptop", true)
	var smokes = Items.make("cigarettes", true)
	ok(G.buyer_takes("nico", watch) and not G.buyer_takes("nico", laptop), "Nico only buys jewelry")
	ok(G.buyer_takes("pawn", laptop) and G.buyer_takes("pawn", Items.make("crowbar")) and not G.buyer_takes("pawn", smokes), "the pawn shop buys electronics and your tools, not store goods")
	ok(G.buyer_takes("dale", smokes) and G.buyer_offer("nico", watch) > G.buyer_offer("dale", watch) and G.buyer_offer("pawn", laptop) > G.buyer_offer("dale", laptop), "Dale takes anything stolen, for less than the specialists pay")
	# walk into the pawn shop and deal at the counter
	var pawn = w.buyers["pawn"]
	var pb = _first(func(n): return n.kind == "door" and n.building != null and n.building.kind == "pawn" and not n.locked)
	var shop = pb.building
	pb.finish(p, "open")
	await frames(30)
	p.global_position = pb.global_position + shop.global_basis.z * 1.4 + Vector3(0, 0.2, 0)
	_face(p, -shop.global_basis.z)
	await frames(2)
	await _hold_w(p, 90, func(): return shop.to_local(p.global_position).z < -3.0)
	var sl: Vector3 = shop.to_local(p.global_position)
	ok(sl.z < -2.5 and sl.z > -5.2 and absf(sl.x) < 5.0, "you walk in through the pawn shop's front door (%.1f, %.1f)" % [sl.x, sl.z])
	G.carry.add(laptop)
	G.heat = 1
	ok(pawn.prompt(p).e == null and pawn.prompt(p).info != "", "Marty won't deal with any heat on you: there's a camera")
	ok(G.sell_to("pawn", [laptop]) == 0 and G.carry.has(laptop), "and the sale doesn't go through")
	G.heat = 0
	ok(pawn.prompt(p).e != null and pawn.prompt(p).e.action == "deal", "clean, he'll deal")
	pawn.finish(p, "deal")
	ok(w.phone.visible and w.phone.deal == "pawn" and w.phone.sell_source().has(laptop), "the deal screen shows what he'll buy from your bag")
	var m0: int = G.money
	w.phone.click({"id": "all"})
	w.phone.click({"id": "sell"})
	var env = G.carry.items.filter(func(i): return i.id == "envelope")
	ok(not G.carry.has(laptop) and env.size() == 1 and Items.value(env[0]) == 420 and G.money == m0, "he pays 70%% for a laptop, in a cash envelope, not money")
	ok(G.buyer_has("pawn") == 4000 - 420, "it comes out of the cash he has on hand")
	w.phone.close()
	# Dale deals with a little heat; nobody deals with a lot
	var tv = Items.make("tv", true)
	G.carry.add(tv)
	G.heat = 1
	ok(w.buyers["dale"].prompt(p).e != null and G.sell_to("dale", [tv]) == int(round(850 * 0.55)), "Dale deals with a little heat on you")
	G.heat = 2
	ok(w.buyers["dale"].prompt(p).e == null, "even Dale won't deal at heat 2")
	G.heat = 0
	# cash on hand runs out and builds back; locked items never sell
	var chain = Items.make("gold_chain", true)
	chain.locked = true
	G.carry.add(watch)
	G.carry.add(chain)
	G.buyer_cash["nico"] = 100.0
	ok(G.sell_to("nico", [watch]) == 0 and G.carry.has(watch), "a buyer can't pay more than he has on hand")
	G._process(30.0)
	ok(G.sell_to("nico", [watch, chain]) == 238 and G.carry.has(chain), "his cash builds back up, and locked items are never sold")
	# envelopes bank in a stash; get busted on the way and they're gone
	var total := 0
	for e in G.carry.items.filter(func(i): return i.id == "envelope"):
		total += Items.value(e)
		G.carry.remove(e)
		G.stash.add(e)
	m0 = G.money
	G.bank_cash()
	ok(total == 420 + 468 + 238 and G.money == m0 + total, "envelopes bank at full value in a stash")
	var lost = Items.make("envelope")
	lost.amt = 500
	G.carry.add(lost)
	m0 = G.money
	G.arrest()
	ok(G.money <= m0 and not G.carry.has(lost), "busted before you bank it, the envelope's gone")
	# Nico's room is open for business; all three are a walk from the garage
	var d206 = _first(func(n): return n.kind == "door" and n.special == "business")
	ok(d206 != null and d206.prompt(p).e != null and d206.prompt(p).e.action == "open", "room 206 opens: Nico is upstairs at the motel")
	for id in ["pawn", "nico", "dale"]:
		var spot: Vector3 = w.buyers[id].global_position
		var pth := NavigationServer3D.map_get_path(map, Vector3(30, 0.1, 4), spot, true)
		var e: Vector3 = pth[pth.size() - 1] if pth.size() > 0 else Vector3(9999, 0, 0)
		ok(pth.size() > 1 and e.distance_to(spot) < 1.6, "you can walk from the garage to %s (%.1f m short)" % [G.BUYERS[id].who, e.distance_to(spot)])
	# their cash on hand survives a save: a throwaway file, never the real one
	G.buyer_cash["pawn"] = 1234.0
	G.save_path = "user://smoke_buyers_test.json"
	G.save_enabled = true
	G.save_game()
	G.buyer_cash["pawn"] = 0.0
	G.load_game()
	G.save_enabled = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://smoke_buyers_test.json"))
	ok(G.buyer_has("pawn") == 1234, "buyers' cash on hand survives a save")

# --- driving: your car, stolen cars, cruisers ---
func _keys_up() -> void:
	for k in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE, KEY_E]:
		_key(k, false)

## Hold W and steer with A/D toward a point, like a player would.
func _drive_to(p, target: Vector3, frames_max: int, tol := 4.0) -> bool:
	var v = p.vehicle
	_key(KEY_W, true)
	var a_down := false
	var d_down := false
	for i in frames_max:
		var to: Vector3 = target - v.global_position
		to.y = 0.0
		if to.length() < tol:
			break
		var ang: float = (-v.global_basis.z).signed_angle_to(to.normalized(), Vector3.UP)
		var want_a := ang > 0.06
		var want_d := ang < -0.06
		if want_a != a_down:
			_key(KEY_A, want_a)
			a_down = want_a
		if want_d != d_down:
			_key(KEY_D, want_d)
			d_down = want_d
		await physics_frame
	_keys_up()
	var left: Vector3 = target - v.global_position
	return Vector2(left.x, left.z).length() < tol

func _park(v, pos: Vector3, yaw: float) -> void:
	v.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	v.speed = 0.0
	v.steer = 0.0

func _driving(p) -> void:
	G.new_game()
	_keys_up()
	await frames(5)
	var car = w.my_car
	ok(car != null and car.mine and car.global_position.distance_to(Vector3(30, 0, 3.2)) < 0.5, "your car is parked outside the garage")
	ok(car.spot.prompt(p).e != null and car.spot.prompt(p).e.action == "drive", "your car opens for you: no breaking in")
	car.spot.finish(p, "drive")
	await frames(2)
	ok(p.vehicle == car and not p.body.visible and p.collision_layer == 0, "you get in and drive")
	# real keys: gas, steer, brake
	_park(car, Vector3(40, 0, 1.0), -PI * 0.5)
	await frames(5)
	var x0: float = car.global_position.x
	_key(KEY_W, true)
	await frames(150)
	ok(car.speed > 12.0 and car.global_position.x - x0 > 15.0, "W drives the car up the street (%.1f m/s, %.0f m)" % [car.speed, car.global_position.x - x0])
	var yaw0: float = car.rotation.y
	_key(KEY_A, true)
	await frames(40)
	_key(KEY_A, false)
	ok(angle_difference(yaw0, car.rotation.y) > 0.25, "A steers left")
	_key(KEY_W, false)
	_key(KEY_S, true)
	var slowest := 99.0
	var t_stop := 0
	for i in 150:
		await physics_frame
		if absf(car.speed) < slowest:
			slowest = absf(car.speed)
			t_stop = i
	_key(KEY_S, false)
	ok(slowest < 0.5 and t_stop < 75 and car.speed < -2.0, "S brakes to a stop in about a second, then reverses (%.1f m/s)" % car.speed)
	# out of town and onto Route 9, all the way to the pawn shop's lot
	_park(car, Vector3(60, 0, 1.0), -PI * 0.5)
	await frames(5)
	var got: bool = await _drive_to(p, Vector3(100, 0, 1.0), 600)
	got = got and await _drive_to(p, Vector3(114, 0, -7.6), 300, 3.0)
	ok(got and car.wrecked() == false, "you can drive out of Elm Hollow up Route 9 to the pawn shop (%.0f, %.0f)" % [car.global_position.x, car.global_position.z])
	# curbs don't stop a car
	_park(car, Vector3(-12.5, 0, -1.0), PI)
	await frames(5)
	var top := 0.0
	_key(KEY_W, true)
	for i in 80:
		await physics_frame
		if car.global_position.z > 4.8 and car.global_position.z < 6.2:
			top = maxf(top, car.global_position.y)
	_keys_up()
	ok(car.global_position.z > 6.0 and top > 0.05, "the car climbs the curb onto the sidewalk (top %.2f m)" % top)
	# a hard crash costs you
	_park(car, Vector3(-12.5, 0, -1.0), PI)
	await frames(5)
	var hp0: float = car.hp
	var wall_house = null
	for b in w.buildings:
		if b.kind == "house" and absf(b.global_position.z - 11.0) < 0.5 and b.global_position.x > -25.0 and b.global_position.x < -15.0:
			wall_house = b
	_park(car, wall_house.global_position + Vector3(2.5, 0, -6.0), PI)
	car.speed = 18.0
	_key(KEY_W, true)
	await frames(60)
	_keys_up()
	ok(car.hp < hp0 - 10.0, "driving into a house hurts the car (%d%%)" % int(car.hp))
	# get out
	car.speed = 0.0
	await frames(10)
	_key(KEY_E, true)
	await frames(3)
	_key(KEY_E, false)
	await frames(3)
	ok(p.vehicle == null and p.body.visible and p.collision_layer == 4 and p.global_position.distance_to(car.global_position) < 3.5, "E gets you out next to the car")
	# a stolen car: hotwire it, and it's reported later (or at once if its alarm went off)
	var stolen = null
	var alarmed = null
	for v in w.vehicles:
		if v.mine or v.spot == null or v.global_position.x > 104.0:
			continue
		if v.spot.car_alarm and alarmed == null:
			alarmed = v
		elif not v.spot.car_alarm and stolen == null:
			stolen = v
	stolen.spot.locked = false
	ok(stolen.spot.prompt(p).f != null and stolen.spot.prompt(p).f.action == "hotwire", "a broken-into car can be hotwired")
	stolen.spot.finish(p, "hotwire")
	await frames(2)
	ok(p.vehicle == stolen and stolen.stolen and not stolen.reported, "you hotwire it and drive off; it isn't reported yet")
	stolen.stolen_t = 91.0
	await frames(2)
	ok(stolen.reported, "the owner reports it a minute and a half later")
	var cop = load("res://scripts/cop.gd").new()
	w.add_child(cop)
	cop.setup(w)
	cop.global_position = stolen.global_position + Vector3(6, 0, 0)
	G.heat = 0
	cop._on_sight(p)
	ok(G.heat == 1, "a cop who sees you in a reported car runs the plate: heat")
	cop.queue_free()
	G.heat = 0
	p.exit_vehicle()
	await frames(2)
	alarmed.spot.locked = true
	alarmed.spot.finish(p, "force")
	alarmed.spot.finish(p, "hotwire")
	ok(alarmed.reported, "a car whose alarm you set off is reported the moment you take it")
	p.exit_vehicle()
	G.heat = 0
	await frames(2)
	# cruisers drive the roads after you
	var path: Array = w.road_route(Vector3(30, 0, 0), Vector3(150, 0, 0))
	ok(path.size() > 2 and path.any(func(q): return q.distance_to(Vector3(95, 0, 0)) < 1.0) and path[path.size() - 1].distance_to(Vector3(150, 0, 0)) < 1.0, "cruisers route along the roads, out of town onto Route 9")
	_park(car, Vector3(-40, 0, 1.0), -PI * 0.5)
	car.spot.finish(p, "drive")
	await frames(2)
	G.add_heat(2, car.global_position, false, "test")
	var closest := 999.0
	for i in 60 * 12:
		await physics_frame
		for cr in w.police.cruisers:
			closest = minf(closest, cr.global_position.distance_to(car.global_position))
		if closest < 12.0:
			break
	ok(not w.police.cruisers.is_empty(), "with heat on you in a car, cruisers come")
	ok(closest < 12.0, "a cruiser drives the roads right up to you (%.0f m)" % closest)
	ok(w.police.cops.filter(func(c): return is_instance_valid(c)).is_empty(), "no officers on foot while you're driving")
	# get out with them on you: a cruiser stops and drops an officer
	p.exit_vehicle()
	var deployed := false
	for i in 60 * 6:
		await physics_frame
		if w.police.cruisers.any(func(c): return is_instance_valid(c) and c.mode == "parked"):
			deployed = true
			break
	ok(deployed and not w.police.cops.is_empty(), "once you're on foot, a cruiser stops and an officer gets out")
	# stopped next to a cop with heat on you: he pulls you out
	w.police.clear_all()
	G.heat = 2
	G.spotted(car.global_position)
	car.speed = 0.0
	car.spot.finish(p, "drive")
	await frames(2)
	p.cuffing(0.1)
	ok(p.vehicle == null and p.cuff > 0.0, "stopped with a cop at the door, you're pulled out and cuffs go on")
	car.spot.finish(p, "drive")
	car.speed = 10.0
	p.cuffing(0.1)
	ok(p.vehicle == car, "moving, nobody can pull you out")
	p.exit_vehicle(true)
	G.heat = 0
	w.police.clear_all()
	# after a bust, your car is towed home and fixed
	car.hp = 20.0
	_park(car, Vector3(-60, 0, 1.0), 0.0)
	w.on_player_down("arrested")
	await frames(60 * 3)
	ok(car.global_position.distance_to(Vector3(30, 0, 3.2)) < 0.6 and car.hp == 100.0, "after a bust your car is back outside the garage, fixed")

# --- crypto: a home add-on that mines coins, the Coin ATM, the power flag ---
func _rack(slot: int):
	return _first(func(n): return n.kind == "rack" and n.slot == slot)

func _crypto(p) -> void:
	G.new_game()
	await frames(5)
	var lap = _first(func(n): return n.kind == "upgrades" and n.label == "laptop")
	ok(lap != null and lap.prompt(p).e == null, "the laptop in unit 3B does nothing until it's your place")
	G.money = 10000
	G.take_home("elm_court", false)
	ok(lap.prompt(p).e != null and lap.prompt(p).e.action == "upgrades", "once you lease 3B, its laptop opens your home upgrades")
	lap.finish(p, "upgrades")
	await process_frame
	await process_frame
	ok(w.phone.visible and w.phone.upgrades == "elm_court" and w.phone.zones.any(func(z): return z.id == "buy_addon"), "the upgrades screen offers a crypto rack")
	w.phone.click({"id": "buy_addon", "arg": "crypto_rack"})
	await frames(2)
	var r1 = _rack(1)
	ok(G.addon_count("elm_court", "crypto_rack") == 1 and G.money == 9600 - 2500 and r1 != null, "buying a rack costs $2,500 and puts one in the apartment")
	var bed = _first(func(n): return n.kind == "bed" and n.home_id == "elm_court")
	ok(r1.global_position.distance_to(bed.global_position) < 3.5 and absf(r1.global_position.y - 7.3) < 0.3, "the rack stands in 3B's bedroom")
	G.buy_addon("elm_court", "crypto_rack")
	var m0: int = G.money
	G.buy_addon("elm_court", "crypto_rack")
	await frames(2)
	ok(G.addon_count("elm_court", "crypto_rack") == 2 and G.money == m0 and _rack(2) != null, "there's room for two racks, and no more")
	w.phone.close()
	# mining, card wear, quiet mode
	var a: Dictionary = G.addons("elm_court")[0]
	G._process(240.0)
	ok(absf(a.coins - 1.0) < 0.05 and a.gpus[0] < 97.0 and a.gpus[0] > 93.0, "a rack mines about a coin every 4 minutes, and its cards wear (%.2f coins)" % a.coins)
	r1.finish(p, "quiet")
	var c0: float = a.coins
	G._process(240.0)
	ok(a.quiet and absf(a.coins - c0 - 0.5) < 0.05, "quiet mode mines at half speed")
	r1.finish(p, "quiet")
	# take the coins onto a cold wallet
	r1.finish(p, "coins")
	var wallets: Array = G.carry.items.filter(func(i): return i.id == "cold_wallet")
	ok(a.coins == 0.0 and wallets.size() == 1 and absf(wallets[0].coins - 1.5) < 0.06, "taking the coins puts them on a cold wallet in your bag")
	ok(Items.value(wallets[0]) == int(round(wallets[0].coins * G.coin_price)), "the wallet is worth today's coin price")
	# dead cards stop mining; a new card from the shop brings one back
	a.gpus = [0.0, 0.0, 0.0, 0.0]
	G._process(240.0)
	ok(a.coins == 0.0, "with every card dead, the rack mines nothing")
	G.carry.add(Items.make("gpu"))
	ok(r1.prompt(p).f != null and r1.prompt(p).f.action == "swap_card", "carrying a graphics card, you can swap it in")
	r1.finish(p, "swap_card")
	ok(G.rack_cards(a) == 1 and G.find_tool("gpu") == null, "the new card runs and leaves your bag")
	# cash out at the Coin ATM in the pawn shop
	var atm = _first(func(n): return n.kind == "coin_atm")
	ok(atm != null and atm.building != null and atm.building.kind == "pawn", "the Coin ATM is in Route 9 Pawn & Loan")
	G.heat = 1
	ok(atm.prompt(p).e == null and G.cash_out_wallets() == 0, "the ATM won't pay out with heat on you")
	G.heat = 0
	var coins: float = wallets[0].coins
	var want := int(round(coins * G.coin_price * 0.95))
	atm.finish(p, "cash_out")
	var cash: Array = G.carry.items.filter(func(i): return i.id == "atm_cash")
	ok(cash.size() == 1 and Items.value(cash[0]) == want and G.carry.items.filter(func(i): return i.id == "cold_wallet").is_empty(), "the ATM pays out cash, less a 5%% fee (%s)" % Items.money(want))
	G.carry.remove(cash[0])
	G.stash.add(cash[0])
	m0 = G.money
	G.bank_cash()
	ok(G.money == m0 + want, "the ATM cash banks at a stash")
	# the coin price moves
	var hist: int = G.coin_history.size()
	G.coin_t = 0.01
	G._process(0.02)
	ok(G.coin_history.size() == hist + 1 and G.coin_price >= 40.0 and G.coin_price <= 160.0, "the coin price moves every few minutes")
	# save and load
	a.coins = 2.5
	G.save_path = "user://smoke_crypto_test.json"
	G.save_enabled = true
	G.save_game()
	G.homes = {}
	G.load_game()
	G.save_enabled = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://smoke_crypto_test.json"))
	await frames(2)
	ok(G.addon_count("elm_court", "crypto_rack") == 2 and absf(G.addons("elm_court")[0].coins - 2.5) < 0.01 and _rack(2) != null, "racks and their coins survive a save")
	# heavy power use gets the place flagged, then raided
	G.home_stash("elm_court").add(Items.make("watch"))
	for x in G.addons("elm_court"):
		x.gpus = [100.0, 100.0, 100.0, 100.0]
		x.quiet = false
	G.homes["elm_court"].flag = 0.0
	G._process(1000.0)
	var f1: float = G.homes["elm_court"].flag
	ok(f1 > 20.0 and f1 < 30.0, "two racks at full speed raise the power flag (%d%% in 17 minutes)" % int(f1))
	G._process(3200.0)
	await frames(2)
	ok(G.addons("elm_court").is_empty() and _rack(1) == null and G.homes["elm_court"].flag == 0.0, "a full flag brings a raid that takes the racks")
	ok(G.home_stash("elm_court").items.size() == 1, "the raid doesn't touch your stash")

# --- the grow tent: seeds, water, light, harvest, and who buys it ---

func _empty(g) -> void:
	for it in g.items.duplicate():
		g.remove(it)

func _table(slot := 1):
	return _first(func(n): return n.kind == "grow" and n.slot == slot)

func _weed(p) -> void:
	G.new_game()
	await frames(5)
	G.money = 20000
	G.take_home("elm_court", false)
	ok(Items.SHOP.has("seeds") and G.buy("seeds") and G.stash.items.any(func(i): return i.id == "seeds"), "seed packs are in the phone shop")
	# the home panel by the door
	var panel = _first(func(n): return n.kind == "upgrades" and n.label == "home panel" and n.home_id == "elm_court")
	ok(panel != null and panel.prompt(p).e != null and panel.prompt(p).e.action == "upgrades", "3B has a home panel by the door")
	var door3b = w.home_doors["elm_court"]
	ok(panel.global_position.distance_to(door3b.global_position) < 2.5, "the panel is right by the apartment door")
	var mpanel = _first(func(n): return n.kind == "upgrades" and n.label == "home panel" and n.home_id == "motel")
	ok(mpanel != null and mpanel.prompt(p).e == null, "room 104 has one too, but it isn't yours yet")
	panel.finish(p, "upgrades")
	await process_frame
	await process_frame
	ok(w.phone.visible and w.phone.upgrades == "elm_court" and w.phone.zones.any(func(z): return z.id == "buy_addon" and z.arg == "grow_table"), "the panel opens add-ons and upgrades, and offers a grow table")
	ok(not w.phone.zones.any(func(z): return z.id == "buy_up"), "with nothing installed there's nothing to upgrade")
	var m0: int = G.money
	w.phone.click({"id": "buy_addon", "arg": "grow_table"})
	await frames(2)
	await process_frame
	var t = _table(1)
	ok(G.addon_count("elm_court", "grow_table") == 1 and G.money == m0 - 2500 and t != null, "a grow table costs $2,500 and goes in 3B")
	ok(w.phone.zones.any(func(z): return z.id == "buy_up" and z.arg == "grow_lights") and w.phone.zones.any(func(z): return z.id == "buy_up" and z.arg == "drip"), "now the panel offers table upgrades")
	w.phone.close()
	var bed = _first(func(n): return n.kind == "bed" and n.home_id == "elm_court")
	ok(t.global_position.distance_to(bed.global_position) < 7.0 and absf(t.global_position.y - 7.3) < 0.3, "the table stands in 3B's living room")
	G.buy_addon("elm_court", "grow_table")
	G.buy_addon("elm_court", "grow_table")
	await frames(2)
	var t2 = _table(2)
	ok(G.addon_count("elm_court", "grow_table") == 2 and t2 != null and t2.global_position.distance_to(t.global_position) > 2.0, "there's room for two tables, side by side under the windows")
	# walk up to it
	var face: Vector3 = t.global_basis.z
	p.global_position = t.global_position + face * 0.6 + Vector3(0, -0.8, 0)
	p.yaw.rotation.y = atan2(face.x, face.z)
	await frames(10)
	ok(p.find_focus() == t, "standing in the aisle, the table is what you look at")
	var a = G._addon("elm_court", "grow_table", 1)
	ok(t.prompt(p).e == null, "an empty table needs a seed pack")
	G.stash.remove(G.stash.items.filter(func(i): return i.id == "seeds")[0])
	G.home_stash("elm_court").add(Items.make("seeds"))
	ok(t.prompt(p).e != null and t.prompt(p).e.action == "plant", "a seed pack in the 3B wardrobe is close enough to plant")
	t.finish(p, "plant")
	ok(a.plants.size() == 6 and G.home_stash("elm_court").items.is_empty() and a.water == 1.0, "planting uses the pack: six seedlings, watered")
	await frames(40)
	var k: Node3D = t.get_parent()
	var plants: Array = k.get_meta("plants")
	ok(plants.size() == 6 and plants[5].visible and plants[0].scale.x < 0.3 and k.get_meta("grow_light").visible, "six seedlings show small under a lit light frame")
	ok(absf(G.home_load("elm_court") - 1.0) < 0.01, "a planted table draws power like a rack")
	# growing, drinking, going dry
	G._process(480.0)
	ok(absf(G.table_growth(a) - 0.5) < 0.02 and a.water < 0.01, "in 8 minutes the plants grow halfway and drink the table dry")
	ok(t.prompt(p).e != null and t.prompt(p).e.action == "water", "a dry table asks for water")
	G._process(120.0)
	ok(absf(G.table_growth(a) - 0.5) < 0.02 and a.plants[0].hp > 0.75 and a.plants[0].hp < 0.85, "dry plants stop growing and start to suffer")
	t.finish(p, "water")
	ok(a.water == 1.0, "watering fills it back up")
	G._process(480.0)
	ok(G.table_ready(a) and t.prompt(p).e.action == "harvest", "16 minutes of light and water and they're ready")
	await frames(40)
	var bud = plants[0].get_children().filter(func(c): return String(c.name).ends_with("_Bud"))[0]
	ok(plants[0].scale.x > 0.8 and bud.visible, "grown plants show full size, with buds")
	var want: int = G.table_yield(a, "elm_court")
	ok(want == 12, "plants that went dry for two minutes give 2 bags each instead of 3 (%d)" % want)
	t.finish(p, "harvest")
	var bags: Array = G.carry.items.filter(func(i): return i.id == "weed")
	ok(bags.size() == want and a.plants.is_empty(), "harvesting bags it into your bag and empties the table")
	# who buys it
	ok(G.buyer_offer("nico", bags[0]) == 42 and G.buyer_offer("dale", bags[0]) == 27 and not G.buyer_takes("pawn", bags[0]), "Nico pays $42 a bag, Dale $27, and Marty won't touch it")
	var paid: int = G.sell_to("nico", bags)
	ok(paid == 42 * want and G.carry.items.filter(func(i): return i.id == "weed").is_empty(), "Nico buys the harvest (%s)" % Items.money(paid))
	# a perfect run, and the light turned down
	G.carry.add(Items.make("seeds"))
	t.finish(p, "plant")
	G._process(470.0)
	t.finish(p, "water")
	G._process(470.0)
	t.finish(p, "water")
	G._process(30.0)
	ok(G.table_ready(a) and G.table_yield(a, "elm_court") == 18, "kept watered, six plants give 18 bags")
	G.harvest_table("elm_court", 1)
	G.carry.add(Items.make("seeds"))
	t.finish(p, "plant")
	t.finish(p, "table_light")
	G._process(480.0)
	ok(a.quiet and absf(G.home_load("elm_court") - 0.5) < 0.01 and absf(G.table_growth(a) - 0.25) < 0.02 and absf(a.water - 0.5) < 0.02, "with the light down: half the power, half the growth, half the water")
	t.finish(p, "table_light")
	# upgrades from the panel
	G.money = 20000
	ok(G.buy_upgrade("elm_court", "grow_lights") and G.buy_upgrade("elm_court", "drip") and G.buy_upgrade("elm_court", "big_pots") and G.money == 20000 - 3600, "lights, drip and bigger pots cost $3,600 together")
	ok(not G.buy_upgrade("elm_court", "grow_lights") and not G.buy_upgrade("elm_court", "cooling"), "an upgrade installs once, and only for add-ons you have")
	a.plants = []
	a.bags = 0
	_empty(G.carry)
	G.carry.add(Items.make("seeds"))
	t.finish(p, "plant")
	G._process(480.0)
	ok(absf(G.table_growth(a) - 0.65) < 0.02 and absf(a.water - 2.0 / 3.0) < 0.02, "better lights grow 30% faster, and drip water lasts three times as long")
	G._process(300.0)
	ok(G.table_ready(a) and G.table_yield(a, "elm_court") == 24, "ready in about 12 minutes, and bigger pots make it 24 bags")
	G.harvest_table("elm_court", 1)
	_empty(G.carry)
	_empty(G.home_stash("elm_court"))
	# the meter bypass
	G.buy_addon("elm_court", "crypto_rack")
	G.carry.add(Items.make("seeds"))
	t.finish(p, "plant")
	var f0: float = G.homes.elm_court.flag
	G._process(60.0)
	var rise: float = G.homes.elm_court.flag - f0
	ok(G.buy_upgrade("elm_court", "meter") and absf(G.power_free("elm_court") - 1.5) < 0.01, "the meter bypass lets a whole add-on more run free")
	f0 = G.homes.elm_court.flag
	G._process(60.0)
	ok(rise > 0.5 and G.homes.elm_court.flag - f0 < rise * 0.4, "with it, the same setup barely moves the flag")
	# left dry, they die
	a.water = 0.0
	G._process(610.0)
	await frames(40)
	ok(G.table_live(a) == 0 and not k.get_meta("grow_light").visible, "left dry for 10 minutes, the plants die and the light goes off")
	ok(t.prompt(p).e != null and t.prompt(p).e.action == "clear_table", "dead plants can be pulled")
	t.finish(p, "clear_table")
	ok(a.plants.is_empty(), "pulling them empties the table")
	# save and load
	G.carry.add(Items.make("seeds"))
	t.finish(p, "plant")
	G._process(300.0)
	G.save_path = "user://smoke_weed_test.json"
	G.save_enabled = true
	G.save_game()
	G.homes = {}
	G.load_game()
	G.save_enabled = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://smoke_weed_test.json"))
	await frames(2)
	var b = G._addon("elm_court", "grow_table", 1)
	ok(b != null and absf(G.table_growth(b) - 300.0 * 1.3 / 960.0) < 0.01 and _table(1) != null and _table(2) != null and G.has_up("elm_court", "drip"), "the tables, their plants and the upgrades survive a save")
	# a raid takes the upgrades with the add-ons
	G.raid("elm_court")
	ok(G.addons("elm_court").is_empty() and not G.has_up("elm_court", "meter"), "a raid takes the add-ons and the upgrades")
	# the motel's panel
	G.take_home("motel", false)
	mpanel.finish(p, "upgrades")
	await process_frame
	await process_frame
	ok(w.phone.visible and w.phone.upgrades == "motel" and not w.phone.zones.any(func(z): return z.id == "buy_addon"), "the motel room's panel says nothing fits there")
	w.phone.close()

## Drive at walking pace toward a point, then brake to a stop: parking in a garage.
func _creep_to(p, target: Vector3, frames_max: int, top := 6.0, tol := 1.2) -> bool:
	var v = p.vehicle
	var a_down := false
	var d_down := false
	var w_down := false
	for i in frames_max:
		var to: Vector3 = target - v.global_position
		to.y = 0.0
		if to.length() < tol:
			break
		var want_w: bool = v.speed < top
		if want_w != w_down:
			_key(KEY_W, want_w)
			w_down = want_w
		var ang: float = (-v.global_basis.z).signed_angle_to(to.normalized(), Vector3.UP)
		var want_a := ang > 0.04
		var want_d := ang < -0.04
		if want_a != a_down:
			_key(KEY_A, want_a)
			a_down = want_a
		if want_d != d_down:
			_key(KEY_D, want_d)
			d_down = want_d
		await physics_frame
	_keys_up()
	_key(KEY_SPACE, true)
	for i in 120:
		if absf(v.speed) < 0.2:
			break
		await physics_frame
	_keys_up()
	var left: Vector3 = target - v.global_position
	return Vector2(left.x, left.z).length() < tol + 1.0

func _chop(p) -> void:
	G.new_game()
	_keys_up()
	await frames(5)
	ok(not w.chop.has("lot4") and w.plot_signs[4][0].text.begins_with("FOR SALE"), "Lot 4 starts for sale, with nothing on it")
	G.money = 60000
	var desk = _first(func(n): return n.kind == "desk" and n.home_id == "land")
	ok(desk != null and desk.prompt(p).e != null and desk.prompt(p).e.action == "listings", "the land office desk sells land and permits")
	desk.finish(p, "listings")
	await process_frame
	await process_frame
	ok(w.phone.visible and w.phone.screen == "land" and w.phone.zones.any(func(z): return z.id == "buy_land" and z.arg == "lot4"), "the land office lists Lot 4 and Lot 5")
	w.phone.click({"id": "buy_land", "arg": "lot4"})
	await frames(2)
	ok(G.has_home("lot4") and G.money == 20000, "buying Lot 4 costs $40,000")
	ok(w.plot_signs[4][0].text.begins_with("PRIVATE"), "the sign at Lot 4's gate says it's private now")
	await process_frame
	ok(w.phone.zones.any(func(z): return z.id == "build" and z.arg == "lot4"), "the land office offers a chop garage permit for your lot")
	w.phone.click({"id": "build", "arg": "lot4"})
	await frames(3)
	w.phone.close()
	ok(G.addon_count("lot4", "chop_garage") == 1 and G.money == 8000 and w.chop.has("lot4"), "a chop garage costs $12,000 and goes up")
	var bay_at: Vector3 = w.chop["lot4"].bay
	ok(Rect2(283, 24, 10, 10).has_point(Vector2(bay_at.x, bay_at.z)), "it stands on Lot 4's garage pad")
	var door = w.chop["lot4"].door
	ok(not door.is_open, "its roll-up door starts closed")
	ok(w.contracts.size() == 3, "the contracts board wants three cars")
	var board = _first(func(n): return n.kind == "board" and n.home_id == "lot4")
	board.finish(p, "contracts")
	await process_frame
	await process_frame
	ok(w.phone.visible and w.phone.screen == "contracts" and w.phone.zones.filter(func(z): return z.id == "mark").size() == 3, "the board lists them, each with where it's parked")
	var c: Dictionary = w.contracts[0]
	w.phone.click({"id": "mark", "arg": c.car})
	w.phone.close()
	ok(w.contract_target == c.car, "marking one puts it on your map")
	# steal it, drive it out to the lot and into the bay
	var car = c.car
	car.spot.finish(p, "hotwire")
	await frames(2)
	ok(p.vehicle == car and car.stolen, "hotwiring the contract car")
	_park(car, Vector3(262, 0, 29), -PI * 0.5)
	G.heat = 1
	await frames(5)
	_park(car, Vector3(272, 0, 29), -PI * 0.5)
	await frames(20)
	ok(not door.is_open, "the door stays shut when you drive up with heat")
	G.heat = 0
	_park(car, Vector3(262, 0, 29), -PI * 0.5)
	await frames(5)
	var parked := await _creep_to(p, bay_at, 900)
	ok(door.is_open, "with no heat, the door rolls up as you drive in")
	ok(parked and car.global_position.x > 284.0 and absf(car.global_position.z - 29.0) < 1.5, "you drive through the gate and into the bay (stopped at %.1f, %.1f; bay at %.1f, %.1f)" % [car.global_position.x, car.global_position.z, bay_at.x, bay_at.z])
	_key(KEY_E, true)
	await frames(3)
	_keys_up()
	await frames(3)
	ok(p.vehicle == null and w.car_in_bay("lot4") == car, "out of the car, it's standing in the bay")
	var bay = _first(func(n): return n.kind == "bay" and n.home_id == "lot4")
	G.heat = 1
	ok(bay.prompt(p).e == null, "nobody touches it while you have heat")
	G.heat = 0
	ok(bay.prompt(p).e != null and bay.prompt(p).e.action == "deliver" and bay.prompt(p).f.action == "strip", "a contract car: hand it over, or strip it instead")
	var pay: int = c.pay
	bay.finish(p, "deliver")
	var env: Array = G.carry.items.filter(func(i): return i.id == "envelope")
	ok(env.size() == 1 and int(env[0].amt) == pay, "handing it over leaves an envelope with the contract pay (%s)" % Items.money(pay))
	ok(not car.stolen and car.global_position.distance_to(car.home_xf.origin) < 0.5 and w.contract_for(car) == null and w.contracts.size() == 3, "the car's gone, a different one turns up in its spot, and a new contract goes up")
	# strip any other stolen car
	var other = w.vehicles.filter(func(v): return v.spot != null and v.spot.kind == "car" and not v.mine and w.contract_for(v) == null)[0]
	other.spot.finish(p, "hotwire")
	await frames(2)
	_park(other, bay_at + Vector3(0, 0.3, 0), -PI * 0.5)
	await frames(5)
	p.exit_vehicle(false)
	await frames(3)
	ok(bay.prompt(p).e != null and bay.prompt(p).e.action == "strip" and bay.prompt(p).f == null, "any other stolen car can only be stripped")
	bay.finish(p, "strip")
	var bin: Array = G.home_stash("lot4").items
	ok(bin.any(func(i): return i.id == "rims") and bin.any(func(i): return i.id == "catalytic"), "stripping puts the rims and catalytic converter in the parts bin")
	ok(w.car_in_bay("lot4") == null and not other.stolen, "the stripped car is gone")
	var rims = bin.filter(func(i): return i.id == "rims")[0]
	ok(G.buyer_offer("pawn", rims) == 288 and G.buyer_offer("dale", rims) == 240 and not G.buyer_takes("nico", rims), "Marty pays 60% for parts and Dale 50%; Nico doesn't want them")
	var bin_spot = _first(func(n): return n.kind == "home_stash" and n.home_id == "lot4")
	ok(bin_spot != null and bin_spot.prompt(p).e != null, "the parts bin opens like a stash")
	# on foot with heat, the door won't open
	door.set_open(false)
	G.heat = 1
	ok(door.prompt(p).e == null, "on foot, your garage won't open with heat on you")
	G.heat = 0
	# save and load
	G.save_path = "user://smoke_chop_test.json"
	G.save_enabled = true
	G.save_game()
	G.homes = {}
	G.load_game()
	G.save_enabled = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://smoke_chop_test.json"))
	await frames(2)
	ok(G.has_home("lot4") and G.addon_count("lot4", "chop_garage") == 1 and w.chop.has("lot4") and G.home_stash("lot4").items.size() >= 2, "your land, the garage and the parts bin survive a save")
	G.new_game()
	await frames(2)
	ok(not w.chop.has("lot4") and w.plot_signs[4][0].text.begins_with("FOR SALE"), "a new game puts Lot 4 back on the market")

# --- the character creator and the look ---

func _creator(p) -> void:
	const Body = preload("res://scripts/body.gd")
	G.look = {}
	var cr = w.creator
	ok(cr != null and not cr.visible, "the creator stays shut in a test run (no save file)")
	# every option builds
	var b = Body.new()
	root.add_child(b)
	var built := 0
	var lists := {"frame": Body.FRAMES, "hair": Body.HAIRS, "beard": Body.BEARDS, "top": Body.TOPS, "bottom": Body.BOTTOMS, "shoes": Body.SHOES, "hat": Body.HATS, "glasses": Body.GLASSES}
	for k in lists:
		for o in lists[k]:
			var lk := Body.DEFAULT_LOOK.duplicate()
			lk[k] = o[0]
			b.setup_look(lk)
			if b.get_child_count() >= 12 and b.head != null and b.arms.size() == 2 and b.legs.size() == 2:
				built += 1
	var total := 0
	for k in lists:
		total += lists[k].size()
	ok(built == total, "every frame, hairstyle, beard, top, bottom, shoe, hat and pair of glasses builds (%d/%d)" % [built, total])
	var lk2 := Body.DEFAULT_LOOK.duplicate()
	lk2.hair = "afro"
	lk2.beard = "full"
	b.setup_look(lk2)
	b.mask_node.visible = true
	b.animate(0.016, 0.0)
	ok(not b.extras.visible, "the ski mask hides the face, hair and beard")
	b.queue_free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var clean := true
	for i in 30:
		var r := Body.random_look(rng)
		if Body.clean_look(r) != r:
			clean = false
	ok(clean, "random looks only use options that exist")
	var bad := Body.clean_look({"hair": "rainbow", "skin": 99, "top": "cape", "name": "Rook"})
	ok(bad.hair == Body.DEFAULT_LOOK.hair and bad.skin == Body.SKINS.size() - 1 and bad.top == Body.DEFAULT_LOOK.top and bad.name == "Rook", "a broken look is cleaned up instead of crashing")
	# open it the way the first launch does
	cr.open(true)
	await frames(3)
	ok(cr.visible and p.input_locked, "first launch: the creator covers the screen and you can't move")
	cr.click({"id": "tab", "arg": "hair"})
	await frames(2)
	ok(cr.zones.filter(func(z): return z.id == "pick" and z.arg[0] == "hair").size() == Body.HAIRS.size(), "the hair tab shows every hairstyle")
	ok(cr.zones.filter(func(z): return z.id == "pick" and z.arg[0] == "hair_c").size() == Body.HAIR_COLORS.size(), "and the hair colors")
	cr.click({"id": "pick", "arg": ["hair", "bald"]})
	await frames(2)
	var tile = cr.zones.filter(func(z): return z.id == "pick" and z.arg[0] == "hair" and z.arg[1] == "mohawk")[0]
	cr.mouse = tile.rect.get_center()
	await frames(3)
	ok(cr.body.look.hair == "mohawk" and cr.look.hair != "mohawk", "hovering a tile tries it on without picking it")
	cr.mouse = Vector2(-50, -50)
	await frames(3)
	ok(cr.body.look.hair == cr.look.hair, "moving off puts the look back")
	cr.click(tile)
	cr.click({"id": "pick", "arg": ["hair_c", 4]})
	cr.click({"id": "tab", "arg": "beard"})
	cr.click({"id": "pick", "arg": ["beard", "goatee"]})
	cr.click({"id": "tab", "arg": "top"})
	cr.click({"id": "pick", "arg": ["top", "leather"]})
	cr.click({"id": "pick", "arg": ["top_c", 0]})
	await frames(2)
	ok(cr.look.hair == "mohawk" and cr.look.hair_c == 4 and cr.look.beard == "goatee" and cr.look.top == "leather" and cr.body.look.top == "leather", "clicking picks: a ginger mohawk, a goatee, a black leather jacket")
	cr.click({"id": "tab", "arg": "glasses"})
	await frames(30)
	ok(cr.cam.position.z > -2.5, "head tabs zoom the camera in on the face")
	cr.look.name = ""
	ok(not cr.confirm() and cr.visible and cr.note != "", "no street name, no confirming")
	cr.name_edit.text = "Rook"
	cr.name_edit.text_changed.emit("Rook")
	ok(cr.board.text.ends_with("ROOK"), "the name goes up on the booking board")
	ok(cr.confirm() and not cr.visible and not p.input_locked, "confirming closes it and hands you control")
	ok(G.look.name == "Rook" and G.look.hair == "mohawk" and G.look.beard == "goatee", "the look is kept")
	ok(p.body.look.hair == "mohawk" and p.body.look.top == "leather", "your character in the world wears it")
	# change it later at the wardrobe
	G.money = 50000
	G.take_home("motel", false)
	var ward = _first(func(n): return n.kind == "home_stash" and n.home_id == "motel")
	ok(ward.prompt(p).f != null and ward.prompt(p).f.action == "wardrobe", "the wardrobe at home offers to change your look")
	ward.finish(p, "wardrobe")
	await frames(2)
	ok(cr.visible and not cr.first and cr.look.hair == "mohawk", "it opens the creator on your current look")
	cr.click({"id": "pick", "arg": ["hair", "bald"]})
	cr.cancel()
	ok(not cr.visible and G.look.hair == "mohawk", "cancel leaves your look alone")
	var bin = _first(func(n): return n.kind == "home_stash" and n.home_id == "lot4")
	ok(bin == null or bin.prompt(p).f == null, "a chop garage's parts bin isn't a wardrobe")
	cr.randomize_look()
	ok(cr.look.name == "Rook", "the dice change the look, not the name")
	# saved, and kept through a new game
	G.save_path = "user://smoke_look_test.json"
	G.save_enabled = true
	G.save_game()
	G.look = {}
	G.load_game()
	G.save_enabled = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://smoke_look_test.json"))
	ok(G.look.name == "Rook" and G.look.hair == "mohawk", "the look survives a save")
	G.new_game()
	ok(G.look.name == "Rook", "a new game keeps your character")
	# a crowd of different people
	var hairs := {}
	for n in get_nodes_in_group("witnesses"):
		if n.get("body") != null and n.body.look.has("hair"):
			hairs[n.body.look.hair] = true
	ok(hairs.size() >= 4, "townspeople get different faces and hair (%d hairstyles seen)" % hairs.size())
