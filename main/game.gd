class_name Game
extends Node3D
## Root of the running game. Builds the world, runs the server-side rules
## (spawning, towns, loot, infected population, saving), and connects the UI.
##
## UE5 mapping:
##   server rules (this file's server_* functions) -> ASurvivalGameMode
##   replicated world state                     -> ASurvivalGameState
##   per-player persistent data                  -> ASurvivalPlayerState + save system
##   spawners (MultiplayerSpawner)               -> SpawnActor on server with bReplicates

static var instance: Game

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const INFECTED_SCENE := preload("res://actors/infected/infected.tscn")
const ITEM_SCENE := preload("res://actors/loot/world_item.tscn")
const TOWN_ACTIVATE_DISTANCE := 230.0
const TOWN_DEACTIVATE_SECONDS := 120.0

var generator: WorldGenerator
var streamer: TerrainStreamer
var sky: SkyController
var players_root: Node3D
var infected_root: Node3D
var items_root: Node3D
var hud: Hud
var menu: MainMenu
var local_player: Player
var world_config: Dictionary = {}
var pvp_enabled := true
var world_ready := false

# Server state
var persistence: ServerPersistence
var _towns: Array[Dictionary] = []
var _town_state: Dictionary = {}       # town id -> { active, last_near, last_roll, items: Array[WorldItem], remaining: Array }
var _item_counter := 0
var _infected_counter := 0
var _director_timer := 0.0
var _town_timer := 0.0
var _save_timer := 0.0
var _server_rng := RandomNumberGenerator.new()
var _pending_spawn: Dictionary = {}    # peer id -> spawn position (sent in welcome)
var _autotest_deadline := -1.0
var _screenshot_time := -1.0
var _screenshot_aimed := false


func _ready() -> void:
	instance = self
	InputSetup.ensure_actions()
	_build_tree()
	Net.player_registered.connect(_on_player_registered)
	Net.player_left.connect(_on_player_left)
	Net.server_disconnected.connect(_on_server_lost)
	Net.connection_failed.connect(func(reason: String) -> void: menu.show_status(reason, true))
	if Net.cli.has("autotest"):
		_autotest_deadline = float(Net.cli.autotest)
	if Net.cli.has("screenshot"):
		_screenshot_time = float(Net.cli.get("screenshot_at", 20))
	# Command line shortcuts.
	if Net.is_dedicated:
		start_dedicated_server()
	elif Net.cli.has("host"):
		host_game(Net.player_name, Net.port(), bool(Net.config.get("PvpEnabled", true)))
	elif Net.cli.has("join"):
		join_game(String(Net.cli.join), Net.port(), Net.player_name)


func _build_tree() -> void:
	streamer = TerrainStreamer.new()
	streamer.name = "Terrain"
	add_child(streamer)
	players_root = _container("Players")
	infected_root = _container("Infected")
	items_root = _container("Items")
	_spawner("PlayerSpawner", players_root, PLAYER_SCENE.resource_path)
	_spawner("InfectedSpawner", infected_root, INFECTED_SCENE.resource_path)
	_spawner("ItemSpawner", items_root, ITEM_SCENE.resource_path)
	if DisplayServer.get_name() != "headless":
		sky = SkyController.new()
		sky.name = "Sky"
		add_child(sky)
	var ui := CanvasLayer.new()
	ui.name = "UI"
	add_child(ui)
	hud = Hud.new()
	hud.visible = false
	ui.add_child(hud)
	menu = MainMenu.new()
	ui.add_child(menu)
	menu.host_requested.connect(host_game)
	menu.join_requested.connect(join_game)
	hud.respawn_requested.connect(_on_respawn_requested)
	hud.quit_requested.connect(leave_game)
	if Net.is_dedicated:
		menu.visible = false


func _on_respawn_requested() -> void:
	if local_player != null:
		local_player.server_respawn.rpc_id(1)


func _container(n: String) -> Node3D:
	var node := Node3D.new()
	node.name = n
	add_child(node)
	return node


