extends Control
## Bag, gear, loot and stash screen, laid out like Rob Run's trunk / bag / equipment
## screen: three dark panels, condensed italic headers, lime tabs, rendered item icons on
## rarity-colored tiles, X'd-out slots you can't use, key hints along the bottom.
## Added on top of Rob Run: item weight and a weight bar, drop previews (green fits,
## red doesn't), a HOT mark on stolen goods, locks that stop you selling an item,
## and rotation while dragging.
##   Drag to move. Shift+click: quick transfer. Right-click: lock. R while dragging: rotate.
const Items = preload("res://scripts/items.gd")
const S = preload("res://ui/style.gd")

const SLOTS := ["mask", "armor", "bag", "pouch", "weapon"]
const QUICK_CATS := ["tool", "med", "ammo"]
const GAP := 4.0
const PAD := 16.0
const EQUIP_W := 300.0
const BAG_COLS := 8
const BAG_ROWS := 6

var world
var mode := ""          # inv, loot, stash
var other = null
var other_title := ""
var other_place := ""
var source = null
var pitch := 62.0
var zones: Array = []
var drag = null
var mouse := Vector2(-100, -100)
var note := ""
var note_t := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

func open_inventory() -> void:
	mode = "inv"
	other = null
	_show()

func open_loot(src) -> void:
	mode = "loot"
	source = src
	other = src.grid
	other_title = src.label
	other_place = src.building.label if src.building != null else ""
	_show()

func open_stash() -> void:
	mode = "stash"
	other = Game.stash
	other_title = "Stash"
	other_place = "Unit 4  ·  safe from arrests and deaths"
	_show()

## A home's own stash: a private copy nobody else can reach.
func open_home_stash(id: String) -> void:
	mode = "stash"
	other = Game.home_stash(id)
	other_title = "Stash"
	other_place = "%s  ·  private, safe from arrests and deaths" % Game.HOMES[id].name
	_show()

func _show() -> void:
	visible = true
	note = ""
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	queue_redraw()

func close() -> void:
	if not visible:
		return
	if drag != null:
		_return_drag()
	if mode == "stash":
		Game.bank_cash(other)
	visible = false
	Game.save_game()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _say(t: String) -> void:
	note = t
	note_t = 4.0

func _process(delta: float) -> void:
	if visible:
		note_t -= delta
		queue_redraw()

# ---- layout ------------------------------------------------------------------------

func _grid_size(g) -> Vector2:
	return Vector2(g.w, g.h) * pitch - Vector2(GAP, GAP)

