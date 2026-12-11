extends Control
## The phone: jobs and status, who the buyers are (it can't sell anything), and the shop.
## A deal with a buyer, face to face, uses the same screen: sell from your bag for a cash
## envelope, up to what he has on hand.
const Items = preload("res://scripts/items.gd")
const S = preload("res://ui/style.gd")

var world
var tab := "jobs"
var deal := ""             # the buyer you're dealing with in person, "" = the phone
var upgrades := ""         # the home whose upgrades laptop you're on
var screen := ""           # a counter or board you're standing at: "land" or "contracts"
var picked: Array = []
var scroll := 0
var zones: Array = []
var mouse := Vector2(-100, -100)
var note := ""
var body_box: StyleBoxFlat
var screen_box: StyleBoxFlat

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	body_box = StyleBoxFlat.new()
	body_box.bg_color = Color(0.04, 0.042, 0.048)
	body_box.set_corner_radius_all(44)
	body_box.border_color = Color(0.26, 0.27, 0.29)
	body_box.set_border_width_all(3)
	body_box.shadow_color = Color(0, 0, 0, 0.45)
	body_box.shadow_size = 18
	screen_box = StyleBoxFlat.new()
	screen_box.bg_color = Color(0.115, 0.12, 0.13)
	screen_box.set_corner_radius_all(32)

func open_phone() -> void:
	deal = ""
	upgrades = ""
	screen = ""
	tab = "jobs"
	_show()

func open_deal(id: String) -> void:
	deal = id
	upgrades = ""
	screen = ""
	tab = "deal"
	_show()

## The laptop on your workbench: buy add-ons for this home and see how it's running.
func open_upgrades(home: String) -> void:
	deal = ""
	screen = ""
	upgrades = home
	tab = "upgrades"
	_show()

## The land office counter ("land") or a chop garage's contracts board ("contracts").
func open_screen(kind: String) -> void:
	deal = ""
	upgrades = ""
	screen = kind
	tab = kind
	_show()

func _show() -> void:
	picked.clear()
	scroll = 0
	note = ""
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close() -> void:
	if not visible:
		return
	visible = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(_d: float) -> void:
	if visible:
		queue_redraw()

## The items in your bag this buyer will look at.
func sell_source() -> Array:
	var out: Array = []
	for it in Game.carry.items:
		if Game.buyer_takes(deal, it):
			out.append(it)
	return out

func picked_total() -> int:
	var t := 0
	for it in picked:
		t += Game.buyer_offer(deal, it)
	return t

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		mouse = e.position
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			scroll += 1
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP:
			scroll = maxi(0, scroll - 1)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			for z in zones:
				if z.rect.has_point(e.position):
					click(z)
					return

func click(z: Dictionary) -> void:
	match z.id:
		"tab":
			tab = z.arg
			scroll = 0
			picked.clear()
		"row":
			var it: Dictionary = z.arg
			if it.locked:
				note = "Locked. Unlock it in your bag (right-click) to sell it."
			elif picked.has(it):
				picked.erase(it)
			else:
				picked.append(it)
		"all":
			picked.clear()
			var room := Game.buyer_has(deal)
			for it in sell_source():
				var o := Game.buyer_offer(deal, it)
				if not it.locked and Items.def(it).cat == "loot" and o <= room:
					picked.append(it)
					room -= o
		"sell":
			var got := Game.sell_to(deal, picked.duplicate())
			note = ("%s in an envelope. Bank it at a stash." % Items.money(got)) if got > 0 else ""
			picked.clear()
		"buy":
			Game.buy(z.arg)
		"buy_addon":
			if Game.buy_addon(upgrades, z.arg):
				note = "%s set up." % Game.ADDONS[z.arg].name
		"buy_up":
			if Game.buy_upgrade(upgrades, z.arg):
				note = "%s installed." % Game.UPGRADES[z.arg].name
		"buy_land":
			if Game.take_home(z.arg, true):
				note = "%s is yours." % Game.HOMES[z.arg].short
		"build":
			if Game.buy_addon(z.arg, "chop_garage"):
				note = "Chop garage built on %s." % Game.HOMES[z.arg].short
		"mark":
			world.contract_target = z.arg
			note = "Marked on your map."
		"close":
			close()

