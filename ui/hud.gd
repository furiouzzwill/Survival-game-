class_name Hud
extends Control
## In-game HUD: survival bars, status, clock and weather, crosshair, pickup
## prompt, toasts, inventory screen, pause and death screens.
## UE5: UMG WBP_HUD bound to the survival/inventory components (MVVM view models).

signal respawn_requested
signal quit_requested

const BAR_DEFS := [
	["health", "Health", Color(0.82, 0.25, 0.22)],
	["blood", "Blood", Color(0.6, 0.08, 0.12)],
	["hunger", "Food", Color(0.85, 0.6, 0.25)],
	["thirst", "Water", Color(0.3, 0.6, 0.9)],
	["stamina", "Stamina", Color(0.75, 0.8, 0.7)],
]

var player: Player

var _bars: Dictionary = {}
var _temp_label: Label
var _flags_label: Label
var _clock_label: Label
var _prompt: Label
var _crosshair: Label
var _hitmarker: Label
var _hands_label: Label
var _toasts: VBoxContainer
var _damage_flash: ColorRect
var _inventory_panel: PanelContainer
var _inv_list: ItemList
var _equip_list: ItemList
var _weight_label: Label
var _death_panel: PanelContainer
var _death_label: Label
var _pause_panel: PanelContainer
var _hit_t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_flash = ColorRect.new()
	_damage_flash.color = Color(0.6, 0.0, 0.0, 0.0)
	_damage_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_damage_flash)
	_build_stats()
	_build_center()
	_build_top()
	_build_inventory()
	_build_death()
	_build_pause()


# --- Layout ------------------------------------------------------------------

func _panel(anchor: Control.LayoutPreset, min_size: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.05, 0.62)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = min_size
	p.set_anchors_and_offsets_preset(anchor, Control.PRESET_MODE_MINSIZE, 16)
	add_child(p)
	return p


func _build_stats() -> void:
	var p := _panel(Control.PRESET_BOTTOM_LEFT, Vector2(280, 0))
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var box := VBoxContainer.new()
	p.add_child(box)
	for def in BAR_DEFS:
		var row := HBoxContainer.new()
		box.add_child(row)
		var l := Label.new()
		l.text = def[1]
		l.custom_minimum_size.x = 70
		l.add_theme_font_size_override("font_size", 13)
		row.add_child(l)
		var bar := ProgressBar.new()
		bar.max_value = 100.0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(180, 14)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var fill := StyleBoxFlat.new()
		fill.bg_color = def[2]
		bar.add_theme_stylebox_override("fill", fill)
		row.add_child(bar)
		_bars[def[0]] = bar
	_temp_label = Label.new()
	_temp_label.add_theme_font_size_override("font_size", 13)
	box.add_child(_temp_label)
	_flags_label = Label.new()
	_flags_label.add_theme_color_override("font_color", Color(1.0, 0.65, 0.4))
	_flags_label.add_theme_font_size_override("font_size", 13)
	box.add_child(_flags_label)


func _build_center() -> void:
	_crosshair = _center_label("·", 28, Vector2(0, -4))
	_hitmarker = _center_label("✕", 22, Vector2(0, -2))
	_hitmarker.modulate = Color(1, 1, 1, 0)
	_prompt = _center_label("", 16, Vector2(0, 46))
	_toasts = VBoxContainer.new()
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 70)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toasts)
	var hint := Label.new()
	hint.text = "WASD move · Shift sprint · C crouch · E pick up · LMB attack · R reload · F light · V view · Tab inventory · Esc menu"
	hint.add_theme_font_size_override("font_size", 11)
	hint.modulate = Color(1, 1, 1, 0.45)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 8)
	add_child(hint)
	var hands := _panel(Control.PRESET_BOTTOM_RIGHT, Vector2(220, 0))
	hands.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hands.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hands_label = Label.new()
	hands.add_child(_hands_label)


func _center_label(text: String, size: int, offset: Vector2) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.position = offset - Vector2(200, 20)
	l.size = Vector2(400, 40)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _build_top() -> void:
	var p := _panel(Control.PRESET_TOP_RIGHT, Vector2(240, 0))
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_clock_label = Label.new()
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	p.add_child(_clock_label)


