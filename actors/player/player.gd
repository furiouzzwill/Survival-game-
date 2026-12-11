class_name Player
extends CharacterBody3D
## The survivor. The controlling client moves it (smooth, no prediction code);
## the server decides everything that matters: stats, inventory, hits, loot.
##
## UE5 mapping:
##   this class          -> ASurvivorCharacter : ACharacter
##   movement            -> UCharacterMovementComponent (server-authoritative with
##                          client prediction built in: an upgrade over this prototype)
##   survival / inventory -> USurvivalComponent / UInventoryComponent
##   server_* / client_* RPCs -> UFUNCTION(Server, Reliable) / UFUNCTION(Client, Reliable)

signal stats_updated(stats: Dictionary)
signal inventory_updated(inventory: Dictionary)
signal toast(message: String)
signal died_local(cause: String)
signal hit_marker
signal damaged(amount: float)

enum MoveState { IDLE, WALK, SPRINT, CROUCH, CROUCH_WALK }

const WALK_SPEED := 3.3
const SPRINT_SPEED := 6.4
const CROUCH_SPEED := 1.6
const ACCEL := 14.0
const JUMP_VELOCITY := 4.6
const MOUSE_SENSITIVITY := 0.0024
const INTERACT_RANGE := 3.0
const EYE_HEIGHT := 1.6
const FISTS := {"Name": "Fists", "WeaponType": "Melee", "Damage": 9.0, "Range": 1.6, "FireRate": 1.7, "NoiseRadius": 3.0, "BleedChance": 0.0}

# Replicated by OwnerSync (controlling client -> everyone)
var move_state: int = MoveState.IDLE
var flashlight_on := false
var aim_pitch := 0.0
# Replicated by ServerSync (server -> everyone)
var display_name := "Survivor"
var health := 100.0
var is_dead := false
var hands_item := ""
var spawn_position := Vector3.ZERO

# Server only
var survival: SurvivalModel
var inventory: InventoryModel
var _attack_cooldown := 0.0
var _stats_timer := 0.0
var _footstep_timer := 0.0
var _inventory_dirty := true
var _rng := RandomNumberGenerator.new()

# Local (controlling client) only
var last_stats: Dictionary = {}
var last_inventory: Dictionary = {}
var third_person := true
var crouching := false
var _pivot: Node3D
var _spring: SpringArm3D
var _camera: Camera3D
var _autotest_time := -1.0

# Visuals (every peer)
var _model: Node3D
var _limbs: Dictionary = {}
var _held: Node3D
var _held_id := ""
var _flashlight: SpotLight3D
var _name_label: Label3D
var _anim_phase := 0.0
var _last_pos := Vector3.ZERO
var _swing_t := 0.0
var _dead_t := 0.0


func peer_id() -> int:
	return name.to_int()


func _enter_tree() -> void:
	set_multiplayer_authority(peer_id())
	$ServerSync.set_multiplayer_authority(1)


## Server: called before the node is added to the tree.
func server_setup(p_name: String, saved: Dictionary, spawn: Vector3) -> void:
	display_name = p_name
	spawn_position = spawn
	position = spawn
	_rng.randomize()
	survival = SurvivalModel.new()
	inventory = InventoryModel.new(DataRegistry.shared())
	if saved.has("survival") and not bool(saved.get("dead", false)):
		survival.from_dict(saved.survival)
		inventory.from_dict(saved.get("inventory", {}))
	else:
		_give_starter_kit()
	health = survival.health
	hands_item = inventory.equipped_item("Hands")
	inventory.changed.connect(func() -> void: _inventory_dirty = true)


func _give_starter_kit() -> void:
	inventory.add("Bandage", 1)
	inventory.add("Apple", 1)


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50.0)
	_last_pos = global_position
	if DisplayServer.get_name() != "headless" or is_multiplayer_authority():
		_build_visual()
	if is_multiplayer_authority():
		_setup_local_control()


# --- Visuals -----------------------------------------------------------------

