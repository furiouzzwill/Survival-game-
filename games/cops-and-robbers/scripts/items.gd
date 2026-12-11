extends RefCounted
## Item catalog. Sizes are grid cells (w x h), weights in kg, values in dollars.
## Stolen loot is "hot": it only turns into money by selling it to a buyer, face to face.
## Cash is the exception: it counts as money once it's in your stash. Buyers pay in cash
## envelopes, which work the same way. Each loot item has a type, which decides who buys it.

const CAT_COLORS := {
	"cash": Color("3e7d4a"), "loot": Color("7d6236"), "gear": Color("3f5674"),
	"tool": Color("6e5130"), "med": Color("8a3434"), "ammo": Color("5f5f33"), "crypto": Color("2f5f6e"),
}

const ITEMS := {
	# Cash
	"cash_roll": {"name": "Cash roll", "w": 1, "h": 1, "kg": 0.1, "value": 120, "cat": "cash", "desc": "Loose bills. Becomes money once it's in your stash."},
	"cash_bundle": {"name": "Cash bundle", "w": 1, "h": 1, "kg": 0.3, "value": 450, "cat": "cash", "desc": "A register's worth of bills. Becomes money in your stash."},
	"safe_cash": {"name": "Safe stack", "w": 2, "h": 1, "kg": 0.8, "value": 1400, "cat": "cash", "desc": "Banded stacks from a safe. Becomes money in your stash."},
	"atm_cash": {"name": "ATM cash", "w": 1, "h": 1, "kg": 0.1, "value": 0, "cat": "cash", "desc": "Cash from the Coin ATM. Becomes money once it's in a stash."},
	# Crypto
	"cold_wallet": {"name": "Cold wallet", "w": 1, "h": 1, "kg": 0.05, "value": 0, "cat": "crypto", "desc": "A USB key with mined coins on it. Cash it out at the Coin ATM; it's worth whatever a coin is worth that day."},
	# Stripped from stolen cars in your chop garage
	"rims": {"name": "Set of rims", "w": 2, "h": 2, "kg": 6.0, "value": 480, "cat": "loot", "type": "parts", "desc": "Four alloy wheels off a stolen car. Marty buys parts."},
	"catalytic": {"name": "Catalytic converter", "w": 2, "h": 1, "kg": 3.0, "value": 420, "cat": "loot", "type": "parts", "desc": "Cut from under a stolen car. There's platinum inside, and Marty doesn't ask."},
	# Grown at home
	"weed": {"name": "Bag of weed", "w": 1, "h": 1, "kg": 0.03, "value": 60, "cat": "loot", "type": "weed", "desc": "An ounce from your own grow table. Nico pays best; Dale downstairs pays less but he's right there."},
	"envelope": {"name": "Cash envelope", "w": 1, "h": 1, "kg": 0.1, "value": 0, "cat": "cash", "desc": "What a buyer paid you. Becomes money once it's in a stash. Lose the bag, lose the envelope."},
	# Loot
	"watch": {"name": "Wristwatch", "w": 1, "h": 1, "kg": 0.2, "value": 280, "cat": "loot", "type": "jewelry", "desc": "Nice watch. Small and light."},
	"gold_chain": {"name": "Gold chain", "w": 1, "h": 1, "kg": 0.1, "value": 420, "cat": "loot", "type": "jewelry", "desc": "Best value for the space."},
	"jewelry_box": {"name": "Jewelry box", "w": 2, "h": 1, "kg": 0.9, "value": 650, "cat": "loot", "type": "jewelry", "desc": "Rings, earrings, a few loose stones."},
	"phone": {"name": "Smartphone", "w": 1, "h": 1, "kg": 0.2, "value": 220, "cat": "loot", "type": "electronics", "desc": "Locked, but the pawn shop knows a guy."},
	"tablet": {"name": "Tablet", "w": 1, "h": 2, "kg": 0.5, "value": 300, "cat": "loot", "type": "electronics", "desc": ""},
	"laptop": {"name": "Laptop", "w": 2, "h": 2, "kg": 2.2, "value": 600, "cat": "loot", "type": "electronics", "desc": ""},
	"console": {"name": "Game console", "w": 2, "h": 1, "kg": 3.0, "value": 380, "cat": "loot", "type": "electronics", "desc": ""},
	"tv": {"name": "Flat TV", "w": 4, "h": 3, "kg": 11.0, "value": 850, "cat": "loot", "type": "electronics", "desc": "Big payout, big and heavy. You'll feel it when you run."},
	"liquor": {"name": "Liquor", "w": 1, "h": 2, "kg": 1.4, "value": 90, "cat": "loot", "type": "store", "desc": ""},
	"cigarettes": {"name": "Cigarette carton", "w": 2, "h": 1, "kg": 0.5, "value": 110, "cat": "loot", "type": "store", "desc": ""},
	"lottery": {"name": "Scratch cards", "w": 1, "h": 1, "kg": 0.1, "value": 60, "cat": "loot", "type": "store", "desc": ""},
	"handbag": {"name": "Handbag", "w": 2, "h": 2, "kg": 0.9, "value": 260, "cat": "loot", "type": "goods", "desc": ""},
	"sunglasses": {"name": "Sunglasses", "w": 1, "h": 1, "kg": 0.1, "value": 90, "cat": "loot", "type": "goods", "desc": ""},
	"car_stereo": {"name": "Car stereo", "w": 2, "h": 1, "kg": 1.6, "value": 240, "cat": "loot", "type": "electronics", "desc": ""},
	"power_drill": {"name": "Power drill", "w": 2, "h": 2, "kg": 2.0, "value": 170, "cat": "loot", "type": "goods", "desc": ""},
	# Gear (goes in equipment slots)
	"ski_mask": {"name": "Ski mask", "w": 1, "h": 1, "kg": 0.1, "value": 40, "cat": "gear", "slot": "mask", "price": 60, "desc": "Witnesses can't see your face. Wearing it in public is suspicious. Take it off out of sight to shake masked-suspect heat."},
	"duffel_small": {"name": "Small duffel", "w": 2, "h": 2, "kg": 0.8, "value": 60, "cat": "gear", "slot": "bag", "grid": [6, 4], "cap": 14.0, "price": 250, "desc": "6x4 grid, 14 kg."},
	"duffel_large": {"name": "Large duffel", "w": 3, "h": 2, "kg": 1.4, "value": 200, "cat": "gear", "slot": "bag", "grid": [8, 6], "cap": 28.0, "price": 1200, "desc": "8x6 grid, 28 kg."},
	"vest_light": {"name": "Light vest", "w": 2, "h": 2, "kg": 2.5, "value": 250, "cat": "gear", "slot": "armor", "armor": 40, "price": 600, "desc": "Soaks 40 damage."},
	"vest_heavy": {"name": "Heavy vest", "w": 2, "h": 3, "kg": 6.0, "value": 700, "cat": "gear", "slot": "armor", "armor": 90, "price": 2200, "desc": "Soaks 90 damage. Slows you down a bit."},
	"tool_pouch": {"name": "Tool pouch", "w": 1, "h": 1, "kg": 0.4, "value": 80, "cat": "gear", "slot": "pouch", "price": 350, "desc": "Opens quick slots 3 and 4."},
	"pistol": {"name": "Pistol", "w": 2, "h": 1, "kg": 0.9, "value": 400, "cat": "gear", "slot": "weapon", "mag": 12, "price": 900, "desc": "Aim it at witnesses to stop them calling. Cops shoot back at anyone holding one."},
	# Tools and consumables (quick slots or bag)
	"lockpick": {"name": "Lockpick set", "w": 1, "h": 1, "kg": 0.1, "value": 40, "cat": "tool", "uses": 5, "price": 120, "desc": "Opens doors and cars quietly. Picked doors don't trip alarms."},
	"crowbar": {"name": "Crowbar", "w": 1, "h": 3, "kg": 1.8, "value": 30, "cat": "tool", "price": 80, "desc": "Forces doors and smashes car windows. Fast, loud, and trips alarms."},
	"seeds": {"name": "Seed pack", "w": 1, "h": 1, "kg": 0.05, "value": 150, "cat": "tool", "price": 150, "desc": "Six seeds: one grow table's worth. Plant them at the table."},
	"gpu": {"name": "Graphics card", "w": 2, "h": 1, "kg": 0.8, "value": 300, "cat": "tool", "price": 300, "desc": "A replacement card for a crypto rack. Cards wear out from mining."},
	"medkit": {"name": "Medkit", "w": 1, "h": 1, "kg": 0.4, "value": 60, "cat": "med", "heal": 50, "price": 150, "desc": "Heals 50."},
	"ammo_9mm": {"name": "9mm rounds", "w": 1, "h": 1, "kg": 0.3, "value": 40, "cat": "ammo", "count": 24, "price": 60, "desc": "24 rounds."},
}

