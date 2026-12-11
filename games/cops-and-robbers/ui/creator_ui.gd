extends Control
## The character creator: CREATE YOUR CRIMINAL. Your character stands in a live 3D preview
## against a police lineup wall. Tabs down the left pick what to change; tiles and swatches
## on the right pick the option, and hovering one tries it on. Your street name goes on the
## booking board above the wall. Opens on first launch, and from the wardrobe in your home.
const S = preload("res://ui/style.gd")
const Body = preload("res://scripts/body.gd")

const TABS := [["body", "Body"], ["face", "Face"], ["hair", "Hair"], ["beard", "Facial hair"], ["top", "Top"],
	["bottom", "Bottom"], ["shoes", "Shoes"], ["hat", "Headwear"], ["glasses", "Glasses"]]
const HEAD_TABS := ["face", "hair", "beard", "hat", "glasses"]
const NAMES := ["Slim", "Ace", "Lucky", "Ghost", "Dutch", "Rook", "Moose", "Vegas", "Tiny", "Smokey", "Dice", "Nova",
	"Jinx", "Duke", "Kit", "Echo", "Bones", "Sully", "Red", "Mack"]

var world
var first := true          # first launch: there's no going back without a character
var look := {}
var tab := "body"
var zones: Array = []
var mouse := Vector2(-50, -50)
var note := ""
var yaw := 0.0
var dragging := false
var cam_t := 0.0           # 0 = whole body, 1 = close on the head
var shown_key := ""        # what the preview is showing: "" = the look, or "hair=afro" while hovering
var rng := RandomNumberGenerator.new()

var vpc: SubViewportContainer
var vp: SubViewport
var stage: Node3D
var body: Node3D
var cam: Camera3D
var board: Label3D
var name_edit: LineEdit
var overlay: Control

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	rng.randomize()
	vpc = SubViewportContainer.new()
	vpc.stretch = true
	vpc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vpc)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vpc.add_child(vp)
	_build_stage()
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	name_edit = LineEdit.new()
	name_edit.max_length = 16
	name_edit.placeholder_text = "Your street name"
	name_edit.add_theme_font_override("font", S.F_HEAD)
	name_edit.add_theme_font_size_override("font_size", 30)
	name_edit.add_theme_color_override("font_color", S.TEXT)
	name_edit.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.3))
	name_edit.add_theme_color_override("caret_color", S.ACCENT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.095, 0.1)
	sb.border_color = S.ACCENT
	sb.border_width_bottom = 3
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.skew = Vector2(-0.12, 0)
	name_edit.add_theme_stylebox_override("normal", sb)
	var sbf := sb.duplicate()
	sbf.bg_color = Color(0.12, 0.125, 0.13)
	name_edit.add_theme_stylebox_override("focus", sbf)
	name_edit.text_changed.connect(func(t): look.name = t; _update_board(); note = "")
	name_edit.text_submitted.connect(func(_t): confirm())
	add_child(name_edit)

