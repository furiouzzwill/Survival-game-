extends Node3D
## Builds the map from the Blender kit: the Elm Hollow district, where every house is a job
## and none is for sale (streets, houses, a corner store, a jeweler (closed this build), the
## police station, your garage), Route 9 east through the Outskirts past the pawn shop, the
## Sunset Motel and the Elm Court apartments, and Pine County: the land office, Ridge Rd and
## its fenced plots. Then it bakes navigation and
## spawns the player, witnesses and police. Homes are real rooms you walk into: the motel's
## twelve rooms and Elm Court's eight apartments each sit behind their own door, and only the
## one you rent opens for you. Stolen goods are sold face to face, out on Route 9: Marty at
## the pawn shop, Nico in motel room 206, and Dale in Elm Court's storage room.
const Items = preload("res://scripts/items.gd")
const Building = preload("res://scripts/building.gd")
const Interact = preload("res://scripts/interactable.gd")
const Npc = preload("res://scripts/npc.gd")
const Police = preload("res://scripts/police.gd")
const Player = preload("res://scripts/player.gd")
const Body = preload("res://scripts/body.gd")
const Hud = preload("res://ui/hud.gd")
const InvUI = preload("res://ui/inventory_ui.gd")
const PhoneUI = preload("res://ui/phone_ui.gd")
const CreatorUI = preload("res://ui/creator_ui.gd")
const Vehicle = preload("res://scripts/vehicle.gd")

const SIDINGS := [Color("9fb4c4"), Color("d9cba8"), Color("9aa88a"), Color("e6e2d8"), Color("b9b2a6"), Color("d8c27a"), Color("c99a86"), Color("8fa3a8")]
const CAR_PAINT := [Color("7a2d2a"), Color("2d4a6e"), Color("c9c7c0"), Color("3b3e42"), Color("5a6b45"), Color("b08a3e"), Color("1d1f22"), Color("8a8f96")]
const ROADS := [
	# [center, size] road slabs: main street, Elm Ave, Oak Ave, and three cross streets
	[Vector3(11, 0, 0), Vector2(180, 9)], [Vector3(11, 0, -46), Vector2(180, 9)], [Vector3(11, 0, 46), Vector2(180, 9)],
	[Vector3(-72, 0, 0), Vector2(9, 101)], [Vector3(17, 0, 0), Vector2(9, 101)], [Vector3(95, 0, 0), Vector2(9, 101)],
]
## Route 9 runs east from Elm Hollow's main street to Pine County; Ridge Rd is county gravel.
const HIGHWAY := [Vector3(240.5, 0, 0), Vector2(279, 9)]
const RIDGE_RD := [Vector3(262, 0, -17), Vector2(7, 162)]
const COUNTY_X := 185.0
## Pine County plots: rect is (x, z, width, depth) on the ground. Lots 1 to 3 are owned and
## built up to different tiers; 4 and 5 are for sale, with their build pads staked out.
const PLOTS := [
	{"id": 1, "rect": Rect2(216, -54, 38, 40), "gate": ["e", -30.0], "size": "homestead", "owner": "Hollis", "yard": Rect2(229, -37, 25, 13),
	 "build": [["KIT_farmhouse", Vector3(236, 0, -40), 0.0, "home"], ["KIT_barn", Vector3(229, 0, -30), PI * 0.5, "barn"], ["KIT_pole_garage", Vector3(244, 0, -24), PI, "garage"]],
	 "car": [Vector3(250, 0, -30.5), PI * 0.5], "bales": [Vector3(220, 0, -44), Vector3(221.5, 0, -46.5), Vector3(219.5, 0, -48)]},
	{"id": 2, "rect": Rect2(266, -44, 30, 30), "gate": ["w", -29.0], "size": "lot", "owner": "Dwyer", "yard": Rect2(266, -34, 24, 9),
	 "build": [["KIT_trailer", Vector3(282, 0, -38), 0.0, "home"], ["KIT_shed", Vector3(291.5, 0, -24), -PI * 0.5, "barn"]],
	 "car": [Vector3(276, 0, -28.5), PI * 0.5]},
	{"id": 3, "rect": Rect2(216, 14, 38, 40), "gate": ["e", 30.0], "size": "homestead", "owner": "Okafor", "yard": Rect2(228, 26, 26, 9),
	 "build": [["KIT_cabin", Vector3(238, 0, 40), PI, "home"], ["KIT_shed", Vector3(224, 0, 30), PI * 0.5, "barn"], ["KIT_carport", Vector3(246, 0, 24.5), 0.0, "garage"]],
	 "car": [Vector3(246, 0, 21), 0.0]},
	{"id": 4, "rect": Rect2(266, 14, 30, 30), "gate": ["w", 29.0], "size": "lot", "price": 40000,
	 "pads": [["Home pad", Rect2(268, 36, 14, 6)], ["Garage pad", Rect2(283, 24, 10, 10)]]},
	{"id": 5, "rect": Rect2(266, -98, 60, 44), "gate": ["w", -76.0], "size": "ranch", "price": 150000,
	 "pads": [["Home pad", Rect2(298, -96, 14, 10)], ["Barn pad", Rect2(270, -70, 14, 12)], ["Barn pad", Rect2(288, -70, 14, 12)],
			  ["Workshop pad", Rect2(314, -70, 9, 9)], ["Garage pad", Rect2(315, -85, 10, 10)]]},
]
const PLOT_PADS := {"lot": "home and garage pads", "homestead": "home, barn and garage pads", "ranch": "home, two barns, workshop and garage pads"}
## Car paint names, for the contracts board ("a maroon sedan on Oak Ave").
const PAINT_NAMES := ["maroon", "navy", "silver", "charcoal", "olive", "gold", "black", "grey"]

var kit: Node3D
var nav: NavigationRegion3D
var player
var police
var hud
var inv_ui
var creator
var phone
var buildings: Array = []
var safehouse
var spawn_xf := Transform3D.IDENTITY
var rng := RandomNumberGenerator.new()
var mats := {}
var neighbor_calls: Array = []
var home_doors := {}       # home id -> your front door
var home_spawns := {}      # home id -> where you wake up after a bust, by the bed
var buyers := {}           # buyer id -> the spot you deal with him at
var vehicles: Array = []   # every drivable car, parked or not
var my_car                 # yours: parked outside the garage
var home_buildings := {}   # home id -> its building
var home_tags := {"motel": "r104", "elm_court": "3B"}
var addon_nodes := {}      # home id -> [nodes built for its add-ons]
var road_nodes: Array = []
var road_links := {}       # node index -> [neighbor indices]
var plot_signs := {}       # lot id -> [its for-sale Label3D, its listing interact]
var chop := {}             # land home id ("lot4") -> {"b": building, "door": roll door, "bay": Vector3}
var contracts: Array = []  # [{"car": vehicle, "pay": int, "desc": String, "where": String}]
var contract_target        # the contract car marked on the minimap
var _door_t := 0.0

func _ready() -> void:
	rng.seed = 7
	seed(rng.seed)
	kit = (load("res://art/district_kit.glb") as PackedScene).instantiate()
	_environment()
	nav = NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.agent_radius = 0.3
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.3
	nm.agent_max_slope = 40.0
	nm.cell_size = 0.15
	nm.cell_height = 0.1
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.filter_baking_aabb = AABB(Vector3(-80, -1, -100), Vector3(420, 13, 166))
	nm.region_min_size = 4.0
	nav.navigation_mesh = nm
	add_child(nav)
	_ground_and_roads()
	_place_buildings()
	_parked_cars()
	_street_props()
	_boundary()
	_road_graph()
	for id in ["lot4", "lot5"]:
		_build_addons(id)
	nav.bake_navigation_mesh(false)
	for v in vehicles:
		v.after_bake()
	police = Police.new()
	police.world = self
	police.spawns = _road_spawns()
	add_child(police)
	refresh_contracts()
	player = Player.new()
	player.world = self
	add_child(player)
	player.respawn(spawn_xf)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.world = self
	layer.add_child(hud)
	inv_ui = InvUI.new()
	inv_ui.world = self
	layer.add_child(inv_ui)
	phone = PhoneUI.new()
	phone.world = self
	layer.add_child(phone)
	var top := CanvasLayer.new()
	top.layer = 5
	add_child(top)
	creator = CreatorUI.new()
	creator.world = self
	top.add_child(creator)
	# first launch: make your criminal before anything else
	if Game.look.is_empty() and Game.save_enabled:
		creator.open.call_deferred(true)
	Game.message.emit("Elm Hollow, 7:40 pm. Case a house, a parked car or the corner store. Tab: bag  P: phone  M: mask", "info")

func _material(key: String, c: Color, rough := 0.9, emit := 0.0) -> StandardMaterial3D:
	if not mats.has(key):
		var m := Body.mat(c, rough)
		if emit > 0.0:
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = emit
		mats[key] = m
	return mats[key]

# ---- environment -----------------------------------------------------------------

func _environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.22, 0.3, 0.48)
	sm.sky_horizon_color = Color(0.9, 0.66, 0.5)
	sm.ground_horizon_color = Color(0.5, 0.42, 0.38)
	sm.ground_bottom_color = Color(0.16, 0.15, 0.15)
	sm.sun_angle_max = 12.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.58, 0.6)
	env.fog_density = 0.0012
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-22, -128, 0)
	sun.light_color = Color(1.0, 0.78, 0.58)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)