func _layout() -> Dictionary:
	zones.clear()
	var carry = Game.carry
	var cols: int = BAG_COLS + (other.w if other != null else 0)
	var rows: int = maxi(BAG_ROWS, other.h if other != null else 0)
	pitch = floorf(minf(62.0, minf((size.x - 60.0 - EQUIP_W - PAD * 4.0 - 28.0) / cols, (size.y - 300.0) / rows)))
	var bag_w := BAG_COLS * pitch - GAP + PAD * 2.0
	var oth_w := (_grid_size(other).x + PAD * 2.0) if other != null else 0.0
	var total := bag_w + EQUIP_W + 14.0 + ((oth_w + 14.0) if other != null else 0.0)
	var x := (size.x - total) * 0.5
	var h := maxf(570.0, 104.0 + BAG_ROWS * pitch - GAP + 58.0)
	var oth_h := (104.0 + _grid_size(other).y + 58.0) if other != null else 0.0
	h = maxf(h, oth_h)
	var y := maxf(20.0, (size.y - h) * 0.5 - 10.0)
	var L := {}
	if other != null:
		L.other = Rect2(x, y, oth_w, maxf(oth_h, 420.0))
		zones.append({"type": "grid", "grid": other, "rect": Rect2(L.other.position + Vector2(PAD, 104), _grid_size(other))})
		x += oth_w + 14.0
	L.bag = Rect2(x, y, bag_w, h)
	zones.append({"type": "grid", "grid": carry, "rect": Rect2(L.bag.position + Vector2(PAD, 104), _grid_size(carry))})
	x += bag_w + 14.0
	L.equip = Rect2(x, y, EQUIP_W, h)
	var e: Vector2 = L.equip.position + Vector2(PAD, 58)
	var iw := EQUIP_W - PAD * 2.0
	var half := (iw - 8.0) * 0.5
	var slot_rects := {
		"weapon": Rect2(e, Vector2(iw, 96)),
		"armor": Rect2(e + Vector2(0, 104), Vector2(half, 112)),
		"bag": Rect2(e + Vector2(half + 8, 104), Vector2(half, 112)),
		"mask": Rect2(e + Vector2(0, 224), Vector2(half, 80)),
		"pouch": Rect2(e + Vector2(0, 340), Vector2(108, 126)),
	}
	L.stats = Rect2(e + Vector2(half + 8, 224), Vector2(half, 80))
	L.pouch_label = e + Vector2(0, 330)
	for s in SLOTS:
		zones.append({"type": "slot", "slot": s, "rect": slot_rects[s]})
	var qx: float = e.x + 116.0
	var qw := (iw - 116.0 - 6.0) * 0.5
	for i in 4:
		zones.append({"type": "quick", "i": i, "rect": Rect2(qx + (i % 2) * (qw + 6.0), e.y + 340.0 + (i / 2) * 66.0, qw, 60)})
	if other != null and mode == "loot":
		zones.append({"type": "button", "id": "take_all", "rect": Rect2(L.other.end.x - 150, L.other.end.y - 44, 140, 32)})
	zones.append({"type": "button", "id": "close", "rect": Rect2(L.equip.end.x - 110, L.equip.end.y - 44, 100, 32)})
	return L

func _zone_at(p: Vector2):
	for z in zones:
		if z.rect.has_point(p):
			return z
	return null

func _cell_at(z: Dictionary, p: Vector2) -> Vector2i:
	var c: Vector2 = ((p - z.rect.position) / pitch).floor()
	return Vector2i(int(c.x), int(c.y))

func _item_at(p: Vector2):
	var z = _zone_at(p)
	if z == null:
		return null
	match z.type:
		"grid":
			var c := _cell_at(z, p)
			return z.grid.item_at(c.x, c.y)
		"slot":
			return Game.equip[z.slot]
		"quick":
			return Game.quick[z.i] if z.i < Game.quick_count() else null
	return null

# ---- input -------------------------------------------------------------------------

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		mouse = e.position
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		mouse = e.position
		var z = _zone_at(mouse)
		if z != null and z.type == "button":
			if z.id == "take_all":
				take_all()
			elif z.id == "close":
				close()
			return
		var it = _item_at(mouse)
		if it == null:
			return
		if e.shift_pressed or e.double_click:
			quick_move(it, z)
		else:
			_begin_drag(it, z)
	elif e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		mouse = e.position
		if drag != null:
			_drop(mouse)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
		var it = _item_at(e.position)
		if it != null:
			it.locked = not it.locked
			_say(("Locked: %s won't be sold." if it.locked else "Unlocked: %s can be sold.") % Items.def(it).name)

func _input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey) or not e.pressed or e.echo:
		return
	if e.keycode == KEY_R and drag != null:
		drag.it.rot = not drag.it.rot
		var d := Items.dims(drag.it)
		drag.off = Vector2(d.x, d.y) * pitch * 0.5
		get_viewport().set_input_as_handled()
	elif e.keycode == KEY_E and mode == "loot":
		take_all()
		get_viewport().set_input_as_handled()

