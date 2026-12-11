class_name MainMenu
extends Control
## Title screen: play solo / host co-op, or join a server by address.
## UE5: UMG widget WBP_MainMenu calling OpenLevel / ClientTravel.

signal host_requested(player_name: String, port: int, pvp: bool)
signal join_requested(address: String, port: int, player_name: String)

var _name: LineEdit
var _address: LineEdit
var _port: SpinBox
var _pvp: CheckBox
var _status: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.07, 0.065)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(440, 0)
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)

	var title := Label.new()
	title.text = "SURVIVAL"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(0.85, 0.82, 0.7))
	box.add_child(title)
	var sub := Label.new()
	sub.text = "working title  ·  pre-alpha"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", Color(0.55, 0.55, 0.5))
	box.add_child(sub)
	box.add_child(HSeparator.new())

	_name = _labeled_line(box, "Survivor name", Net.player_name)
	var row := HBoxContainer.new()
	box.add_child(row)
	var port_label := Label.new()
	port_label.text = "Port"
	port_label.custom_minimum_size.x = 120
	row.add_child(port_label)
	_port = SpinBox.new()
	_port.min_value = 1024
	_port.max_value = 65535
	_port.value = Net.port()
	_port.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_port)
	_pvp = CheckBox.new()
	_pvp.text = "PvP on (when hosting)"
	_pvp.button_pressed = bool(Net.config.get("PvpEnabled", true))
	box.add_child(_pvp)

	var host := Button.new()
	host.text = "Play  /  Host co-op server"
	host.custom_minimum_size.y = 44
	host.pressed.connect(func() -> void: host_requested.emit(_player_name(), int(_port.value), _pvp.button_pressed))
	box.add_child(host)

	box.add_child(HSeparator.new())
	_address = _labeled_line(box, "Server address", "127.0.0.1")
	var join := Button.new()
	join.text = "Join server"
	join.custom_minimum_size.y = 40
	join.pressed.connect(func() -> void: join_requested.emit(_address.text.strip_edges(), int(_port.value), _player_name()))
	box.add_child(join)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_status)

	var hint := Label.new()
	hint.text = "Dedicated server:  godot --headless -- --server --port=24680"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", Color(0.45, 0.45, 0.42))
	hint.add_theme_font_size_override("font_size", 12)
	box.add_child(hint)

	var quit := Button.new()
	quit.text = "Quit"
	quit.pressed.connect(func() -> void: get_tree().quit())
	box.add_child(quit)


func _labeled_line(parent: Control, label_text: String, value: String) -> LineEdit:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size.x = 120
	row.add_child(l)
	var e := LineEdit.new()
	e.text = value
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(e)
	return e


func _player_name() -> String:
	var n := _name.text.strip_edges()
	return n if not n.is_empty() else "Survivor"


func show_status(text: String, is_error: bool) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4) if is_error else Color(0.8, 0.8, 0.75))