func _spawner(n: String, root: Node, scene_path: String) -> void:
	var sp := MultiplayerSpawner.new()
	sp.name = n
	add_child(sp)
	sp.spawn_path = sp.get_path_to(root)
	sp.add_spawnable_scene(scene_path)


# --- Starting / joining ----------------------------------------------------------

func start_dedicated_server() -> void:
	if Net.host(Net.port(), true) != OK:
		push_error("Dedicated server failed to start")
		get_tree().quit(1)
		return
	_server_start_world()
	print("[Game] Dedicated server running. Seed %d, PvP %s" % [world_config.seed, "on" if pvp_enabled else "off"])


func host_game(player_name: String, port: int, pvp: bool) -> void:
	Net.player_name = player_name
	Net.config["PvpEnabled"] = pvp
	if Net.host(port, false) != OK:
		return
	_server_start_world()
	var saved := persistence.get_player(player_name)
	var spawn := _spawn_for_saved(saved)
	_enter_world_locally(spawn)
	_server_spawn_player(1, player_name, saved, spawn)


func join_game(address: String, port: int, player_name: String) -> void:
	Net.player_name = player_name
	menu.show_status("Connecting to %s:%d..." % [address, port], false)
	Net.join(address, port)


func leave_game() -> void:
	if multiplayer.is_server() and persistence != null:
		_save_all()
	Net.leave()
	_reset_world()
	menu.visible = true
	hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _server_start_world() -> void:
	var cfg := Net.config
	pvp_enabled = bool(cfg.get("PvpEnabled", true))
	world_config = {
		"seed": int(cfg.get("WorldSeed", 1337)),
		"size": float(cfg.get("WorldSizeMeters", 8192.0)),
		"pvp": pvp_enabled,
		"server_name": String(cfg.get("ServerName", "Server")),
		"view_radius": int(cfg.get("ViewRadiusChunks", 6)),
	}
	_setup_world(world_config)
	_server_rng.seed = int(world_config.seed) ^ int(Time.get_unix_time_from_system())
	WeatherService.start_server(int(world_config.seed), float(Net.cli.get("hour", cfg.get("StartHour", 8.0))),
		float(cfg.get("TimeScale", 8.0)), String(Net.cli.get("season", cfg.get("StartSeason", "LateSummer"))))
	if Net.cli.has("weather"):
		WeatherService.model.force_state(String(Net.cli.weather))   # dev: --weather=Fog
	persistence = ServerPersistence.new(int(world_config.seed))
	persistence.load_file()
	_towns = generator.all_towns()
	_town_state.clear()
	for t in _towns:
		_town_state[t.id] = {"active": false, "last_near": 0.0, "last_roll": -1e9, "items": [], "remaining": []}
	print("[Game] World ready: %d towns, %.1f km map" % [_towns.size(), generator.size_m / 1000.0])


func _setup_world(cfg: Dictionary) -> void:
	generator = WorldGenerator.new(int(cfg.seed), float(cfg.size), DataRegistry.shared())
	streamer.setup(generator, DisplayServer.get_name() != "headless")
	pvp_enabled = bool(cfg.get("pvp", true))
	_build_world_bounds()
	world_ready = true


func _build_world_bounds() -> void:
	var old := get_node_or_null("WorldBounds")
	if old:
		old.free()
	var body := StaticBody3D.new()
	body.name = "WorldBounds"
	body.collision_mask = 0
	add_child(body)
	var h := generator.half
	for n in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var cs := CollisionShape3D.new()
		var plane := WorldBoundaryShape3D.new()
		plane.plane = Plane(n, -h)
		cs.shape = plane
		body.add_child(cs)


func _reset_world() -> void:
	world_ready = false
	WeatherService.stop()
	for root in [players_root, infected_root, items_root]:
		for c in root.get_children():
			c.queue_free()
	streamer.clear()
	local_player = null
	_pending_spawn.clear()