func _slab(center: Vector3, size: Vector3, m: Material, collide := true, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = m
	mi.mesh = bm
	mi.position = center
	if collide:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		sb.add_child(cs)
		mi.add_child(sb)
	(parent if parent != null else nav).add_child(mi)
	return mi

func _ground_and_roads() -> void:
	_slab(Vector3(60, -0.25, 0), Vector3(900, 0.5, 700), _material("grass", Color(0.3, 0.38, 0.24)))
	var asphalt := _material("asphalt", Color(0.17, 0.17, 0.18), 0.95)
	var walk := _material("sidewalk", Color(0.62, 0.61, 0.57))
	var paint := _material("paint", Color(0.85, 0.78, 0.45), 0.7)
	for r in ROADS:
		var c: Vector3 = r[0]
		var s: Vector2 = r[1]
		_slab(c + Vector3(0, 0.005, 0), Vector3(s.x, 0.01, s.y), asphalt, false)
		var along_x := s.x > s.y
		var lo := (c.x - s.x * 0.5) if along_x else (c.z - s.y * 0.5)
		var hi := (c.x + s.x * 0.5) if along_x else (c.z + s.y * 0.5)
		var cuts := [-72.0, 17.0, 95.0] if along_x else [-46.0, 0.0, 46.0]
		for seg in _segments(lo, hi, cuts, 5.5):
			var mid: float = (seg[0] + seg[1]) * 0.5
			var ln: float = seg[1] - seg[0]
			for side in [-1, 1]:
				var off := (s.y if along_x else s.x) * 0.5 + 1.0
				var sc := Vector3(mid, 0.04, c.z + side * off) if along_x else Vector3(c.x + side * off, 0.04, mid)
				_slab(sc, Vector3(ln, 0.08, 2.0) if along_x else Vector3(2.0, 0.08, ln), walk, true)
		var n := int((s.x if along_x else s.y) / 6.0)
		for i in n:
			var t := -0.5 + (i + 0.5) / n
			var p := c + (Vector3(t * s.x, 0.012, 0) if along_x else Vector3(0, 0.012, t * s.y))
			_slab(p, Vector3(2.6, 0.005, 0.15) if along_x else Vector3(0.15, 0.005, 2.6), paint, false)
	# the lot behind the store and jeweler
	_slab(Vector3(48, 0.006, -29), Vector3(24, 0.01, 14), asphalt, false)
	_highway(asphalt, paint)

func _highway(asphalt: Material, paint: Material) -> void:
	var gravel := _material("gravel", Color(0.45, 0.42, 0.37), 0.95)
	var line := _material("edge_line", Color(0.86, 0.86, 0.82), 0.7)
	var hc: Vector3 = HIGHWAY[0]
	var hs: Vector2 = HIGHWAY[1]
	_slab(hc + Vector3(0, 0.005, 0), Vector3(hs.x, 0.01, hs.y), asphalt, false)
	for side in [-1, 1]:
		_slab(Vector3(hc.x + 3, 0.004, side * 5.6), Vector3(hs.x - 6, 0.008, 2.2), gravel, false)
		_slab(Vector3(hc.x + 3, 0.012, side * 4.15), Vector3(hs.x - 6, 0.004, 0.14), line, false)
	for i in int(hs.x / 9.0):
		_slab(Vector3(hc.x - hs.x * 0.5 + 4.5 + i * 9.0, 0.012, 0), Vector3(3.0, 0.005, 0.15), paint, false)
	# Ridge Rd, gravel, north and south of the highway
	var rc: Vector3 = RIDGE_RD[0]
	var rs: Vector2 = RIDGE_RD[1]
	var z0 := rc.z - rs.y * 0.5
	var z1 := rc.z + rs.y * 0.5
	for seg in [[z0, -4.5], [4.5, z1]]:
		_slab(Vector3(rc.x, 0.006, (seg[0] + seg[1]) * 0.5), Vector3(rs.x, 0.012, seg[1] - seg[0]), gravel, false)
	# the pawn shop's apron, the motel lot and the land office lot
	_slab(Vector3(115, 0.006, -7.8), Vector3(16, 0.012, 2.2), asphalt, false)
	_slab(Vector3(115, 0.04, -9.55), Vector3(14, 0.08, 1.3), _material("sidewalk", Color(0.62, 0.61, 0.57)), true)
	_slab(Vector3(150.5, 0.006, -9.25), Vector3(43, 0.012, 9.5), asphalt, false)
	for i in 11:
		_slab(Vector3(140.0 + i * 3.0, 0.014, -11.3), Vector3(0.12, 0.004, 5.0), line, false)
	_slab(Vector3(205, 0.006, -8.0), Vector3(20, 0.012, 7.0), gravel, false)
	# Elm Court's lot, on the south side of the highway
	_slab(Vector3(150, 0.006, 10.2), Vector3(30, 0.012, 7.0), asphalt, false)
	for i in 9:
		_slab(Vector3(138.0 + i * 3.0, 0.014, 11.0), Vector3(0.12, 0.004, 5.0), line, false)

func _segments(lo: float, hi: float, cuts: Array, gap: float) -> Array:
	var out: Array = []
	var a := lo
	for c in cuts:
		if c - gap > a and c - gap < hi:
			if c - gap - a > 2.0:
				out.append([a, c - gap])
		a = maxf(a, c + gap)
	if hi - a > 2.0:
		out.append([a, hi])
	return out

# ---- buildings -------------------------------------------------------------------

func _kit_copy(kit_name: String) -> Node3D:
	var k: Node3D = kit.get_node(kit_name).duplicate()
	k.transform = Transform3D.IDENTITY
	return k

func _place(kit_name: String, pos: Vector3, yaw: float, kind: String, label: String) -> Node3D:
	var b := Building.new()
	b.kind = kind
	b.label = label
	b.world = self
	b.transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	nav.add_child(b)
	var k := _kit_copy(kit_name)
	b.add_child(k)
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	b.add_child(sb)
	var markers := {}
	for c in k.get_children():
		if c is MeshInstance3D:
			var nm := String(c.name)
			if nm.ends_with("_Steps") or nm.ends_with("_Wire"):
				continue
			if nm.ends_with("_Ramp"):
				c.visible = false
			var cs := CollisionShape3D.new()
			cs.shape = c.mesh.create_trimesh_shape()
			sb.add_child(cs)
		elif c.name.begins_with("M_"):
			markers[_marker_key(c.name)] = c
	b.set_meta("markers", markers)
	b.set_meta("kit", k)
	buildings.append(b)
	return b

static func _marker_key(n: String) -> String:
	var key := n.substr(2)
	var rx := RegEx.create_from_string("_\\d{3}$")
	return rx.sub(key, "")

func _footprint(b: Node3D, x0: float, x1: float, depth: float, height: float) -> void:
	b.cx = (x0 + x1) * 0.5
	b.half_w = (x1 - x0) * 0.5
	b.depth = depth
	b.height = height

func _mesh(b: Node3D, role: String) -> MeshInstance3D:
	var k: Node3D = b.get_meta("kit")
	for c in k.get_children():
		if c is MeshInstance3D and String(c.name).ends_with("_" + role):
			return c
	return null

func _marker_xf(b: Node3D, key: String) -> Transform3D:
	var m: Node3D = b.get_meta("markers")[key]
	return b.global_transform * m.transform

func _spot(b: Node3D, key: String, kind: String, label := "") -> Node3D:
	var it := Interact.new()
	it.kind = kind
	it.label = label
	it.building = b
	it.world = self
	nav.add_child(it)
	it.global_transform = _marker_xf(b, key)
	return it

func _door(b: Node3D, key: String, w: float, h: float, col: Color, locked: bool, special := "") -> Node3D:
	var d := _spot(b, key, "door")
	d.locked = locked
	d.special = special
	d.make_door(w, h, col)
	return d

func _place_buildings() -> void:
	var house_kits := ["KIT_house_a", "KIT_house_b", "KIT_house_c"]
	var spots: Array = []
	for x in [-55.0, -38.0, -21.0, -4.0]:
		spots.append([Vector3(x, 0, -11), 0.0])     # main street, north side
		spots.append([Vector3(x, 0, 11), PI])       # main street, south side
		spots.append([Vector3(x, 0, -35), PI])      # Elm Ave, south side
		spots.append([Vector3(x, 0, 35), 0.0])      # Oak Ave, north side
	for x in [48.0, 66.0, 82.0]:
		spots.append([Vector3(x, 0, 11), PI])
	for x in [48.0, 66.0]:
		spots.append([Vector3(x, 0, 35), 0.0])
	# every house here is a job: none of them is ever for sale
	var n := 0
	for s in spots:
		n += 1
		_house(house_kits[n % 3], s[0], s[1], n)
	_store()
	_jeweler()
	_station()
	_garage()
	_pawn_shop()
	_elm_court()
	_motel()
	_county()

func _house(kit_name: String, pos: Vector3, yaw: float, n: int) -> void:
	var b := _place(kit_name, pos, yaw, "house", "House")
	b.label = "%d %s" % [100 + n * 4, "Elm Hollow Rd" if absf(pos.z) < 20 else ("Elm Ave" if pos.z < 0 else "Oak Ave")]
	var walls := _mesh(b, "Walls")
	walls.material_override = _material("siding%d" % (n % SIDINGS.size()), SIDINGS[(n * 3) % SIDINGS.size()])
	var home := rng.randf() < 0.55
	var col := Color(0.36, 0.22, 0.14).lerp(Color(0.55, 0.15, 0.12), rng.randf())
	_door(b, "door_front", 0.95, 2.1, col, true)
	_door(b, "door_back", 0.95, 2.1, Color(0.85, 0.85, 0.82), rng.randf() < 0.75)
	for key in ["loot_tv", "loot_kitchen", "loot_dresser", "loot_wardrobe"]:
		var t: String = key.substr(5)
		var it := _spot(b, key, "loot", {"tv": "TV stand", "kitchen": "kitchen drawers", "dresser": "dresser", "wardrobe": "wardrobe"}[t])
		it.table = t
	var sf := _spot(b, "safe", "safe", "safe")
	sf.table = "house_safe"
	if rng.randf() < 0.4:
		b.arm()
		_spot(b, "alarm_panel", "alarm")
		_alarm_sign(b)
	if home:
		_mesh(b, "Glass").material_override = _material("lit_window", Color(1.0, 0.78, 0.45), 0.3, 1.3)
		var count := 1 + int(rng.randf() < 0.4)
		for i in count:
			var npc := Npc.new()
			nav.add_child(npc)
			npc.global_transform = _marker_xf(b, "resident_%d" % (i + 1))
			npc.rotate_y(rng.randf_range(-PI, PI))
			npc.setup("resident", b, self, Color.from_hsv(rng.randf(), 0.35, 0.6))
			b.residents.append(npc)
	var dx: float = b.get_meta("markers")["door_front"].position.x
	_prop("KIT_prop_mailbox", b.global_transform * Vector3(dx + 1.8, 0, 4.0), b.rotation.y)
	if rng.randf() < 0.6:
		_prop("KIT_prop_tree", b.global_transform * Vector3(rng.randf_range(-5, 5), 0, -13.0), rng.randf() * TAU)

## A Label3D on a kit marker, reading toward the marker's front.
func _kit_label(k: Node3D, key: String, text: String, size: int, col: Color, px := 0.01) -> Label3D:
	var m: Node3D = null
	for c in k.get_children():
		if c.name.begins_with("M_") and _marker_key(c.name) == key:
			m = c
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.double_sided = false
	k.add_child(l)
	if m != null:
		l.transform = m.transform
		l.position += m.basis.z * 0.015
	return l

func _alarm_sign(b: Node3D) -> void:
	# A yard sign: the physical tell that this house has an alarm.
	var post := _slab(b.global_transform * Vector3(-4.6, 0.45, 2.6), Vector3(0.05, 0.9, 0.05), _material("signpost", Color(0.3, 0.3, 0.3)), false)
	var plate := _slab(Vector3(0, 0.45, 0), Vector3(0.5, 0.32, 0.03), _material("alarm_sign", Color(0.12, 0.3, 0.7), 0.5, 0.25), false, post)
	post.rotation.y = b.rotation.y
	var l := Label3D.new()
	l.text = "SAFEHOME\nprotected"
	l.font_size = 22
	l.pixel_size = 0.004
	l.modulate = Color(1, 1, 1)
	l.outline_size = 0
	l.position = Vector3(0, 0, 0.02)
	plate.add_child(l)

func _store() -> void:
	var b := _place("KIT_corner_store", Vector3(32, 0, -7), 0.0, "store", "Corner store")
	b.public = true
	b.back_rooms_z = -7.2
	b.half_w = 7.0
	b.depth = 10.0
	b.height = 3.6
	b.arm()
	_door(b, "door_front", 1.8, 2.3, Color(0.55, 0.7, 0.8), false)
	_door(b, "door_back", 1.0, 2.1, Color(0.4, 0.42, 0.44), true)
	_spot(b, "alarm_panel", "alarm")
	var r := _spot(b, "register", "register", "register")
	r.table = "register"
	for key in ["loot_shelf_1", "loot_shelf_2"]:
		var sh := _spot(b, key, "loot", "shelf")
		sh.table = "shelf"
	var br := _spot(b, "loot_backroom", "loot", "stock boxes")
	br.table = "backroom"
	var ss := _spot(b, "safe", "safe", "safe")
	ss.table = "store_safe"
	var clerk := Npc.new()
	nav.add_child(clerk)
	clerk.global_transform = _marker_xf(b, "clerk")
	clerk.setup("clerk", b, self, Color(0.2, 0.45, 0.35))
	b.residents.append(clerk)
	_sign(b, "sign", "ELM HOLLOW MART", Color(0.1, 0.35, 0.2), 48)
	_mesh(b, "Glass").material_override = _material("shop_glass", Color(0.85, 0.9, 0.8), 0.2, 0.5)

func _jeweler() -> void:
	var b := _place("KIT_jeweler", Vector3(50, 0, -7), 0.0, "jeweler", "Jeweler")
	b.half_w = 5.0
	b.height = 3.6
	_door(b, "door_front", 1.4, 2.3, Color(0.2, 0.18, 0.16), true, "reinforced")
	_door(b, "door_back", 1.0, 2.1, Color(0.3, 0.3, 0.32), true, "reinforced")
	_sign(b, "sign", "HALVERSON FINE JEWELRY", Color(0.85, 0.72, 0.4), 30)

func _station() -> void:
	var b := _place("KIT_police_station", Vector3(76, 0, -22), 0.0, "police", "Police station")
	b.half_w = 11.0
	b.depth = 14.0
	b.height = 4.2
	_door(b, "door_front", 2.4, 2.6, Color(0.45, 0.55, 0.62), true, "police")
	var m := Node3D.new()
	m.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(6, 0, -14))
	b.get_meta("kit").add_child(m)
	b.get_meta("markers")["door_back"] = m
	_door(b, "door_back", 1.0, 2.2, Color(0.4, 0.42, 0.44), true, "police")
	_sign(b, "sign", "ELM HOLLOW POLICE", Color(0.95, 0.95, 0.95), 40)
	for i in [1, 2, 4]:
		var xf := _marker_xf(b, "car_%d" % i)
		make_car("car_police", xf.origin, PI + 0.0, Color(0, 0, 0, 0), true)
	_slab(Vector3(76, 0.006, -12), Vector3(24, 0.01, 12), _material("asphalt", Color.BLACK), false)