func _hit(r: Rect2, id: String, arg = null) -> void:
	zones.append({"rect": r, "id": id, "arg": arg})

func _button(r: Rect2, label: String, id: String, arg = null, on := true, primary := true) -> void:
	var hot := on and r.has_point(mouse)
	var bg := (S.ACCENT.lightened(0.15) if hot else S.ACCENT) if primary else (Color(0.24, 0.25, 0.27) if hot else Color(0.18, 0.19, 0.2))
	if not on:
		bg = Color(0.17, 0.175, 0.185)
	draw_colored_polygon(PackedVector2Array([r.position + Vector2(8, 0), Vector2(r.end.x, r.position.y), r.end - Vector2(8, 0), Vector2(r.position.x, r.end.y)]), bg)
	var fg := Color(0.06, 0.07, 0.04) if primary and on else (S.TEXT if on else Color(1, 1, 1, 0.3))
	S.text(self, S.F_HEAD, r.position + Vector2(0, r.size.y * 0.5 + 8), label.to_upper(), 22, fg, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	if on:
		_hit(r, id, arg)

func _draw() -> void:
	if size != get_viewport_rect().size:
		size = get_viewport_rect().size
	zones.clear()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
	if upgrades != "":
		_draw_panel()
		return
	var h := minf(820.0, size.y - 50.0)
	var w := 450.0
	var body := Rect2((size.x - w) * 0.5, (size.y - h) * 0.5, w, h)
	draw_style_box(body_box, body)
	var scr := body.grow(-12)
	draw_style_box(screen_box, scr)
	# status bar
	var clock: String = world.hud._clock() if world != null and world.hud != null else "19:40"
	S.text(self, S.F_BOLD, scr.position + Vector2(30, 30), clock, 19)
	draw_rect(Rect2(scr.get_center().x - 50, scr.position.y + 12, 100, 24), Color(0.03, 0.03, 0.035))
	for i in 4:
		draw_rect(Rect2(scr.end.x - 92 + i * 7, scr.position.y + 30 - (i + 1) * 4, 5, (i + 1) * 4), S.TEXT)
	draw_rect(Rect2(scr.end.x - 56, scr.position.y + 16, 26, 13), S.TEXT, false, 1.5)
	draw_rect(Rect2(scr.end.x - 54, scr.position.y + 18, 17, 9), S.ACCENT)
	var x := scr.position.x + 22
	var iw := scr.size.x - 44
	var y := scr.position.y + 84
	if screen != "":
		S.text(self, S.F_HEAD, Vector2(x, y), {"land": "LAND OFFICE", "contracts": "CONTRACTS"}[screen], 38)
		S.text(self, S.F_BOLD, Vector2(x, y), Items.money(Game.money), 24, S.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, iw)
		S.text(self, S.F_SEMI, Vector2(x, y + 26), {"land": "PINE COUNTY  ·  LAND AND PERMITS", "contracts": "CARS WANTED WHOLE  ·  PAID ON DELIVERY"}[screen], 17, S.MUTED)
		y += 50
	elif upgrades != "":
		S.text(self, S.F_HEAD, Vector2(x, y), "UPGRADES", 38)
		S.text(self, S.F_BOLD, Vector2(x, y), Items.money(Game.money), 24, S.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, iw)
		S.text(self, S.F_SEMI, Vector2(x, y + 26), String(Game.HOMES[upgrades].name).to_upper(), 17, S.MUTED)
		y += 50
	elif deal != "":
		var bd: Dictionary = Game.BUYERS[deal]
		S.text(self, S.F_HEAD, Vector2(x, y), String(bd.who).to_upper(), 38)
		S.text(self, S.F_BOLD, Vector2(x, y), Items.money(Game.buyer_has(deal)), 24, S.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, iw)
		S.text(self, S.F_SEMI, Vector2(x, y + 26), S.fit(S.F_SEMI, String(bd.name).to_upper(), 17, iw - 120), 17, S.MUTED)
		S.text(self, S.F_SEMI, Vector2(x, y + 26), "ON HAND", 17, S.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, iw)
		y += 50
	else:
		S.text(self, S.F_HEAD, Vector2(x, y), {"jobs": "JOBS", "buyers": "BUYERS", "shop": "SHOP"}[tab], 38)
		S.text(self, S.F_BOLD, Vector2(x, y), Items.money(Game.money), 24, S.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, iw)
		y += 20
		var tw := (iw - 12) / 3.0
		var counts := {"jobs": "", "buyers": str(Game.BUYERS.size()), "shop": ""}
		for i in 3:
			var id: String = ["jobs", "buyers", "shop"][i]
			var tr := Rect2(x + i * (tw + 6), y, tw, 36)
			S.pill(self, tr, id, counts[id], tab == id)
			_hit(tr, "tab", id)
		y += 56
	var bottom := scr.end.y - 64
	var home: bool = world.at_safehouse()
	match tab:
		"jobs":
			_jobs(x, y, iw, bottom)
		"buyers":
			_buyers(x, y, iw, bottom)
		"deal":
			_deal(x, y, iw, bottom)
		"land":
			_land(x, y, iw, bottom)
		"contracts":
			_contracts(x, y, iw, bottom)
		"shop":
			if not home:
				_card(x, y, iw, "Deliveries", "", "Everything you buy is dropped in your stash, so you have to be at the garage to order.")
			else:
				_shop(x, y, iw, bottom)
	if note != "":
		S.text(self, S.F_BOLD, Vector2(x, bottom - 8), note, 18, S.ACCENT, HORIZONTAL_ALIGNMENT_CENTER, iw)
	var kw := S.keyhint(self, Vector2(scr.get_center().x - 50, scr.end.y - 26), "P", "Close")
	_hit(Rect2(scr.get_center().x - 56, scr.end.y - 42, kw + 12, 32), "close")

func _wrap_lines(s: String, font: Font, size: int, w: float) -> Array:
	var out: Array = []
	for para in s.split("\n"):
		var line := ""
		for word in para.split(" "):
			var test := (line + " " + word).strip_edges()
			if S.text_w(font, test, size) > w:
				out.append(line)
				line = word
			else:
				line = test
		out.append(line)
	return out

## A rounded info card. Returns its height.
func _card(x: float, y: float, w: float, title: String, tag: String, body: String, tag_col := S.ACCENT, fs := 18) -> float:
	var lines := _wrap_lines(body, S.F_SEMI, fs, w - 28)
	var lh := fs + 5.0
	var h := 48.0 + lines.size() * lh + 6.0
	draw_rect(Rect2(x, y, w, h), Color(0.165, 0.172, 0.185))
	draw_rect(Rect2(x, y, 4, h), tag_col)
	S.text(self, S.F_HEAD, Vector2(x + 16, y + 32), title.to_upper(), 25)
	if tag != "":
		S.text(self, S.F_BOLD, Vector2(x, y + 31), tag, 20, tag_col, HORIZONTAL_ALIGNMENT_RIGHT, w - 14)
	var ly := y + 58
	for l in lines:
		S.text(self, S.F_SEMI, Vector2(x + 16, ly), l, fs, Color(1, 1, 1, 0.78))
		ly += lh
	return h

func _jobs(x: float, y: float, w: float, bottom: float) -> void:
	var houses := 0
	var alarmed := 0
	var home := 0
	for b in world.buildings:
		if b.kind == "house":
			houses += 1
			alarmed += int(b.alarmed)
			home += int(not b.residents.is_empty())
	var cars := get_tree().get_nodes_in_group("interact").filter(func(n): return n.kind == "car")
	var car_alarms := cars.filter(func(n): return n.car_alarm).size()
	var st := "Banked %s  ·  sold %s  ·  arrests %d  ·  deaths %d" % [Items.money(int(Game.stats.banked)), Items.money(int(Game.stats.sold)), int(Game.stats.arrests), int(Game.stats.deaths)]
	var unbanked := 0
	for it in Game.carry.items:
		if Items.def(it).cat == "cash":
			unbanked += Items.value(it)
	if unbanked > 0:
		st += "\n%s in cash in your bag, not banked yet." % Items.money(unbanked)
	var cards := [
		["Tonight", "HEAT %d" % Game.heat, st, S.RED if Game.heat > 0 else S.ACCENT],
		["Houses", str(houses), "%d have an alarm: look for the blue SAFEHOME yard sign. Lit windows mean someone's home (%d tonight)." % [alarmed, home], S.ACCENT],
		["Parked cars", str(cars.size()), "A blinking red light on the dash means a car alarm (%d)." % car_alarms, S.ACCENT],
		["Elm Hollow Mart", "1", "Register, shelves, back room and a safe. The clerk calls it in unless you keep a gun on him.", S.ACCENT],
		["Halverson Jewelry", "LATER", "Mid-tier job. Needs a drill, which comes in a later build.", S.MUTED],
	]
	for c in cards:
		var h := _card(x, y, w, c[0], c[1], c[2], c[3])
		y += h + 10
		if y > bottom - 40:
			break

## The home panel (a wall screen by the door, or the laptop in 3B): add-ons to buy for this
## home, upgrades for what's here, and how it's all running. Drawn as a wide screen.
func _draw_panel() -> void:
	var w := minf(1240.0, size.x - 80.0)
	var h := minf(780.0, size.y - 60.0)
	var body := Rect2((size.x - w) * 0.5, (size.y - h) * 0.5, w, h)
	draw_style_box(body_box, body)
	var scr := body.grow(-14)
	draw_style_box(screen_box, scr)
	var x := scr.position.x + 26
	var iw := scr.size.x - 52
	var y := scr.position.y + 52
	var home := upgrades
	var hd: Dictionary = Game.HOMES[home]
	S.text(self, S.F_HEAD, Vector2(x, y), "HOME PANEL", 38)
	S.text(self, S.F_BOLD, Vector2(x, y), Items.money(Game.money), 26, S.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, iw)
	S.text(self, S.F_SEMI, Vector2(x, y + 26), String(hd.name).to_upper() + "  ·  ADD-ONS AND UPGRADES", 17, S.MUTED)
	y += 52
	var bottom := scr.end.y - 56
	if not Game.addon_max_any(home):
		_card(x, y, iw, "Nothing to install here", "", "A motel room has no space for add-ons, and the power is on the motel's meter. Lease Elm Court unit 3B for crypto racks and grow tables, or buy land in Pine County for a chop garage.", S.MUTED, 17)
		_panel_footer(scr, x, iw, bottom)
		return
	# power across the top
	var flag := int(Game.homes[home].flag)
	var load_txt := "Power draw %.1f  ·  free %.1f  ·  flag %d%%" % [Game.home_load(home), Game.power_free(home), flag]
	S.text(self, S.F_BOLD, Vector2(x, y + 4), load_txt.to_upper(), 17, S.RED if flag >= 75 else (S.AMBER if flag >= 40 else S.MUTED))
	y += 14
	_bar_line(Rect2(x, y, iw, 6), flag / 100.0, S.RED if flag >= 75 else S.ACCENT)
	y += 26
	var gap := 18.0
	var cw := (iw - gap * 2) / 3.0
	var cols := [x, x + cw + gap, x + (cw + gap) * 2]
	for i in 3:
		S.text(self, S.F_BOLD, Vector2(cols[i], y + 4), ["ADD-ONS", "UPGRADES", "RUNNING"][i], 18, S.MUTED)
	y += 18
	# add-ons
	var cy: float = y
	for type in Game.ADDONS:
		var d: Dictionary = Game.ADDONS[type]
		var mx := Game.addon_max(home, type)
		if mx <= 0:
			continue
		var n := Game.addon_count(home, type)
		var hh := _card(cols[0], cy, cw, String(d.name), Items.money(int(d.price)), "%s\nRoom for %d here; you have %d.\n \n " % [d.desc, mx, n], S.ACCENT, 16)
		_button(Rect2(cols[0] + cw - 120, cy + hh - 44, 108, 34), "Buy" if n < mx else "Full", "buy_addon", type, n < mx and Game.money >= int(d.price))
		cy += hh + 10
	# upgrades
	cy = y
	var ups: Array = Game.upgrades_for(home)
	if ups.is_empty():
		_card(cols[1], cy, cw, "Nothing yet", "", "Upgrades show here for the add-ons you have: better lights and drip irrigation for grow tables, cooling and overclocking for racks.", S.MUTED, 16)
	for id in ups:
		cy += _up_row(cols[1], cy, cw, id, home) + 8
	# running
	_card(cols[2], y, cw, "This place", "", "\n".join(_running_lines(home)), S.ACCENT, 16)
	_panel_footer(scr, x, iw, bottom)

## One upgrade as a compact row: name and what it does on the left, the price to install
## (or INSTALLED) on the right.
func _up_row(x: float, y: float, w: float, id: String, home: String) -> float:
	var u: Dictionary = Game.UPGRADES[id]
	var have := Game.has_up(home, id)
	var lines := _wrap_lines(String(u.desc), S.F_SEMI, 15, w - 168)
	var h := maxf(66.0, 40.0 + lines.size() * 19.0)
	draw_rect(Rect2(x, y, w, h), Color(0.165, 0.172, 0.185))
	draw_rect(Rect2(x, y, 4, h), S.MUTED if have else S.ACCENT)
	S.text(self, S.F_HEAD, Vector2(x + 16, y + 28), String(u.name).to_upper(), 21)
	var ly := y + 48
	for l in lines:
		S.text(self, S.F_SEMI, Vector2(x + 16, ly), l, 15, Color(1, 1, 1, 0.78))
		ly += 19
	if have:
		S.text(self, S.F_BOLD, Vector2(x, y + h * 0.5 + 7), "INSTALLED", 18, S.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, w - 16)
	else:
		_button(Rect2(x + w - 142, y + (h - 34) * 0.5, 130, 34), Items.money(int(u.price)), "buy_up", id, Game.money >= int(u.price))
	return h

func _panel_footer(scr: Rect2, x: float, iw: float, bottom: float) -> void:
	if note != "":
		S.text(self, S.F_BOLD, Vector2(x, bottom + 6), note, 18, S.ACCENT, HORIZONTAL_ALIGNMENT_CENTER, iw)
	var kw := S.keyhint(self, Vector2(scr.get_center().x - 50, scr.end.y - 22), "P", "Close")
	_hit(Rect2(scr.get_center().x - 56, scr.end.y - 38, kw + 12, 32), "close")

func _running_lines(home: String) -> Array:
	var lines: Array = []
	var racks := Game.addons(home).filter(func(a): return a.type == "crypto_rack")
	for a in racks:
		lines.append("Rack %d: %.2f coins, %d/4 cards%s." % [a.slot, a.coins, Game.rack_cards(a), ", quiet" if a.quiet else ""])
	if not racks.is_empty():
		var hist: Array = Game.coin_history
		var trend: String = "up" if hist.size() > 1 and hist[hist.size() - 1] >= hist[hist.size() - 2] else "down"
		lines.append("1 coin = %s today (%s). Cash out at the Coin ATM in the pawn shop." % [Items.money(int(Game.coin_price)), trend])
	for a in Game.addons(home).filter(func(a): return a.type == "grow_table"):
		var t := "Table %d: " % a.slot
		if a.bags > 0:
			lines.append(t + "%d bags waiting to be picked up." % a.bags)
		elif a.plants.is_empty():
			lines.append(t + "empty. Plant a seed pack.")
		elif Game.table_live(a) == 0:
			lines.append(t + "the plants died.")
		else:
			lines.append(t + "%d plants, %d%% grown, water %d%%%s." % [Game.table_live(a), int(Game.table_growth(a) * 100), int(a.water * 100), ", light down" if a.quiet else ""])
	if lines.is_empty():
		lines.append("Nothing installed yet. Buy an add-on on the left.")
	return lines

func _land(x: float, y: float, w: float, bottom: float) -> void:
	for id in ["lot4", "lot5"]:
		var d: Dictionary = Game.HOMES[id]
		var mine := Game.has_home(id)
		var body := String(d.desc)
		if mine:
			var built := Game.addon_count(id, "chop_garage") > 0
			body += "\nGarage pad: %s\nHome pad: building homes comes in a later build." % ("chop garage built." if built else "chop garage, %s." % Items.money(int(Game.ADDONS.chop_garage.price)))
			var h := _card(x, y, w, String(d.name), "YOURS", body + "\n \n ", S.ACCENT, 16)
			_button(Rect2(x + w - 150, y + h - 44, 138, 34), "Built" if built else "Build garage", "build", id, not built and Game.money >= int(Game.ADDONS.chop_garage.price))
			y += h + 10
		else:
			var h := _card(x, y, w, String(d.name), Items.money(int(d.buy)), body + "\n ", S.ACCENT, 16)
			_button(Rect2(x + w - 120, y + h - 44, 108, 34), "Buy", "buy_land", id, Game.money >= int(d.buy))
			y += h + 10
	_card(x, y, w, "Lots 1 to 3", "", "Owned: the Hollis, Dwyer and Okafor places. Plots go back on the market when an owner's gone 14 days.", S.MUTED, 16)

## The contracts board in your chop garage: three cars somebody wants, where they're
## parked, and what they pay on delivery to your bay.
func _contracts(x: float, y: float, w: float, bottom: float) -> void:
	for c in world.contracts:
		var marked: bool = world.contract_target == c.car
		var state := "  ·  STOLEN, BRING IT IN" if c.car.stolen else ""
		var h := _card(x, y, w, String(c.desc).capitalize(), Items.money(int(c.pay)), "Parked: %s%s\nHotwire it, lose any heat, drive it into the bay whole.\n \n " % [c.where, state], S.ACCENT, 16)
		_button(Rect2(x + w - 120, y + h - 44, 108, 34), "Marked" if marked else "Mark", "mark", c.car, not marked)
		y += h + 10
	_card(x, y, w, "Anything else", "", "Any other stolen car: strip it in the bay. Rims, the catalytic converter and sometimes the stereo go in the parts bin. Marty pays 60% for parts.", S.MUTED, 16)

func _bar_line(r: Rect2, frac: float, col: Color) -> void:
	draw_rect(r, Color(0, 0, 0, 0.5))
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y)), col)

