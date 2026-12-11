extends CharacterBody3D
## Third-person robber. WASD move, Shift sprint, C crouch, Space jump, E use (hold),
## F loud option, M mask, 1 draw pistol, right mouse aim, left mouse shoot, R reload,
## 2-5 quick slots, Tab inventory, P phone, H hands up.
## In a car: W/S gas and brake (reverse when stopped), A/D steer, Space handbrake, E get out.
const Body = preload("res://scripts/body.gd")
const Items = preload("res://scripts/items.gd")

const WALK := 3.3
const RUN := 5.6
const SPRINT := 7.2
const CROUCH := 1.9

var world
var body
var yaw: Node3D
var pitch: Node3D
var arm: SpringArm3D
var cam: Camera3D
var muzzle: OmniLight3D

var masked := false
var drawn := false
var aiming := false
var crouching := false
var surrendered := false
var dead := false
var crime_act := 0.0
var cuff := 0.0
var cuff_t := 0.0
var stamina := 1.0
var shoot_cd := 0.0
var hurt_t := 0.0
var unseen_mask_check := 0.0
var input_locked := false
var vehicle = null          # the car you're driving
var mouse_t := 9.0          # seconds since you last moved the camera

var focus = null
var hold_opt = null
var hold_target = null
var hold_t := 0.0
var hold_from := Vector3.ZERO

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 2 | 16
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	body = Body.new()
	add_child(body)
	_apply_look()
	Game.look_changed.connect(_apply_look)
	yaw = Node3D.new()
	yaw.top_level = true
	add_child(yaw)
	pitch = Node3D.new()
	yaw.add_child(pitch)
	arm = SpringArm3D.new()
	arm.spring_length = 3.4
	arm.collision_mask = 3
	var sph := SphereShape3D.new()
	sph.radius = 0.2
	arm.shape = sph
	arm.add_excluded_object(get_rid())
	pitch.add_child(arm)
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.far = 400.0
	cam.h_offset = 0.55
	arm.add_child(cam)
	pitch.rotation.x = -0.22
	muzzle = OmniLight3D.new()
	muzzle.light_color = Color(1, 0.8, 0.4)
	muzzle.omni_range = 6.0
	muzzle.light_energy = 0.0
	body.gun_node.add_child(muzzle)
	Game.gear_changed.connect(_gear_visuals)
	_gear_visuals()

func _gear_visuals() -> void:
	body.set_bag(Game.equip.bag.id if Game.equip.bag != null else "")
	body.vest_node.visible = Game.equip.armor != null
	if Game.equip.mask == null and masked:
		masked = false
	body.mask_node.visible = masked
	if Game.equip.weapon == null:
		drawn = false

## Your character's look, from the creator (or a default until you've made one).
func _apply_look() -> void:
	var held_gun: bool = body.gun_node != null and body.gun_node.visible
	if muzzle != null and muzzle.get_parent() != null:
		muzzle.get_parent().remove_child(muzzle)   # it rides on the gun, which is rebuilt
	body.setup_look(Game.look if not Game.look.is_empty() else Body.DEFAULT_LOOK)
	body.mask_node.visible = masked
	body.gun_node.visible = held_gun
	body.set_bag(body._bag)
	if muzzle != null:
		body.gun_node.add_child(muzzle)

func respawn(at: Transform3D) -> void:
	global_transform = at
	velocity = Vector3.ZERO
	dead = false
	surrendered = false
	cuff = 0.0
	drawn = false
	aiming = false
	masked = false
	body.pose = "idle"
	body.rotation = Vector3.ZERO
	body.position = Vector3.ZERO
	yaw.rotation.y = at.basis.get_euler().y
	_gear_visuals()

# ---- input -----------------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if dead or input_locked:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s := 0.0022 * (0.6 if aiming else 1.0)
		mouse_t = 0.0
		yaw.rotation.y -= e.relative.x * s
		pitch.rotation.x = clampf(pitch.rotation.x - e.relative.y * s, -1.2, 0.7)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif aiming:
			shoot()
	elif e is InputEventKey and e.pressed and not e.echo and vehicle == null:
		match e.keycode:
			KEY_M:
				toggle_mask()
			KEY_1:
				toggle_draw()
			KEY_R:
				reload()
			KEY_H:
				surrendered = not surrendered
				Game.message.emit("Hands up. You'll be cuffed, not shot." if surrendered else "Hands down.", "info")
			KEY_2, KEY_3, KEY_4, KEY_5:
				use_quick(e.keycode - KEY_2)