func _garage() -> void:
	var b := _place("KIT_safehouse_garage", Vector3(30, 0, 8), PI, "safehouse", "Your garage")
	safehouse = b
	b.half_w = 3.5
	b.depth = 7.0
	b.height = 3.2
	b.public = true
	b.back_rooms_z = -99.0
	var rd := _spot(b, "door_roll", "garage_door")
	rd.make_door(3.0, 2.8, Color(0.55, 0.57, 0.58), true)
	_door(b, "door_side", 0.95, 2.1, Color(0.3, 0.33, 0.36), false)
	_spot(b, "stash", "stash", "stash")
	_spot(b, "bench", "bench", "workbench")
	spawn_xf = _marker_xf(b, "spawn")
	spawn_xf = Transform3D(Basis.IDENTITY, spawn_xf.origin + Vector3(0, 0.15, 0))
	var l := Label3D.new()
	l.text = "UNIT 4"
	l.font_size = 64
	l.pixel_size = 0.006
	l.modulate = Color(0.9, 0.85, 0.3)
	b.add_child(l)
	l.position = Vector3(0, 3.05, 0.2)

# ---- home add-ons ---------------------------------------------------------------------

## Keep a home's add-ons (racks, grow tables) in step with the run state: build the ones that
## are new, take away the ones that are gone (a raid), leave the rest alone. Called when
## you buy one, when a raid takes them, and at load.
func _build_addons(home: String) -> void:
	var have: Array = Game.addons(home)
	var keep: Array = []
	for n in addon_nodes.get(home, []):
		if is_instance_valid(n) and have.any(func(a): return is_same(a, n.get_meta("addon"))):
			keep.append(n)
		elif is_instance_valid(n):
			buildings.erase(n)
			if chop.has(home) and chop[home].b == n:
				chop.erase(home)
			n.queue_free()
	addon_nodes[home] = keep
	if home.begins_with("lot"):
		_build_land(home, have, keep)
		return
	if not home_buildings.has(home):
		return
	var b = home_buildings[home]
	var tag: String = home_tags[home]
	for a in have:
		if keep.any(func(n): return is_same(n.get_meta("addon"), a)):
			continue
		if a.type == "crypto_rack":
			var key := "rack%d_%s" % [a.slot, tag]
			var k := _kit_copy("KIT_crypto_rack")
			nav.add_child(k)
			k.global_transform = _marker_xf(b, key)
			var it := Interact.new()
			it.kind = "rack"
			it.label = "crypto rack"
			it.home_id = home
			it.slot = int(a.slot)
			it.world = self
			k.add_child(it)
			it.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.9, 0.42))
			# one status light per card: green running, red dead
			var leds: Array = []
			for i in 4:
				var led := _slab(Vector3(-0.39 + i * 0.26, 1.13, 0.23), Vector3(0.05, 0.03, 0.02), _material("led_ok", Color(0.3, 1.0, 0.45), 0.3, 4.0), false, k)
				leds.append(led)
			k.set_meta("leds", leds)
			var sb := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(1.2, 1.95, 0.55)
			cs.shape = bs
			cs.position.y = 0.98
			sb.add_child(cs)
			k.add_child(sb)
			k.set_meta("addon", a)
			var fan := _light(k.global_transform * Vector3(0, 1.1, 0.5), Color(0.4, 1.0, 0.55), 2.5, 0.5, k)
			fan.global_position = k.global_transform * Vector3(0, 1.1, 0.5)
			addon_nodes[home].append(k)
		elif a.type == "grow_table":
			var k := _kit_copy("KIT_grow_table")
			nav.add_child(k)
			k.global_transform = _marker_xf(b, "table%d_%s" % [a.slot, tag])
			var it := Interact.new()
			it.kind = "grow"
			it.label = "grow table"
			it.home_id = home
			it.slot = int(a.slot)
			it.world = self
			k.add_child(it)
			it.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.9, 0.9))
			var marks := _kit_markers(k)
			var plants: Array = []
			for i in Game.TABLE_PLANTS:
				var pl := _kit_copy("KIT_weed_plant")
				k.add_child(pl)
				pl.transform = marks["plant%d" % (i + 1)].transform
				pl.rotate_object_local(Vector3.UP, i * 1.7)
				pl.set_meta("size", 0.85)
				pl.visible = false
				plants.append(pl)
			k.set_meta("plants", plants)
			var sb := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(2.3, 1.0, 1.06)
			cs.shape = bs
			cs.position.y = 0.5
			sb.add_child(cs)
			k.add_child(sb)
			k.set_meta("addon", a)
			var grow := _light(Vector3.ZERO, Color(1.0, 0.82, 0.95), 3.6, 1.6, k)
			grow.position = marks["light"].transform.origin
			k.set_meta("grow_light", grow)
			addon_nodes[home].append(k)
			_update_table(k)

## Your land in Pine County: the plot sign, and whatever you've built on its pads.
func _build_land(home: String, have: Array, keep: Array) -> void:
	_update_plot_sign(int(home.substr(3)))
	for a in have:
		if a.type == "chop_garage" and not keep.any(func(n): return is_same(n.get_meta("addon"), a)):
			var b := _build_chop(home)
			b.set_meta("addon", a)
			addon_nodes[home].append(b)
			if police != null:
				# built after the world was baked: police need the new walls in their navmesh
				nav.bake_navigation_mesh(true)

## The chop garage on a lot's garage pad. Its roll-up door faces the lot's gate side, and
## opens by itself when you drive up with no heat.
func _build_chop(home: String) -> Node3D:
	var p := plot_def(int(home.substr(3)))
	var pr: Rect2 = p.pads.filter(func(d): return d[0] == "Garage pad")[0][1]
	var b := _place("KIT_chop_garage", Vector3(pr.position.x, 0, pr.get_center().y), -PI * 0.5, "chop", "Your chop garage")
	_footprint(b, -5, 5, 10, 4.2)
	b.public = true
	var door := _spot(b, "door", "garage_door")
	door.home_id = home
	door.make_door(4.0, 3.4, Color(0.8, 0.8, 0.76), true)
	var bay := _spot(b, "bay_use", "bay", "the bay")
	bay.home_id = home
	var board := _spot(b, "board", "board", "contracts board")
	board.home_id = home
	var bin := _spot(b, "bin", "home_stash", "parts bin")
	bin.home_id = home
	_sign(b, "sign", "PINE COUNTY AUTO", Color(0.95, 0.88, 0.7), 30)
	for key in ["light1", "light2"]:
		_light(_marker_xf(b, key).origin, Color(0.92, 0.97, 1.0), 9.0, 1.2)
	_light(_marker_xf(b, "porch_light").origin, Color(1.0, 0.8, 0.55), 8.0, 1.0)
	chop[home] = {"b": b, "door": door, "bay": _marker_xf(b, "bay").origin}
	return b