## The lineup room inside the preview: a wall with height lines, a booking board, a floor,
## a key light that throws your shadow on the wall.
func _build_stage() -> void:
	stage = Node3D.new()
	vp.add_child(stage)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1d2327")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.82, 0.9)
	env.ambient_light_energy = 0.32
	we.environment = env
	stage.add_child(we)
	var wall_c := Color("4f6b74")
	_slab(Vector3(8, 4, 0.1), Vector3(0, 2.0, 0.95), wall_c)
	_slab(Vector3(8, 0.04, 4), Vector3(0, -0.02, 0), Color("2b3034"))
	_slab(Vector3(8, 0.12, 0.06), Vector3(0, 0.06, 0.9), Color("2b3034"))
	# height lines every six inches, labelled every foot
	for i in range(6, 15):
		var h := i * 0.1524
		var major := i % 2 == 0
		_slab(Vector3(6.5, 0.022 if major else 0.01, 0.01), Vector3(0, h, 0.895), Color(1, 1, 1, 0.75 if major else 0.4))
		if major:
			for sx in [-1.0, 1.0]:
				var l := Label3D.new()
				l.text = "%d'" % (i / 2)
				l.font = S.F_HEAD
				l.font_size = 96
				l.pixel_size = 0.0022
				l.modulate = Color(1, 1, 1, 0.8)
				l.outline_size = 0
				l.position = Vector3(sx * 1.25, h + 0.1, 0.89)
				l.rotation.y = PI
				stage.add_child(l)
	board = Label3D.new()
	board.font = S.F_HEAD
	board.font_size = 120
	board.pixel_size = 0.0016
	board.outline_size = 18
	board.outline_modulate = Color(0.05, 0.06, 0.06)
	board.modulate = S.ACCENT
	board.position = Vector3(0, 2.3, 0.88)
	board.rotation.y = PI
	stage.add_child(board)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.42, PI + 0.45, 0)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	stage.add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(1.6, 1.8, -2.2)
	fill.light_color = Color(0.75, 0.85, 1.0)
	fill.light_energy = 0.35
	fill.omni_range = 7.0
	stage.add_child(fill)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-1.4, 2.4, 0.5)
	rim.light_color = Color(1.0, 0.85, 0.6)
	rim.light_energy = 0.6
	rim.omni_range = 3.5
	stage.add_child(rim)
	body = Body.new()
	stage.add_child(body)
	body.pose = "pose"
	cam = Camera3D.new()
	cam.current = true
	stage.add_child(cam)