func toggle_mask() -> void:
	if Game.equip.mask == null:
		Game.message.emit("No mask equipped.", "info")
		return
	masked = not masked
	body.mask_node.visible = masked
	if not masked:
		Game.mask_off_unseen()

func toggle_draw() -> void:
	if Game.equip.weapon == null:
		Game.message.emit("No weapon equipped.", "info")
		return
	drawn = not drawn

func use_quick(i: int) -> void:
	if i >= Game.quick_count():
		return
	var it = Game.quick[i]
	if it == null:
		return
	if it.id == "medkit":
		if Game.health >= 100.0:
			Game.message.emit("Already at full health.", "info")
			return
		Game.health = minf(100.0, Game.health + Items.def(it).heal)
		Game.quick[i] = null
		Game.gear_changed.emit()
		Game.message.emit("Patched up.", "good")
	else:
		Game.message.emit("%s is used automatically when you need it." % Items.def(it).name, "info")

func reload() -> void:
	var w = Game.equip.weapon
	if w == null:
		return
	var need: int = Items.def(w).mag - int(w.ammo)
	if need <= 0:
		return
	var got := Game.take_ammo(need)
	if got == 0:
		Game.message.emit("No ammo.", "bad")
		return
	w.ammo += got
	Game.gear_changed.emit()

func shoot() -> void:
	var w = Game.equip.weapon
	if not drawn or w == null or shoot_cd > 0.0:
		return
	if int(w.ammo) <= 0:
		Game.message.emit("Empty. Press R to reload.", "bad")
		return
	w.ammo -= 1
	shoot_cd = 0.28
	muzzle.light_energy = 8.0
	var from := cam.global_position
	var to := from - cam.global_basis.z * 80.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2 | 8)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and hit.collider.has_method("hit"):
		hit.collider.hit(34.0, self)
	world.gunshot(global_position)
	Game.gear_changed.emit()

# ---- being hurt and caught -------------------------------------------------------

func damage(amount: float) -> void:
	if dead:
		return
	if vehicle != null:
		# the car takes most of it
		vehicle.hp = maxf(0.0, vehicle.hp - amount * 0.7)
		amount *= 0.3
	hurt_t = 0.35
	var soak := minf(Game.armor, amount * 0.7)
	Game.armor -= soak
	Game.health -= amount - soak
	if Game.health <= 0.0:
		dead = true
		body.pose = "down"
		world.on_player_down("killed")

func cuffing(delta: float) -> void:
	if dead:
		return
	if vehicle != null:
		if vehicle.abs_speed() > 2.0:
			return
		exit_vehicle(true)
		Game.message.emit("A cop yanked you out of the car.", "bad")
	cuff_t = 0.25
	cuff += delta / (0.8 if surrendered else 2.4)
	if cuff >= 1.0:
		dead = true
		world.on_player_down("arrested")