## The car standing in a garage's bay, if any (parked, nobody in it).
func car_in_bay(home: String):
	if not chop.has(home):
		return null
	var at: Vector3 = chop[home].bay
	for v in vehicles:
		if is_instance_valid(v) and not v.ai and v.driver == null and Vector2(v.global_position.x - at.x, v.global_position.z - at.z).length() < 2.6:
			return v
	return null

## Three cars wanted by the buyer behind the contracts board: parked cars somewhere on
## the map, picked so they're spread out. A finished contract is replaced by a new one.
func refresh_contracts() -> void:
	contracts = contracts.filter(func(c): return is_instance_valid(c.car))
	var pool: Array = vehicles.filter(func(v): return v.spot != null and v.spot.kind == "car" and not v.mine and not v.stolen and not contracts.any(func(c): return c.car == v))
	while contracts.size() < 3 and not pool.is_empty():
		var v = pool[rng.randi() % pool.size()]
		pool.erase(v)
		contracts.append({"car": v, "pay": 1800 + rng.randi_range(0, 24) * 50, "desc": "%s sedan" % _paint_name(v), "where": place_name(v.home_xf.origin)})
	if contract_target != null and not contracts.any(func(c): return c.car == contract_target):
		contract_target = null

func contract_for(v):
	for c in contracts:
		if c.car == v:
			return c
	return null

func _paint_name(v) -> String:
	return PAINT_NAMES[int(v.get_meta("paint_i", 0)) % PAINT_NAMES.size()]

## Where something is, the way a buyer would put it.
func place_name(pos: Vector3) -> String:
	if pos.x > COUNTY_X:
		return "Pine County"
	if pos.x > 95.0:
		return "Route 9, by the %s" % ("pawn shop" if pos.x < 130 else ("motel" if pos.z < 0 else "Elm Court lot"))
	if absf(pos.z) < 20.0:
		return "Elm Hollow Rd"
	return "Elm Ave" if pos.z < 0 else "Oak Ave"

## Hand a contract car over in your bay: the buyer's driver takes it and leaves an envelope.
func deliver_car(home: String) -> int:
	var v = car_in_bay(home)
	var c = contract_for(v) if v != null else null
	if c == null or not v.stolen:
		return 0
	if Game.heat > 0:
		Game.message.emit("Not with heat on you. Lose it first.", "bad")
		return 0
	var env := Items.make("envelope")
	env.amt = int(c.pay)
	if not Game.carry.add(env) and not Game.home_stash(home).add(env):
		Game.money += int(c.pay)
		Game.money_changed.emit()
	Game.stats.sold += int(c.pay)
	Game.gear_changed.emit()
	Game.message.emit("The buyer's driver took the %s and left %s in an envelope. Get it to a stash." % [c.desc, Items.money(int(c.pay))], "good")
	retire_car(v)
	Game.save_game()
	return int(c.pay)

## Strip a stolen car in your bay: rims, the catalytic converter and maybe the stereo go in
## the parts bin (or your bag), and what's left of it is gone by morning.
func strip_car(home: String) -> Array:
	var v = car_in_bay(home)
	if v == null or not v.stolen or v.mine:
		return []
	if Game.heat > 0:
		Game.message.emit("Not with heat on you. Lose it first.", "bad")
		return []
	var parts: Array = [Items.make("rims"), Items.make("catalytic")]
	if rng.randf() < 0.5:
		parts.append(Items.make("car_stereo"))
	var lost := 0
	for it in parts:
		if not Game.home_stash(home).add(it) and not Game.carry.add(it):
			lost += 1
	Game.gear_changed.emit()
	var names: Array = parts.map(func(it): return String(Items.def(it).name).to_lower())
	Game.message.emit("Stripped: %s. They're in the parts bin.%s" % [", ".join(names), "" if lost == 0 else " %d didn't fit anywhere." % lost], "good")
	retire_car(v)
	Game.save_game()
	return parts

## A car that's been handed over or stripped is gone. Another one turns up in its old
## spot, a different colour, locked, nobody looking for it.
func retire_car(v) -> void:
	var i := (int(v.get_meta("paint_i", 0)) + 3) % CAR_PAINT.size()
	v.set_meta("paint_i", i)
	for c in v.visual.get_children():
		if String(c.name).ends_with("_Body"):
			c.material_override = _material("paint%s" % CAR_PAINT[i].to_html(false), CAR_PAINT[i], 0.35)
	v.reset_home()
	v.stolen = false
	v.reported = false
	v.stolen_t = 0.0
	v.hotwired = false
	if v.spot != null:
		v.spot.locked = true
		v.spot.searched = false
	if contract_target == v:
		contract_target = null
	contracts = contracts.filter(func(c): return c.car != v)
	refresh_contracts()

## Roll-up doors on your land open by themselves when you drive up, unless you bring heat.
func _chop_doors() -> void:
	for home in chop:
		var d = chop[home].door
		if not is_instance_valid(d) or d.is_open or player.vehicle == null:
			continue
		if player.global_position.distance_to(d.global_position) < 14.0:
			if Game.heat > 0:
				if not d.get_meta("warned", false):
					d.set_meta("warned", true)
					Game.message.emit("Not opening up with heat on you: you'd lead them right to your land.", "bad")
			else:
				d.set_meta("warned", false)
				d.set_open(true)

## The markers inside one kit copy, by name (M_plant1 -> "plant1").
func _kit_markers(k: Node3D) -> Dictionary:
	var out := {}
	for c in k.get_children():
		if String(c.name).begins_with("M_"):
			out[_marker_key(String(c.name))] = c
	return out

## Show a table's plants as they are: seedlings grow to full size by three quarters of the
## way, buds show from flowering, orange hairs when they're nearly ready. Dry plants yellow,
## dead ones go brown and slump. The grow light dims when turned down and goes off empty.
func _update_table(k: Node3D) -> void:
	var a: Dictionary = k.get_meta("addon")
	var plants: Array = k.get_meta("plants")
	for i in plants.size():
		var pl: Node3D = plants[i]
		if i >= a.plants.size():
			pl.visible = false
			continue
		var st: Dictionary = a.plants[i]
		pl.visible = true
		var g: float = st.g
		var sc := lerpf(0.18, 1.0, minf(g / 0.75, 1.0)) * float(pl.get_meta("size", 1.0))
		var dead: bool = st.hp <= 0.0
		pl.scale = Vector3(sc, sc * (0.7 if dead else 1.0), sc)
		var leaf_mat = null
		if dead:
			leaf_mat = _material("leaf_dead", Color(0.42, 0.32, 0.2), 0.9)
		elif a.water <= 0.0 or st.hp < 0.6:
			leaf_mat = _material("leaf_dry", Color(0.55, 0.58, 0.22), 0.8)
		for c in pl.get_children():
			if not c is MeshInstance3D:
				continue
			var nm := String(c.name)
			if nm.ends_with("_Leaf"):
				c.material_override = leaf_mat
			elif nm.ends_with("_Bud"):
				c.visible = g >= 0.6 and not dead
			elif nm.ends_with("_Pistil"):
				c.visible = g >= 0.85 and not dead
	var lit: bool = Game.table_live(a) > 0
	var grow: OmniLight3D = k.get_meta("grow_light")
	grow.visible = lit
	grow.light_energy = 0.8 if a.quiet else 1.6
	for c in k.get_children():
		if c is MeshInstance3D and String(c.name).ends_with("_GrowGlow"):
			c.material_override = null if lit else _material("grow_off", Color(0.2, 0.2, 0.22), 0.6)

func _update_addon_lights() -> void:
	for home in addon_nodes:
		for k in addon_nodes[home]:
			if is_instance_valid(k) and k.has_meta("plants"):
				_update_table(k)
			if not is_instance_valid(k) or not k.has_meta("leds"):
				continue
			var a: Dictionary = k.get_meta("addon")
			var leds: Array = k.get_meta("leds")
			for i in 4:
				var dead: bool = a.gpus[i] <= 0.0
				leds[i].material_override = _material("led_dead" if dead else ("led_quiet" if a.quiet else "led_ok"), Color(1.0, 0.2, 0.15) if dead else (Color(1.0, 0.75, 0.2) if a.quiet else Color(0.3, 1.0, 0.45)), 0.3, 4.0)

# ---- buyers: face to face, out on Route 9 -------------------------------------------

## A buyer: someone standing by a counter or table, and the spot you deal with him at.
func _buyer(id: String, spot_xf: Transform3D, stand_xf: Transform3D, look_at_pos: Vector3, shirt: Color) -> Node3D:
	var it := Interact.new()
	it.kind = "buyer"
	it.label = String(Game.BUYERS[id].who)
	it.buyer_id = id
	it.world = self
	nav.add_child(it)
	it.global_transform = spot_xf
	var guy := Body.new()
	nav.add_child(guy)
	guy.setup(shirt, Color(0.16, 0.16, 0.18), Color(0.6, 0.44, 0.32))
	guy.global_position = stand_xf.origin
	var flat := Vector3(look_at_pos.x, stand_xf.origin.y, look_at_pos.z)
	if flat.distance_to(stand_xf.origin) > 0.1:
		guy.look_at(flat, Vector3.UP)
	buyers[id] = it
	return it

