extends Node
## Run state that outlives a raid: money, stash, gear, heat, and the arrest/death rules.
##   Home with zero heat + loot in the stash = banked.
##   Arrested = the bag's contents are taken, your gear stays.
##   Killed = everything you carry is gone (bag contents, equipped gear, quick slots).
const Items = preload("res://scripts/items.gd")
const InvGrid = preload("res://scripts/inv_grid.gd")
const Body = preload("res://scripts/body.gd")

signal message(text: String, tone: String)
signal heat_changed(level: int)
signal money_changed
signal gear_changed
signal busted(kind: String, lost: int)
signal addons_changed(home: String)
signal look_changed

const POCKETS := [3, 2, 4.0]
const UNSEEN_BEFORE_DECAY := 16.0
const SECONDS_PER_LEVEL := 9.0
## Buyers: people out on Route 9 who turn stolen goods into cash, face to face. Nobody buys
## over the phone. Each one takes certain types of goods at his own rate, won't deal above
## his heat limit, and only has so much cash on hand, which builds back up over time.
## They pay in a cash envelope that still has to make it home to a stash.
const BUYERS := {
	"pawn": {"name": "Route 9 Pawn & Loan", "short": "Pawn shop", "who": "Marty", "where": "Route 9, first building out of town",
		"rates": {"electronics": 0.7, "goods": 0.6, "parts": 0.6, "jewelry": 0.5, "gear": 0.5, "tool": 0.5},
		"max_heat": 0, "cash": 4000, "refill": 8.0,
		"no_heat": "Marty: \"Camera's on. Come back when nobody's looking for you.\"",
		"pitch": "Best on electronics and car parts, buys back gear and tools. No deal with any heat: there's a camera."},
	"nico": {"name": "Nico", "short": "Nico", "who": "Nico", "where": "Sunset Motel, room 206",
		"rates": {"jewelry": 0.85, "weed": 0.7},
		"max_heat": 0, "cash": 2500, "refill": 5.0,
		"no_heat": "Nico: \"You brought cops to a motel? Keep walking.\"",
		"pitch": "Gold, watches and weed, best prices for all three. WE BUY GOLD in the window. No deal with any heat."},
	"dale": {"name": "Dale", "short": "Dale", "who": "Dale", "where": "Elm Court, 2nd floor storage",
		"rates": {"jewelry": 0.55, "electronics": 0.55, "goods": 0.55, "store": 0.55, "parts": 0.5, "weed": 0.45},
		"max_heat": 1, "cash": 1500, "refill": 3.0,
		"no_heat": "Dale: \"Not with that much heat. I live here.\"",
		"pitch": "Anything stolen, cheap. The only one for store goods, and he'll deal with a little heat."},
}
const KIND_NAMES := {"electronics": "electronics", "goods": "bags, shades, drills", "jewelry": "jewelry",
	"store": "store goods", "parts": "car parts", "weed": "weed", "gear": "your gear", "tool": "your tools"}
## Homes you can rent or buy. Only your own door opens for you.
## Rent is paid on taking the place; the weekly rent cycle isn't simulated yet.
const HOMES := {
	"motel": {"name": "Sunset Motel, room 104", "short": "room 104", "rent": 150, "buy": 0, "stash": [4, 4]},
	"elm_court": {"name": "Elm Court, unit 3B", "short": "unit 3B", "rent": 400, "buy": 30000, "stash": [8, 8]},
	# Pine County land, bought at the land office. The stash is the parts bin in a chop garage.
	"lot4": {"name": "Lot 4, Pine County", "short": "Lot 4", "rent": 0, "buy": 40000, "stash": [6, 6], "land": true,
		"desc": "A lot off Ridge Rd, 30 x 30 m, with a home pad and a garage pad."},
	"lot5": {"name": "Lot 5, Pine County", "short": "Lot 5", "rent": 0, "buy": 150000, "stash": [8, 6], "land": true,
		"desc": "A ranch at the end of Ridge Rd, 60 x 44 m: home, two barn, workshop and garage pads."},
}

