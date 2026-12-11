extends CharacterBody3D
## A police officer. Responds to the last known position, chases on sight, cuffs you
## if you're close and not a threat, shoots only at high heat or at an armed suspect.
const Body = preload("res://scripts/body.gd")

const SIGHT := 30.0
const RUN := 5.9
const WALK := 2.6

var world
var agent: NavigationAgent3D
var body
var state := "respond"   # respond, chase, search, leave, dead
var hp := 100.0
var target := Vector3.ZERO
var repath := 0.0
var look := 0.0
var sees := false
var lost_t := 0.0
var search_t := 0.0
var shoot_cd := 1.2
var leave_t := 0.0
var stuck_t := 0.0
var stuck_from := Vector3.ZERO
var dead_t := 0.0
var flash: OmniLight3D

func setup(w) -> void:
	world = w
	collision_layer = 8
	collision_mask = 1 | 2 | 16
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.27   # under the navmesh's 0.3 agent radius, so paths through doorways fit
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	body = Body.new()
	add_child(body)
	body.setup(Color(0.16, 0.22, 0.38), Color(0.1, 0.12, 0.2), [Color(0.9, 0.75, 0.62), Color(0.55, 0.39, 0.27), Color(0.36, 0.25, 0.18)].pick_random(), Color(0.1, 0.13, 0.24))
	flash = OmniLight3D.new()
	flash.light_color = Color(1, 0.8, 0.4)
	flash.omni_range = 5.0
	flash.light_energy = 0.0
	flash.position = Vector3(0.33, 1.3, -0.7)
	body.add_child(flash)
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.7
	agent.target_desired_distance = 1.2
	agent.radius = 0.3
	agent.height = 1.8
	add_child(agent)
	add_to_group("cops")
	target = Game.last_known

func _physics_process(delta: float) -> void:
	if state == "dead":
		body.animate(delta, 0.0)
		dead_t += delta
		if dead_t > 40.0:
			world.police.remove_cop(self)
		return
	var p = world.player
	look -= delta
	if look <= 0.0:
		look = 0.15
		sees = not p.dead and _can_see(p)
		if sees:
			_on_sight(p)
	if Game.heat == 0 and state != "leave":
		state = "leave"
		leave_t = 0.0
		target = world.police.nearest_spawn(global_position)
	var speed := RUN
	var shooting := false
	var d: float = global_position.distance_to(p.global_position)
	match state:
		"respond":
			target = Game.last_known
			if global_position.distance_to(target) < 3.0:
				_start_search()
		"chase":
			target = p.global_position
			if not sees:
				lost_t += delta
				if lost_t > 1.5:
					_start_search()
			else:
				lost_t = 0.0
				var lethal: bool = Game.heat >= 5 or (Game.heat >= 3 and (p.drawn or Game.shot_at_cops))
				if lethal and d < 24.0 and d > 2.2:
					shooting = true
					speed = 0.0
					shoot_cd -= delta
					if shoot_cd <= 0.0:
						shoot_cd = randf_range(0.75, 1.15)
						_shoot(p, d)
				elif d < 1.7:
					speed = 0.6
					p.cuffing(delta)
		"search":
			speed = WALK * 1.3
			search_t += delta
			if agent.is_navigation_finished() or search_t > 6.0:
				search_t = 0.0
				var r := Game.last_known + Vector3(randf_range(-14, 14), 0, randf_range(-14, 14))
				target = NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, r)
		"leave":
			speed = WALK
			leave_t += delta
			if agent.is_navigation_finished() or leave_t > 45.0 or (leave_t > 6.0 and d > 45.0):
				world.police.remove_cop(self)
				return
	_move(speed, delta, shooting, p)
	flash.light_energy = maxf(0.0, flash.light_energy - delta * 40.0)

func _on_sight(p) -> void:
	if Game.heat > 0:
		Game.spotted(p.global_position)
		if state != "leave":
			state = "chase"
	elif p.vehicle != null and p.vehicle.reported:
		Game.add_heat(1, p.global_position, p.masked, "A cop ran your plate: stolen car")
		Game.spotted(p.global_position)
		state = "chase"
	elif p.crime_act > 0.0 or p.drawn or p.masked:
		var why := "A cop saw you breaking in" if p.crime_act > 0.0 else ("A cop saw your gun" if p.drawn else "A cop clocked your mask")
		Game.add_heat(1, p.global_position, p.masked, why)
		Game.spotted(p.global_position)
		state = "chase"

func _start_search() -> void:
	state = "search"
	search_t = 99.0

func _move(speed: float, delta: float, shooting: bool, p) -> void:
	repath -= delta
	if repath <= 0.0:
		repath = 0.3
		agent.target_position = target
	var dir := Vector3.ZERO
	if speed > 0.0 and not agent.is_navigation_finished():
		dir = agent.get_next_path_position() - global_position
		dir.y = 0.0
		dir = dir.normalized() if dir.length() > 0.05 else Vector3.ZERO
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	velocity.y = -0.5 if is_on_floor() else velocity.y - 18.0 * delta
	move_and_slide()
	var face := dir
	if shooting or (state == "chase" and sees):
		face = p.global_position - global_position
	if Vector2(face.x, face.z).length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-face.x, -face.z), minf(1.0, delta * 8.0))
	body.pose = "aim" if shooting else ("draw" if Game.heat >= 3 else "idle")
	body.gun_node.visible = Game.heat >= 3
	body.animate(delta, Vector2(velocity.x, velocity.z).length())
	stuck_t += delta
	if stuck_t > 1.5:
		if speed > 1.0 and global_position.distance_to(stuck_from) < 0.4 and not shooting:
			# caught on a corner: step along the path toward the next point, then repath
			var nxt := agent.get_next_path_position()
			var step := Vector3(nxt.x - global_position.x, 0, nxt.z - global_position.z)
			if step.length() > 0.05:
				global_position += step.limit_length(0.45) + Vector3(0, 0.05, 0)
			else:
				global_position += Vector3(randf_range(-0.6, 0.6), 0.2, randf_range(-0.6, 0.6))
			repath = 0.0
		stuck_t = 0.0
		stuck_from = global_position

func _can_see(p) -> bool:
	var to: Vector3 = p.global_position - global_position
	var dist := to.length()
	if dist > SIGHT:
		return false
	if dist > 3.0 and (-global_basis.z).angle_to(Vector3(to.x, 0, to.z)) > deg_to_rad(65.0 if state != "chase" else 100.0):
		return false
	var crouch: float = 0.8 if p.crouching else 1.3
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.65, p.global_position + Vector3.UP * crouch, 3)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _shoot(p, d: float) -> void:
	flash.light_energy = 6.0
	var move: float = Vector2(p.velocity.x, p.velocity.z).length()
	var chance := clampf(0.72 - d * 0.02 - move * 0.045, 0.12, 0.8)
	if randf() < chance:
		p.damage(15.0)

func hit(dmg: float, _from) -> void:
	if state == "dead":
		return
	hp -= dmg
	Game.shot_at_cops = true
	if Game.heat < 4:
		Game.add_heat(4 - Game.heat, global_position, world.player.masked, "You shot at a cop")
	if hp <= 0.0:
		state = "dead"
		body.pose = "down"
		body.gun_node.visible = false
		collision_layer = 0
		Game.add_heat(5 - Game.heat, global_position, world.player.masked, "Officer down")
	else:
		state = "chase"