func _build_visual() -> void:
	_model = AssetLibrary.instantiate("SM_Survivor", false)
	_model.rotation.y = PI   # Blender/glTF characters face +Z; Godot forward is -Z
	add_child(_model)
	for limb in ["Arm_L", "Arm_R", "Leg_L", "Leg_R", "Head", "Torso"]:
		var n := _model.find_child(limb, true, false)
		if n is Node3D:
			_limbs[limb] = n
	_flashlight = SpotLight3D.new()
	_flashlight.spot_range = 32.0
	_flashlight.spot_angle = 24.0
	_flashlight.light_energy = 5.0
	_flashlight.light_color = Color(1.0, 0.95, 0.85)
	_flashlight.shadow_enabled = true
	_flashlight.position = Vector3(0.15, 1.45, -0.3)
	_flashlight.visible = false
	add_child(_flashlight)
	if not is_multiplayer_authority():
		_name_label = Label3D.new()
		_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_name_label.position.y = 2.1
		_name_label.pixel_size = 0.003
		_name_label.outline_size = 8
		_name_label.visibility_range_end = 20.0
		add_child(_name_label)


func _animate(delta: float) -> void:
	if _model == null:
		return
	var flat_speed := Vector2(global_position.x - _last_pos.x, global_position.z - _last_pos.z).length() / maxf(delta, 0.0001)
	_last_pos = global_position
	if is_dead:
		_dead_t = minf(1.0, _dead_t + delta * 2.0)
		_model.rotation.x = lerpf(0.0, -PI * 0.5, _dead_t)
		_model.position.y = lerpf(0.0, 0.25, _dead_t)
		return
	_dead_t = 0.0
	_model.rotation.x = 0.0
	_model.position.y = 0.0
	var crouched := move_state == MoveState.CROUCH or move_state == MoveState.CROUCH_WALK
	_model.scale = Vector3(1.0, 0.72 if crouched else 1.0, 1.0)
	var amount := clampf(flat_speed / SPRINT_SPEED, 0.0, 1.0)
	_anim_phase += delta * (4.0 + flat_speed * 1.6)
	var swing := sin(_anim_phase) * amount
	_set_limb_x("Leg_L", swing * 0.8)
	_set_limb_x("Leg_R", -swing * 0.8)
	_set_limb_x("Arm_L", -swing * 0.7)
	var arm_r := swing * 0.7
	if not hands_item.is_empty():
		arm_r = -1.3 + aim_pitch * 0.6   # hold the weapon up toward the crosshair
	if _swing_t > 0.0:
		_swing_t = maxf(0.0, _swing_t - delta * 3.5)
		arm_r = -1.8 + (1.0 - _swing_t) * 2.0
	_set_limb_x("Arm_R", arm_r)
	if _flashlight != null:
		_flashlight.visible = flashlight_on
		_flashlight.rotation.x = aim_pitch
	if _name_label != null:
		_name_label.text = display_name
	if _held_id != hands_item:
		_update_held_item()


func _set_limb_x(limb: String, angle: float) -> void:
	if _limbs.has(limb):
		(_limbs[limb] as Node3D).rotation.x = angle


func _update_held_item() -> void:
	_held_id = hands_item
	if _held != null:
		_held.queue_free()
		_held = null
	if hands_item.is_empty() or not _limbs.has("Arm_R"):
		return
	var model := String(GameData.item(hands_item).get("Model", ""))
	_held = AssetLibrary.instantiate(model, false)
	_held.position = Vector3(0.0, -0.6, 0.0)   # the hand, at the end of the arm
	_held.rotation.x = -PI * 0.5               # item forward (-Z) along the arm
	(_limbs["Arm_R"] as Node3D).add_child(_held)


# --- Local control (the player at this keyboard) -------------------------------

func _setup_local_control() -> void:
	_pivot = Node3D.new()
	_pivot.name = "CameraPivot"
	_pivot.position = Vector3(0, EYE_HEIGHT, 0)
	add_child(_pivot)
	_spring = SpringArm3D.new()
	_spring.collision_mask = 1
	_spring.margin = 0.2
	_pivot.add_child(_spring)
	_camera = Camera3D.new()
	_camera.fov = 72.0
	_camera.far = 1500.0
	_spring.add_child(_camera)
	_camera.make_current()
	_apply_view_mode()
	if spawn_position != Vector3.ZERO:
		global_position = spawn_position
	_last_pos = global_position
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if Net.cli.has("autotest"):
		_autotest_time = 0.0


func camera() -> Camera3D:
	return _camera


func _apply_view_mode() -> void:
	if _spring == null:
		return
	_spring.spring_length = 2.6 if third_person else 0.0
	_spring.position = Vector3(0.45, 0.15, 0.0) if third_person else Vector3(0, 0.05, -0.15)
	if _model != null:
		_model.visible = third_person