## Home add-ons, bought from the laptop on your workbench. Each one sits in a real spot in
## the home and works while you play. Racks and lights draw power, and heavy power use
## flags the place: a full flag brings a police raid that takes the add-ons (the stash is
## always safe).
const ADDONS := {
	"crypto_rack": {"name": "Crypto rack", "price": 2500, "homes": {"elm_court": 2}, "power": 1.0,
		"desc": "Four graphics cards mining coins onto a cold wallet. Cards wear out; buy spares in the shop."},
	"chop_garage": {"name": "Chop garage", "price": 12000, "homes": {"lot4": 1, "lot5": 1}, "power": 0.0,
		"desc": "A steel garage on the garage pad: a lift, a parts bin and a contracts board. Built by the county's contractor, no questions."},
	"grow_table": {"name": "Grow table", "price": 2500, "homes": {"elm_court": 2}, "power": 1.0,
		"desc": "A flood table for six plants under a light frame, ready in about 16 minutes. Keep it watered. Seeds are in the shop."},
}
const COIN_PER_SEC := 1.0 / 240.0   # a full rack with four good cards: one coin every 4 minutes
const GPU_WEAR := 1.0 / 60.0        # card health lost per second at full speed (about 100 minutes)
const POWER_FREE := 0.5             # load the power company doesn't notice
const FLAG_RATE := 1.0 / 60.0       # flag gained per second per unit of load over that
const FLAG_DECAY := 0.01
const ATM_FEE := 0.05
const GROW_TIME := 960.0            # seed to harvest under full light: 16 minutes
const WATER_TIME := 480.0           # a full table drinks its water in 8 minutes (24 with drip irrigation)
const TABLE_PLANTS := 6
const DRY_HURT := 1.0 / 600.0       # plant health lost per second with no water (10 minutes to dead)
const BAGS_PER_PLANT := 3           # a perfect plant; a struggling one gives less (one more with bigger pots)
## Upgrades bought from a home panel. Each one is for the whole home: every table, or every
## rack, in that place gets it. "for" names the add-on it needs; "" means the home itself.
const UPGRADES := {
	"grow_lights": {"for": "grow_table", "name": "Full-spectrum lights", "price": 1500, "desc": "Plants grow 30% faster."},
	"drip": {"for": "grow_table", "name": "Drip irrigation", "price": 900, "desc": "Water lasts three times as long."},
	"big_pots": {"for": "grow_table", "name": "Bigger pots", "price": 1200, "desc": "One more bag from every healthy plant."},
	"cooling": {"for": "crypto_rack", "name": "Rack cooling", "price": 800, "desc": "Graphics cards wear out half as fast."},
	"overclock": {"for": "crypto_rack", "name": "Overclocking", "price": 1500, "desc": "25% more coins, and 25% more power."},
	"meter": {"for": "", "name": "Meter bypass", "price": 3000, "desc": "A jumper on the meter: a whole add-on more runs before the power company notices."},
}
const COIN_MOVE := 300.0            # the coin price moves every 5 minutes

var save_enabled := true
var save_path := "user://save.json"

var money := 0
var buyer_cash := {}       # buyer id -> cash on hand
var stash = InvGrid.new(10, 10)
var carry = InvGrid.new(3, 2, 4.0)
var equip := {"mask": null, "armor": null, "bag": null, "pouch": null, "weapon": null}
var quick: Array = [null, null, null, null]
var health := 100.0
var armor := 0.0
var stats := {"banked": 0, "arrests": 0, "deaths": 0, "sold": 0}

var heat := 0
var heat_masked := false
var face_seen := false
var unseen := 999.0
var decay := 0.0
var last_known := Vector3.ZERO
var shot_at_cops := false
var look := {}             # your character from the creator; kept across new games, like cosmetics in Rob Run
var homes := {}            # id -> {"stash": InvGrid, "owned": bool, "addons": [], "flag": 0.0, "up": []}
var coin_price := 90.0
var coin_history: Array = [90.0]
var coin_t := COIN_MOVE
var spawn_home := ""       # the home whose bed you wake up in after a bust, "" = the garage

func _ready() -> void:
	if "--no-save" in OS.get_cmdline_user_args():
		save_enabled = false
	if not load_game():
		new_game()

## Keep the look made in the creator.
func set_look(lk: Dictionary) -> void:
	look = Body.clean_look(lk)
	look_changed.emit()
	save_game()

func new_game() -> void:
	money = 400
	_fill_buyers({})
	stash = InvGrid.new(10, 10)
	equip = {"mask": Items.make("ski_mask"), "armor": null, "bag": Items.make("duffel_small"), "pouch": null, "weapon": null}
	quick = [Items.make("lockpick"), Items.make("medkit"), null, null]
	_rebuild_carry([])
	stash.add(Items.make("crowbar"))
	stash.add(Items.make("lockpick"))
	health = 100.0
	armor = 0.0
	heat = 0
	stats = {"banked": 0, "arrests": 0, "deaths": 0, "sold": 0}
	homes = {}
	spawn_home = ""
	coin_price = 90.0
	coin_history = [90.0]
	coin_t = COIN_MOVE
	_changed_all()
	for id in HOMES:
		addons_changed.emit(id)

func _changed_all() -> void:
	money_changed.emit()
	gear_changed.emit()
	heat_changed.emit(heat)