## Route 9 Pawn & Loan: the first building past the town line. Marty works the counter
## under a camera; the counter runs wall to wall and the back door is steel.
func _pawn_shop() -> void:
	var b := _place("KIT_pawn_shop", Vector3(115, 0, -10.2), 0.0, "pawn", "Route 9 Pawn & Loan")
	_footprint(b, -6, 6, 10, 5.0)
	b.public = true
	b.back_rooms_z = -5.2
	_door(b, "door_front", 1.2, 2.3, Color(0.6, 0.66, 0.68), false)
	_door(b, "door_back", 1.0, 2.1, Color(0.3, 0.3, 0.32), true, "reinforced")
	var front := _marker_xf(b, "buyer").origin + b.global_basis.z * 1.0
	_buyer("pawn", _marker_xf(b, "buyer"), _marker_xf(b, "clerk"), front, Color(0.25, 0.3, 0.42))
	var sign := _sign(b, "sign", "PAWN", Color(1.0, 0.55, 0.2), 96)
	sign.shaded = false
	var sub := Label3D.new()
	sub.text = "ROUTE 9 PAWN & LOAN"
	sub.font_size = 30
	sub.pixel_size = 0.01
	sub.modulate = Color(0.95, 0.92, 0.85)
	sub.outline_size = 6
	sub.outline_modulate = Color(0, 0, 0, 0.6)
	nav.add_child(sub)
	sub.global_transform = _marker_xf(b, "sign")
	sub.global_position += b.global_basis.z * 0.12 + Vector3(0, -0.4, 0)
	sign.global_position += Vector3(0, 0.12, 0)
	for pair in [["win_l", "WE BUY\nELECTRONICS"], ["win_r", "TOOLS · GOLD\nLOANS"]]:
		var l := _sign(b, pair[0], pair[1], Color(1.0, 0.85, 0.3), 30)
		l.pixel_size = 0.011
		l.global_position = _marker_xf(b, pair[0]).origin + b.global_basis.z * 0.3
	_wall_label(b, "cam_sign", "SMILE\nYOU'RE ON CAMERA", 22, Color(0.85, 0.2, 0.15))
	var atm := _spot(b, "coin_atm", "coin_atm", "Coin ATM")
	atm.building = b
	var al := _sign(b, "coin_atm_sign", "COIN ATM", Color(1.0, 0.62, 0.2), 26)
	al.pixel_size = 0.0042
	al.global_transform = _marker_xf(b, "coin_atm_sign")
	al.global_position += al.global_basis.z * 0.03
	for key in ["light", "light_b"]:
		_light(_marker_xf(b, key).origin, Color(0.95, 0.97, 1.0), 9.0, 1.1)
	_light(_marker_xf(b, "sign").origin + b.global_basis.z * 2.5, Color(1.0, 0.55, 0.25), 9.0, 1.2)
	_robbable_car(Vector3(108.5, 0, -7.6), PI * 0.5, CAR_PAINT[5])

# ---- homes: Elm Court, the Sunset Motel ---------------------------------------------

func _light(pos: Vector3, col: Color, rng_m: float, energy: float, parent: Node = null) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.light_color = col
	o.omni_range = rng_m
	o.light_energy = energy
	(parent if parent != null else nav).add_child(o)
	o.global_position = pos
	return o

func _clerk(b: Node3D, key: String, shirt: Color) -> void:
	var c := Npc.new()
	nav.add_child(c)
	c.global_transform = _marker_xf(b, key)
	c.setup("clerk", b, self, shirt)
	b.residents.append(c)

func _elm_court() -> void:
	# out on Route 9 across from the motel: homes stay out of the district you rob
	var b := _place("KIT_elm_court", Vector3(150, 0, 16), PI, "apartments", "Elm Court")
	_footprint(b, -14, 14, 12, 10.5)
	b.public = true
	b.back_rooms_z = -99.0
	_door(b, "door_front", 1.3, 2.5, Color(0.55, 0.68, 0.75), false)
	_door(b, "door_stairs", 1.0, 2.1, Color(0.3, 0.32, 0.34), false)
	for f in [2, 3]:
		_door(b, "storage_%d" % f, 0.95, 2.1, Color(0.42, 0.44, 0.46), false)
		_door(b, "laundry_%d" % f, 0.95, 2.1, Color(0.42, 0.44, 0.46), false)
	for tag in ["1A", "1B", "2A", "2B", "2C", "3A", "3B", "3C"]:
		var mine: bool = tag == "3B"
		var d := _door(b, "unit_" + tag, 0.95, 2.1, Color(0.36, 0.24, 0.16), true, "home" if mine else "private")
		if mine:
			d.home_id = "elm_court"
			d.info_text = "Unit 3B. Lease it at the lobby desk: $400 a week, or $30,000 to buy."
			home_doors["elm_court"] = d
		else:
			d.info_text = "Unit %s. Someone else's apartment: nobody else gets in." % tag
		var l := Label3D.new()
		l.text = tag
		l.font_size = 26
		l.pixel_size = 0.004
		l.modulate = Color(0.85, 0.72, 0.4)
		l.outline_size = 0
		nav.add_child(l)
		var xf := _marker_xf(b, "unit_" + tag)
		l.global_transform = xf
		l.global_position = xf * Vector3(-0.8, 1.7, 0.12)
	var desk := _spot(b, "leasing", "desk", "leasing desk")
	desk.home_id = "elm_court"
	_home_room(b, "elm_court", "3B")
	home_buildings["elm_court"] = b
	# the upgrades laptop on 3B's workbench
	var bench := _marker_xf(b, "bench_3B")
	var lap := _slab(bench.origin + Vector3(0, 0.03, 0), Vector3(0.34, 0.02, 0.24), _material("laptop", Color(0.12, 0.12, 0.14)), false)
	lap.global_basis = bench.basis
	var lid := _slab(Vector3(0, 0.12, -0.12), Vector3(0.34, 0.22, 0.015), _material("laptop", Color.BLACK), false, lap)
	lid.rotation.x = 0.25
	_slab(Vector3(0, 0, 0.008), Vector3(0.3, 0.18, 0.002), _material("laptop_screen", Color(0.3, 0.65, 1.0), 0.3, 1.5), false, lid)
	var panel := _spot(b, "panel_3B", "upgrades", "home panel")
	panel.home_id = "elm_court"
	var up := _spot(b, "bench_3B", "upgrades", "laptop")
	up.home_id = "elm_court"
	Game.addons_changed.connect(_build_addons)
	_build_addons("elm_court")
	# Dale deals out of the 2nd-floor storage room, at a folding table under a bare bulb
	_buyer("dale", _marker_xf(b, "dale_table"), _marker_xf(b, "dale"), _marker_xf(b, "storage_2").origin, Color(0.45, 0.32, 0.2))
	_light(_marker_xf(b, "storagelight_2").origin, Color(1.0, 0.82, 0.55), 6.0, 1.1)
	_clerk(b, "clerk", Color(0.35, 0.3, 0.5))
	_sign(b, "sign", "ELM COURT", Color(0.92, 0.86, 0.7), 34)
	_wall_label(b, "stairs_sign", "STAIRS", 30, Color(0.9, 0.9, 0.9))
	_wall_label(b, "elevator_sign", "OUT OF ORDER", 18, Color(0.9, 0.3, 0.25))
	for key in ["light", "hall_2", "hallw_2", "halle_2", "hall_3", "hallw_3", "halle_3", "stairlight_1", "stairlight_2", "stairlight_3", "laundrylight_2", "laundrylight_3"]:
		_light(_marker_xf(b, key).origin, Color(1.0, 0.86, 0.66), 9.0, 1.1)
	_light(b.global_transform * Vector3(0, 2.6, 1.0), Color(1.0, 0.8, 0.55), 7.0, 1.0)
	for p in [[Vector3(143, 0, 10.6), 0.0], [Vector3(158.5, 0, 10.6), 0.0]]:
		_robbable_car(p[0], p[1], CAR_PAINT[(int(p[0].x) / 3) % CAR_PAINT.size()])

## Your room in a home building: the stash, the bed, its lights, and where you wake up.
func _home_room(b: Node3D, id: String, tag: String) -> void:
	var st := _spot(b, "stash_" + tag, "home_stash", "stash")
	st.home_id = id
	var bd := _spot(b, "bed_" + tag, "bed", "bed")
	bd.home_id = id
	for key in ["light_" + tag, "lightb_" + tag]:
		if b.get_meta("markers").has(key):
			_light(_marker_xf(b, key).origin, Color(1.0, 0.86, 0.68), 6.0, 1.2)
	var sp := _marker_xf(b, "spawn_" + tag)
	home_spawns[id] = Transform3D(Basis(Vector3.UP, sp.basis.get_euler().y), sp.origin + Vector3(0, 0.15, 0))

func _motel() -> void:
	var b := _place("KIT_motel", Vector3(150, 0, -16), 0.0, "motel", "Sunset Motel")
	_footprint(b, -19, 21.3, 8, 6.5)
	b.public = true
	b.back_rooms_z = -99.0
	_door(b, "door_office", 1.1, 2.2, Color(0.6, 0.7, 0.75), false)
	var desk := _spot(b, "desk", "desk", "front desk")
	desk.home_id = "motel"
	_clerk(b, "clerk", Color(0.6, 0.35, 0.25))
	for f in [1, 2]:
		for i in range(1, 7):
			var num: int = f * 100 + i
			var key := "room%d" % num
			var special := "home" if num == 104 else ("business" if num == 206 else "private")
			var d := _door(b, key, 0.95, 2.1, Color(0.17, 0.42, 0.43), num != 206, special)
			if num == 206:
				d.info_text = "Room 206."
			elif num == 104:
				d.home_id = "motel"
				d.info_text = "Room 104. Rent it at the office: $150 a week."
				home_doors["motel"] = d
			else:
				d.info_text = "Room %d. Someone else's room: nobody else gets in." % num
			var l := Label3D.new()
			l.text = str(num)
			l.font_size = 26
			l.pixel_size = 0.004
			l.modulate = Color(0.85, 0.72, 0.4)
			l.outline_size = 0
			nav.add_child(l)
			var xf := _marker_xf(b, key)
			l.global_transform = xf
			l.global_position = xf * Vector3(-0.8, 1.6, 0.16)
	_home_room(b, "motel", "r104")
	home_buildings["motel"] = b
	var panel := _spot(b, "panel_r104", "upgrades", "home panel")
	panel.home_id = "motel"
	# Nico buys jewelry out of room 206, upstairs. The sign in the window is all the advertising.
	var door206 := _marker_xf(b, "room206")
	_buyer("nico", _marker_xf(b, "table_r206"), _marker_xf(b, "host_r206"), door206.origin, Color(0.12, 0.12, 0.14))
	_light(_marker_xf(b, "light_r206").origin, Color(1.0, 0.85, 0.65), 6.0, 1.2)
	var tbl := _marker_xf(b, "table_r206").origin
	_slab(tbl + Vector3(0.12, 0.03, 0.05), Vector3(0.22, 0.04, 0.18), _material("scale", Color(0.2, 0.21, 0.23)), false)
	_slab(tbl + Vector3(-0.15, 0.02, -0.1), Vector3(0.16, 0.02, 0.07), _material("cash_bills", Color(0.42, 0.6, 0.4)), false)
	var gold := Label3D.new()
	gold.text = "WE BUY\nGOLD"
	gold.font_size = 40
	gold.pixel_size = 0.006
	gold.modulate = Color(0.85, 0.08, 0.06)
	gold.outline_size = 10
	gold.outline_modulate = Color(1.0, 0.95, 0.85)
	gold.shaded = false
	nav.add_child(gold)
	gold.global_transform = door206
	gold.global_position = door206 * Vector3(2.2, 1.55, 0.14)
	_sign(b, "sign", "SUNSET\nMOTEL", Color(0.75, 0.25, 0.12), 70)
	var v := _sign(b, "vacancy", "VACANCY", Color(1.0, 0.25, 0.18), 34)
	v.shaded = false
	for key in ["light_1", "light_2", "light_3"]:
		_light(_marker_xf(b, key).origin, Color(1.0, 0.8, 0.55), 9.0, 1.1)
	_light(_marker_xf(b, "sign").origin + Vector3(0, 0, 2.0), Color(1.0, 0.55, 0.3), 9.0, 1.4)
	_light(b.global_transform * Vector3(-15.2, 2.9, -4.5), Color(1.0, 0.9, 0.75), 7.0, 1.0)
	for p in [[Vector3(145, 0, -11.3), PI], [Vector3(160, 0, -11.3), PI]]:
		_robbable_car(p[0], p[1], CAR_PAINT[(int(p[0].x) / 5) % CAR_PAINT.size()])

