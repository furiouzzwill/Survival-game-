extends CharacterBody3D
## A car you can drive, and the police cruisers that chase you in one.
## Arcade handling: throttle and brake, steering that tightens up at speed, a handbrake
## for slides, crash damage and spinning wheels. The collision box floats CLEARANCE above
## the road and a ray keeps the car on the ground, so curbs, doorsteps and floors don't
## stop it, but walls, trees, people and other cars do.
## With ai = true it's a cruiser: it drives the road grid to where you were last seen,
## chases your car when it can see it, and drops an officer when you're on foot.
const Cop = preload("res://scripts/cop.gd")

const MAX_FWD := 24.0       # m/s, about 54 mph
const MAX_REV := 7.0
const ACCEL := 10.0
const BRAKE := 24.0
const COAST := 3.0
const HANDBRAKE := 16.0
const WHEELBASE := 2.9
const CLEARANCE := 0.25
const REPORT_AFTER := 90.0  # a stolen car is reported this long after you take it

var world
var kind := "sedan"         # sedan, van, police
var mine := false           # your own car: no heat for driving it
var hotwired := false
var stolen := false
var reported := false
var stolen_t := 0.0
var hp := 100.0
var speed := 0.0            # forward speed in m/s, negative when reversing
var steer := 0.0
var driver = null           # the player while they're in it
var spot                    # the interact node at the driver's door
var visual: Node3D
var wheels := {}
var spin := 0.0
var bake_body: StaticBody3D
var crash_cd := 0.0
var home_xf := Transform3D.IDENTITY

# what's pressing the pedals: the player, or the cruiser AI
var in_throttle := 0.0
var in_steer := 0.0
var in_handbrake := false

# cruiser AI
var ai := false
var mode := "drive"         # drive, pursue, parked, leave
var route: Array = []
var route_goal := Vector3.ZERO
var repath := 0.0
var sees := false
var look := 0.0
var lost_t := 0.0
var stuck_t := 0.0
var stuck_from := Vector3.ZERO
var reverse_t := 0.0
var life := 0.0

func setup(baked: bool) -> void:
	collision_layer = 16
	collision_mask = 1 | 2 | 4 | 8 | 16
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var size := Vector3(2.0, 1.55, 4.9) if kind == "van" else Vector3(1.8, 1.1, 4.5)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position.y = CLEARANCE + size.y * 0.5
	add_child(cs)
	for c in visual.get_children():
		var nm := String(c.name)
		for w in ["FL", "FR", "BL", "BR"]:
			if nm.ends_with("_Wheel_" + w):
				wheels[w] = c
	if baked:
		# a parked car is a hole in the navmesh, like any obstacle: this static copy is
		# only there while the navmesh bakes, then the world frees it
		bake_body = StaticBody3D.new()
		var bcs := CollisionShape3D.new()
		var bbs := BoxShape3D.new()
		bbs.size = Vector3(size.x, size.y + CLEARANCE, size.z)
		bcs.shape = bbs
		bcs.position.y = bbs.size.y * 0.5
		bake_body.add_child(bcs)
		add_child(bake_body)
	home_xf = global_transform if is_inside_tree() else transform

func after_bake() -> void:
	if bake_body != null:
		bake_body.queue_free()
		bake_body = null

func abs_speed() -> float:
	return absf(speed)

func mph() -> int:
	return int(round(absf(speed) * 2.237))

func wrecked() -> bool:
	return hp <= 0.0

## Back where it started, repaired: your car after a bust.
func reset_home() -> void:
	global_transform = home_xf
	speed = 0.0
	steer = 0.0
	hp = 100.0

# ---- frame -------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	crash_cd -= delta
	if stolen and not reported:
		stolen_t += delta
		if stolen_t > REPORT_AFTER:
			reported = true
	if ai:
		_ai(delta)
	elif driver == null:
		in_throttle = 0.0
		in_steer = 0.0
		in_handbrake = absf(speed) < 3.0
	_drive(delta)

func _drive(delta: float) -> void:
	var throttle := in_throttle if not wrecked() else 0.0
	if throttle > 0.0:
		if speed < -0.3:
			speed = move_toward(speed, 0.0, BRAKE * delta)
		elif speed < MAX_FWD * throttle:
			speed = move_toward(speed, MAX_FWD * throttle, ACCEL * delta)
		else:
			speed = move_toward(speed, MAX_FWD * throttle, COAST * delta)
	elif throttle < 0.0:
		if speed > 0.3:
			speed = move_toward(speed, 0.0, BRAKE * delta)
		else:
			speed = move_toward(speed, -MAX_REV, ACCEL * 0.6 * delta)
	else:
		speed = move_toward(speed, 0.0, COAST * delta)
	if in_handbrake:
		speed = move_toward(speed, 0.0, HANDBRAKE * delta)
	var lim := lerpf(0.62, 0.2, clampf(absf(speed) / MAX_FWD, 0.0, 1.0))
	steer = move_toward(steer, clampf(in_steer, -1.0, 1.0) * lim, 3.0 * delta)
	var yaw_rate := speed * tan(steer) / WHEELBASE
	if in_handbrake and absf(speed) > 4.0:
		yaw_rate *= 1.5
	rotation.y += yaw_rate * delta
	var fwd := -global_basis.z
	var before := global_position
	velocity = fwd * speed
	move_and_slide()
	var hit_speed := 0.0
	var hit_what = null
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		n.y = 0.0
		if n.length() < 0.1:
			continue
		var into := -(fwd * speed).dot(n.normalized())
		if into > hit_speed:
			hit_speed = into
			hit_what = c.get_collider()
	if get_slide_collision_count() > 0:
		var moved := global_position - before
		var real := Vector3(moved.x, 0.0, moved.z).dot(fwd) / maxf(delta, 0.001)
		if absf(real) < absf(speed):
			speed = real
	if hit_speed > 7.0 and crash_cd <= 0.0:
		crash_cd = 0.6
		_crash(hit_speed, hit_what)
	_ground(delta)
	spin -= speed * delta / 0.34
	for w in wheels:
		wheels[w].rotation = Vector3(spin, steer if w.begins_with("F") else 0.0, 0.0)