func _enter_world_locally(spawn: Vector3) -> void:
	menu.visible = false
	hud.visible = true
	streamer.ensure_area_loaded(spawn, 2)


# --- Join handshake (server side) ---------------------------------------------------

func _on_player_registered(peer_id: int, info: Dictionary) -> void:
	if not world_ready:
		return
	var saved := persistence.get_player(String(info.name))
	var spawn := _spawn_for_saved(saved)
	_pending_spawn[peer_id] = spawn
	client_welcome.rpc_id(peer_id, world_config, spawn)
	WeatherService.send_state_to(peer_id)


@rpc("authority", "call_remote", "reliable")
func client_welcome(cfg: Dictionary, spawn: Vector3) -> void:
	world_config = cfg
	_setup_world(cfg)
	_enter_world_locally(spawn)
	menu.show_status("", false)
	server_client_ready.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func server_client_ready() -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if not Net.players.has(id) or not _pending_spawn.has(id):
		return
	var pname := String(Net.players[id].name)
	_server_spawn_player(id, pname, persistence.get_player(pname), _pending_spawn[id])
	_pending_spawn.erase(id)


func _spawn_for_saved(saved: Dictionary) -> Vector3:
	if saved.has("pos") and not bool(saved.get("dead", false)) and not Net.cli.has("spawn"):
		var p: Array = saved.pos
		return Vector3(p[0], p[1] + 0.5, p[2])
	return server_pick_spawn()


func server_pick_spawn() -> Vector3:
	# Dev shortcut: --spawn=town drops you next to a random town (testing loot/infected).
	if String(Net.cli.get("spawn", "")) == "town" and not _towns.is_empty():
		var t: Dictionary = _towns[_server_rng.randi() % _towns.size()]
		var b: Dictionary = t.buildings[0]
		var p: Vector3 = b.pos + Basis(Vector3.UP, float(b.yaw)) * Vector3(0, 0, 7.0)
		return Vector3(p.x, generator.height_at(p.x, p.z) + 1.0, p.z)
	return generator.coast_spawn_point(_server_rng)


func _server_spawn_player(peer_id: int, pname: String, saved: Dictionary, spawn: Vector3) -> void:
	streamer.ensure_area_loaded(spawn, 2)
	var p: Player = PLAYER_SCENE.instantiate()
	p.name = str(peer_id)
	p.server_setup(pname, saved, spawn)
	players_root.add_child(p, true)
	print("[Game] Spawned %s at %s" % [pname, spawn.round()])


func _on_player_left(peer_id: int) -> void:
	var p := players_root.get_node_or_null(str(peer_id)) as Player
	if p != null:
		persistence.set_player(p.display_name, p.server_snapshot())
		persistence.save_file()
		p.queue_free()
	_pending_spawn.erase(peer_id)


