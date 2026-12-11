extends Control
## The in-game HUD, in the same style as the inventory: minimap and wanted level top
## left, compass top center, money top right, event feed bottom left, quick bar with
## item icons bottom center, bag weight bottom right, prompts with key caps.
const Items = preload("res://scripts/items.gd")
const S = preload("res://ui/style.gd")
const Minimap = preload("res://ui/minimap.gd")

var world
var msgs: Array = []
var busted_kind := ""
var busted_t := 0.0
var help := false
var alarm_b = null
var map
var clock := 19.0 * 60.0 + 40.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Game.message.connect(func(t, tone): msgs.append({"t": t, "tone": tone, "age": 0.0, "clock": _clock()}))
	map = Minimap.new()
	map.world = world
	map.position = Vector2(20, 20)
	map.size = Vector2(230, 230)
	add_child(map)

func _clock() -> String:
	var m := int(clock) % (24 * 60)
	return "%02d:%02d" % [m / 60, m % 60]

func alarm_banner(b) -> void:
	alarm_b = b

func busted(kind: String) -> void:
	busted_kind = kind
	busted_t = 3.2

func toggle_help() -> void:
	help = not help

func _process(delta: float) -> void:
	clock += delta / 6.0
	for m in msgs:
		m.age += delta
	msgs = msgs.filter(func(m): return m.age < 10.0)
	while msgs.size() > 6:
		msgs.pop_front()
	busted_t -= delta
	if map != null:
		map.world = world
		map.visible = world != null and not world.ui_open()
	queue_redraw()

func _star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + i * PI / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	draw_colored_polygon(pts, col)

func _bar(r: Rect2, frac: float, col: Color) -> void:
	draw_rect(r, Color(0, 0, 0, 0.55))
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y)), col)

func _draw() -> void:
	if size != get_viewport_rect().size:
		size = get_viewport_rect().size
	if world == null or world.player == null:
		return
	var p = world.player
	var sz := size
	if world.ui_open():
		return
	if p.hurt_t > 0.0:
		draw_rect(Rect2(Vector2.ZERO, sz), Color(0.7, 0, 0, 0.25 * p.hurt_t / 0.35))
	_wanted(p)
	_compass(p, sz)
	# money
	S.text(self, S.F_HEAD, Vector2(0, 56), Items.money(Game.money), 46, S.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, sz.x - 28, 6)
	var unbanked := 0
	for it in Game.carry.items:
		if Items.def(it).cat == "cash":
			unbanked += Items.value(it)
	if unbanked > 0:
		S.text(self, S.F_BOLD, Vector2(0, 84), "+%s IN THE BAG, NOT BANKED" % Items.money(unbanked), 19, S.AMBER, HORIZONTAL_ALIGNMENT_RIGHT, sz.x - 28, 4)
	if not help:
		S.keyhint(self, Vector2(sz.x - 28, 116), "F1", "Controls", true)
	_alarm(sz)
	if p.aiming:
		var c := sz * 0.5
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			draw_line(c + d * 5, c + d * 13, Color.WHITE, 2.0)
		draw_circle(c, 1.5, S.ACCENT)
	if p.cuff > 0.01 and not p.dead:
		var r := Rect2(sz.x * 0.5 - 190, sz.y * 0.5 + 70, 380, 58)
		draw_rect(r, S.PANEL_HEAD)
		draw_rect(Rect2(r.position, Vector2(4, r.size.y)), S.RED)
		S.text(self, S.F_HEAD, r.position + Vector2(0, 28), "GETTING CUFFED  ·  BREAK AWAY", 24, S.RED, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		_bar(Rect2(r.position + Vector2(20, 40), Vector2(r.size.x - 40, 7)), p.cuff, S.RED)
	if p.vehicle != null:
		_speedo(p, sz)
	else:
		_prompt(p, sz)
	_quickbar(p, sz)
	_bag(sz)
	_feed(sz)
	if busted_t > 0.0:
		draw_rect(Rect2(Vector2.ZERO, sz), Color(0, 0, 0, 0.6))
		S.text(self, S.F_HEAD, Vector2(0, sz.y * 0.46), "BUSTED" if busted_kind == "arrested" else "WASTED", 110, S.RED, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 10)
		S.text(self, S.F_BOLD, Vector2(0, sz.y * 0.46 + 52), ("They take the bag. Your gear stays." if busted_kind == "arrested" else "Everything you carried is gone. The stash is safe.").to_upper(), 26, S.TEXT, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 5)
	if help:
		_help(sz)
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless" and busted_t <= 0.0 and not help:
		S.text(self, S.F_HEAD, Vector2(0, sz.y * 0.5 - 40), "CLICK TO LOOK AROUND", 30, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, sz.x, 6)

func _wanted(p) -> void:
	var r := Rect2(20, 258, 230, 78)
	draw_rect(r, S.PANEL)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 30)), S.PANEL_HEAD)
	S.text(self, S.F_HEAD, r.position + Vector2(10, 23), "WANTED" if Game.heat > 0 else "CLEAN", 22, S.RED if Game.heat > 0 else S.ACCENT)
	for i in 5:
		_star(r.position + Vector2(112 + i * 25, 15), 10.0, S.RED if i < Game.heat else Color(1, 1, 1, 0.16))
	var status: String = Game.heat_status()
	if Game.heat == 0 and world.at_safehouse():
		status = "Safehouse  ·  you can stash"
	S.text(self, S.F_BOLD, r.position + Vector2(10, 52), status.to_upper(), 18, S.TEXT if Game.heat > 0 else S.MUTED)
	var tags: Array = []
	if p.masked:
		tags.append("MASK ON")
	if Game.heat > 0:
		tags.append("FACE KNOWN" if Game.face_seen else "MASKED SUSPECT")
		var n: int = world.police.cops.filter(func(c): return is_instance_valid(c) and c.state != "dead").size()
		var cr: int = world.police.cruisers.filter(func(c): return is_instance_valid(c) and c.mode in ["drive", "pursue"]).size()
		tags.append("%d COP%s" % [n, "" if n == 1 else "S"] if cr == 0 else "%d CRUISER%s" % [cr, "" if cr == 1 else "S"])
	S.text(self, S.F_SEMI, r.position + Vector2(10, 71), "  ·  ".join(tags), 15, Color(1, 0.75, 0.6) if Game.heat > 0 else S.MUTED)