## Who buys what, where. The phone can't sell: you go to them.
func _buyers(x: float, y: float, w: float, bottom: float) -> void:
	S.text(self, S.F_SEMI, Vector2(x, y + 4), "No phone sales. Take it to them on Route 9.", 17, Color(1, 1, 1, 0.7))
	y += 26
	for id in Game.BUYERS:
		var b: Dictionary = Game.BUYERS[id]
		var ok: bool = Game.heat <= int(b.max_heat)
		var body := "%s.  %s\n%s" % [b.where, b.pitch, _pays(b)]
		var h := _card(x, y, w, String(b.name), "%s ON HAND" % Items.money(Game.buyer_has(id)), body, S.ACCENT if ok else S.RED, 16)
		y += h + 8

## "Pays 70% electronics · 50% jewelry, your gear": kinds grouped by rate, best first.
func _pays(b: Dictionary) -> String:
	var by := {}
	for k in b.rates:
		var r := int(round(b.rates[k] * 100))
		if not by.has(r):
			by[r] = []
		by[r].append(Game.KIND_NAMES[k])
	var rates := by.keys()
	rates.sort()
	rates.reverse()
	var parts: Array = []
	for r in rates:
		parts.append("%d%% %s" % [r, ", ".join(by[r])])
	return "Pays " + "  ·  ".join(parts)

