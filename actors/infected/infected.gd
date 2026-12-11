class_name Infected
extends CharacterBody3D
## The infected. All AI runs on the server; clients only see position, rotation
## and state, and animate from that.
##
## Senses: sight (cone + line of sight, shortened by fog, darkness and crouching)
## and hearing (NoiseBus events: gunshots, sprinting, fights; rain masks them).
## UE5: AInfectedCharacter + AInfectedAIController with UAIPerceptionComponent
## (Sight + Hearing senses) and a StateTree/Behavior Tree for the states below.

enum State { IDLE, WANDER, INVESTIGATE, CHASE, ATTACK, DEAD }

const GRAVITY := 9.8
const LOSE_TARGET_SECONDS := 7.0
const CORPSE_SECONDS := 30.0

# Replicated
var type_id := "Walker"
var state: int = State.IDLE
var is_dead := false

# Server only
var row: Dictionary = {}
var hp := 100.0
var target: Node3D
var _last_seen_pos := Vector3.ZERO
var _since_seen := 0.0
var _investigate_pos := Vector3.ZERO
var _wander_target := Vector3.ZERO
var _think_timer := 0.0
var _attack_timer := 0.0
var _detour_timer := 0.0
var _detour_sign := 1.0
var _corpse_timer := 0.0
var _rng := RandomNumberGenerator.new()

# Visuals
var _model: Node3D
var _limbs: Dictionary = {}
var _anim_phase := 0.0
var _last_pos := Vector3.ZERO
var _fall_t := 0.0
var _attack_anim := 0.0


func _ready() -> void:
	row = GameData.registry.row("infected", type_id)
	var scale_f := float(row.get("Scale", 1.0))
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.33 * scale_f
	capsule.height = 1.75 * scale_f
	shape.shape = capsule
	shape.position.y = capsule.height * 0.5
	add_child(shape)
	_last_pos = global_position
	if DisplayServer.get_name() != "headless":
		_model = AssetLibrary.instantiate(String(row.get("Model", "SM_Infected")), false)
		_model.rotation.y = PI
		_model.scale = Vector3.ONE * scale_f
		add_child(_model)
		for limb in ["Arm_L", "Arm_R", "Leg_L", "Leg_R", "Head", "Torso"]:
			var n := _model.find_child(limb, true, false)
			if n is Node3D:
				_limbs[limb] = n
	if multiplayer.is_server():
		_rng.randomize()
		hp = float(row.get("Health", 100.0))
		_wander_target = global_position
		_think_timer = _rng.randf() * 0.5
		NoiseBus.noise_emitted.connect(_on_noise)


func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_server_ai(delta)
	_animate(delta)


# --- Server AI ----------------------------------------------------------------

func _server_ai(delta: float) -> void:
	if global_position.y < -80.0:   # fell out of the world (terrain unloaded under it)
		queue_free()
		return
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	if is_dead:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		_corpse_timer += delta
		if _corpse_timer > CORPSE_SECONDS:
			queue_free()
		return
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_think_timer -= delta
	if _think_timer <= 0.0:
		_think_timer = 0.25 + _rng.randf() * 0.1
		_perceive(0.3)
	var night_boost := 1.15 if WeatherService.model.is_night() else 1.0
	var walk := float(row.get("WalkSpeed", 1.1))
	var chase := float(row.get("ChaseSpeed", 3.4)) * night_boost
	var goal := global_position
	var speed := 0.0
	match state:
		State.IDLE:
			if _rng.randf() < delta * 0.15:
				_pick_wander()
				state = State.WANDER
		State.WANDER:
			goal = _wander_target
			speed = walk * 0.7
			if _flat_dist(goal) < 1.5:
				state = State.IDLE
		State.INVESTIGATE:
			goal = _investigate_pos
			speed = walk * 1.5
			if _flat_dist(goal) < 2.0:
				_wander_target = global_position
				state = State.IDLE
		State.CHASE:
			if not _target_valid():
				_lose_target()
			else:
				goal = target.global_position
				speed = chase
				if _flat_dist(goal) <= float(row.get("AttackRange", 1.7)):
					state = State.ATTACK
		State.ATTACK:
			if not _target_valid():
				_lose_target()
			else:
				goal = target.global_position
				_face(goal, delta)
				var reach := float(row.get("AttackRange", 1.7))
				if _flat_dist(goal) > reach + 0.6:
					state = State.CHASE
				elif _attack_timer <= 0.0:
					_attack_timer = float(row.get("AttackCooldown", 1.4))
					_do_attack()
	_move_toward(goal, speed, delta)
	move_and_slide()


func _move_toward(goal: Vector3, speed: float, delta: float) -> void:
	var to := goal - global_position
	to.y = 0.0
	if speed <= 0.0 or to.length() < 0.3:
		velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
		return
	var dir := to.normalized()
	# Blocked by a wall or tree: try to hop, then sidestep for a moment.
	if is_on_wall():
		if is_on_floor() and _rng.randf() < 0.3:
			velocity.y = 4.0
		if _detour_timer <= 0.0:
			_detour_timer = 0.8
			_detour_sign = -1.0 if _rng.randf() < 0.5 else 1.0
	if _detour_timer > 0.0:
		_detour_timer -= delta
		dir = dir.rotated(Vector3.UP, 1.2 * _detour_sign)
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	_face(global_position + dir, delta)