func _compass(p, sz: Vector2) -> void:
	var w := 460.0
	var r := Rect2(sz.x * 0.5 - w * 0.5, 14, w, 30)
	draw_rect(r, Color(0.08, 0.085, 0.09, 0.55))
	var yaw: float = p.yaw.rotation.y
	var heading := fposmod(-rad_to_deg(yaw), 360.0)
	var names := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}
	for k in range(-120, 121, 15):
		var deg := int(round(heading / 15.0)) * 15 + k
		var off := (deg - heading) * 2.6
		if absf(off) > w * 0.5 - 14:
			continue
		var x := r.get_center().x + off
		var d := posmod(deg, 360)
		if names.has(d):
			S.text(self, S.F_HEAD, Vector2(x - 20, r.position.y + 23), names[d], 20, S.ACCENT if d == 0 else S.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 40)
		else:
			S.text(self, S.F_SEMI, Vector2(x - 20, r.position.y + 21), str(d), 13, S.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 40)
	var c := r.get_center().x
	draw_colored_polygon(PackedVector2Array([Vector2(c - 6, r.end.y + 7), Vector2(c + 6, r.end.y + 7), Vector2(c, r.end.y + 1)]), S.ACCENT)

func _alarm(sz: Vector2) -> void:
	if alarm_b == null or not alarm_b.alarm in ["entry", "ringing"]:
		return
	var t: String = ("ALARM  %ds  ·  CUT THE WIRES AT THE PANEL" % ceili(alarm_b.entry_t)) if alarm_b.alarm == "entry" else "ALARM RINGING  ·  COPS ARE ON THE WAY"
	var w := S.text_w(S.F_HEAD, t, 26) + 60.0
	var r := Rect2(sz.x * 0.5 - w * 0.5, 60, w, 40)
	var flash := 0.75 + 0.25 * sin(Time.get_ticks_msec() / 90.0)
	draw_colored_polygon(PackedVector2Array([r.position + Vector2(10, 0), Vector2(r.end.x, r.position.y), r.end - Vector2(10, 0), Vector2(r.position.x, r.end.y)]), Color(0.75, 0.08, 0.05, 0.9 * flash))
	S.text(self, S.F_HEAD, r.position + Vector2(0, 29), t, 26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, w)