func _deal(x: float, y: float, w: float, bottom: float) -> void:
	var list := sell_source()
	var bd: Dictionary = Game.BUYERS[deal]
	if list.is_empty():
		var wants: Array = []
		for k in bd.rates:
			wants.append(Game.KIND_NAMES[k])
		_card(x, y, w, "Nothing he wants", "", "%s buys %s. Nothing in your bag is any of that." % [bd.who, ", ".join(wants)])
		return
	var rh := 62.0
	var rows := int((bottom - y - 70) / rh)
	scroll = clampi(scroll, 0, maxi(0, list.size() - rows))
	for i in range(scroll, mini(list.size(), scroll + rows)):
		var it: Dictionary = list[i]
		var rr := Rect2(x, y, w, rh - 6)
		var on := picked.has(it)
		draw_rect(rr, Color(S.ACCENT, 0.14) if on else (Color(0.19, 0.2, 0.215) if rr.has_point(mouse) else Color(0.155, 0.162, 0.175)))
		if on:
			draw_rect(Rect2(rr.position, Vector2(4, rr.size.y)), S.ACCENT)
		S.tile(self, Rect2(rr.position + Vector2(10, 4), Vector2(48, 48)), it, 0.45 if it.locked else 1.0, false)
		var d: Dictionary = Items.def(it)
		S.text(self, S.F_BOLD, rr.position + Vector2(70, 25), String(d.name).to_upper(), 21, Color(1, 1, 1, 0.45) if it.locked else S.TEXT)
		var sub := "LOCKED" if it.locked else ("%s  ·  %d%%  ·  %.1f KG" % [String(Game.KIND_NAMES[Items.kind(it)]).to_upper(), int(round(Game.buyer_rate(deal, it) * 100)), d.kg])
		S.text(self, S.F_SEMI, rr.position + Vector2(70, 46), sub, 15, S.AMBER if it.locked else S.MUTED)
		S.text(self, S.F_BOLD, rr.position + Vector2(0, 36), Items.money(Game.buyer_offer(deal, it)), 22, S.ACCENT if not it.locked else Color(1, 1, 1, 0.3), HORIZONTAL_ALIGNMENT_RIGHT, w - 46)
		var cc := rr.position + Vector2(w - 22, rr.size.y * 0.5)
		draw_arc(cc, 9, 0, TAU, 20, S.ACCENT if on else Color(1, 1, 1, 0.35), 2.0)
		if on:
			draw_circle(cc, 5.5, S.ACCENT)
		_hit(rr, "row", it)
		y += rh
	if list.size() > rows:
		S.text(self, S.F_SEMI, Vector2(x, y + 12), "SCROLL FOR MORE  ·  %d ITEMS" % list.size(), 15, S.MUTED)
	var total := picked_total()
	var short := total > Game.buyer_has(deal)
	_button(Rect2(x, bottom - 50, 150, 42), "Pick all", "all", null, true, false)
	var label := ("He has %s" % Items.money(Game.buyer_has(deal))) if short else ("Sell for %s" % Items.money(total))
	_button(Rect2(x + 160, bottom - 50, w - 160, 42), label, "sell", null, not picked.is_empty() and not short)