# ---- carrying ------------------------------------------------------------------

func bag_def() -> Dictionary:
	return Items.def(equip.bag) if equip.bag != null else {}

func _rebuild_carry(keep: Array) -> void:
	var d := bag_def()
	if d.is_empty():
		carry = InvGrid.new(POCKETS[0], POCKETS[1], POCKETS[2])
	else:
		carry = InvGrid.new(d.grid[0], d.grid[1], d.cap)
	for it in keep:
		carry.add(it)
	carry.changed.connect(func(): gear_changed.emit())

func bag_name() -> String:
	return bag_def().get("name", "Pockets")

func can_swap_bag() -> bool:
	return carry.items.is_empty()

## Equips an item into a slot. Returns the item that was there (or null).
func set_slot(slot: String, it) -> Variant:
	var old = equip[slot]
	equip[slot] = it
	if slot == "bag":
		_rebuild_carry([])
	if slot == "armor":
		if old != null:
			old.dur = armor
		armor = float(it.get("dur", Items.def(it).armor)) if it != null else 0.0
	if slot == "pouch" and it == null:
		for i in [2, 3]:
			if quick[i] != null and not stash.add(quick[i]):
				carry.add(quick[i])
			quick[i] = null
	gear_changed.emit()
	return old

func quick_count() -> int:
	return 4 if equip.pouch != null else 2

func carried_items() -> Array:
	var out: Array = []
	for it in quick:
		if it != null:
			out.append(it)
	out.append_array(carry.items)
	return out

func find_tool(id: String):
	for it in carried_items():
		if it.id == id:
			return it
	return null

func use_tool(id: String) -> void:
	var it = find_tool(id)
	if it == null or not it.has("uses"):
		return
	it.uses -= 1
	if it.uses <= 0:
		_remove_carried(it)
		message.emit("%s used up." % Items.def(it).name, "info")
	gear_changed.emit()

func _remove_carried(it) -> void:
	for i in quick.size():
		if quick[i] != null and is_same(quick[i], it):
			quick[i] = null
			return
	carry.remove(it)

func ammo_carried() -> int:
	var n := 0
	for it in carried_items():
		if it.id == "ammo_9mm":
			n += it.count
	return n

func take_ammo(want: int) -> int:
	var got := 0
	for it in carried_items():
		if it.id != "ammo_9mm" or got >= want:
			continue
		var take := mini(want - got, it.count)
		it.count -= take
		got += take
		if it.count <= 0:
			_remove_carried(it)
	gear_changed.emit()
	return got

func carry_ratio() -> float:
	return carry.kg() / maxf(carry.max_kg, 0.1)

# ---- heat ------------------------------------------------------------------------

func add_heat(n: int, pos: Vector3, masked: bool, why: String) -> void:
	var before := heat
	heat = clampi(heat + n, 0, 5)
	if before == 0:
		heat_masked = masked
		face_seen = not masked
	elif not masked:
		face_seen = true
		heat_masked = false
	last_known = pos
	decay = 0.0
	if heat != before:
		heat_changed.emit(heat)
	message.emit("%s  (heat %d)" % [why, heat], "bad")

func spotted(pos: Vector3) -> void:
	unseen = 0.0
	decay = 0.0
	last_known = pos

func mask_off_unseen() -> void:
	if heat > 0 and heat_masked and not face_seen and unseen > 2.5:
		heat = maxi(0, heat - 2)
		heat_masked = false
		heat_changed.emit(heat)
		message.emit("Mask off. They're looking for a masked man, not you.", "good")
		if heat == 0:
			_clean()

func _clean() -> void:
	heat_masked = false
	face_seen = false
	shot_at_cops = false
	message.emit("You lost them. Heat's gone. Get home and stash it.", "good")

func _process(delta: float) -> void:
	_tick_addons(delta)
	for id in BUYERS:
		buyer_cash[id] = minf(float(BUYERS[id].cash), float(buyer_cash.get(id, 0.0)) + float(BUYERS[id].refill) * delta)
	unseen += delta
	if heat > 0 and unseen > UNSEEN_BEFORE_DECAY:
		decay += delta * (0.5 if face_seen else 1.0)
		if decay >= SECONDS_PER_LEVEL:
			decay = 0.0
			heat -= 1
			heat_changed.emit(heat)
			if heat == 0:
				_clean()

func heat_status() -> String:
	if heat == 0:
		return "Clean"
	if unseen < 2.0:
		return "Seen by police"
	if unseen < UNSEEN_BEFORE_DECAY:
		return "Hiding %ds" % int(UNSEEN_BEFORE_DECAY - unseen)
	return "Cooling off"

# ---- banking, selling, buying ----------------------------------------------------