func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or _camera == null:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		_pivot.rotation.x = clampf(_pivot.rotation.x - event.relative.y * MOUSE_SENSITIVITY, -1.35, 1.35)
		aim_pitch = _pivot.rotation.x
	if is_dead:
		return
	if event.is_action_pressed("toggle_view"):
		third_person = not third_person
		_apply_view_mode()
	elif event.is_action_pressed("crouch"):
		crouching = not crouching
	elif event.is_action_pressed("flashlight"):
		flashlight_on = not flashlight_on
	elif event.is_action_pressed("interact"):
		_try_interact()
	elif event.is_action_pressed("reload"):
		server_reload.rpc_id(1)
	elif event.is_action_pressed("attack") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		attack()


func attack() -> void:
	_swing_t = 1.0
	var origin := _camera.global_position
	var dir := -_camera.global_transform.basis.z
	server_attack.rpc_id(1, origin, dir)


func _try_interact() -> void:
	var target := interact_target()
	if target != null:
		server_interact.rpc_id(1, target.get_path())


## The WorldItem under the crosshair, if any (used by the HUD prompt too).
func interact_target() -> WorldItem:
	if _camera == null:
		return null
	var origin := _camera.global_position
	var to := origin + (-_camera.global_transform.basis.z) * (INTERACT_RANGE + _spring.spring_length)
	var q := PhysicsRayQueryParameters3D.create(origin, to, 1 | 8)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not (hit.collider is WorldItem):
		return null
	if (hit.collider as Node3D).global_position.distance_to(global_position) > INTERACT_RANGE + 0.5:
		return null
	return hit.collider


func _physics_process(delta: float) -> void:
	if is_multiplayer_authority():
		_local_movement(delta)
	if multiplayer.is_server() and survival != null:
		_server_tick(delta)
	_animate(delta)