func _slab(size: Vector3, pos: Vector3, c: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = Body.mat(c, 0.95)
	mi.mesh = bm
	mi.position = pos
	stage.add_child(mi)

func _update_board() -> void:
	var n := String(look.get("name", "")).strip_edges().to_upper()
	board.text = "ELM HOLLOW PD  ·  %s" % (n if n != "" else "???")

# ---- opening and closing -----------------------------------------------------------------

func open(is_first: bool) -> void:
	first = is_first
	look = Body.clean_look(Game.look) if not Game.look.is_empty() else Body.random_look(rng)
	if not look.has("name"):
		look.name = ""
	tab = "body"
	note = ""
	yaw = 0.0
	cam_t = 0.0
	name_edit.text = String(look.name)
	_update_board()
	visible = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_show_look(look, "")
	if world != null:
		world.player.input_locked = true
		world.phone.close()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close() -> void:
	visible = false
	name_edit.release_focus()
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if world != null:
		world.player.input_locked = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

## Keep the look: it needs a street name of 2 to 16 letters or numbers.
func confirm() -> bool:
	var n := String(look.get("name", "")).strip_edges()
	var ok := n.length() >= 2 and n.length() <= 16
	for ch in n:
		if not (ch.is_valid_identifier() or ch.is_valid_int() or ch in " -_.'"):
			ok = false
	if not ok:
		note = "Pick a street name: 2 to 16 letters or numbers."
		return false
	look.name = n
	Game.set_look(look)
	close()
	Game.message.emit(("Welcome to Elm Hollow, %s." if first else "Looking good, %s.") % n, "good")
	return true

func cancel() -> void:
	if not first:
		close()

func randomize_look() -> void:
	var n: String = look.get("name", "")
	look = Body.random_look(rng)
	look.name = n
	_show_look(look, "")

func random_name() -> void:
	look.name = NAMES[rng.randi() % NAMES.size()] + ("" if rng.randf() < 0.6 else " %d" % rng.randi_range(2, 99))
	name_edit.text = look.name
	_update_board()
	note = ""

## Change one part of the look.
func pick(key: String, value) -> void:
	look[key] = value
	_show_look(look, "")

func _show_look(lk: Dictionary, key: String) -> void:
	shown_key = key
	body.setup_look(lk)
	body.animate(0.0, 0.0)

# ---- per-frame -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not visible:
		return
	var want := 1.0 if tab in HEAD_TABS else 0.0
	cam_t = move_toward(cam_t, want, delta * 3.0)
	var t := cam_t * cam_t * (3.0 - 2.0 * cam_t)
	cam.fov = lerpf(34.0, 30.0, t)
	cam.position = Vector3(0, 1.2, -4.1).lerp(Vector3(0, 1.74, -2.0), t)
	cam.look_at(Vector3(0, lerpf(1.13, 1.7, t), 0))
	board.modulate.a = 1.0 - t
	if not dragging:
		yaw = lerp_angle(yaw, 0.35 * sin(Time.get_ticks_msec() * 0.0004), minf(1.0, delta * 0.8))
	body.rotation.y = yaw
	body.animate(delta, 0.0)
	queue_redraw()
	overlay.queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		mouse = e.position
		if dragging:
			yaw += e.relative.x * 0.012
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			name_edit.release_focus()
			for z in zones:
				if z.rect.has_point(e.position):
					click(z)
					return
			if vpc.get_rect().has_point(e.position):
				dragging = true
		elif e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
			dragging = false

func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or not e.pressed or name_edit.has_focus():
		return
	match e.physical_keycode:
		KEY_ENTER, KEY_KP_ENTER:
			confirm()
		KEY_ESCAPE:
			cancel()
		KEY_Q:
			yaw -= 0.4
		KEY_E:
			yaw += 0.4
	accept_event()

func click(z: Dictionary) -> void:
	match z.id:
		"tab":
			tab = z.arg
		"pick":
			pick(z.arg[0], z.arg[1])
		"random":
			randomize_look()
		"name":
			random_name()
		"confirm":
			confirm()
		"cancel":
			cancel()
		"turn":
			yaw += z.arg

func _hit(r: Rect2, id: String, arg = null) -> void:
	zones.append({"rect": r, "id": id, "arg": arg})

# ---- drawing -------------------------------------------------------------------------------

func _slant(r: Rect2, c: Color, k := 10.0) -> void:
	draw_colored_polygon(PackedVector2Array([r.position + Vector2(k, 0), Vector2(r.end.x, r.position.y), r.end - Vector2(k, 0), Vector2(r.position.x, r.end.y)]), c)

func _slant_line(r: Rect2, c: Color, w: float, k := 10.0) -> void:
	var p := PackedVector2Array([r.position + Vector2(k, 0), Vector2(r.end.x, r.position.y), r.end - Vector2(k, 0), Vector2(r.position.x, r.end.y), r.position + Vector2(k, 0)])
	draw_polyline(p, c, w, true)

func _button(r: Rect2, label: String, id: String, arg = null, primary := true, fs := 26) -> void:
	var hot := r.has_point(mouse)
	var bg := (S.ACCENT.lightened(0.18) if hot else S.ACCENT) if primary else (Color(0.27, 0.28, 0.3) if hot else Color(0.2, 0.21, 0.22))
	_slant(r.grow(3), Color(0, 0, 0, 0.35), 12)
	_slant(r, bg, 12)
	var fg := Color(0.06, 0.07, 0.04) if primary else S.TEXT
	S.text(self, S.F_HEAD, r.position + Vector2(0, r.size.y * 0.5 + fs * 0.36), label.to_upper(), fs, fg, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_hit(r, id, arg)

## Options and swatches for the open tab: [title, key, options [[value, label]], palette key, palette, palette title].
func _tab_spec() -> Dictionary:
	match tab:
		"body":
			return {"key": "frame", "opts": Body.FRAMES, "pal_key": "skin", "pal": Body.SKINS, "pal_title": "Skin tone"}
		"face":
			var faces: Array = []
			for i in Body.FACES.size():
				faces.append([i, "Face %d" % (i + 1)])
			return {"key": "face", "opts": faces, "pal_key": "skin", "pal": Body.SKINS, "pal_title": "Skin tone"}
		"hair":
			return {"key": "hair", "opts": Body.HAIRS, "pal_key": "hair_c", "pal": Body.HAIR_COLORS, "pal_title": "Hair color"}
		"beard":
			return {"key": "beard", "opts": Body.BEARDS, "pal_key": "hair_c", "pal": Body.HAIR_COLORS, "pal_title": "Color (shared with your hair)"}
		"top":
			return {"key": "top", "opts": Body.TOPS, "pal_key": "top_c", "pal": Body.CLOTH, "pal_title": "Color"}
		"bottom":
			return {"key": "bottom", "opts": Body.BOTTOMS, "pal_key": "bottom_c", "pal": Body.CLOTH, "pal_title": "Color"}
		"shoes":
			return {"key": "shoes", "opts": Body.SHOES, "pal_key": "shoes_c", "pal": Body.CLOTH, "pal_title": "Color"}
		"hat":
			return {"key": "hat", "opts": Body.HATS, "pal_key": "hat_c", "pal": Body.CLOTH, "pal_title": "Color"}
		"glasses":
			return {"key": "glasses", "opts": Body.GLASSES}
	return {}

func _draw() -> void:
	if not visible:
		return
	if size != get_viewport_rect().size:
		size = get_viewport_rect().size
	zones.clear()
	var W := size.x
	var H := size.y
	var lw := 300.0
	var pw := clampf(W * 0.33, 460.0, 560.0)
	var px := W - pw - 32.0
	# backdrop: dark, with diagonal speed stripes
	draw_rect(Rect2(Vector2.ZERO, size), Color("15191c"))
	for i in range(-6, 30):
		var x0 := i * 90.0
		draw_colored_polygon(PackedVector2Array([Vector2(x0, H), Vector2(x0 + 40, H), Vector2(x0 + 40 + H * 0.45, 0), Vector2(x0 + H * 0.45, 0)]), Color(1, 1, 1, 0.018))
	vpc.position = Vector2(lw + 40, 0)
	vpc.size = Vector2(px - lw - 60, H)
	var want_hover := ""
	var hover_look := {}
	# --- left: title and tabs
	var x := 36.0
	var y := 74.0
	S.text(self, S.F_HEAD, Vector2(x, y), "CREATE YOUR" if first else "CHANGE YOUR", 44, S.TEXT)
	S.text(self, S.F_HEAD, Vector2(x, y + 62), "CRIMINAL" if first else "LOOK", 72, S.ACCENT, HORIZONTAL_ALIGNMENT_LEFT, -1, 0)
	S.text(self, S.F_SEMI, Vector2(x, y + 100), "Everyone in Elm Hollow will know this face." if first else "The wardrobe at home. Changes are free.", 18, S.MUTED)
	S.text(self, S.F_SEMI, Vector2(x, y + 122), "Wear a mask on jobs.", 18, S.MUTED)
	y = 240.0
	for i in TABS.size():
		var t = TABS[i]
		var r := Rect2(x, y, lw - 20, 46)
		var on: bool = tab == t[0]
		var hot := r.has_point(mouse)
		_slant(r, S.ACCENT if on else (Color(0.25, 0.26, 0.28) if hot else Color(0.17, 0.18, 0.19)))
		var fg := Color(0.06, 0.07, 0.04) if on else S.TEXT
		S.text(self, S.F_BOLD, Vector2(x + 22, y + 30), "%02d" % (i + 1), 17, fg if on else S.MUTED)
		S.text(self, S.F_HEAD, Vector2(x + 54, y + 33), String(t[1]).to_upper(), 27, fg)
		_hit(r, "tab", t[0])
		y += 54
	# --- right: the option panel
	var spec := _tab_spec()
	var ptop := 40.0
	var pbot := H - 40.0
	draw_rect(Rect2(px, ptop, pw, pbot - ptop), Color(0.12, 0.13, 0.14, 0.96))
	draw_rect(Rect2(px, ptop, pw, 6), S.ACCENT)
	var ix := px + 24
	var iw := pw - 48
	y = ptop + 56
	var tname := ""
	for t in TABS:
		if t[0] == tab:
			tname = t[1]
	S.text(self, S.F_HEAD, Vector2(ix, y), tname.to_upper(), 42)
	S.text(self, S.F_BOLD, Vector2(ix, y - 4), "%d OPTIONS" % spec.opts.size(), 17, S.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, iw)
	y += 22
	var cols := 3
	var gap := 10.0
	var tw := (iw - gap * (cols - 1)) / cols
	var th := 54.0
	for i in spec.opts.size():
		var o = spec.opts[i]
		var r := Rect2(ix + (i % cols) * (tw + gap), y + (i / cols) * (th + gap), tw, th)
		var on: bool = look.get(spec.key) == o[0]
		var hot := r.has_point(mouse)
		_slant(r, Color(0.24, 0.25, 0.27) if hot else Color(0.18, 0.19, 0.2), 8)
		if on:
			_slant_line(r, S.ACCENT, 3.0, 8)
		S.text(self, S.F_HEAD, r.position + Vector2(0, 35), String(o[1]).to_upper(), 22, S.ACCENT if on else S.TEXT, HORIZONTAL_ALIGNMENT_CENTER, tw)
		_hit(r, "pick", [spec.key, o[0]])
		if hot and not on:
			want_hover = "%s=%s" % [spec.key, o[0]]
			hover_look = look.duplicate()
			hover_look[spec.key] = o[0]
	y += ceili(spec.opts.size() / float(cols)) * (th + gap) + 18
	if spec.has("pal"):
		S.text(self, S.F_BOLD, Vector2(ix, y + 4), String(spec.pal_title).to_upper(), 18, S.MUTED)
		y += 22
		var sr := 19.0
		var per := int((iw + 10) / (sr * 2 + 12))
		for i in spec.pal.size():
			var c := Vector2(ix + sr + (i % per) * (sr * 2 + 12), y + sr + (i / per) * (sr * 2 + 12))
			var on: bool = int(look.get(spec.pal_key, -1)) == i
			var hot := c.distance_to(mouse) <= sr
			if on or hot:
				draw_circle(c, sr + 5, S.ACCENT if on else Color(1, 1, 1, 0.5))
			draw_circle(c, sr, Color(spec.pal[i]))
			_hit(Rect2(c - Vector2(sr, sr), Vector2(sr, sr) * 2), "pick", [spec.pal_key, i])
			if hot and not on:
				want_hover = "%s=%d" % [spec.pal_key, i]
				hover_look = look.duplicate()
				hover_look[spec.pal_key] = i
		y += ceili(spec.pal.size() / float(per)) * (sr * 2 + 12)
	# --- bottom of the panel: name, dice, confirm
	var by := pbot - 186
	S.text(self, S.F_BOLD, Vector2(ix, by), "STREET NAME", 18, S.MUTED)
	name_edit.position = Vector2(ix, by + 10)
	name_edit.size = Vector2(iw - 150, 50)
	_button(Rect2(ix + iw - 138, by + 12, 138, 46), "Random", "name", null, false, 22)
	if note != "":
		S.text(self, S.F_BOLD, Vector2(ix, by + 84), note, 18, S.RED)
	var bw := (iw - 12) * 0.38
	_button(Rect2(ix, pbot - 76, bw, 52), "Randomize", "random", null, false, 24)
	if not first:
		_button(Rect2(ix + bw + 12, pbot - 76, bw * 0.62, 52), "Cancel", "cancel", null, false, 24)
	var cx := ix + bw + 12 + (0.0 if first else bw * 0.62 + 12)
	_button(Rect2(cx, pbot - 76, ix + iw - cx, 52), "Hit the streets" if first else "Save look", "confirm", null, true, 28)
	# hover try-on
	if want_hover != shown_key:
		if want_hover == "":
			_show_look.call_deferred(look, "")
		else:
			_show_look.call_deferred(hover_look, want_hover)

func _draw_overlay() -> void:
	if not visible:
		return
	var r := vpc.get_rect()
	var y := r.end.y - 34
	var hint := "DRAG OR Q / E TO TURN  ·  HOVER TO TRY ON  ·  ENTER TO CONFIRM"
	S.text(overlay, S.F_BOLD, Vector2(r.position.x, y), hint, 17, Color(1, 1, 1, 0.6), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	for s in [-1, 1]:
		var c := Vector2(r.get_center().x + s * 190, r.end.y - 86)
		var hot := c.distance_to(mouse) < 24
		overlay.draw_circle(c, 24, Color(0.2, 0.21, 0.22, 0.9) if not hot else Color(0.3, 0.31, 0.33, 0.95))
		var a := PackedVector2Array([c + Vector2(s * 9, 0), c + Vector2(-s * 6, -10), c + Vector2(-s * 6, 10)])
		overlay.draw_colored_polygon(a, S.ACCENT)
		_hit(Rect2(c - Vector2(24, 24), Vector2(48, 48)), "turn", s * 0.6)