## Cash put in a stash (the garage's, or a home's) becomes money. Returns the amount banked.
func bank_cash(grid = null) -> int:
	if grid == null:
		grid = stash
	var total := 0
	for it in grid.items.duplicate():
		if Items.def(it).cat == "cash":
			total += Items.value(it)
			grid.remove(it)
	if total > 0:
		money += total
		stats.banked += total
		money_changed.emit()
		message.emit("Banked %s in cash." % Items.money(total), "good")
	return total

## A buyer's rate for an item (0 = he doesn't buy that).
func buyer_rate(id: String, it) -> float:
	return float(BUYERS[id].rates.get(Items.kind(it), 0.0))

func buyer_takes(id: String, it) -> bool:
	return buyer_rate(id, it) > 0.0

func buyer_offer(id: String, it) -> int:
	return int(round(Items.value(it) * buyer_rate(id, it)))

func buyer_has(id: String) -> int:
	return int(buyer_cash.get(id, 0.0))

func _fill_buyers(saved: Dictionary) -> void:
	buyer_cash = {}
	for id in BUYERS:
		buyer_cash[id] = clampf(float(saved.get(id, BUYERS[id].cash)), 0.0, float(BUYERS[id].cash))

## Sell from your bag to a buyer, face to face. He pays in a cash envelope that goes in the
## bag, and it only becomes money once it's in a stash. Returns what he paid (0 = no deal).
func sell_to(id: String, list: Array) -> int:
	var b: Dictionary = BUYERS[id]
	if heat > int(b.max_heat):
		message.emit(b.no_heat, "bad")
		return 0
	var deal: Array = []
	var total := 0
	for it in list:
		if not it.locked and buyer_takes(id, it) and carry.has(it):
			deal.append(it)
			total += buyer_offer(id, it)
	if total <= 0:
		return 0
	if total > buyer_has(id):
		message.emit("%s only has %s on hand right now." % [b.who, Items.money(buyer_has(id))], "bad")
		return 0
	for it in deal:
		carry.remove(it)
	buyer_cash[id] = float(buyer_cash[id]) - total
	var env := Items.make("envelope")
	env.amt = total
	if not carry.add(env):
		money += total  # can't happen: what he bought made the room
		money_changed.emit()
	stats.sold += total
	message.emit("%s paid %s in an envelope. Get it to a stash to bank it." % [b.who, Items.money(total)], "good")
	gear_changed.emit()
	save_game()
	return total

func buy(id: String) -> bool:
	var price: int = Items.ITEMS[id].price
	if money < price:
		message.emit("Not enough money.", "bad")
		return false
	var it := Items.make(id)
	if not stash.add(it):
		message.emit("No room in the stash.", "bad")
		return false
	money -= price
	money_changed.emit()
	message.emit("Bought %s. It's in your stash." % Items.def(id).name, "info")
	save_game()
	return true

# ---- getting caught ----------------------------------------------------------------

func arrest() -> void:
	var lost: int = carry.value()
	carry.clear()
	var fine := mini(money, 250)
	money -= fine
	stats.arrests += 1
	_reset_after_bust()
	message.emit("Busted. They took the bag (%s) and fined you %s. Your gear stays." % [Items.money(lost), Items.money(fine)], "bad")
	busted.emit("arrested", lost)

func kill() -> void:
	var lost: int = carry.value()
	for s in equip:
		if equip[s] != null:
			lost += Items.value(equip[s])
		equip[s] = null
	for i in quick.size():
		if quick[i] != null:
			lost += Items.value(quick[i])
		quick[i] = null
	_rebuild_carry([])
	armor = 0.0
	stats.deaths += 1
	_reset_after_bust()
	message.emit("You died. Everything you carried is gone (%s). The stash is safe." % Items.money(lost), "bad")
	busted.emit("killed", lost)

func _reset_after_bust() -> void:
	heat = 0
	heat_masked = false
	face_seen = false
	shot_at_cops = false
	health = 100.0
	if equip.armor != null:
		armor = float(Items.def(equip.armor).armor)
	_changed_all()
	save_game()

# ---- homes -----------------------------------------------------------------------

func has_home(id: String) -> bool:
	return homes.has(id)

func home_owned(id: String) -> bool:
	return homes.has(id) and homes[id].owned

func home_stash(id: String):
	return homes[id].stash if homes.has(id) else null