func _begin_drag(it: Dictionary, z: Dictionary) -> void:
	var from := {"type": z.type}
	match z.type:
		"grid":
			from.grid = z.grid
			from.x = it.x
			from.y = it.y
			from.rot = it.rot
			z.grid.remove(it)
		"slot":
			if z.slot == "bag" and not Game.can_swap_bag():
				_say("Empty the bag before taking it off.")
				return
			from.slot = z.slot
			Game.set_slot(z.slot, null)
		"quick":
			from.i = z.i
			Game.quick[z.i] = null
	var off: Vector2 = mouse - (z.rect.position + Vector2(it.x, it.y) * pitch) if z.type == "grid" else Vector2(Items.dims(it)) * pitch * 0.5
	drag = {"it": it, "from": from, "off": off}

func _return_drag() -> void:
	var it: Dictionary = drag.it
	var f: Dictionary = drag.from
	match f.type:
		"grid":
			if not f.grid.place(it, f.x, f.y, f.rot):
				f.grid.items.append(it)
				f.grid.changed.emit()
		"slot":
			Game.set_slot(f.slot, it)
		"quick":
			Game.quick[f.i] = it
	drag = null
	Game.gear_changed.emit()

func _stow_old(old) -> bool:
	if old == null:
		return true
	var f: Dictionary = drag.from
	if f.type == "grid":
		return f.grid.add(old)
	if mode == "stash":
		return Game.carry.add(old) or other.add(old)
	return Game.carry.add(old)

func _drop_cell(z: Dictionary, p: Vector2) -> Vector2i:
	var c: Vector2 = ((p - drag.off - z.rect.position) / pitch + Vector2(0.5, 0.5)).floor()
	return Vector2i(int(c.x), int(c.y))

func _drop(p: Vector2) -> void:
	var it: Dictionary = drag.it
	var z = _zone_at(p)
	var d: Dictionary = Items.def(it)
	if z == null:
		_return_drag()
		return
	match z.type:
		"grid":
			var c := _drop_cell(z, p)
			if not z.grid.weight_ok(it):
				_say("Too heavy. %s holds %.0f kg." % [Game.bag_name(), z.grid.max_kg])
				_return_drag()
			elif z.grid.place(it, c.x, c.y, it.rot):
				drag = null
				Game.gear_changed.emit()
			else:
				_return_drag()
		"slot":
			if d.get("slot", "") != z.slot:
				_say("%s doesn't go in the %s slot." % [d.name, z.slot])
				_return_drag()
				return
			if z.slot == "bag" and not Game.can_swap_bag():
				_say("Empty the bag before swapping it.")
				_return_drag()
				return
			var old = Game.equip[z.slot]
			Game.set_slot(z.slot, it)
			if not _stow_old(old):
				Game.set_slot(z.slot, old)
				_say("No room for the %s you were wearing." % Items.def(old).name)
				_return_drag()
				return
			drag = null
		"quick":
			if z.i >= Game.quick_count():
				_say("Quick slots 4 and 5 need a tool pouch.")
				_return_drag()
				return
			if not d.cat in QUICK_CATS:
				_say("Quick slots take tools, medkits and ammo.")
				_return_drag()
				return
			var old = Game.quick[z.i]
			Game.quick[z.i] = it
			if not _stow_old(old):
				Game.quick[z.i] = old
				_return_drag()
				return
			drag = null
			Game.gear_changed.emit()
		_:
			_return_drag()

func quick_move(it: Dictionary, z: Dictionary) -> void:
	if z.type == "grid" and is_same(z.grid, Game.carry):
		if other != null:
			if other.add(it):
				Game.carry.remove(it)
			else:
				_say("No room there.")
		elif Items.def(it).has("slot") and Game.equip[Items.def(it).slot] == null and Items.def(it).slot != "bag":
			Game.carry.remove(it)
			Game.set_slot(Items.def(it).slot, it)
		return
	if z.type == "grid":
		if Game.carry.add(it):
			z.grid.remove(it)
		else:
			_say("Bag full or too heavy (%.1f / %.0f kg)." % [Game.carry.kg(), Game.carry.max_kg])
		return
	if z.type == "slot" and z.slot != "bag":
		var dest = other if mode == "stash" else Game.carry
		Game.set_slot(z.slot, null)
		if not dest.add(it):
			Game.set_slot(z.slot, it)
			_say("No room.")
	elif z.type == "quick":
		Game.quick[z.i] = null
		if not Game.carry.add(it):
			Game.quick[z.i] = it
			_say("No room in the bag.")
	Game.gear_changed.emit()