const SHOP := ["ski_mask", "lockpick", "crowbar", "medkit", "ammo_9mm", "duffel_small", "duffel_large", "tool_pouch", "vest_light", "vest_heavy", "pistol", "gpu", "seeds"]

static func def(it) -> Dictionary:
	return ITEMS[it if it is String else it.id]

static func make(id: String, hot := false) -> Dictionary:
	var d: Dictionary = ITEMS[id]
	var it := {"id": id, "x": 0, "y": 0, "rot": false, "hot": hot, "locked": false}
	if d.has("uses"):
		it.uses = d.uses
	if d.has("count"):
		it.count = d.count
	if d.has("mag"):
		it.ammo = d.mag
	return it

static func normalize(it: Dictionary) -> Dictionary:
	var o := it.duplicate(true)
	o.x = int(o.get("x", 0)); o.y = int(o.get("y", 0))
	o.rot = bool(o.get("rot", false)); o.hot = bool(o.get("hot", false)); o.locked = bool(o.get("locked", false))
	for k in ["uses", "count", "ammo", "amt"]:
		if o.has(k):
			o[k] = int(o[k])
	if o.has("coins"):
		o.coins = float(o.coins)
	return o

static func dims(it: Dictionary) -> Vector2i:
	var d: Dictionary = ITEMS[it.id]
	return Vector2i(d.h, d.w) if it.get("rot", false) else Vector2i(d.w, d.h)