func _local_movement(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	var input := Vector2.ZERO
	var wants_sprint := false
	if is_dead and _autotest_time >= 0.0:
		_autotest_time += delta
		if fmod(_autotest_time, 3.0) < delta:
			server_respawn.rpc_id(1)   # smoke test: get back up and keep going
	if not is_dead:
		if _autotest_time >= 0.0:
			input = _autotest_input(delta)
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
			wants_sprint = Input.is_action_pressed("sprint")
		if Input.is_action_just_pressed("jump") and is_on_floor() and not crouching:
			velocity.y = JUMP_VELOCITY
	var stamina := float(last_stats.get("stamina", 100.0))
	var sprinting := wants_sprint and input.y < -0.1 and not crouching and stamina > 4.0
	var speed := CROUCH_SPEED if crouching else (SPRINT_SPEED if sprinting else WALK_SPEED)
	var dir := (global_transform.basis * Vector3(input.x, 0.0, input.y))
	dir.y = 0.0
	dir = dir.normalized() * speed
	velocity.x = move_toward(velocity.x, dir.x, ACCEL * delta)
	velocity.z = move_toward(velocity.z, dir.z, ACCEL * delta)
	move_and_slide()
	var moving := Vector2(velocity.x, velocity.z).length() > 0.3
	if crouching:
		move_state = MoveState.CROUCH_WALK if moving else MoveState.CROUCH
	elif moving:
		move_state = MoveState.SPRINT if sprinting else MoveState.WALK
	else:
		move_state = MoveState.IDLE
	if global_position.y < -60.0 and not is_dead:
		global_position = spawn_position


## Smoke-test driver: walks, turns, attacks and opens fire so the server sees real traffic.
func _autotest_input(delta: float) -> Vector2:
	_autotest_time += delta
	rotate_y(delta * 0.35)
	if fmod(_autotest_time, 1.5) < delta:
		attack()
	if fmod(_autotest_time, 4.0) < delta:
		server_use_item.rpc_id(1, 0)
	return Vector2(0.0, -1.0)


# --- Server -------------------------------------------------------------------

func _server_tick(delta: float) -> void:
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	_stats_timer -= delta
	_footstep_timer -= delta
	if _footstep_timer <= 0.0 and not is_dead:
		_footstep_timer = 0.6
		var r := 0.0
		match move_state:
			MoveState.SPRINT: r = 16.0
			MoveState.WALK: r = 6.0
			MoveState.CROUCH_WALK: r = 1.5
		if r > 0.0:
			NoiseBus.emit_noise(global_position, r, self)
	if _stats_timer > 0.0:
		return
	_stats_timer = 0.5
	if is_dead:
		return
	var env := Game.instance.environment_at(global_position + Vector3(0, EYE_HEIGHT, 0)) if Game.instance else {}
	survival.insulation = inventory.insulation()
	survival.waterproofing = inventory.waterproofing()
	survival.tick(0.5, env, _activity())
	health = survival.health
	if survival.is_dead:
		_server_on_death()
		return
	var stats := survival.to_dict()
	stats["flags"] = survival.status_flags()
	stats["air_temp_c"] = env.get("air_temp_c", 0.0)
	stats["sheltered"] = env.get("sheltered", false)
	stats["biome"] = env.get("biome", "")
	client_stats.rpc_id(peer_id(), stats)
	if _inventory_dirty:
		_inventory_dirty = false
		hands_item = inventory.equipped_item("Hands")
		client_inventory.rpc_id(peer_id(), inventory.to_dict())


func _activity() -> SurvivalModel.Activity:
	match move_state:
		MoveState.SPRINT: return SurvivalModel.Activity.SPRINT
		MoveState.WALK, MoveState.CROUCH_WALK: return SurvivalModel.Activity.WALK
	return SurvivalModel.Activity.IDLE


func _sender_is_owner() -> bool:
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	return sender == peer_id() and multiplayer.is_server()


func _sender_is_server() -> bool:
	var sender := multiplayer.get_remote_sender_id()
	return sender == 1 or sender == 0


func server_take_damage(amount: float, cause: String, bleed_chance: float = 0.0, infect_chance: float = 0.0) -> void:
	if not multiplayer.is_server() or is_dead or survival == null:
		return
	if Net.cli.has("god"):   # dev flag: --god (screenshots, testing)
		return
	survival.apply_damage(amount, cause, bleed_chance, infect_chance, _rng)
	health = survival.health
	client_damaged.rpc_id(peer_id(), amount)
	if survival.is_dead:
		_server_on_death()


func _server_on_death() -> void:
	if is_dead:
		return
	is_dead = true
	health = 0.0
	if Game.instance:
		Game.instance.server_drop_items(global_position, inventory.all_stacks())
		Game.instance.server_on_player_died(self)
	inventory.clear()
	client_died.rpc_id(peer_id(), survival.death_cause)
	print("[Game] %s died: %s" % [display_name, survival.death_cause])


func server_snapshot() -> Dictionary:
	return {"pos": [global_position.x, global_position.y, global_position.z],
		"survival": survival.to_dict(), "inventory": inventory.to_dict(), "dead": is_dead}


@rpc("any_peer", "call_local", "reliable")
func server_attack(origin: Vector3, dir: Vector3) -> void:
	if not _sender_is_owner() or is_dead or _attack_cooldown > 0.0:
		return
	var weapon: Dictionary = FISTS
	var hands := inventory.equipped_item("Hands")
	if not hands.is_empty():
		weapon = GameData.item(hands)
	_attack_cooldown = 1.0 / maxf(0.1, float(weapon.get("FireRate", 1.0)))
	var eye := global_position + Vector3(0, EYE_HEIGHT, 0)
	var firearm := String(weapon.get("WeaponType")) == "Firearm"
	var ray_from := eye
	var reach := float(weapon.get("Range", 2.0))
	if firearm:
		if not inventory.consume_round():
			client_toast.rpc_id(peer_id(), "*click* Empty. Press R to reload.")
			return
		if origin.distance_to(eye) < 4.0:
			ray_from = origin
		multicast_gunshot.rpc(global_position)
	NoiseBus.emit_noise(global_position, float(weapon.get("NoiseRadius", 3.0)), self)
	var q := PhysicsRayQueryParameters3D.create(ray_from, ray_from + dir.normalized() * reach, 1 | 2 | 4)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var target: Object = hit.collider
	var dmg := float(weapon.get("Damage", 10.0))
	var bleed := float(weapon.get("BleedChance", 0.0))
	if target is Infected:
		(target as Infected).server_take_damage(dmg, self)
		client_hit_marker.rpc_id(peer_id())
	elif target is Player and target != self:
		if not Game.instance.pvp_enabled:
			client_toast.rpc_id(peer_id(), "PvP is off on this server.")
			return
		(target as Player).server_take_damage(dmg, "Killed by " + display_name, bleed, 0.0)
		client_hit_marker.rpc_id(peer_id())


@rpc("any_peer", "call_local", "reliable")
func server_interact(target_path: NodePath) -> void:
	if not _sender_is_owner() or is_dead:
		return
	var target := get_node_or_null(target_path)
	if not (target is WorldItem):
		return
	var item := target as WorldItem
	if item.global_position.distance_to(global_position) > INTERACT_RANGE + 1.0:
		return
	var what := GameData.item_name(item.item_id)
	var taken := item.server_pickup(inventory)
	if taken > 0:
		client_toast.rpc_id(peer_id(), "Picked up %s%s" % [what, "" if taken == 1 else " x%d" % taken])
	else:
		client_toast.rpc_id(peer_id(), "Too heavy. Drop something first.")


## Use = eat/drink/apply for consumables, equip for clothing and weapons.
@rpc("any_peer", "call_local", "reliable")
func server_use_item(index: int) -> void:
	if not _sender_is_owner() or is_dead or index < 0 or index >= inventory.stacks.size():
		return
	var item_id := String(inventory.stacks[index].item)
	var row := GameData.item(item_id)
	match String(row.get("Category")):
		"Food", "Drink", "Medical":
			if survival.consume(row):
				inventory.remove(item_id, 1)
				client_toast.rpc_id(peer_id(), "Used " + GameData.item_name(item_id))
		_:
			if String(row.get("EquipSlot", "None")) != "None":
				inventory.equip(index)
				hands_item = inventory.equipped_item("Hands")


@rpc("any_peer", "call_local", "reliable")
func server_unequip(slot: String) -> void:
	if _sender_is_owner() and not is_dead:
		inventory.unequip(slot)
		hands_item = inventory.equipped_item("Hands")


@rpc("any_peer", "call_local", "reliable")
func server_drop(index: int) -> void:
	if not _sender_is_owner() or is_dead:
		return
	var st := inventory.take_stack(index)
	if not st.is_empty():
		var forward := -global_transform.basis.z
		Game.instance.server_spawn_item(String(st.item), int(st.qty), global_position + forward * 0.8, int(st.get("ammo", 0)))


@rpc("any_peer", "call_local", "reliable")
func server_reload() -> void:
	if not _sender_is_owner() or is_dead:
		return
	var loaded := inventory.reload_hands()
	if loaded > 0:
		client_toast.rpc_id(peer_id(), "Reloaded (%d)" % loaded)


@rpc("any_peer", "call_local", "reliable")
func server_respawn() -> void:
	if not _sender_is_owner() or not is_dead:
		return
	survival = SurvivalModel.new()
	inventory.clear()
	_give_starter_kit()
	is_dead = false
	health = survival.health
	hands_item = ""
	var pos := Game.instance.server_pick_spawn()
	spawn_position = pos
	_inventory_dirty = true
	client_respawned.rpc_id(peer_id(), pos)


# --- Server -> client ------------------------------------------------------------

@rpc("any_peer", "call_local", "reliable")
func client_stats(stats: Dictionary) -> void:
	if _sender_is_server():
		last_stats = stats
		stats_updated.emit(stats)


@rpc("any_peer", "call_local", "reliable")
func client_inventory(inv: Dictionary) -> void:
	if _sender_is_server():
		last_inventory = inv
		inventory_updated.emit(inv)


@rpc("any_peer", "call_local", "reliable")
func client_toast(message: String) -> void:
	if _sender_is_server():
		toast.emit(message)


@rpc("any_peer", "call_local", "reliable")
func client_died(cause: String) -> void:
	if _sender_is_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		died_local.emit(cause)


@rpc("any_peer", "call_local", "reliable")
func client_respawned(pos: Vector3) -> void:
	if not _sender_is_server():
		return
	global_position = pos
	velocity = Vector3.ZERO
	crouching = false
	if Game.instance:
		Game.instance.streamer.ensure_area_loaded(pos, 2)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


@rpc("any_peer", "call_local", "reliable")
func client_hit_marker() -> void:
	if _sender_is_server():
		hit_marker.emit()


@rpc("any_peer", "call_local", "reliable")
func client_damaged(amount: float) -> void:
	if _sender_is_server():
		damaged.emit(amount)


@rpc("any_peer", "call_local", "unreliable")
func multicast_gunshot(_at: Vector3) -> void:
	if _sender_is_server():
		_swing_t = 0.4   # recoil kick on the arm; audio hooks in here later