func _wall_label(b: Node3D, key: String, text: String, size: int, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.006
	l.modulate = col
	l.outline_size = 4
	l.outline_modulate = Color(0, 0, 0, 0.5)
	nav.add_child(l)
	var xf := _marker_xf(b, key)
	l.global_transform = xf
	l.global_position += xf.basis.z * 0.03

# ---- Pine County -------------------------------------------------------------------

func _county() -> void:
	var b := _place("KIT_land_office", Vector3(205, 0, -14), 0.0, "office", "Land office")
	_footprint(b, -6, 6, 9, 5.2)
	b.public = true
	b.back_rooms_z = -4.9
	_door(b, "door_front", 1.0, 2.15, Color(0.36, 0.26, 0.18), false)
	var desk := _spot(b, "desk", "desk", "land office desk")
	desk.home_id = "land"
	_clerk(b, "clerk", Color(0.55, 0.5, 0.35))
	_sign(b, "sign", "PINE COUNTY LAND OFFICE", Color(0.95, 0.9, 0.75), 22)
	_wall_label(b, "map", "PINE COUNTY PLOTS", 20, Color(0.15, 0.15, 0.12))
	_light(_marker_xf(b, "light").origin, Color(1.0, 0.88, 0.7), 8.0, 1.1)
	_light(_marker_xf(b, "porch_light").origin, Color(1.0, 0.8, 0.55), 6.0, 0.9)
	# the county line, and the far end of Route 9
	var cs := _prop("KIT_prop_county_sign", Vector3(COUNTY_X + 3, 0, 9.0), -PI * 0.5)
	_kit_label(cs, "text", "WELCOME TO\nPINE COUNTY", 64, Color(0.96, 0.92, 0.8), 0.01)
	for z in [-2.4, 2.4]:
		var bar := _prop("KIT_prop_barricade", Vector3(337, 0, z), -PI * 0.5)
		if z < 0:
			_kit_label(bar, "text", "ROAD CLOSED\nBRIDGE OUT", 40, Color(0.95, 0.95, 0.92), 0.008)
	for p in PLOTS:
		_plot(p)

func _plot(p: Dictionary) -> void:
	var r: Rect2 = p.rect
	var gravel := _material("gravel", Color.BLACK)
	var yard := _material("yard_dirt", Color(0.42, 0.37, 0.3), 0.95)
	# fence with a gate gap toward Ridge Rd, and a gravel driveway through it
	var gate_side: String = p.gate[0]
	var gate_z: float = p.gate[1]
	var corners := [Vector3(r.position.x, 0, r.position.y), Vector3(r.end.x, 0, r.position.y), Vector3(r.end.x, 0, r.end.y), Vector3(r.position.x, 0, r.end.y)]
	var sides := {"n": [corners[0], corners[1]], "e": [corners[1], corners[2]], "s": [corners[2], corners[3]], "w": [corners[3], corners[0]]}
	var fence_xf: Array = []
	for side in sides:
		var a: Vector3 = sides[side][0]
		var c: Vector3 = sides[side][1]
		var runs := [[a, c]]
		if side == gate_side:
			var g := Vector3(a.x, 0, gate_z)
			var dir := (c - a).normalized()
			runs = [[a, g - dir * 2.5], [g + dir * 2.5, c]]
		for run in runs:
			_fence_run(run[0], run[1], fence_xf)
	_scatter("KIT_prop_wire_fence", fence_xf)
	var gx: float = r.position.x if gate_side == "w" else r.end.x
	var road_x: float = RIDGE_RD[0].x + (RIDGE_RD[1].x * 0.5 if gate_side == "w" else -RIDGE_RD[1].x * 0.5)
	_slab(Vector3((gx + road_x) * 0.5, 0.008, gate_z), Vector3(absf(gx - road_x) + 0.5, 0.012, 4.5), gravel, false)
	var plot_label := "Lot %d" % p.id
	if p.has("owner"):
		var yr: Rect2 = p.yard
		_slab(Vector3(yr.get_center().x, 0.007, yr.get_center().y), Vector3(yr.size.x, 0.012, yr.size.y), gravel, false)
		var mb := _prop("KIT_prop_mailbox", Vector3(gx + (-1.6 if gate_side == "w" else 1.6), 0, gate_z + 3.4), PI * 0.5 if gate_side == "e" else -PI * 0.5)
		var nm := Label3D.new()
		nm.text = String(p.owner).to_upper()
		nm.font_size = 20
		nm.pixel_size = 0.004
		nm.modulate = Color(0.95, 0.95, 0.9)
		nm.outline_size = 0
		nm.position = Vector3(0.26, 1.15, 0)
		nm.rotation.y = PI * 0.5
		mb.add_child(nm)
		for bd in p.build:
			var kb := _place(bd[0], bd[1], bd[2], "county", "%s %s" % [p.owner, bd[3]])
			var sz: Dictionary = {"KIT_farmhouse": [-6, 8.6, 9, 8.6], "KIT_barn": [-7, 7, 12, 8.8], "KIT_pole_garage": [-4.5, 4.5, 9, 5],
				"KIT_trailer": [-8, 8, 4.6, 3.5], "KIT_shed": [-2, 2, 3.2, 3], "KIT_cabin": [-5, 5.6, 8, 5], "KIT_carport": [-3.2, 3.2, 6.6, 3.2]}
			var f: Array = sz[bd[0]]
			_footprint(kb, f[0], f[1], f[2], f[3])
			var pad := kb.global_transform * Vector3(kb.cx, 0, -kb.depth * 0.5)
			var along := absf(sin(kb.rotation.y)) > 0.5
			var w: float = kb.half_w * 2.0 + 2.0
			var d: float = kb.depth + 2.0
			_slab(Vector3(pad.x, 0.009, pad.z), Vector3(d, 0.012, w) if along else Vector3(w, 0.012, d), gravel, false)
			var door_key := "door"
			var dk: Dictionary = kb.get_meta("markers")
			if dk.has(door_key):
				var dd := _spot(kb, door_key, "unit", "")
				dd.info_text = ("The %s place. Homes out here are private: nobody gets in." % p.owner) if bd[3] == "home" else ("%s's %s. Locked." % [p.owner, {"barn": "shed" if bd[0] == "KIT_shed" else "barn", "garage": "garage"}[bd[3]]])
			if dk.has("porch_light"):
				_light(_marker_xf(kb, "porch_light").origin, Color(1.0, 0.8, 0.55), 7.0, 0.9)
		if p.has("car"):
			_robbable_car(p.car[0], p.car[1], CAR_PAINT[(p.id * 3) % CAR_PAINT.size()])
		for bale in p.get("bales", []):
			var hb := _prop("KIT_prop_hay_bale", bale, rng.randf() * PI)
			_box_collider(hb, Vector3(1.2, 1.2, 1.2), Vector3(0, 0.6, 0))
		return
	# for sale: corner stakes, staked-out pads and a sign at the gate
	for c in corners:
		_prop("KIT_prop_corner_stake", c + Vector3(signf(r.get_center().x - c.x) * 0.6, 0, signf(r.get_center().y - c.z) * 0.6), 0.0)
	for pad in p.pads:
		var pr: Rect2 = pad[1]
		_slab(Vector3(pr.get_center().x, 0.008, pr.get_center().y), Vector3(pr.size.x, 0.012, pr.size.y), yard, false)
		for cx in [pr.position.x, pr.end.x]:
			for cz in [pr.position.y, pr.end.y]:
				_prop("KIT_prop_corner_stake", Vector3(cx, 0, cz), 0.0)
		var st := _prop("KIT_prop_plot_stake", Vector3(pr.get_center().x, 0, pr.end.y + 0.8), 0.0)
		st.scale = Vector3.ONE * 0.8
		_kit_label(st, "text", String(pad[0]).to_upper(), 30, Color(0.15, 0.15, 0.12), 0.005)
	var yaw := -PI * 0.5 if gate_side == "w" else PI * 0.5
	var sx: float = gx + (2.0 if gate_side == "w" else -2.0)
	var sign := _prop("KIT_prop_plot_stake", Vector3(sx, 0, gate_z), yaw)
	var sl := _kit_label(sign, "text", "", 26, Color(0.7, 0.14, 0.1), 0.0042)
	var it := Interact.new()
	it.kind = "listing"
	it.label = "plot sign"
	it.world = self
	nav.add_child(it)
	it.global_position = Vector3(sx, 1.0, gate_z)
	plot_signs[p.id] = [sl, it]
	_update_plot_sign(p.id)

## A plot's sign at the gate: for sale, or yours once you've bought it.
func _update_plot_sign(id: int) -> void:
	if not plot_signs.has(id):
		return
	var p := plot_def(id)
	var mine := Game.has_home("lot%d" % id)
	var l: Label3D = plot_signs[id][0]
	var it = plot_signs[id][1]
	if mine:
		l.text = "PRIVATE PROPERTY\nLOT %d\nKEEP OUT" % id
		l.modulate = Color(0.12, 0.12, 0.1)
		it.info_text = "Lot %d · your land · build on it at the Pine County Land Office" % id
	else:
		l.text = "FOR SALE\nLOT %d  ·  %s\n%s" % [id, String(p.size).to_upper(), Items.money(p.price)]
		l.modulate = Color(0.7, 0.14, 0.1)
		it.info_text = "Lot %d · a %s with %s · %s · sold at the Pine County Land Office" % [id, p.size, PLOT_PADS[p.size], Items.money(p.price)]

func plot_def(id: int) -> Dictionary:
	for p in PLOTS:
		if p.id == id:
			return p
	return {}

func _fence_run(a: Vector3, b: Vector3, xfs: Array) -> void:
	var L := a.distance_to(b)
	if L < 0.5:
		return
	var dir := (b - a) / L
	var basis := Basis(Vector3.UP, atan2(-dir.z, dir.x))
	var n := int(ceil(L / 4.0))
	for i in n:
		var seg := minf(4.0, L - i * 4.0)
		xfs.append(Transform3D(basis.scaled_local(Vector3(seg / 4.0, 1, 1)), a + dir * (i * 4.0)))
	xfs.append(Transform3D(basis.scaled_local(Vector3(0.001, 1, 1)), b))
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(L, 1.3, 0.2)
	cs.shape = bs
	sb.add_child(cs)
	nav.add_child(sb)
	sb.global_transform = Transform3D(basis, (a + b) * 0.5 + Vector3(0, 0.65, 0))

func _box_collider(n: Node3D, size: Vector3, at: Vector3) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = at
	sb.add_child(cs)
	n.add_child(sb)

## Many copies of a kit piece as MultiMeshes (fences, pines): cheap to draw.
func _scatter(kit_name: String, xfs: Array, parent: Node = null) -> void:
	var src: Node3D = kit.get_node(kit_name)
	for c in src.get_children():
		if c is MeshInstance3D:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = c.mesh
			mm.instance_count = xfs.size()
			for i in xfs.size():
				mm.set_instance_transform(i, xfs[i] * c.transform)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			(parent if parent != null else self).add_child(mmi)

func land_listings() -> void:
	phone.open_screen("land")

func _sign(b: Node3D, key: String, text: String, col: Color, size: int) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.01
	l.modulate = col
	l.outline_size = 6
	l.outline_modulate = Color(0, 0, 0, 0.6)
	nav.add_child(l)
	l.global_transform = _marker_xf(b, key)
	l.global_position += b.global_basis.z * 0.12
	return l

# ---- cars and props --------------------------------------------------------------

func make_car(kit_name: String, pos: Vector3, yaw: float, paint: Color, collide: bool) -> Node3D:
	var k := _kit_copy("KIT_" + kit_name)
	k.transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	if paint.a > 0.0:
		for c in k.get_children():
			if String(c.name).ends_with("_Body"):
				c.material_override = _material("paint%s" % paint.to_html(false), paint, 0.35)
	if collide:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(2.0, 1.5, 5.0) if kit_name == "car_van" else Vector3(1.8, 1.35, 4.6)
		cs.shape = bs
		cs.position.y = bs.size.y * 0.5
		sb.add_child(cs)
		k.add_child(sb)
		nav.add_child(k)
	else:
		add_child(k)
	return k

func _parked_cars() -> void:
	var places := [
		[Vector3(-48, 0, -3.2), -PI * 0.5], [Vector3(-26, 0, 3.2), PI * 0.5], [Vector3(-9, 0, -3.2), -PI * 0.5],
		[Vector3(6, 0, 3.2), PI * 0.5], [Vector3(40, 0, 3.2), PI * 0.5], [Vector3(60, 0, -3.2), -PI * 0.5],
		[Vector3(-50, 0, -42.8), -PI * 0.5], [Vector3(-16, 0, -49.2), PI * 0.5], [Vector3(-40, 0, 42.8), -PI * 0.5],
		[Vector3(-4, 0, 49.2), PI * 0.5], [Vector3(57, 0, 42.8), -PI * 0.5], [Vector3(20.2, 0, 26), PI],
	]
	var i := 0
	for p in places:
		i += 1
		_robbable_car(p[0], p[1], CAR_PAINT[i % CAR_PAINT.size()])
	# your own car, on the street outside the garage
	my_car = make_vehicle("car_sedan", Vector3(30, 0, 3.2), PI * 0.5, Color("3f6f73"), true)
	my_car.mine = true
	my_car.hotwired = true
	var it := Interact.new()
	it.kind = "car"
	it.label = "your car"
	it.world = self
	it.car_node = my_car
	my_car.spot = it
	my_car.add_child(it)
	it.transform = Transform3D(Basis.IDENTITY, Vector3(-1.15, 0, -0.2))

func _robbable_car(pos: Vector3, yaw: float, paint: Color) -> Node3D:
	var car := make_vehicle("car_sedan", pos, yaw, paint, true)
	car.set_meta("paint_i", maxi(0, CAR_PAINT.find(paint)))
	var it := Interact.new()
	it.kind = "car"
	it.label = "car"
	it.table = "car"
	it.world = self
	it.locked = true
	it.car_node = car
	it.car_alarm = rng.randf() < 0.35
	car.spot = it
	car.add_child(it)
	it.transform = Transform3D(Basis.IDENTITY, Vector3(-1.15, 0, -0.2))
	if it.car_alarm:
		var led := _slab(Vector3(0.3, 0.95, -0.95), Vector3(0.05, 0.03, 0.05), _material("led", Color(1, 0.1, 0.1), 0.3, 4.0), false, car.visual)
		led.add_to_group("blink")
	return car

## A car you can get into and drive (scripts/vehicle.gd). Parked ones sit in the navmesh
## bake as obstacles; police cruisers (baked = false) are added after it.
func make_vehicle(kit_name: String, pos: Vector3, yaw: float, paint: Color, baked: bool) -> Node3D:
	var v := Vehicle.new()
	v.world = self
	v.kind = {"car_van": "van", "car_police": "police"}.get(kit_name, "sedan")
	v.transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	var k := _kit_copy("KIT_" + kit_name)
	if paint.a > 0.0:
		for c in k.get_children():
			if String(c.name).ends_with("_Body"):
				c.material_override = _material("paint%s" % paint.to_html(false), paint, 0.35)
	v.add_child(k)
	v.visual = k
	(nav if baked else self).add_child(v)
	v.setup(baked)
	v.home_xf = v.global_transform
	vehicles.append(v)
	return v

# ---- the road grid, for police cruisers ---------------------------------------------

## Intersections and road ends: Elm Hollow's grid, Route 9 east, and Ridge Rd.
func _road_graph() -> void:
	var idx := {}
	var add := func(p: Vector3) -> int:
		var key := Vector2i(int(p.x), int(p.z))
		if not idx.has(key):
			idx[key] = road_nodes.size()
			road_nodes.append(p)
			road_links[idx[key]] = []
		return idx[key]
	var link := func(a: Vector3, b: Vector3) -> void:
		var i: int = add.call(a)
		var j: int = add.call(b)
		road_links[i].append(j)
		road_links[j].append(i)
	var xs := [-72.0, 17.0, 95.0]
	var zs := [-46.0, 0.0, 46.0]
	for z in zs:
		for k in 2:
			link.call(Vector3(xs[k], 0, z), Vector3(xs[k + 1], 0, z))
	for x in xs:
		for k in 2:
			link.call(Vector3(x, 0, zs[k]), Vector3(x, 0, zs[k + 1]))
	var hwy := [95.0, 150.0, 205.0, 262.0, 330.0]
	for k in hwy.size() - 1:
		link.call(Vector3(hwy[k], 0, 0), Vector3(hwy[k + 1], 0, 0))
	link.call(Vector3(262, 0, 0), Vector3(262, 0, -90))
	link.call(Vector3(262, 0, 0), Vector3(262, 0, 58))

## The closest point on any road to p.
func road_project(p: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var bd := INF
	for i in road_links:
		for j in road_links[i]:
			if j < i:
				continue
			var q := Geometry3D.get_closest_point_to_segment(Vector3(p.x, 0, p.z), road_nodes[i], road_nodes[j])
			var d := q.distance_to(Vector3(p.x, 0, p.z))
			if d < bd:
				bd = d
				best = q
	return best

func _nearest_node(p: Vector3) -> int:
	var best := 0
	for i in road_nodes.size():
		if road_nodes[i].distance_to(Vector3(p.x, 0, p.z)) < road_nodes[best].distance_to(Vector3(p.x, 0, p.z)):
			best = i
	return best

## Waypoints along the roads from `from` to `goal` (both on or near a road).
func road_route(from: Vector3, goal: Vector3) -> Array:
	var a := _nearest_node(from)
	var b := _nearest_node(goal)
	var dist := {a: 0.0}
	var prev := {}
	var open := [a]
	while not open.is_empty():
		open.sort_custom(func(x, y): return dist[x] < dist[y])
		var u: int = open.pop_front()
		if u == b:
			break
		for v in road_links[u]:
			var nd: float = dist[u] + road_nodes[u].distance_to(road_nodes[v])
			if not dist.has(v) or nd < dist[v]:
				dist[v] = nd
				prev[v] = u
				open.append(v)
	var path: Array = []
	var c := b
	while c != a and prev.has(c):
		path.push_front(road_nodes[c])
		c = prev[c]
	# skip the first node if we're already past it toward the next one
	var start: Vector3 = road_nodes[a]
	if path.is_empty() or Vector3(from.x, 0, from.z).distance_to(path[0]) > start.distance_to(path[0]):
		path.push_front(start)
	path.append(goal)
	return path

## A road end well away from p, where a cruiser can leave.
func road_exit_far_from(p: Vector3) -> Vector3:
	var best: Vector3 = road_nodes[0]
	for n in road_nodes:
		if road_links[road_nodes.find(n)].size() <= 2 and n.distance_to(p) > best.distance_to(p):
			best = n
	return best

func _prop(kit_name: String, pos: Vector3, yaw: float) -> Node3D:
	var k := _kit_copy(kit_name)
	k.transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	nav.add_child(k)
	if kit_name in ["KIT_prop_tree", "KIT_prop_street_lamp", "KIT_prop_mailbox", "KIT_prop_dumpster", "KIT_prop_hydrant"]:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = {"KIT_prop_tree": 0.25, "KIT_prop_street_lamp": 0.12, "KIT_prop_mailbox": 0.3, "KIT_prop_dumpster": 1.0, "KIT_prop_hydrant": 0.18}[kit_name]
		cyl.height = {"KIT_prop_tree": 2.6, "KIT_prop_street_lamp": 6.0, "KIT_prop_mailbox": 1.2, "KIT_prop_dumpster": 1.4, "KIT_prop_hydrant": 0.8}[kit_name]
		cs.shape = cyl
		cs.position.y = cyl.height * 0.5
		sb.add_child(cs)
		k.add_child(sb)
	return k

func _street_props() -> void:
	var lit := 0
	for x in range(-64, 92, 22):
		for side in [-1, 1]:
			var lamp := _prop("KIT_prop_street_lamp", Vector3(x + (11 if side > 0 else 0), 0, side * 6.2), 0.0 if side < 0 else PI)
			if lit < 14:
				lit += 1
				var o := OmniLight3D.new()
				o.light_color = Color(1.0, 0.82, 0.55)
				o.omni_range = 13.0
				o.light_energy = 1.4
				o.position = Vector3(0, 5.5, 1.15)
				lamp.add_child(o)
	for x in range(-60, 12, 24):
		for z in [-52.2, 52.2]:
			_prop("KIT_prop_street_lamp", Vector3(x, 0, z), 0.0 if z < 0 else PI)
	_prop("KIT_prop_dumpster", Vector3(36, 0, -19.5), 0.0)
	_prop("KIT_prop_dumpster", Vector3(56, 0, -36), PI * 0.5)
	_prop("KIT_prop_hydrant", Vector3(14, 0, -6.4), 0.0)
	_prop("KIT_prop_hydrant", Vector3(62, 0, 6.4), 0.0)
	for i in 12:
		_prop("KIT_prop_trash_can", Vector3(rng.randf_range(-64, 88), 0, [-6.6, 6.6].pick_random()), 0.0)

func _boundary() -> void:
	var inv := StandardMaterial3D.new()
	var walls := [
		# Elm Hollow, open on the east where Route 9 leaves town
		[Vector3(11, 2, -58), Vector3(200, 4, 1)], [Vector3(11, 2, 58), Vector3(200, 4, 1)], [Vector3(-82, 2, 0), Vector3(1, 4, 120)],
		[Vector3(104, 2, -46), Vector3(1, 4, 24)], [Vector3(104, 2, 46), Vector3(1, 4, 24)],
		# the Outskirts strip along the highway
		[Vector3(144.5, 2, -34), Vector3(81, 4, 1)], [Vector3(144.5, 2, 34), Vector3(81, 4, 1)],
		# Pine County, and the closed bridge at the far end of Route 9
		[Vector3(COUNTY_X, 2, -67), Vector3(1, 4, 66)], [Vector3(COUNTY_X, 2, 50), Vector3(1, 4, 32)],
		[Vector3(262.5, 2, -100), Vector3(155, 4, 1)], [Vector3(262.5, 2, 66), Vector3(155, 4, 1)], [Vector3(340, 2, -17), Vector3(1, 4, 166)],
	]
	for w in walls:
		var s := _slab(w[0], w[1], inv, true)
		s.visible = false
	# broadleaf trees round Elm Hollow (not across the highway)
	for i in 150:
		var side := i % 4
		var t := rng.randf()
		var p: Vector3
		match side:
			0: p = Vector3(lerpf(-84, 106, t), 0, rng.randf_range(-70, -56))
			1: p = Vector3(lerpf(-84, 106, t), 0, rng.randf_range(56, 70))
			2: p = Vector3(rng.randf_range(-96, -80), 0, lerpf(-60, 60, t))
			_: p = Vector3(rng.randf_range(102, 116), 0, lerpf(-60, 60, t))
		if p.x > 100 and p.z > -38 and p.z < 38:
			continue
		var tree := _prop("KIT_prop_tree", p, rng.randf() * TAU)
		tree.scale = Vector3.ONE * rng.randf_range(1.1, 1.8)
	# pines: the Outskirts edges, all through Pine County, and a thick belt outside it
	var pines: Array = []
	var solid := StaticBody3D.new()
	nav.add_child(solid)
	var tries := 0
	while pines.size() < 900 and tries < 20000:
		tries += 1
		var p := Vector3(rng.randf_range(104, 380), 0, rng.randf_range(-130, 96))
		var inside := _in_county(p) or (p.x < COUNTY_X and p.z > -34 and p.z < 34)
		if p.x < COUNTY_X and (p.z < -46 or p.z > 46):
			continue
		if not _pine_ok(p):
			continue
		var sc := rng.randf_range(0.8, 1.35)
		pines.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), p))
		if inside:
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.3 * sc
			cyl.height = 3.0
			cs.shape = cyl
			cs.position = p + Vector3(0, 1.5, 0)
			solid.add_child(cs)
	_scatter("KIT_prop_pine", pines)

