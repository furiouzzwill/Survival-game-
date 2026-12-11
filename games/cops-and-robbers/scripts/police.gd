extends Node3D
## Sends officers by heat level. On foot: they arrive by car at a road point away from you,
## head to the last known position, and leave once the heat is gone. In a car: cruisers
## drive the roads after you (scripts/vehicle.gd with ai on) and drop an officer when you
## get out.
const Cop = preload("res://scripts/cop.gd")

const WANT := [0, 1, 2, 3, 4, 6]
const WANT_CRUISERS := [0, 1, 1, 2, 2, 3]

var world
var spawns: Array = []    # [position, yaw]
var cops: Array = []
var cars: Array = []
var cruisers: Array = []
var cd := 0.0
var cd_cruiser := 0.0
var blink := 0.0

func _process(delta: float) -> void:
	cd -= delta
	cd_cruiser -= delta
	cops = cops.filter(func(c): return is_instance_valid(c))
	cruisers = cruisers.filter(func(c): return is_instance_valid(c))
	var active := cops.filter(func(c): return c.state != "dead" and c.state != "leave")
	var driving: bool = world.player.vehicle != null
	if driving:
		var chasing := cruisers.filter(func(c): return c.mode in ["drive", "pursue"])
		if Game.heat > 0 and chasing.size() < WANT_CRUISERS[Game.heat] and cd_cruiser <= 0.0:
			cd_cruiser = 4.0
			_spawn_cruiser()
	elif Game.heat > 0 and active.size() < WANT[Game.heat] and cd <= 0.0:
		cd = 2.5
		_spawn()
	if cops.is_empty() and not cars.is_empty() and Game.heat == 0:
		for c in cars:
			c.queue_free()
		cars.clear()
	blink += delta
	for c in cars + cruisers:
		for n in c.find_children("*Siren*", "MeshInstance3D", true, false):
			n.visible = fmod(blink, 0.5) < 0.3

func dispatch() -> void:
	cd = minf(cd, 0.6)

func _spawn() -> void:
	var lk: Vector3 = Game.last_known
	var cam: Camera3D = world.player.cam
	var best: Array = []
	for s in spawns:
		var d: float = s[0].distance_to(lk)
		if d < 26.0 or d > 75.0:
			continue
		var seen: bool = cam.is_position_in_frustum(s[0]) and s[0].distance_to(cam.global_position) < 45.0
		best.append([d + (60.0 if seen else 0.0) + randf() * 25.0, s])
	if best.is_empty():
		for s in spawns:
			best.append([absf(s[0].distance_to(lk) - 50.0), s])
	best.sort_custom(func(a, b): return a[0] < b[0])
	var s: Array = best[0][1]
	var car: Node3D = world.make_car("car_police", s[0], s[1], Color(0, 0, 0, 0), false)
	cars.append(car)
	var cop = Cop.new()
	world.add_child(cop)
	cop.global_position = s[0] + Basis(Vector3.UP, s[1]) * Vector3(1.6, 0.2, 0)
	cop.setup(world)
	cops.append(cop)

## A cruiser comes in on a road out of sight, 40 to 90 m from where you were last seen.
func _spawn_cruiser() -> void:
	var lk: Vector3 = Game.last_known
	var cam: Camera3D = world.player.cam
	var best: Array = []
	for s in spawns:
		var d: float = s[0].distance_to(lk)
		if d < 40.0 or d > 90.0:
			continue
		var seen: bool = cam.is_position_in_frustum(s[0]) and s[0].distance_to(cam.global_position) < 60.0
		best.append([d + (60.0 if seen else 0.0) + randf() * 20.0, s])
	if best.is_empty():
		for s in spawns:
			best.append([absf(s[0].distance_to(lk) - 60.0), s])
	best.sort_custom(func(a, b): return a[0] < b[0])
	var s: Array = best[0][1]
	var v = world.make_vehicle("car_police", Vector3(s[0].x, 0.0, s[0].z), s[1], Color(0, 0, 0, 0), false)
	v.ai = true
	v.mode = "drive"
	v.hotwired = true
	cruisers.append(v)

func remove_cruiser(v) -> void:
	cruisers.erase(v)
	world.vehicles.erase(v)
	v.queue_free()

func nearest_spawn(pos: Vector3) -> Vector3:
	var best: Vector3 = spawns[0][0]
	for s in spawns:
		if s[0].distance_to(pos) < best.distance_to(pos):
			best = s[0]
	return best

func remove_cop(c) -> void:
	cops.erase(c)
	c.queue_free()

func clear_all() -> void:
	for c in cops:
		if is_instance_valid(c):
			c.queue_free()
	cops.clear()
	for c in cars:
		c.queue_free()
	cars.clear()
	for v in cruisers:
		if is_instance_valid(v):
			world.vehicles.erase(v)
			v.queue_free()
	cruisers.clear()