func _on_server_lost() -> void:
	_reset_world()
	menu.visible = true
	hud.visible = false
	menu.show_status("Lost connection to the server.", true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Called by Player when the local peer's own player node appears.
func register_local_player(p: Player) -> void:
	local_player = p
	hud.bind_player(p)


# --- Per-frame -----------------------------------------------------------------

func _process(delta: float) -> void:
	if not world_ready:
		return
	_update_focus()
	if local_player == null:
		_find_local_player()
	if multiplayer.is_server():
		_server_process(delta)
	if _autotest_deadline > 0.0:
		_autotest_deadline -= delta
		if _autotest_deadline <= 0.0:
			_finish_autotest()
	if _screenshot_time > 0.0:
		_screenshot_time -= delta
		if _screenshot_time < 2.0 and not _screenshot_aimed:
			_aim_at_nearest_building()
		if _screenshot_time <= 0.0:
			_take_screenshot()


func _find_local_player() -> void:
	var me := players_root.get_node_or_null(str(multiplayer.get_unique_id())) as Player
	if me != null and not Net.is_dedicated:
		register_local_player(me)


func _update_focus() -> void:
	var focus: Array[Dictionary] = []
	var view := int(world_config.get("view_radius", 6))
	if local_player != null:
		focus.append({"pos": local_player.global_position, "radius": view})
	if multiplayer.is_server():
		for p: Player in players_root.get_children():
			if p != local_player:
				focus.append({"pos": p.global_position, "radius": 3})
	streamer.focus_points = focus


func alive_players() -> Array[Player]:
	var out: Array[Player] = []
	for p: Player in players_root.get_children():
		if not p.is_dead and p.is_inside_tree():
			out.append(p)
	return out


## Weather and shelter at a point, for survival ticks. Server only.
func environment_at(pos: Vector3) -> Dictionary:
	var w := WeatherService.model
	var biome := generator.biome_at(pos.x, pos.z)
	var offset := float(generator.biome_row(biome).get("TempOffsetC", 0.0))
	var q := PhysicsRayQueryParameters3D.create(pos, pos + Vector3(0, 12, 0), 1)
	var sheltered := not get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	return {
		"air_temp_c": w.air_temp_c(offset, pos.y),
		"wind": w.wind_speed,
		"precipitation": w.precipitation(),
		"sheltered": sheltered,
		"biome": biome,
	}


# --- Server simulation ---------------------------------------------------------

func _server_process(delta: float) -> void:
	_town_timer -= delta
	if _town_timer <= 0.0:
		_town_timer = 1.0
		_server_update_towns()
	_director_timer -= delta
	if _director_timer <= 0.0:
		_director_timer = 2.0
		_server_infected_director()
	_save_timer -= delta
	if _save_timer <= 0.0:
		_save_timer = float(Net.config.get("SaveIntervalSeconds", 60))
		_save_all()


func _save_all() -> void:
	for p: Player in players_root.get_children():
		if p.survival != null:
			persistence.set_player(p.display_name, p.server_snapshot())
	persistence.save_file()


func server_spawn_item(item_id: String, qty: int, pos: Vector3, ammo: int = 0, town_id: String = "") -> WorldItem:
	if not multiplayer.is_server() or not GameData.registry.has_item(item_id) or qty <= 0:
		return null
	_item_counter += 1
	var it: WorldItem = ITEM_SCENE.instantiate()
	it.name = "Item_%d" % _item_counter
	it.item_id = item_id
	it.qty = qty
	it.ammo = ammo
	it.town_id = town_id
	it.position = pos
	it.rotation.y = _server_rng.randf() * TAU
	items_root.add_child(it, true)
	return it


func server_drop_items(pos: Vector3, stacks: Array[Dictionary]) -> void:
	for i in stacks.size():
		var st := stacks[i]
		var ang := float(i) / maxf(1.0, stacks.size()) * TAU
		var p := pos + Vector3(cos(ang), 0.0, sin(ang)) * 0.9
		p.y = generator.height_at(p.x, p.z) + 0.05
		server_spawn_item(String(st.item), int(st.qty), p, int(st.get("ammo", 0)))


func server_on_player_died(p: Player) -> void:
	persistence.set_player(p.display_name, {"dead": true})


func _server_spawn_infected(pos: Vector3, type_id: String) -> void:
	_infected_counter += 1
	var z: Infected = INFECTED_SCENE.instantiate()
	z.name = "Infected_%d" % _infected_counter
	z.type_id = type_id
	z.position = pos
	z.rotation.y = _server_rng.randf() * TAU
	infected_root.add_child(z, true)


func _pick_infected_type() -> String:
	var night := WeatherService.model.is_night()
	var rows := GameData.registry.table("infected")
	var total := 0.0
	for k: String in rows:
		total += float(rows[k].get("NightSpawnWeight" if night else "SpawnWeight", 1.0))
	var r := _server_rng.randf() * total
	for k: String in rows:
		r -= float(rows[k].get("NightSpawnWeight" if night else "SpawnWeight", 1.0))
		if r <= 0.0:
			return k
	return "Walker"


## Keeps a believable number of infected around every player, based on the
## biome, nearby towns and time of day. Removes the ones nobody is near.
func _server_infected_director() -> void:
	var alive := alive_players()
	var all_infected := infected_root.get_children()
	var cap_global := int(Net.config.get("InfectedCapGlobal", 160))
	var cap_player := int(Net.config.get("InfectedCapPerPlayer", 22))
	for z: Infected in all_infected:
		var near := false
		for p in alive:
			if p.global_position.distance_to(z.global_position) < 280.0:
				near = true
				break
		if not near and not z.is_dead:
			z.queue_free()
	var count_total := infected_root.get_child_count()
	for p in alive:
		if count_total >= cap_global:
			return
		var near_count := 0
		for z: Infected in all_infected:
			if is_instance_valid(z) and not z.is_dead and z.global_position.distance_to(p.global_position) < 160.0:
				near_count += 1
		var biome := generator.biome_at(p.global_position.x, p.global_position.z)
		var desired := int(round(float(generator.biome_row(biome).get("InfectedPerKm2", 6.0)) * 0.6))
		for t in _towns:
			if Vector3(t.center).distance_to(p.global_position) < float(t.radius) + 150.0:
				desired += 5
				break
		if WeatherService.model.is_night():
			desired += 3
		desired = mini(desired, cap_player)
		if near_count >= desired:
			continue
		var spawn := _find_hidden_spawn(p.global_position, alive)
		if spawn != Vector3.INF:
			_server_spawn_infected(spawn, _pick_infected_type())
			count_total += 1


func _find_hidden_spawn(around: Vector3, alive: Array[Player]) -> Vector3:
	for _attempt in 6:
		var ang := _server_rng.randf() * TAU
		var d := _server_rng.randf_range(55.0, 115.0)
		var x := around.x + cos(ang) * d
		var z := around.z + sin(ang) * d
		if absf(x) > generator.half - 20.0 or absf(z) > generator.half - 20.0:
			continue
		var h := generator.height_at(x, z)
		if h < 0.6:
			continue
		var ok := true
		for p in alive:
			if Vector2(p.global_position.x - x, p.global_position.z - z).length() < 45.0:
				ok = false
				break
		if ok and streamer.is_loaded(TerrainStreamer.chunk_of(Vector3(x, 0, z))):
			return Vector3(x, h + 0.6, z)
	return Vector3.INF


## Towns come alive when a player approaches: loot appears in buildings and a few
## infected shamble around. Left alone, the town is packed away (what's left is
## remembered) and its loot respawns after LootRespawnMinutes.
func _server_update_towns() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var alive := alive_players()
	for t in _towns:
		var st: Dictionary = _town_state[t.id]
		var center: Vector3 = t.center
		var near := false
		for p in alive:
			if Vector2(p.global_position.x - center.x, p.global_position.z - center.z).length() < float(t.radius) + TOWN_ACTIVATE_DISTANCE:
				near = true
				break
		if near:
			st.last_near = now
			if not st.active:
				_activate_town(t, st, now)
		elif st.active and now - float(st.last_near) > TOWN_DEACTIVATE_SECONDS:
			_deactivate_town(st)


func _activate_town(t: Dictionary, st: Dictionary, now: float) -> void:
	# The server only keeps terrain near players; load the town's ground before
	# anything physical (residents) is placed on it.
	for b: Dictionary in t.buildings:
		streamer.ensure_area_loaded(b.pos, 1)
	st.active = true
	var respawn_s := float(Net.config.get("LootRespawnMinutes", 30)) * 60.0
	var spawned: Array = []
	if now - float(st.last_roll) > respawn_s:
		st.last_roll = now
		var rng := RandomNumberGenerator.new()
		rng.seed = LootRoller.hash_seed([generator.seed_value, int(now), t.id.hash()])
		var table := GameData.registry.row("loot_tables", String(t.loot_table))
		var spots: Array = []
		for b: Dictionary in t.buildings:
			spots.append_array(_loot_spots(b))
		for p: Dictionary in t.props:
			spots.append_array(_loot_spots(p))
		for spot: Vector3 in spots:
			for drop in LootRoller.roll(table, rng):
				spawned.append(server_spawn_item(drop.item, drop.qty, spot + Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)), 0, t.id))
	else:
		for r: Dictionary in st.remaining:
			spawned.append(server_spawn_item(r.item, r.qty, r.pos, r.ammo, t.id))
	st.items = spawned
	st.remaining = []
	var residents := 4 if t.military else 2 + _server_rng.randi() % 3
	for i in residents:
		var b: Dictionary = t.buildings[_server_rng.randi() % t.buildings.size()]
		var pos: Vector3 = b.pos + Vector3(_server_rng.randf_range(-7, 7), 0, _server_rng.randf_range(6, 9))
		pos.y = generator.height_at(pos.x, pos.z) + 0.6
		if streamer.is_loaded(TerrainStreamer.chunk_of(pos)):
			_server_spawn_infected(pos, _pick_infected_type())