func _build_inventory() -> void:
	_inventory_panel = _panel(Control.PRESET_CENTER, Vector2(640, 420))
	_inventory_panel.visible = false
	var root := VBoxContainer.new()
	_inventory_panel.add_child(root)
	var title := Label.new()
	title.text = "INVENTORY"
	title.add_theme_font_size_override("font_size", 20)
	root.add_child(title)
	_weight_label = Label.new()
	root.add_child(_weight_label)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(cols)
	_inv_list = ItemList.new()
	_inv_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inv_list.custom_minimum_size = Vector2(360, 300)
	_inv_list.item_activated.connect(func(i: int) -> void: _use(i))
	cols.add_child(_inv_list)
	_equip_list = ItemList.new()
	_equip_list.custom_minimum_size = Vector2(240, 300)
	_equip_list.item_activated.connect(_unequip_index)
	cols.add_child(_equip_list)
	var buttons := HBoxContainer.new()
	root.add_child(buttons)
	for spec in [["Use / Equip", "_use_selected"], ["Drop", "_drop_selected"], ["Unequip", "_unequip_selected"], ["Close", "_close_inventory"]]:
		var b := Button.new()
		b.text = spec[0]
		b.pressed.connect(Callable(self, spec[1]))
		buttons.add_child(b)
	var tip := Label.new()
	tip.text = "Double-click an item to use or equip it. Double-click equipment to take it off."
	tip.add_theme_font_size_override("font_size", 11)
	tip.modulate = Color(1, 1, 1, 0.6)
	root.add_child(tip)


func _build_death() -> void:
	_death_panel = _panel(Control.PRESET_CENTER, Vector2(380, 180))
	_death_panel.visible = false
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_death_panel.add_child(box)
	var t := Label.new()
	t.text = "YOU DIED"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 40)
	t.add_theme_color_override("font_color", Color(0.85, 0.2, 0.2))
	box.add_child(t)
	_death_label = Label.new()
	_death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_death_label)
	var r := Button.new()
	r.text = "Respawn on the coast"
	r.pressed.connect(_on_respawn_pressed)
	box.add_child(r)
	var q := Button.new()
	q.text = "Quit to menu"
	q.pressed.connect(func() -> void: quit_requested.emit())
	box.add_child(q)


func _build_pause() -> void:
	_pause_panel = _panel(Control.PRESET_CENTER, Vector2(300, 140))
	_pause_panel.visible = false
	var box := VBoxContainer.new()
	_pause_panel.add_child(box)
	var resume := Button.new()
	resume.text = "Resume"
	resume.pressed.connect(_close_pause)
	box.add_child(resume)
	var quit := Button.new()
	quit.text = "Save & quit to menu"
	quit.pressed.connect(_on_quit_pressed)
	box.add_child(quit)


# --- Binding -------------------------------------------------------------------

func bind_player(p: Player) -> void:
	player = p
	p.stats_updated.connect(_on_stats)
	p.inventory_updated.connect(_on_inventory)
	p.toast.connect(show_toast)
	p.died_local.connect(_on_died)
	p.hit_marker.connect(func() -> void: _hit_t = 0.25)
	p.damaged.connect(func(amount: float) -> void: _damage_flash.color.a = clampf(amount / 40.0, 0.15, 0.5))
	if not p.last_stats.is_empty():
		_on_stats(p.last_stats)
	if not p.last_inventory.is_empty():
		_on_inventory(p.last_inventory)


func _on_stats(s: Dictionary) -> void:
	for key: String in _bars:
		(_bars[key] as ProgressBar).value = float(s.get(key, 0.0))
	_temp_label.text = "Body %.1f°C   Air %.0f°C%s" % [float(s.get("body_temp", 37.0)), float(s.get("air_temp_c", 0.0)),
		"   (sheltered)" if bool(s.get("sheltered", false)) else ""]
	var flags: PackedStringArray = s.get("flags", PackedStringArray())
	_flags_label.text = "  ".join(flags)