func take_all() -> void:
	if other == null:
		return
	var left := 0
	for it in other.items.duplicate():
		if Game.carry.add(it):
			other.remove(it)
		else:
			left += 1
	_say("Took everything." if left == 0 else "%d item%s didn't fit." % [left, "" if left == 1 else "s"])

# ---- drawing -----------------------------------------------------------------------

func _draw_grid(z: Dictionary) -> void:
	var g = z.grid
	var o: Vector2 = z.rect.position
	var cell := pitch - GAP
	var is_bag: bool = is_same(g, Game.carry)
	for y in (BAG_ROWS if is_bag else g.h):
		for x in (BAG_COLS if is_bag else g.w):
			S.empty_cell(self, Rect2(o + Vector2(x, y) * pitch, Vector2(cell, cell)), x >= g.w or y >= g.h)
	for it in g.items:
		var dm := Items.dims(it)
		S.tile(self, Rect2(o + Vector2(it.x, it.y) * pitch, Vector2(dm.x, dm.y) * pitch - Vector2(GAP, GAP)), it)

func _drop_preview() -> void:
	var z = _zone_at(mouse)
	if z == null or z.type != "grid":
		return
	var c := _drop_cell(z, mouse)
	var dm := Items.dims(drag.it)
	var ok: bool = z.grid.fits(drag.it, c.x, c.y, drag.it.rot) and z.grid.weight_ok(drag.it)
	var r := Rect2(z.rect.position + Vector2(c.x, c.y) * pitch, Vector2(dm.x, dm.y) * pitch - Vector2(GAP, GAP)).intersection(z.rect)
	draw_rect(r, Color(S.ACCENT, 0.28) if ok else Color(S.RED, 0.3))
	draw_rect(r, S.ACCENT if ok else S.RED, false, 2.0)