func _deactivate_town(st: Dictionary) -> void:
	st.active = false
	var remaining: Array = []
	for it in st.items:
		if is_instance_valid(it) and not it.is_queued_for_deletion():
			var w := it as WorldItem
			remaining.append({"item": w.item_id, "qty": w.qty, "ammo": w.ammo, "pos": w.position})
			w.queue_free()
	st.items = []
	st.remaining = remaining


## Where loot appears inside each kind of building (model space, meters).
func _loot_spots(b: Dictionary) -> Array:
	var local: Array[Vector3] = []
	match String(b.model):
		"SM_Cabin":
			local = [Vector3(-1.7, 0.58, -2.6), Vector3(1.7, 0.58, -2.6), Vector3(1.8, 0.58, 1.2), Vector3(-1.6, 0.58, 0.8)]
		"SM_Tent_Military":
			local = [Vector3(-0.8, 0.05, -1.0), Vector3(0.8, 0.05, 0.6)]
		"SM_Car_Wreck":
			local = [Vector3(0.0, 0.05, -2.6)]
	var out: Array = []
	var basis := Basis(Vector3.UP, float(b.yaw))
	for l in local:
		out.append(Vector3(b.pos) + basis * l)
	return out


## Dev: --screenshot=path.png [--screenshot_at=seconds] saves a frame and quits.
func _aim_at_nearest_building() -> void:
	_screenshot_aimed = true
	if local_player == null:
		return
	var me := local_player.global_position
	var best := Vector3.INF
	for t in generator.towns_overlapping(Rect2(me.x - 300, me.z - 300, 600, 600)):
		for b: Dictionary in t.buildings:
			if me.distance_to(b.pos) < me.distance_to(best):
				best = b.pos
	if best != Vector3.INF:
		local_player.rotation.y = atan2(-(best.x - me.x), -(best.z - me.z)) + 0.35
		var pivot := local_player.get_node_or_null("CameraPivot") as Node3D
		if pivot:
			pivot.rotation.x = -0.12


func _take_screenshot() -> void:
	_screenshot_time = -1.0
	var path := String(Net.cli.screenshot)
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("[Screenshot] saved %s (%dx%d), chunks=%d" % [path, img.get_width(), img.get_height(), streamer.loaded_count()])
	get_tree().quit(0)


func _finish_autotest() -> void:
	_autotest_deadline = -1.0
	var lp := local_player
	print("[Autotest] done. players=%d infected=%d items=%d chunks=%d local=%s pos=%s" % [
		players_root.get_child_count(), infected_root.get_child_count(), items_root.get_child_count(),
		streamer.loaded_count(), lp != null, lp.global_position.round() if lp else Vector3.ZERO])
	if lp != null:
		print("[Autotest] stats=%s" % [lp.last_stats])
		print("[Autotest] inventory=%s" % [lp.last_inventory.get("stacks", [])])
	if multiplayer.is_server() and persistence != null:
		_save_all()
	get_tree().quit(0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and multiplayer.is_server() and persistence != null:
		_save_all()