# ---- frame -------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	crime_act = maxf(0.0, crime_act - delta)
	shoot_cd -= delta
	hurt_t -= delta
	muzzle.light_energy = maxf(0.0, muzzle.light_energy - delta * 60.0)
	cuff_t -= delta
	if cuff_t <= 0.0:
		cuff = maxf(0.0, cuff - delta * 0.5)
	mouse_t += delta
	if vehicle != null:
		_drive_frame(delta)
		return
	yaw.global_position = global_position + Vector3(0, 1.55 if not crouching else 1.15, 0)
	if dead:
		body.animate(delta, 0.0)
		return
	var ui_busy: bool = world.ui_open()
	var mv := Vector2.ZERO
	if not ui_busy and not input_locked:
		mv = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
		if Input.is_physical_key_pressed(KEY_A): mv.x -= 1
		if Input.is_physical_key_pressed(KEY_D): mv.x += 1
		if Input.is_physical_key_pressed(KEY_W): mv.y -= 1
		if Input.is_physical_key_pressed(KEY_S): mv.y += 1
		mv = mv.limit_length(1.0)
		crouching = Input.is_physical_key_pressed(KEY_C)
		aiming = drawn and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	else:
		aiming = false
	if surrendered:
		mv = Vector2.ZERO
	var sprinting := Input.is_physical_key_pressed(KEY_SHIFT) and mv.length() > 0.1 and stamina > 0.05 and not crouching and not aiming
	var speed := CROUCH if crouching else (SPRINT if sprinting else RUN)
	if aiming:
		speed = WALK * 0.8
	stamina = clampf(stamina + (-delta / 6.0 if sprinting else delta / 4.0), 0.0, 1.0)
	speed *= weight_factor()
	var basis_y := Basis(Vector3.UP, yaw.rotation.y)
	var dir := basis_y * Vector3(mv.x, 0, mv.y)
	velocity.x = move_toward(velocity.x, dir.x * speed, 40.0 * delta)
	velocity.z = move_toward(velocity.z, dir.z * speed, 40.0 * delta)
	if is_on_floor():
		velocity.y = -0.5
		if Input.is_physical_key_pressed(KEY_SPACE) and not ui_busy and not surrendered and not crouching:
			velocity.y = 5.2
	else:
		velocity.y -= 18.0 * delta
	move_and_slide()
	# facing and pose
	if aiming:
		body.rotation.y = lerp_angle(body.rotation.y, yaw.rotation.y, minf(1.0, delta * 18.0))
	elif dir.length() > 0.1:
		body.rotation.y = lerp_angle(body.rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 10.0))
	body.pose = "hands_up" if surrendered else ("aim" if aiming else ("work" if hold_target != null else ("draw" if drawn else "idle")))
	body.gun_node.visible = drawn
	body.scale.y = 0.8 if crouching else 1.0
	body.animate(delta, Vector2(velocity.x, velocity.z).length())
	arm.spring_length = lerpf(arm.spring_length, 1.6 if aiming else 3.4, minf(1.0, delta * 10.0))
	cam.fov = lerpf(cam.fov, 52.0 if aiming else 70.0, minf(1.0, delta * 10.0))
	cam.h_offset = lerpf(cam.h_offset, 0.55, minf(1.0, delta * 6.0))
	if not ui_busy:
		_interact(delta)
	else:
		_cancel_hold()

# ---- driving -----------------------------------------------------------------------

func enter_vehicle(v) -> void:
	if vehicle != null or v.driver != null:
		return
	vehicle = v
	v.driver = self
	_cancel_hold()
	focus = null
	drawn = false
	aiming = false
	crouching = false
	surrendered = false
	body.visible = false
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	global_position = v.global_position + Vector3(0, 0.25, 0)
	yaw.rotation.y = v.rotation.y
	pitch.rotation.x = -0.2
	mouse_t = 9.0
	_wait_release = true
	if v.mine:
		Game.message.emit("Your car. W/S drive, A/D steer, Space handbrake, E to get out.", "info")
	elif v.stolen:
		Game.message.emit("It's running. It'll be reported stolen soon, so don't keep it long.", "info")

## Step out on the driver's side, or wherever there's room. forced: pulled out by a cop.
func exit_vehicle(forced := false) -> void:
	var v = vehicle
	if v == null:
		return
	var space := get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.8
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1 | 16
	q.exclude = [v.get_rid()]
	var out: Vector3 = v.global_transform * Vector3(-1.75, 0, -0.2)
	for off in [Vector3(-1.75, 0, -0.2), Vector3(1.75, 0, -0.2), Vector3(0, 0, 3.2), Vector3(0, 0, -3.2), Vector3(-1.75, 0, 1.4)]:
		var at: Vector3 = v.global_transform * off
		q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 1.0, 0))
		if space.intersect_shape(q, 1).is_empty():
			out = at
			break
	v.driver = null
	v.in_throttle = 0.0
	v.in_steer = 0.0
	vehicle = null
	global_position = out + Vector3(0, 0.15, 0)
	velocity = Vector3.ZERO
	collision_layer = 4
	collision_mask = 1 | 2 | 16
	body.visible = true
	body.rotation.y = v.rotation.y
	_wait_release = true
	if not forced and v.abs_speed() > 6.0:
		Game.message.emit("You bailed out of a moving car.", "info")