## Rent (buy = false) or buy a home with money. Buying a place you rent keeps its stash.
func take_home(id: String, buy: bool) -> bool:
	var d: Dictionary = HOMES[id]
	var cost: int = d.buy if buy else d.rent
	if money < cost:
		message.emit("You need %s for that. You have %s." % [Items.money(cost), Items.money(money)], "bad")
		return false
	money -= cost
	if homes.has(id):
		homes[id].owned = homes[id].owned or buy
	else:
		homes[id] = {"stash": InvGrid.new(d.stash[0], d.stash[1]), "owned": buy, "addons": [], "flag": 0.0, "up": []}
	money_changed.emit()
	message.emit(("%s is yours." if buy else "You rent %s now. Your key fits the door.") % d.name, "good")
	addons_changed.emit(id)
	save_game()
	return true

# ---- save ------------------------------------------------------------------------

func save_game() -> void:
	if not save_enabled:
		return
	var d := {
		"v": 1, "look": look, "money": money, "buyers": buyer_cash, "stash": stash.to_data(), "carry": carry.to_data(),
		"equip": equip, "quick": quick, "health": health, "armor": armor, "stats": stats,
		"homes": _homes_data(), "spawn_home": spawn_home, "coin_price": coin_price, "coin_history": coin_history,
	}
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))

func load_game() -> bool:
	if not save_enabled or not FileAccess.file_exists(save_path):
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if typeof(d) != TYPE_DICTIONARY or int(d.get("v", 0)) != 1:
		return false
	look = Body.clean_look(d.look) if typeof(d.get("look")) == TYPE_DICTIONARY and not d.look.is_empty() else {}
	money = int(d.money)
	for p in d.get("pending", []):  # saves from before the phone fence was removed
		money += int(p.amount)
	_fill_buyers(d.get("buyers", {}))
	stash = InvGrid.new()
	stash.load_data(d.stash)
	for s in equip:
		equip[s] = Items.normalize(d.equip[s]) if d.equip.get(s) != null else null
	quick = []
	for q in d.quick:
		quick.append(Items.normalize(q) if q != null else null)
	var c = InvGrid.new()
	c.load_data(d.carry)
	_rebuild_carry(c.items)
	health = float(d.health)
	armor = float(d.armor)
	stats = d.stats
	homes = {}
	for id in d.get("homes", {}):
		if HOMES.has(id):
			var g = InvGrid.new()
			g.load_data(d.homes[id].stash)
			homes[id] = {"stash": g, "owned": bool(d.homes[id].owned), "addons": _load_addons(d.homes[id].get("addons", [])), "flag": float(d.homes[id].get("flag", 0.0)), "up": Array(d.homes[id].get("up", []))}
	coin_price = float(d.get("coin_price", 90.0))
	coin_history = d.get("coin_history", [coin_price])
	spawn_home = String(d.get("spawn_home", ""))
	if not homes.has(spawn_home):
		spawn_home = ""
	heat = 0
	_changed_all()
	for id in HOMES:
		addons_changed.emit(id)
	return true

func _homes_data() -> Dictionary:
	var out := {}
	for id in homes:
		out[id] = {"stash": homes[id].stash.to_data(), "owned": homes[id].owned, "addons": homes[id].get("addons", []), "flag": homes[id].get("flag", 0.0), "up": homes[id].get("up", [])}
	return out

func _load_addons(raw: Array) -> Array:
	var out: Array = []
	for a in raw:
		var o: Dictionary = a.duplicate(true)
		o.slot = int(o.slot)
		if o.type == "grow_tent":
			o.type = "grow_table"   # saves from before tables replaced the tent
		if o.has("coins"):
			o.coins = float(o.coins)
			o.quiet = bool(o.get("quiet", false))
			o.gpus = o.gpus.map(func(g): return float(g))
		if o.type == "grow_table":
			o.plants = o.get("plants", []).map(func(pl): return {"g": float(pl.g), "hp": float(pl.hp)})
			o.water = float(o.get("water", 1.0))
			o.quiet = bool(o.get("quiet", false))
			o.bags = int(o.get("bags", 0))
			o.said = String(o.get("said", ""))
		out.append(o)
	return out

# ---- home add-ons ------------------------------------------------------------------

func addons(home: String) -> Array:
	return homes[home].addons if homes.has(home) else []

func addon_count(home: String, type: String) -> int:
	return addons(home).filter(func(a): return a.type == type).size()

func addon_max(home: String, type: String) -> int:
	return int(ADDONS[type].homes.get(home, 0))