func _on_inventory(inv: Dictionary) -> void:
	_inv_list.clear()
	for st: Dictionary in inv.get("stacks", []):
		var row := GameData.item(String(st.item))
		var text := String(row.get("DisplayName", st.item))
		if int(st.qty) > 1:
			text += "  x%d" % int(st.qty)
		if String(row.get("WeaponType", "None")) == "Firearm":
			text += "  [%d loaded]" % int(st.get("ammo", 0))
		_inv_list.add_item(text)
	_equip_list.clear()
	var eq: Dictionary = inv.get("equipped", {})
	for slot in InventoryModel.SLOTS:
		var st: Dictionary = eq.get(slot, {})
		_equip_list.add_item("%s: %s" % [slot, "—" if st.is_empty() else GameData.item_name(String(st.item))])
	_weight_label.text = "Weight %.1f / %.1f kg" % [float(inv.get("weight", 0.0)), float(inv.get("capacity", 12.0))]
	var hands: Dictionary = eq.get("Hands", {})
	if hands.is_empty():
		_hands_label.text = "Hands: fists"
	else:
		var row := GameData.item(String(hands.item))
		var ammo_text := ""
		if String(row.get("WeaponType")) == "Firearm":
			var reserve := 0
			for st: Dictionary in inv.get("stacks", []):
				if st.item == row.get("AmmoItem"):
					reserve += int(st.qty)
			ammo_text = "   %d / %d" % [int(hands.get("ammo", 0)), reserve]
		_hands_label.text = "%s%s" % [row.get("DisplayName", hands.item), ammo_text]


func _on_died(cause: String) -> void:
	_inventory_panel.visible = false
	_pause_panel.visible = false
	_death_label.text = cause
	_death_panel.visible = true


func show_toast(message: String) -> void:
	var l := Label.new()
	l.text = message
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	_toasts.add_child(l)
	var tw := create_tween()
	tw.tween_interval(2.2)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)


# --- Input & per-frame ------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not visible or player == null or _death_panel.visible:
		return
	if event.is_action_pressed("inventory"):
		if _inventory_panel.visible:
			_close_inventory()
		else:
			_inventory_panel.visible = true
			_pause_panel.visible = false
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		if _inventory_panel.visible:
			_close_inventory()
		elif _pause_panel.visible:
			_close_pause()
		else:
			_pause_panel.visible = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE \
			and not _inventory_panel.visible and not _pause_panel.visible:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_respawn_pressed() -> void:
	_death_panel.visible = false
	respawn_requested.emit()


func _on_quit_pressed() -> void:
	_pause_panel.visible = false
	quit_requested.emit()


func _unequip_index(i: int) -> void:
	if player != null:
		player.server_unequip.rpc_id(1, InventoryModel.SLOTS[i])


func _close_inventory() -> void:
	_inventory_panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _close_pause() -> void:
	_pause_panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _use(i: int) -> void:
	if player != null:
		player.server_use_item.rpc_id(1, i)


func _use_selected() -> void:
	for i in _inv_list.get_selected_items():
		_use(i)


func _drop_selected() -> void:
	for i in _inv_list.get_selected_items():
		player.server_drop.rpc_id(1, i)


func _unequip_selected() -> void:
	for i in _equip_list.get_selected_items():
		_unequip_index(i)


func _process(delta: float) -> void:
	if not visible:
		return
	var w := WeatherService.model
	if w != null and Game.instance != null:
		_clock_label.text = "%s   Day %d\n%s · %s" % [w.clock_string(), w.day + 1,
			String(w.season_row().get("DisplayName", "")), String(GameData.registry.row("weather", w.state).get("DisplayName", w.state))]
		if player != null and player.last_stats.has("biome"):
			_clock_label.text += "\n" + String(GameData.registry.row("biomes", String(player.last_stats.biome)).get("DisplayName", ""))
	_damage_flash.color.a = maxf(0.0, _damage_flash.color.a - delta * 0.8)
	_hit_t = maxf(0.0, _hit_t - delta)
	_hitmarker.modulate.a = _hit_t * 4.0
	var target: WorldItem = player.interact_target() if player != null and not player.is_dead else null
	_prompt.text = "[E] Pick up %s" % target.display_text() if target != null else ""