func _draw() -> void:
	if size != get_viewport_rect().size:
		size = get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.38))
	var L := _layout()
	var c = Game.carry
	if other != null:
		var r: Rect2 = L.other
		S.panel(self, r, other_title, Items.money(other.value()))
		S.pill(self, Rect2(r.position + Vector2(PAD, 58), Vector2(130, 34)), "Items" if mode == "stash" else "Inside", str(other.items.size()), true)
		S.pill(self, Rect2(r.position + Vector2(PAD + 138, 58), Vector2(150, 34)), "Space", "%d%%" % int(100.0 * _used(other) / float(other.w * other.h)), false)
		S.text(self, S.F_SEMI, Vector2(r.position.x + PAD, r.end.y - 22), other_place, 18, S.MUTED)
		if mode == "loot":
			S.keyhint(self, Vector2(r.end.x - PAD, r.end.y - 28), "E", "Take all", true)
		else:
			S.text(self, S.F_SEMI, Vector2(r.position.x, r.end.y - 22), "Cash banks when you close", 17, S.ACCENT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - PAD)
	var b: Rect2 = L.bag
	S.panel(self, b, "Bag", Items.money(c.value()))
	var ratio: float = c.kg() / maxf(c.max_kg, 0.1)
	var wb := Rect2(b.position + Vector2(PAD, 58), Vector2(b.size.x - PAD * 2.0, 34))
	draw_rect(wb, Color(0.09, 0.095, 0.1, 0.95))
	var col: Color = S.RED if ratio > 0.85 else (S.AMBER if ratio > 0.5 else S.ACCENT)
	draw_rect(Rect2(wb.position, Vector2(wb.size.x * clampf(ratio, 0, 1), 34)), Color(col, 0.85))
	S.text(self, S.F_HEAD, wb.position + Vector2(12, 26), Game.bag_name().to_upper(), 22, Color(0.06, 0.07, 0.05) if ratio > 0.3 else S.TEXT)
	S.text(self, S.F_BOLD, wb.position + Vector2(0, 25), "%.1f / %.0f KG%s" % [c.kg(), c.max_kg, "  ·  SLOWED" if ratio > 0.5 else ""], 20, S.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, wb.size.x - 12, 4)
	var x0 := S.keyhint(self, Vector2(b.position.x + PAD, b.end.y - 28), "SHIFT", "Transfer")
	var x1 := S.keyhint(self, Vector2(b.position.x + PAD + x0 + 16, b.end.y - 28), "RMB", "Lock")
	S.keyhint(self, Vector2(b.position.x + PAD + x0 + x1 + 32, b.end.y - 28), "R", "Rotate")
	var er: Rect2 = L.equip
	S.panel(self, er, "Equipment", Items.money(_gear_value()))
	for z in zones:
		match z.type:
			"grid":
				_draw_grid(z)
			"slot":
				var it = Game.equip[z.slot]
				if it != null:
					S.tile(self, z.rect, it, 1.0, false)
				else:
					S.empty_cell(self, z.rect)
					S.text(self, S.F_HEAD, z.rect.position + Vector2(0, z.rect.size.y * 0.5 + 8), z.slot.to_upper(), 22, Color(1, 1, 1, 0.22), HORIZONTAL_ALIGNMENT_CENTER, z.rect.size.x)
			"quick":
				var open: bool = z.i < Game.quick_count()
				var q = Game.quick[z.i] if open else null
				if q != null:
					S.tile(self, z.rect, q, 1.0, false)
				else:
					S.empty_cell(self, z.rect, not open)
				S.text(self, S.F_BOLD, z.rect.position + Vector2(6, 17), str(z.i + 2), 15, Color(1, 1, 1, 0.5))
	S.text(self, S.F_HEAD, L.pouch_label, "POUCH", 22, Color(1, 1, 1, 0.75))
	_stats(L.stats)
	S.keyhint(self, Vector2(er.end.x - PAD, er.end.y - 28), "TAB", "Close", true)
	if note_t > 0.0:
		var w := S.text_w(S.F_BOLD, note, 20) + 40.0
		var nr := Rect2(size.x * 0.5 - w * 0.5, er.end.y + 14, w, 34)
		draw_rect(nr, Color(0.09, 0.095, 0.1, 0.95))
		draw_rect(Rect2(nr.position, Vector2(4, nr.size.y)), S.ACCENT)
		S.text(self, S.F_BOLD, nr.position + Vector2(0, 24), note, 20, S.TEXT, HORIZONTAL_ALIGNMENT_CENTER, w)
	if drag != null:
		_drop_preview()
		var dm := Items.dims(drag.it)
		S.tile(self, Rect2(mouse - drag.off, Vector2(dm.x, dm.y) * pitch - Vector2(GAP, GAP)), drag.it, 0.85)
	else:
		var it = _item_at(mouse)
		if it != null:
			_tooltip(it)

func _used(g) -> int:
	var n := 0
	for it in g.items:
		var d := Items.dims(it)
		n += d.x * d.y
	return n