func _in_county(p: Vector3) -> bool:
	return p.x > COUNTY_X and p.x < 340 and p.z > -100 and p.z < 66

## Keep trees off the roads, plots, lots and buildings, and thin them out in the open.
func _pine_ok(p: Vector3) -> bool:
	if absf(p.z) < 10.0:
		return false
	if absf(p.x - RIDGE_RD[0].x) < 7.0 and p.z > -104 and p.z < 70:
		return false
	if p.x < 180 and p.x > 122 and p.z > -27 and p.z < 0:
		return false
	if p.x < 126 and p.z > -26 and p.z < 0:
		return false
	if p.x < 174 and p.x > 126 and p.z > 0 and p.z < 31:
		return false
	if p.x > 192 and p.x < 220 and p.z > -30 and p.z < 0:
		return false
	for pl in PLOTS:
		if (pl.rect as Rect2).grow(3.0).has_point(Vector2(p.x, p.z)):
			return false
		var gz: float = pl.gate[1]
		if absf(p.z - gz) < 5.0 and absf(p.x - RIDGE_RD[0].x) < 14.0:
			return false
	if _in_county(p):
		return rng.randf() < 0.55
	return true

func _road_spawns() -> Array:
	var out: Array = []
	for x in range(-66, 92, 12):
		out.append([Vector3(x, 0.1, 2.2), -PI * 0.5])
		out.append([Vector3(x, 0.1, -43.8), PI * 0.5])
		out.append([Vector3(x, 0.1, 48.2), -PI * 0.5])
	for z in range(-40, 44, 12):
		for x in [-72.0, 17.0, 95.0]:
			out.append([Vector3(x + 2.2, 0.1, z), PI])
	for x in range(110, 334, 12):
		out.append([Vector3(x, 0.1, 2.2), -PI * 0.5])
		out.append([Vector3(x, 0.1, -2.2), PI * 0.5])
	for z in range(-92, 62, 12):
		if absf(z) > 8:
			out.append([Vector3(RIDGE_RD[0].x + 1.8, 0.1, z), PI])
	return out