func _crash(hit_speed: float, _what) -> void:
	var was := hp
	hp = maxf(0.0, hp - (hit_speed - 5.0) * 4.0)
	if world != null:
		world.noise(global_position, 18.0, false)
	if driver != null and was > 0.0 and hp <= 0.0:
		Game.message.emit("The engine's dead. Get out and run.", "bad")
	elif driver != null and hit_speed > 12.0:
		Game.message.emit("Hard crash. The car's at %d%%." % int(hp), "bad")

## Keep the wheels on the ground: a ray down from above the car finds the road, curb,
## sidewalk or floor, and the car settles on it. Anything taller than the clearance is
## a wall to the collision box instead.
func _ground(delta: float) -> void:
	var from := global_position + Vector3.UP * 1.4
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.2, 1)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		global_position.y -= 9.0 * delta
		return
	var gy: float = hit.position.y
	if gy > global_position.y:
		global_position.y = minf(gy, global_position.y + 4.0 * delta)
	else:
		global_position.y = maxf(gy, global_position.y - 9.0 * delta)

# ---- cruiser AI ----------------------------------------------------------------------

func _ai(delta: float) -> void:
	life += delta
	var p = world.player
	var pv = p.vehicle
	var aim: Vector3 = pv.global_position if pv != null else p.global_position
	var d := global_position.distance_to(aim)
	look -= delta
	if look <= 0.0:
		look = 0.2
		sees = not p.dead and d < 45.0 and _clear_line(aim)
		if sees and Game.heat > 0:
			Game.spotted(aim)
		elif sees and pv != null and pv.reported and Game.heat == 0:
			Game.add_heat(1, aim, p.masked, "A cruiser ran your plate: stolen car")
			Game.spotted(aim)
	if Game.heat == 0 and mode != "leave":
		mode = "leave"
		_route_to(world.road_exit_far_from(aim))
	match mode:
		"drive":
			repath -= delta
			if repath <= 0.0 or route.is_empty():
				repath = 2.0
				_route_to(Game.last_known)
			if sees and pv != null and d < 40.0:
				mode = "pursue"
			elif pv == null and (d < 22.0 or (route.size() <= 1 and global_position.distance_to(route_goal) < 9.0)):
				_deploy()
				return
			_follow(delta)
		"pursue":
			if pv == null:
				if d < 22.0:
					_deploy()
					return
				mode = "drive"
				return
			lost_t = 0.0 if sees else lost_t + delta
			if lost_t > 3.0:
				mode = "drive"
				repath = 0.0
			var lead: Vector3 = aim + pv.velocity * 0.5
			_steer_at(lead, 1.0, delta)
		"parked":
			in_throttle = 0.0
			in_steer = 0.0
			in_handbrake = true
		"leave":
			_follow(delta)
			if life > 8.0 and (route.is_empty() or d > 70.0):
				world.police.remove_cruiser(self)

func _clear_line(to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.3, to + Vector3.UP * 1.2, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _route_to(goal: Vector3) -> void:
	route_goal = world.road_project(goal)
	route = world.road_route(global_position, route_goal)

func _follow(delta: float) -> void:
	while route.size() > 1 and Vector2(route[0].x - global_position.x, route[0].z - global_position.z).length() < 7.0:
		route.pop_front()
	if route.is_empty():
		in_throttle = 0.0
		in_handbrake = true
		return
	var near_end := route.size() == 1 and global_position.distance_to(route[0]) < 14.0
	_steer_at(route[0], 0.45 if near_end else 1.0, delta)
	if route.size() == 1 and global_position.distance_to(route[0]) < 4.0:
		route.clear()

func _steer_at(target: Vector3, power: float, delta: float) -> void:
	var to := target - global_position
	to.y = 0.0
	var fwd := -global_basis.z
	var ang := fwd.signed_angle_to(to.normalized(), Vector3.UP) if to.length() > 0.5 else 0.0
	in_handbrake = false
	if reverse_t > 0.0:
		reverse_t -= delta
		in_throttle = -1.0
		in_steer = -signf(ang)
		return
	in_steer = clampf(ang * 2.2, -1.0, 1.0)
	in_throttle = power * (0.45 if absf(ang) > 1.1 else 1.0)
	stuck_t += delta
	if stuck_t > 1.3:
		if global_position.distance_to(stuck_from) < 0.8 and in_throttle > 0.3:
			reverse_t = 1.1
		stuck_t = 0.0
		stuck_from = global_position

## Stop and send an officer out on foot, where you were last seen.
func _deploy() -> void:
	mode = "parked"
	var cop = Cop.new()
	world.add_child(cop)
	cop.global_position = global_transform * Vector3(-1.7, 0.2, 0.0)
	cop.setup(world)
	world.police.cops.append(cop)