func _shop(x: float, y: float, w: float, bottom: float) -> void:
	var rh := 70.0
	var rows := int((bottom - y - 10) / rh)
	var list: Array = Items.SHOP
	scroll = clampi(scroll, 0, maxi(0, list.size() - rows))
	for i in range(scroll, mini(list.size(), scroll + rows)):
		var id: String = list[i]
		var d: Dictionary = Items.ITEMS[id]
		var rr := Rect2(x, y, w, rh - 6)
		draw_rect(rr, Color(0.155, 0.162, 0.175))
		S.tile(self, Rect2(rr.position + Vector2(8, 6), Vector2(52, 52)), Items.make(id), 1.0, false)
		S.text(self, S.F_BOLD, rr.position + Vector2(72, 26), String(d.name).to_upper(), 21)
		var desc: String = String(d.desc).split(".")[0]
		S.text(self, S.F_SEMI, rr.position + Vector2(72, 48), S.fit(S.F_SEMI, desc, 15, w - 180), 15, S.MUTED)
		S.text(self, S.F_BOLD, rr.position + Vector2(0, 26), Items.money(d.price), 21, S.ACCENT if Game.money >= d.price else Color(1, 0.5, 0.45), HORIZONTAL_ALIGNMENT_RIGHT, w - 12)
		_button(Rect2(rr.end.x - 86, rr.position.y + 34, 76, 26), "Buy", "buy", id, Game.money >= d.price)
		y += rh
	if list.size() > rows:
		S.text(self, S.F_SEMI, Vector2(x, y + 12), "SCROLL FOR MORE", 15, S.MUTED)