func _prompt(p, sz: Vector2) -> void:
	var cx := sz.x * 0.5
	var y := sz.y - 196
	if p.hold_target != null:
		var t: String = String(p.hold_opt.text).to_upper()
		var w := S.text_w(S.F_BOLD, t, 22) + 40.0
		var r := Rect2(cx - w * 0.5, y - 26, w, 48)
		draw_rect(r, S.PANEL_HEAD)
		S.text(self, S.F_BOLD, r.position + Vector2(0, 25), t, 22, S.TEXT, HORIZONTAL_ALIGNMENT_CENTER, w)
		draw_rect(Rect2(r.position + Vector2(12, 34), Vector2(w - 24, 6)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(r.position + Vector2(12, 34), Vector2((w - 24) * clampf(p.hold_progress(), 0, 1), 6)), S.ACCENT)
		return
	if p.focus == null or p.dead:
		return
	var pr: Dictionary = p.focus.prompt(p)
	var rows: Array = []
	if pr.e != null:
		rows.append(["E", ("HOLD  " if pr.e.time > 0.0 else "") + String(pr.e.text).to_upper()])
	if pr.f != null:
		rows.append(["F", ("HOLD  " if pr.f.time > 0.0 else "") + String(pr.f.text).to_upper()])
	if pr.info != "":
		rows.append(["", pr.info])
	for row in rows:
		var t: String = row[1]
		var w := S.text_w(S.F_BOLD, t, 20) + (60.0 if row[0] != "" else 32.0)
		var r := Rect2(cx - w * 0.5, y - 18, w, 34)
		draw_rect(r, Color(0.08, 0.085, 0.09, 0.82))
		if row[0] != "":
			S.keyhint(self, r.position + Vector2(10, 17), row[0], t)
		else:
			S.text(self, S.F_SEMI, r.position + Vector2(0, 23), t, 19, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, w)
		y += 40

## Driving: speed, the car's condition, and the keys.
func _speedo(p, sz: Vector2) -> void:
	var v = p.vehicle
	var w := 296.0
	var r := Rect2(sz.x - 316, sz.y - 200, w, 92)
	draw_rect(r, Color(0.08, 0.085, 0.09, 0.82))
	S.text(self, S.F_HEAD, r.position + Vector2(18, 58), str(v.mph()), 58, S.TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, 5)
	S.text(self, S.F_BOLD, r.position + Vector2(18 + S.text_w(S.F_HEAD, str(v.mph()), 58) + 8, 56), "MPH", 20, S.MUTED)
	var tag: String = "YOUR CAR" if v.mine else ("STOLEN · REPORTED" if v.reported else "STOLEN")
	S.text(self, S.F_BOLD, r.position + Vector2(0, 26), tag, 17, S.ACCENT if v.mine else (S.RED if v.reported else S.AMBER), HORIZONTAL_ALIGNMENT_RIGHT, w - 16)
	S.text(self, S.F_SEMI, r.position + Vector2(0, 50), "CAR %d%%" % int(v.hp), 17, S.TEXT if v.hp > 35.0 else S.RED, HORIZONTAL_ALIGNMENT_RIGHT, w - 16)
	_bar(Rect2(r.position + Vector2(150, 60), Vector2(w - 166, 6)), v.hp / 100.0, Color(0.9, 0.3, 0.28) if v.hp <= 35.0 else S.ACCENT)
	var kx := S.keyhint(self, r.position + Vector2(18, r.size.y - 12), "E", "Get out")
	S.keyhint(self, r.position + Vector2(18 + kx + 14, r.size.y - 12), "SPACE", "Handbrake")

func _quickbar(p, sz: Vector2) -> void:
	var cw := 64.0
	var ww := 128.0
	var gap := 6.0
	var total := ww + 4.0 * (cw + gap)
	var x := sz.x * 0.5 - total * 0.5
	var y := sz.y - 86.0
	# health, armor, breath
	_bar(Rect2(x, y - 22, total, 6), Game.health / 100.0, Color(0.9, 0.3, 0.28))
	if Game.equip.armor != null:
		_bar(Rect2(x, y - 13, total, 4), Game.armor / float(Items.def(Game.equip.armor).armor), Color(0.45, 0.7, 1.0))
	if p.stamina < 0.99:
		_bar(Rect2(x + total * 0.25, y - 31, total * 0.5, 3), p.stamina, Color(1, 1, 1, 0.8))
	for i in 5:
		var r := Rect2(x, y, ww if i == 0 else cw, cw)
		var locked: bool = i >= 1 and i - 1 >= Game.quick_count()
		var it = Game.equip.weapon if i == 0 else (null if locked else Game.quick[i - 1])
		if it != null:
			S.tile(self, r, it, 1.0, false)
		else:
			S.empty_cell(self, r, locked)
		if i == 0 and p.drawn:
			draw_rect(r.grow(2), S.ACCENT, false, 2.0)
		S.text(self, S.F_BOLD, r.position + Vector2(6, 17), str(i + 1), 15, Color(1, 1, 1, 0.6), HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
		if i == 0 and it != null:
			S.text(self, S.F_BOLD, r.position + Vector2(0, r.size.y - 6), "%d | %d" % [it.ammo, Game.ammo_carried()], 17, S.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 6, 4)
		x += r.size.x + gap

func _bag(sz: Vector2) -> void:
	var r := Rect2(sz.x - 316, sz.y - 96, 296, 78)
	draw_rect(r, S.PANEL)
	var ic := Rect2(r.position + Vector2(7, 7), Vector2(64, 64))
	if Game.equip.bag != null:
		S.tile(self, ic, Game.equip.bag, 1.0, false)
	else:
		S.empty_cell(self, ic)
	var x := r.position.x + 82
	S.text(self, S.F_HEAD, Vector2(x, r.position.y + 27), Game.bag_name().to_upper(), 22)
	S.text(self, S.F_BOLD, Vector2(x, r.position.y + 27), Items.money(Game.carry.value()), 20, S.AMBER if Game.carry.value() > 0 else S.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, r.end.x - x - 12)
	var ratio: float = Game.carry_ratio()
	_bar(Rect2(x, r.position.y + 38, r.end.x - x - 12, 8), ratio, S.RED if ratio > 0.85 else (S.AMBER if ratio > 0.5 else S.ACCENT))
	S.text(self, S.F_SEMI, Vector2(x, r.position.y + 66), "%.1f / %.0f KG%s" % [Game.carry.kg(), Game.carry.max_kg, "  ·  SLOWED" if ratio > 0.5 else ""], 16, S.MUTED)

func _feed(sz: Vector2) -> void:
	var y := sz.y - 34.0
	for i in range(msgs.size() - 1, -1, -1):
		var m: Dictionary = msgs[i]
		var a := clampf(10.0 - m.age, 0.0, 1.0)
		var col: Color = {"bad": Color(1, 0.84, 0.38), "good": S.ACCENT, "info": S.TEXT}.get(m.tone, S.TEXT)
		col.a = a
		S.text(self, S.F_BOLD, Vector2(22, y), m.clock, 17, Color(1, 1, 1, 0.55 * a), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
		S.text(self, S.F_BOLD, Vector2(66, y), S.fit(S.F_BOLD, m.t, 18, sz.x * 0.5 - 330), 18, col, HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
		y -= 25.0

func _help(sz: Vector2) -> void:
	var rows := [
		["WASD", "Move"], ["SHIFT", "Sprint"], ["C", "Crouch"], ["SPACE", "Jump"],
		["E", "Use  ·  hold for locks, searching, safes"], ["F", "Loud option  ·  crowbar"],
		["M", "Mask on / off"], ["1", "Draw pistol"], ["RMB", "Aim  ·  freezes witnesses"], ["LMB", "Shoot"], ["R", "Reload"],
		["2-5", "Quick slots"], ["H", "Hands up"], ["TAB", "Bag and gear"], ["P", "Phone  ·  jobs, buyers, shop"], ["E", "Get in a car  ·  hotwire a stolen one"], ["W S A D", "Drive  ·  SPACE handbrake  ·  E get out"],
	]
	var w := 620.0
	var h := 70.0 + ceilf(rows.size() / 2.0) * 34.0 + 118.0
	var r := Rect2(sz.x * 0.5 - w * 0.5, sz.y * 0.5 - h * 0.5, w, h)
	S.panel(self, r, "Controls", "F1 to close")
	for i in rows.size():
		var col := i % 2
		var row := i / 2
		S.keyhint(self, r.position + Vector2(20 + col * 300, 80 + row * 34), rows[i][0], rows[i][1])
	var y := r.position.y + 80 + ceilf(rows.size() / 2.0) * 34 + 10
	for l in ["Zero heat + stash = banked.  Arrested = lose the bag, keep gear.  Killed = lose everything carried.",
			"Picked locks are quiet and skip alarms. Crowbars are fast, loud and trip them.",
			"Mask off out of sight drops masked-suspect heat by 2."]:
		S.text(self, S.F_SEMI, Vector2(r.position.x + 20, y), l, 18, S.MUTED, HORIZONTAL_ALIGNMENT_LEFT, w - 40)
		y += 26
