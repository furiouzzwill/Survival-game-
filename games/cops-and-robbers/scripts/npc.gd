extends CharacterBody3D
## A witness: a resident at home or a store clerk. They don't walk around; they notice,
## reach for a phone, and call the police unless you keep a gun on them.
const Body = preload("res://scripts/body.gd")

const SIGHT := 16.0
const CALL_TIME := 4.5

var role := "resident"
var building
var world
var body
var state := "idle"    # idle, alert, cower, done, dead
var call_t := 0.0
var calm_t := 0.0
var look_t := 0.0
var seen_masked := true
var hp := 40.0
var face_to := Vector3.ZERO
var face_t := 0.0

func setup(r: String, b, w, shirt: Color) -> void:
	role = r
	building = b
	world = w
	collision_layer = 8
	collision_mask = 1 | 16
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	body = Body.new()
	add_child(body)
	var skins := [Color(0.93, 0.78, 0.65), Color(0.72, 0.53, 0.38), Color(0.45, 0.31, 0.22), Color(0.85, 0.66, 0.5)]
	body.setup(shirt, Color(0.2, 0.22, 0.3).lerp(Color(0.4, 0.33, 0.25), randf()), skins.pick_random())
	add_to_group("witnesses")

func _physics_process(delta: float) -> void:
	if state == "dead":
		body.animate(delta, 0.0)
		return
	var p = world.player
	look_t -= delta
	if look_t <= 0.0:
		look_t = 0.2
		_look(p)
	match state:
		"idle":
			body.pose = "idle"
			if face_t > 0.0:
				face_t -= delta
				_face(face_to, delta)
		"alert":
			body.pose = "phone"
			_face(p.global_position, delta)
			if aimed_at(p):
				state = "cower"
				calm_t = 0.0
				Game.message.emit("They freeze with their hands up.", "info")
			else:
				call_t -= delta
				if call_t <= 0.0:
					_report()
		"cower":
			body.pose = "hands_up"
			_face(p.global_position, delta)
			var near: bool = p.global_position.distance_to(global_position) < 18.0
			if aimed_at(p) or (near and _can_see(p)):
				calm_t = 0.0
			else:
				calm_t += delta
				if calm_t > 8.0:
					state = "alert"
					call_t = CALL_TIME * 0.6
		"done":
			body.pose = "hands_up" if p.global_position.distance_to(global_position) < 8.0 else "idle"
	body.animate(delta, 0.0)

func _look(p) -> void:
	if p.dead:
		return
	if state == "idle" and _can_see(p) and _suspicious(p):
		state = "alert"
		call_t = CALL_TIME
		seen_masked = p.masked
		Game.message.emit("%s spotted you!" % ("The clerk" if role == "clerk" else "Someone inside"), "bad")
	elif state == "alert" and not p.masked and _can_see(p):
		seen_masked = false

func _suspicious(p) -> bool:
	if building.trespassing(p.global_position):
		return true
	if p.crime_act > 0.0 or p.drawn:
		return true
	return role == "clerk" and p.masked and building.contains(p.global_position, 1.0)

func _can_see(p) -> bool:
	var to: Vector3 = p.global_position - global_position
	var d := to.length()
	if d > SIGHT:
		return false
	var fwd := -global_basis.z
	if d > 2.5 and fwd.angle_to(Vector3(to.x, 0, to.z)) > deg_to_rad(75.0):
		return false
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.7, p.global_position + Vector3.UP * 1.3, 3)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func aimed_at(p) -> bool:
	if not (p.drawn and p.aiming) or p.global_position.distance_to(global_position) > 14.0:
		return false
	var cam: Camera3D = p.cam
	var to := (global_position + Vector3.UP * 1.2) - cam.global_position
	return (-cam.global_basis.z).angle_to(to) < deg_to_rad(9.0)

func hear(pos: Vector3) -> void:
	if state == "idle":
		face_to = pos
		face_t = 6.0

func _face(pos: Vector3, delta: float) -> void:
	var d := pos - global_position
	if Vector2(d.x, d.z).length() < 0.1:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), minf(1.0, delta * 5.0))

func _report() -> void:
	state = "done"
	var who := "The clerk" if role == "clerk" else "A resident"
	Game.add_heat(1, building.global_position + building.global_basis.z * 3.0, seen_masked, "%s called the cops%s" % [who, "" if seen_masked else " and saw your face"])
	world.police.dispatch()

func hit(dmg: float, _from) -> void:
	if state == "dead":
		return
	hp -= dmg
	if hp <= 0.0:
		state = "dead"
		body.pose = "down"
		collision_layer = 0
		Game.add_heat(3, global_position, world.player.masked, "Civilian shot")
		world.police.dispatch()
	elif state == "idle":
		state = "alert"
		call_t = 1.5
		seen_masked = world.player.masked