# ---- events ------------------------------------------------------------------------

func ui_open() -> bool:
	return inv_ui.visible or phone.visible

## Sound that witnesses can hear. Loud noises in a neighborhood may get called in.
func noise(pos: Vector3, radius: float, loud: bool) -> void:
	for w in get_tree().get_nodes_in_group("witnesses"):
		if w.global_position.distance_to(pos) < radius:
			w.hear(pos)
	if loud:
		var chance := 0.35 if radius < 25.0 else 0.6
		if rng.randf() < chance:
			neighbor_calls.append({"t": 9.0, "pos": pos, "masked": player.masked})

func gunshot(pos: Vector3) -> void:
	noise(pos, 50.0, false)
	neighbor_calls.append({"t": 4.0, "pos": pos, "masked": player.masked, "shots": true})

func _process(delta: float) -> void:
	for c in neighbor_calls.duplicate():
		c.t -= delta
		if c.t <= 0.0:
			neighbor_calls.erase(c)
			if c.get("shots", false):
				Game.add_heat(1, c.pos, c.masked, "Shots fired. Someone called it in")
			else:
				Game.add_heat(1, c.pos, c.masked, "A neighbor heard the noise and called it in")
			police.dispatch()
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 1.2) < 0.15
	for n in get_tree().get_nodes_in_group("blink"):
		n.visible = blink
	_led_t -= delta
	if _led_t <= 0.0:
		_led_t = 0.5
		_update_addon_lights()
	_door_t -= delta
	if _door_t <= 0.0:
		_door_t = 0.25
		_chop_doors()

var _led_t := 0.0

func on_player_down(kind: String) -> void:
	hud.busted(kind)
	await get_tree().create_timer(2.6).timeout
	if kind == "arrested":
		Game.arrest()
	else:
		Game.kill()
	police.clear_all()
	if player.vehicle != null:
		player.exit_vehicle(true)
	# your car gets towed back to the garage, fixed up
	if my_car != null and is_instance_valid(my_car):
		my_car.reset_home()
	inv_ui.close()
	phone.close()
	var sh: String = Game.spawn_home
	if sh != "" and Game.has_home(sh) and home_spawns.has(sh):
		player.respawn(home_spawns[sh])
	else:
		player.respawn(spawn_xf)

func at_safehouse() -> bool:
	return safehouse.contains(player.global_position, 1.0)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_TAB, KEY_I:
				if phone.visible:
					phone.close()
				if inv_ui.visible:
					inv_ui.close()
				elif not player.dead:
					inv_ui.open_inventory()
			KEY_P:
				if inv_ui.visible:
					inv_ui.close()
				if phone.visible:
					phone.close()
				elif not player.dead:
					phone.open_phone()
			KEY_ESCAPE:
				if inv_ui.visible:
					inv_ui.close()
				elif phone.visible:
					phone.close()
				else:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_F1:
				hud.toggle_help()