## Buy an add-on for a home you have. It goes in the first free spot.
func buy_addon(home: String, type: String) -> bool:
	var d: Dictionary = ADDONS[type]
	if not homes.has(home):
		message.emit("You need the place first.", "bad")
		return false
	if addon_count(home, type) >= addon_max(home, type):
		message.emit("No room for another %s here." % String(d.name).to_lower(), "bad")
		return false
	if money < int(d.price):
		message.emit("You need %s for that. You have %s." % [Items.money(int(d.price)), Items.money(money)], "bad")
		return false
	var used: Array = addons(home).filter(func(a): return a.type == type).map(func(a): return a.slot)
	var slot := 1
	while slot in used:
		slot += 1
	var a := {"type": type, "slot": slot}
	if type == "crypto_rack":
		a.merge({"coins": 0.0, "gpus": [100.0, 100.0, 100.0, 100.0], "quiet": false})
	elif type == "grow_table":
		a.merge({"plants": [], "water": 1.0, "quiet": false, "bags": 0, "said": ""})
	homes[home].addons.append(a)
	money -= int(d.price)
	money_changed.emit()
	addons_changed.emit(home)
	message.emit("%s set up. %s" % [d.name, d.desc], "good")
	save_game()
	return true

func rack_cards(a: Dictionary) -> int:
	return a.gpus.filter(func(g): return g > 0.0).size()

## A rack's draw on the meter: full speed 1, quiet half, nothing when every card is dead.
func addon_load(a: Dictionary) -> float:
	if a.type == "crypto_rack":
		return 0.0 if rack_cards(a) == 0 else (0.5 if a.quiet else 1.0)
	if a.type == "grow_table":
		return 0.0 if table_live(a) == 0 else (0.5 if a.quiet else 1.0)
	return float(ADDONS[a.type].power)

func home_load(home: String) -> float:
	var t := 0.0
	var oc := 1.25 if has_up(home, "overclock") else 1.0
	for a in addons(home):
		t += addon_load(a) * (oc if a.type == "crypto_rack" else 1.0)
	return t

func _tick_addons(delta: float) -> void:
	# the coin price wanders, a step every few minutes
	coin_t -= delta
	while coin_t <= 0.0:
		coin_t += COIN_MOVE
		coin_price = clampf(coin_price * randf_range(0.85, 1.17), 40.0, 160.0)
		coin_history.append(coin_price)
		if coin_history.size() > 12:
			coin_history.pop_front()
	for home in homes:
		var h: Dictionary = homes[home]
		if not h.has("addons") or h.addons.is_empty():
			continue
		for a in h.addons:
			if a.type == "crypto_rack":
				var cards := rack_cards(a)
				var pace := 0.5 if a.quiet else 1.0
				var boost := 1.25 if has_up(home, "overclock") else 1.0
				var wear := 0.5 if has_up(home, "cooling") else 1.0
				a.coins += COIN_PER_SEC * pace * boost * cards / 4.0 * delta
				for i in 4:
					if a.gpus[i] > 0.0:
						a.gpus[i] = maxf(0.0, a.gpus[i] - GPU_WEAR * pace * wear * delta)
						if a.gpus[i] == 0.0:
							message.emit("A graphics card burned out in a crypto rack.", "bad")
			elif a.type == "grow_table":
				_tick_table(home, a, delta)
		var before: float = h.flag
		var over := home_load(home) - power_free(home)
		if over > 0.0:
			h.flag = minf(100.0, h.flag + over * FLAG_RATE * delta)
		else:
			h.flag = maxf(0.0, h.flag - FLAG_DECAY * delta)
		if before < 75.0 and h.flag >= 75.0:
			message.emit("The power company flagged the usage at %s. Ease off, or expect a visit." % HOMES[home].short, "bad")
		if before < 90.0 and h.flag >= 90.0:
			message.emit("Word is the police are getting a warrant for %s." % HOMES[home].short, "bad")
		if h.flag >= 100.0:
			raid(home)

## How much power a home draws before the power company notices.
func power_free(home: String) -> float:
	return POWER_FREE + (1.0 if has_up(home, "meter") else 0.0)

func has_up(home: String, id: String) -> bool:
	return homes.has(home) and homes[home].get("up", []).has(id)

## The upgrades a home's panel offers: the home's own, and those for add-ons it has.
func upgrades_for(home: String) -> Array:
	var out: Array = []
	for id in UPGRADES:
		var need: String = UPGRADES[id]["for"]
		if (need == "" and not addons(home).is_empty()) or (need != "" and addon_count(home, need) > 0):
			out.append(id)
	return out

func addon_max_any(home: String) -> bool:
	for type in ADDONS:
		if addon_max(home, type) > 0:
			return true
	return false

func buy_upgrade(home: String, id: String) -> bool:
	if not has_home(home) or has_up(home, id) or not upgrades_for(home).has(id):
		return false
	var price: int = UPGRADES[id].price
	if money < price:
		message.emit("Not enough money.", "bad")
		return false
	money -= price
	money_changed.emit()
	if not homes[home].has("up"):
		homes[home].up = []
	homes[home].up.append(id)
	message.emit("%s installed at %s." % [UPGRADES[id].name, HOMES[home].short], "good")
	addons_changed.emit(home)
	save_game()
	return true