static func kg(it: Dictionary) -> float:
	return float(ITEMS[it.id].kg)

static func value(it: Dictionary) -> int:
	if it.has("amt"):
		return int(it.amt)
	if it.has("coins"):
		return int(round(float(it.coins) * coin_price()))
	var d: Dictionary = ITEMS[it.id]
	if d.has("count"):
		return int(round(float(d.value) * it.get("count", d.count) / float(d.count)))
	return int(d.value)

## Today's price of one coin, from the run state (90 when there's no game running).
static func coin_price() -> float:
	var ml = Engine.get_main_loop()
	if ml is SceneTree and ml.root.has_node("Game"):
		return float(ml.root.get_node("Game").coin_price)
	return 90.0

## What a buyer sees: the loot type (jewelry, electronics, goods, store), else the category.
static func kind(it) -> String:
	var d: Dictionary = def(it)
	return String(d.get("type", d.cat))

static func color(it: Dictionary) -> Color:
	return CAT_COLORS[ITEMS[it.id].cat]

static func short(it: Dictionary) -> String:
	var n: String = ITEMS[it.id].name
	if it.has("amt"):
		return "%s %s" % [n, money(int(it.amt))]
	if it.has("coins"):
		return "%s %.2f coins" % [n, float(it.coins)]
	if it.has("uses"):
		return "%s x%d" % [n, it.uses]
	if it.has("count"):
		return "%s x%d" % [n, it.count]
	return n

static func money(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-$" if v < 0 else "$") + s + out