func _drive_frame(delta: float) -> void:
	var v = vehicle
	global_position = v.global_position + Vector3(0, 0.25, 0)
	body.rotation.y = v.rotation.y
	if dead:
		v.in_throttle = 0.0
		v.in_handbrake = true
		return
	var ui_busy: bool = world.ui_open()
	var throttle := 0.0
	var steer_in := 0.0
	var hb := false
	if not ui_busy and not input_locked:
		if Input.is_physical_key_pressed(KEY_W): throttle += 1.0
		if Input.is_physical_key_pressed(KEY_S): throttle -= 1.0
		if Input.is_physical_key_pressed(KEY_A): steer_in += 1.0
		if Input.is_physical_key_pressed(KEY_D): steer_in -= 1.0
		hb = Input.is_physical_key_pressed(KEY_SPACE)
		if Input.is_physical_key_pressed(KEY_E) and not _wait_release:
			exit_vehicle()
			return
	v.in_throttle = throttle
	v.in_steer = steer_in
	v.in_handbrake = hb
	# chase camera: swings in behind the car unless you've been looking around
	if mouse_t > 1.2 and v.abs_speed() > 1.0:
		var heading: float = v.rotation.y + (PI if v.speed < -0.5 else 0.0)
		yaw.rotation.y = lerp_angle(yaw.rotation.y, heading, minf(1.0, delta * 2.5))
		pitch.rotation.x = lerpf(pitch.rotation.x, -0.2, minf(1.0, delta * 2.0))
	arm.spring_length = lerpf(arm.spring_length, 6.2, minf(1.0, delta * 4.0))
	cam.fov = lerpf(cam.fov, 70.0 + v.abs_speed() * 0.35, minf(1.0, delta * 3.0))
	cam.h_offset = lerpf(cam.h_offset, 0.0, minf(1.0, delta * 6.0))

func weight_factor() -> float:
	var r := Game.carry_ratio()
	var f := 1.0 - 0.35 * clampf((r - 0.5) / 0.5, 0.0, 1.0)
	if Game.equip.armor != null and Game.equip.armor.id == "vest_heavy":
		f *= 0.9
	return f

# ---- interaction -------------------------------------------------------------------

func find_focus():
	var best = null
	var best_score := 99.0
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var eye := global_position + Vector3.UP * 1.3
	for n in get_tree().get_nodes_in_group("interact"):
		var at: Vector3 = n.global_position + Vector3.UP * (1.0 if n.kind in ["door", "garage_door", "car", "unit"] else 0.0)
		var to: Vector3 = at - eye
		var flat := Vector3(to.x, 0, to.z)
		if flat.length() > 2.3 or absf(to.y) > 1.6:
			continue
		var ang := fwd.angle_to(flat) if flat.length() > 0.2 else 0.0
		if ang > deg_to_rad(80.0):
			continue
		var q := PhysicsRayQueryParameters3D.create(eye, at, 1)
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and hit.position.distance_to(at) > 0.7:
			continue
		var score := flat.length() + ang * 1.5
		if score < best_score:
			best_score = score
			best = n
	return best

func _interact(delta: float) -> void:
	if hold_target != null:
		var key_down := Input.is_physical_key_pressed(KEY_E if hold_opt.get("key", "e") == "e" else KEY_F)
		if not key_down or global_position.distance_to(hold_from) > 0.7 or not is_instance_valid(hold_target):
			_cancel_hold()
			return
		hold_t += delta
		if hold_opt.crime:
			crime_act = 0.5
		if hold_t >= hold_opt.time:
			var t = hold_target
			var a: String = hold_opt.action
			_cancel_hold()
			_wait_release = true
			if a in ["force", "search", "crack", "pick"]:
				crime_act = 1.0
			t.finish(self, a)
		return
	focus = find_focus()
	if focus == null or _wait_release:
		return
	var pr: Dictionary = focus.prompt(self)
	for key in ["e", "f"]:
		var opt = pr[key]
		if opt == null:
			continue
		if Input.is_physical_key_pressed(KEY_E if key == "e" else KEY_F):
			start(focus, opt, key)
			return

func start(target, opt: Dictionary, key := "e") -> void:
	if opt.time <= 0.0:
		target.finish(self, opt.action)
		_wait_release = true
		return
	hold_target = target
	hold_opt = opt.duplicate()
	hold_opt.key = key
	hold_t = 0.0
	hold_from = global_position

var _wait_release := false

func _cancel_hold() -> void:
	hold_target = null
	hold_opt = null
	hold_t = 0.0

func _process(_d: float) -> void:
	if vehicle != null:
		yaw.global_position = vehicle.global_position + Vector3(0, 1.75, 0)
	if _wait_release and not Input.is_physical_key_pressed(KEY_E) and not Input.is_physical_key_pressed(KEY_F):
		_wait_release = false

func hold_progress() -> float:
	if hold_target == null:
		return -1.0
	return hold_t / maxf(hold_opt.time, 0.01)