## How long a table's water lasts, in seconds at full light.
func water_time(home: String) -> float:
	return WATER_TIME * (3.0 if has_up(home, "drip") else 1.0)

## A table's plants grow while they have water; the water runs down as they grow (slower
## under a turned-down light). Dry plants stop growing and lose health, and dead ones
## yield nothing.
func _tick_table(home: String, a: Dictionary, delta: float) -> void:
	if table_live(a) == 0:
		return
	var pace := 0.5 if a.quiet else 1.0
	var grow := pace * (1.3 if has_up(home, "grow_lights") else 1.0)
	var wt := water_time(home)
	var wet := minf(delta, a.water * wt / pace)
	if wet > 0.0:
		a.water = maxf(0.0, a.water - pace * wet / wt)
		for pl in a.plants:
			if pl.hp > 0.0:
				pl.g = minf(1.0, pl.g + grow * wet / GROW_TIME)
	var dry := delta - wet
	if a.water <= 0.0:
		a.water = 0.0
		if a.said != "dry":
			a.said = "dry"
			message.emit("The plants in %s are out of water. They'll die without it." % HOMES[home].short, "bad")
		if dry > 0.0:
			for pl in a.plants:
				if pl.hp > 0.0:
					pl.hp = maxf(0.0, pl.hp - DRY_HURT * dry)
			if table_live(a) == 0:
				message.emit("The plants in %s died of thirst." % HOMES[home].short, "bad")
				addons_changed.emit(home)
	if table_ready(a) and a.said == "":
		a.said = "ready"
		message.emit("The plants in %s are ready to harvest." % HOMES[home].short, "good")

func table_live(a: Dictionary) -> int:
	return a.plants.filter(func(pl): return pl.hp > 0.0).size()

## How far along the plants are, 0 to 1 (they're planted together and grow together).
func table_growth(a: Dictionary) -> float:
	var g := 0.0
	for pl in a.plants:
		if pl.hp > 0.0:
			g = maxf(g, pl.g)
	return g

func table_ready(a: Dictionary) -> bool:
	return table_live(a) > 0 and table_growth(a) >= 1.0

## Bags a harvest would give now: three from a healthy plant, fewer from one that went dry.
func table_yield(a: Dictionary, home := "") -> int:
	var per := BAGS_PER_PLANT + (1 if home != "" and has_up(home, "big_pots") else 0)
	var n := 0
	for pl in a.plants:
		if pl.hp > 0.0:
			n += maxi(1, int(round(per * pl.hp)))
	return n

## Something you're carrying, or failing that something in this home's stash: you're
## standing in your own place, so the wardrobe counts.
func _find_for_home(home: String, id: String):
	for it in carried_items():
		if it.id == id:
			return it
	if homes.has(home):
		for it in homes[home].stash.items:
			if it.id == id:
				return it
	return null

func _use_up(home: String, it) -> void:
	if homes.has(home) and homes[home].stash.items.any(func(x): return is_same(x, it)):
		homes[home].stash.remove(it)
	else:
		_remove_carried(it)

## Plant a seed pack (from your bag or the stash here). Dead plants are pulled first.
func plant_seeds(home: String, slot: int) -> bool:
	var a = _addon(home, "grow_table", slot)
	if a == null or table_live(a) > 0 or a.bags > 0:
		return false
	var seeds = _find_for_home(home, "seeds")
	if seeds == null:
		message.emit("You need a seed pack. They're in the phone shop.", "bad")
		return false
	_use_up(home, seeds)
	a.plants = []
	for i in TABLE_PLANTS:
		a.plants.append({"g": 0.0, "hp": 1.0})
	a.water = 1.0
	a.said = ""
	gear_changed.emit()
	addons_changed.emit(home)
	var mins := GROW_TIME / 60.0 / (1.3 if has_up(home, "grow_lights") else 1.0)
	message.emit("Six seeds in and watered. Ready in about %d minutes under full light." % int(round(mins)), "good")
	save_game()
	return true

func water_table(home: String, slot: int) -> void:
	var a = _addon(home, "grow_table", slot)
	if a == null or table_live(a) == 0:
		return
	a.water = 1.0
	if a.said == "dry":
		a.said = "ready" if table_ready(a) else ""
	message.emit("Watered. That holds them about %d minutes." % int(water_time(home) / 60.0 / (0.5 if a.quiet else 1.0)), "info")
	save_game()