func _stats(r: Rect2) -> void:
	S.empty_cell(self, r)
	S.text(self, S.F_BOLD, r.position + Vector2(10, 22), "HEALTH", 15, S.MUTED)
	S.text(self, S.F_BOLD, r.position + Vector2(0, 22), str(int(Game.health)), 18, S.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)
	draw_rect(Rect2(r.position + Vector2(10, 30), Vector2(r.size.x - 20, 5)), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(r.position + Vector2(10, 30), Vector2((r.size.x - 20) * Game.health / 100.0, 5)), Color(0.9, 0.3, 0.28))
	var amax: float = float(Items.def(Game.equip.armor).armor) if Game.equip.armor != null else 0.0
	S.text(self, S.F_BOLD, r.position + Vector2(10, 60), "ARMOR", 15, S.MUTED)
	S.text(self, S.F_BOLD, r.position + Vector2(0, 60), "%d / %d" % [int(Game.armor), int(amax)], 18, S.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)
	draw_rect(Rect2(r.position + Vector2(10, 68), Vector2(r.size.x - 20, 5)), Color(0, 0, 0, 0.5))
	if amax > 0.0:
		draw_rect(Rect2(r.position + Vector2(10, 68), Vector2((r.size.x - 20) * Game.armor / amax, 5)), Color(0.45, 0.7, 1.0))

func _gear_value() -> int:
	var t := 0
	for s in SLOTS:
		if Game.equip[s] != null:
			t += Items.value(Game.equip[s])
	for q in Game.quick:
		if q != null:
			t += Items.value(q)
	return t

func _tooltip(it: Dictionary) -> void:
	var d: Dictionary = Items.def(it)
	var dm := Items.dims(it)
	var rr: int = S.rarity(it)
	var w := 340.0
	var lines: Array = []
	lines.append(["%s  ·  %d×%d  ·  %.1f kg" % [String(d.cat).capitalize(), dm.x, dm.y, d.kg], S.F_SEMI, 18, S.MUTED])
	if d.cat == "cash":
		lines.append(["Worth %s once it's in your stash" % Items.money(Items.value(it)), S.F_BOLD, 19, S.ACCENT])
	else:
		lines.append(["Value %s" % Items.money(Items.value(it)), S.F_BOLD, 20, S.TEXT])
		var offers: Array = []
		for id in Game.BUYERS:
			if Game.buyer_takes(id, it):
				offers.append("%s %s" % [Game.BUYERS[id].short, Items.money(Game.buyer_offer(id, it))])
		lines.append(["   ·   ".join(offers) if not offers.is_empty() else "No buyer wants it", S.F_SEMI, 18, S.ACCENT if not offers.is_empty() else S.MUTED])
	if it.get("hot", false):
		lines.append(["HOT  ·  stolen. Taken if you're arrested.", S.F_BOLD, 17, Color(1, 0.55, 0.35)])
	if it.get("locked", false):
		lines.append(["LOCKED  ·  you won't sell it", S.F_BOLD, 17, S.AMBER])
	if d.desc != "":
		var line := ""
		for word in String(d.desc).split(" "):
			var test := (line + " " + word).strip_edges()
			if S.text_w(S.F_MED, test, 17) > w - 28:
				lines.append([line, S.F_MED, 17, Color(1, 1, 1, 0.7)])
				line = word
			else:
				line = test
		lines.append([line, S.F_MED, 17, Color(1, 1, 1, 0.7)])
	var h := 52.0 + lines.size() * 23.0 + 8.0
	var p := mouse + Vector2(20, 20)
	p.x = minf(p.x, size.x - w - 8)
	p.y = minf(p.y, size.y - h - 8)
	draw_rect(Rect2(p + Vector2(0, 4), Vector2(w, h)), Color(0, 0, 0, 0.3))
	draw_rect(Rect2(p, Vector2(w, h)), Color(0.1, 0.105, 0.11, 0.98))
	S.gradient_rect(self, Rect2(p, Vector2(w, 44)), S.RARITY[rr].lightened(0.1), S.RARITY[rr].darkened(0.3))
	S.text(self, S.F_HEAD, p + Vector2(14, 31), String(d.name).to_upper(), 26)
	S.text(self, S.F_BOLD, p + Vector2(0, 29), String(S.RARITY_NAME[rr]).to_upper(), 16, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_RIGHT, w - 14)
	var y := p.y + 70.0
	for l in lines:
		S.text(self, l[1], Vector2(p.x + 14, y), l[0], l[2], l[3])
		y += 23.0