func _face(point: Vector3, delta: float) -> void:
	var to := point - global_position
	if Vector2(to.x, to.z).length() < 0.05:
		return
	var desired := atan2(-to.x, -to.z)
	rotation.y = lerp_angle(rotation.y, desired, clampf(8.0 * delta, 0.0, 1.0))


func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()


func _pick_wander() -> void:
	var ang := _rng.randf() * TAU
	_wander_target = global_position + Vector3(cos(ang), 0.0, sin(ang)) * _rng.randf_range(4.0, 14.0)


func _target_valid() -> bool:
	return is_instance_valid(target) and not (target is Player and (target as Player).is_dead)


func _lose_target() -> void:
	target = null
	_investigate_pos = _last_seen_pos
	state = State.INVESTIGATE


## Looks for players: within sight range (fog, night, crouching shrink it),
## inside the view cone (or very close), and with clear line of sight.
func _perceive(dt: float) -> void:
	if Game.instance == null:
		return
	var visibility := WeatherService.model.visibility()
	var sight := float(row.get("SightRange", 38.0)) * visibility
	var half_cone := deg_to_rad(float(row.get("SightAngleDeg", 120.0)) * 0.5)
	var eye := global_position + Vector3(0, 1.6, 0)
	var forward := -global_transform.basis.z
	var best: Player = null
	var best_d := INF
	for p: Player in Game.instance.alive_players():
		var to := p.global_position - global_position
		var d := to.length()
		var crouched := p.move_state == Player.MoveState.CROUCH or p.move_state == Player.MoveState.CROUCH_WALK
		var range_here := sight * (0.5 if crouched else 1.0)
		if d > range_here or d >= best_d:
			continue
		var close_sense := d < 3.0
		if not close_sense:
			var flat := Vector3(to.x, 0, to.z).normalized()
			if forward.angle_to(flat) > half_cone:
				continue
		var q := PhysicsRayQueryParameters3D.create(eye, p.global_position + Vector3(0, 1.4, 0), 1)
		if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			continue
		best = p
		best_d = d
	if best != null:
		if target != best:
			NoiseBus.emit_noise(global_position, 10.0, self)   # the groan pulls nearby infected in
		target = best
		_last_seen_pos = best.global_position
		_since_seen = 0.0
		if state != State.ATTACK:
			state = State.CHASE
	elif target != null:
		_since_seen += dt
		if _since_seen > LOSE_TARGET_SECONDS:
			_lose_target()
		elif _target_valid():
			_last_seen_pos = target.global_position


func _on_noise(pos: Vector3, radius: float, source: Node) -> void:
	if is_dead or source == self or state == State.CHASE or state == State.ATTACK:
		return
	if pos.distance_to(global_position) <= radius * float(row.get("HearingMultiplier", 1.0)):
		_investigate_pos = pos
		state = State.INVESTIGATE


func _do_attack() -> void:
	_attack_anim = 1.0
	if target is Player:
		(target as Player).server_take_damage(float(row.get("AttackDamage", 14.0)), "Killed by the infected",
			float(row.get("BleedChance", 0.3)), float(row.get("InfectChance", 0.12)))


func server_take_damage(amount: float, attacker: Node3D) -> void:
	if is_dead:
		return
	hp -= amount
	if attacker != null:
		target = attacker
		_last_seen_pos = attacker.global_position
		_since_seen = 0.0
		state = State.CHASE
	if hp <= 0.0:
		_die()


func _die() -> void:
	is_dead = true
	state = State.DEAD
	collision_layer = 0
	collision_mask = 1
	if Game.instance and _rng.randf() < 0.18:
		var loot := LootRoller.roll(GameData.registry.row("loot_tables", "Residential"), _rng)
		if not loot.is_empty():
			Game.instance.server_spawn_item(String(loot[0].item), int(loot[0].qty), global_position + Vector3(0, 0.1, 0))


# --- Animation (all peers) ------------------------------------------------------

func _animate(delta: float) -> void:
	if _model == null:
		return
	var flat_speed := Vector2(global_position.x - _last_pos.x, global_position.z - _last_pos.z).length() / maxf(delta, 0.0001)
	_last_pos = global_position
	if is_dead:
		_fall_t = minf(1.0, _fall_t + delta * 2.5)
		_model.rotation.x = lerpf(0.0, PI * 0.5, _fall_t)
		_model.position.y = lerpf(0.0, 0.2, _fall_t)
		return
	_anim_phase += delta * (2.5 + flat_speed * 2.0)
	var amount := clampf(flat_speed / 4.0, 0.15, 1.0)
	var swing := sin(_anim_phase) * amount
	_set_limb_x("Leg_L", swing * 0.75)
	_set_limb_x("Leg_R", -swing * 0.75)
	if state == State.ATTACK:
		_attack_anim = fmod(_attack_anim + delta * 2.0, 1.0)
	var reach := -1.45 + sin(_anim_phase * 0.7) * 0.12
	var claw := sin(_attack_anim * PI) * 1.0
	_set_limb_x("Arm_L", reach + claw)
	_set_limb_x("Arm_R", reach + claw * 0.8 + 0.1)
	if _limbs.has("Head"):
		(_limbs["Head"] as Node3D).rotation.z = sin(_anim_phase * 0.5) * 0.25


func _set_limb_x(limb: String, angle: float) -> void:
	if _limbs.has(limb):
		(_limbs[limb] as Node3D).rotation.x = angle