## Cut the plants and bag them. Bags go in your bag, then the stash here; anything that
## still doesn't fit waits on the table.
func harvest_table(home: String, slot: int) -> int:
	var a = _addon(home, "grow_table", slot)
	if a == null:
		return 0
	if table_ready(a):
		a.bags += table_yield(a, home)
		a.plants = []
		a.said = ""
	var got := 0
	var stashed := 0
	while a.bags > 0:
		var it := Items.make("weed")
		if carry.add(it):
			got += 1
		elif homes[home].stash.add(it):
			stashed += 1
		else:
			break
		a.bags -= 1
	gear_changed.emit()
	addons_changed.emit(home)
	var parts: Array = []
	if got > 0:
		parts.append("%d in your bag" % got)
	if stashed > 0:
		parts.append("%d in the stash" % stashed)
	if a.bags > 0:
		parts.append("%d left on the table (no room)" % a.bags)
	message.emit("Harvested: %s. Nico pays best for it." % ", ".join(parts), "good")
	save_game()
	return got + stashed

## Pull dead plants so the table stops showing them.
func clear_table(home: String, slot: int) -> void:
	var a = _addon(home, "grow_table", slot)
	if a != null and table_live(a) == 0:
		a.plants = []
		a.said = ""
		addons_changed.emit(home)
		message.emit("Dead plants pulled. The table's ready for seeds.", "info")
		save_game()

## The police raid a flagged home: every add-on and what's on it is seized. The stash
## isn't touched.
func raid(home: String) -> void:
	var h: Dictionary = homes[home]
	var lost: int = h.addons.size()
	h.addons = []
	h.flag = 0.0
	h.up = []
	message.emit("Police raided %s on a power company tip. They took %d add-on%s, the upgrades and everything on them. The stash was hidden." % [HOMES[home].short, lost, "" if lost == 1 else "s"], "bad")
	addons_changed.emit(home)
	save_game()

## Move a rack's coins onto the cold wallet in your bag (one is made if you don't carry one).
func take_coins(home: String, slot: int) -> float:
	var a = _addon(home, "crypto_rack", slot)
	if a == null or a.coins < 0.01:
		return 0.0
	var wallet = null
	for it in carry.items:
		if it.id == "cold_wallet":
			wallet = it
	if wallet == null:
		wallet = Items.make("cold_wallet")
		wallet.coins = 0.0
		if not carry.add(wallet):
			message.emit("No room in your bag for a cold wallet.", "bad")
			return 0.0
	var got: float = a.coins
	wallet.coins += got
	a.coins = 0.0
	gear_changed.emit()
	message.emit("%.2f coins on the wallet (about %s today)." % [got, Items.money(int(got * coin_price))], "good")
	save_game()
	return got

func toggle_quiet(home: String, slot: int, type := "crypto_rack") -> void:
	var a = _addon(home, type, slot)
	if a != null:
		a.quiet = not a.quiet
		if type == "grow_table":
			message.emit("Grow light turned down: half the growth, half the power." if a.quiet else "Grow light at full.", "info")
		else:
			message.emit("Rack on quiet: half the coins, half the power." if a.quiet else "Rack at full speed.", "info")
		addons_changed.emit(home)

## Swap the most worn-out card for a graphics card from your bag.
func swap_card(home: String, slot: int) -> bool:
	var a = _addon(home, "crypto_rack", slot)
	var card = _find_for_home(home, "gpu")
	if a == null or card == null:
		return false
	var worst := 0
	for i in 4:
		if a.gpus[i] < a.gpus[worst]:
			worst = i
	a.gpus[worst] = 100.0
	_use_up(home, card)
	gear_changed.emit()
	addons_changed.emit(home)
	message.emit("New card in. %d of 4 running." % rack_cards(a), "good")
	save_game()
	return true

func _addon(home: String, type: String, slot: int):
	for a in addons(home):
		if a.type == type and int(a.slot) == slot:
			return a
	return null

## Cash out every cold wallet in your bag at the Coin ATM, less its fee. The cash comes
## out in your hand: get it to a stash.
func cash_out_wallets() -> int:
	if heat > 0:
		message.emit("There's a camera on the ATM. Not with heat on you.", "bad")
		return 0
	var coins := 0.0
	for it in carry.items.duplicate():
		if it.id == "cold_wallet":
			coins += float(it.coins)
			carry.remove(it)
	if coins <= 0.0:
		return 0
	var total := int(round(coins * coin_price * (1.0 - ATM_FEE)))
	var cash := Items.make("atm_cash")
	cash.amt = total
	if not carry.add(cash):
		money += total
	stats.sold += total
	gear_changed.emit()
	message.emit("Cashed out %.2f coins at %s each: %s after the fee. Get it to a stash." % [coins, Items.money(int(coin_price)), Items.money(total)], "good")
	save_game()
	return total
