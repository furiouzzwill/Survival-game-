extends Node3D
## Everything the player can use: doors, alarm panels, loot spots, safes, registers,
## parked cars (break in, search, hotwire, drive), your own car, the stash locker, the
## garage door and the buyers out on Route 9; and for
## homes, the front desks, home stashes, beds and the land office's plot listings.
## prompt() says what E (and F, when there's a loud option) would do; finish() does it.
const Items = preload("res://scripts/items.gd")
const InvGrid = preload("res://scripts/inv_grid.gd")
const Body = preload("res://scripts/body.gd")

const TABLES := {
	"tv": [["tv", 0.65, 1, 1], ["console", 0.55, 1, 1], ["tablet", 0.35, 1, 1]],
	"kitchen": [["liquor", 0.8, 1, 2], ["cash_roll", 0.5, 1, 1], ["phone", 0.25, 1, 1]],
	"dresser": [["watch", 0.6, 1, 1], ["gold_chain", 0.45, 1, 2], ["cash_roll", 0.6, 1, 2], ["sunglasses", 0.4, 1, 1], ["jewelry_box", 0.25, 1, 1]],
	"wardrobe": [["handbag", 0.5, 1, 1], ["laptop", 0.45, 1, 1], ["power_drill", 0.3, 1, 1], ["cash_roll", 0.35, 1, 1]],
	"house_safe": [["safe_cash", 0.8, 1, 1], ["gold_chain", 0.7, 1, 2], ["watch", 0.5, 1, 1], ["jewelry_box", 0.5, 1, 1]],
	"register": [["cash_bundle", 1.0, 1, 2], ["lottery", 0.6, 1, 2]],
	"shelf": [["cigarettes", 0.9, 1, 2], ["liquor", 0.8, 1, 2], ["lottery", 0.4, 1, 1]],
	"backroom": [["cigarettes", 0.8, 2, 3], ["liquor", 0.7, 1, 2], ["cash_roll", 0.4, 1, 1]],
	"store_safe": [["safe_cash", 1.0, 1, 2], ["cash_bundle", 0.7, 1, 1]],
	"car": [["phone", 0.45, 1, 1], ["sunglasses", 0.5, 1, 1], ["cash_roll", 0.5, 1, 1], ["car_stereo", 0.6, 1, 1], ["handbag", 0.25, 1, 1], ["laptop", 0.12, 1, 1]],
}
const RESTOCK := 360.0

var kind := ""
var label := ""
var building
var world
var locked := false
var is_open := false
var searched := false
var cracked := false
var table := ""
var special := ""
var car_alarm := false
var grid
var pivot: Node3D
var panel: StaticBody3D
var door_w := 0.95
var touched_t := -1.0
var agent_t := 0.0
var flash_t := 0.0
var car_node: Node3D
var home_id := ""          # your door, desks, home stashes and beds: which home they belong to
var info_text := ""        # what a door you can't open, or a listing, says
var call_text := ""        # listings: what you hear when you call the number
var buyer_id := ""         # buyers: which one (Game.BUYERS)
var slot := 0              # home add-ons: which one of its kind

func _ready() -> void:
	add_to_group("interact")

# ---- construction ------------------------------------------------------------------

func make_door(w: float, h: float, col: Color, roll := false) -> void:
	door_w = w
	pivot = Node3D.new()
	add_child(pivot)
	panel = StaticBody3D.new()
	panel.collision_layer = 2
	panel.collision_mask = 0
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	if roll:
		bs.size = Vector3(w, h, 0.08)
		bm.size = bs.size
		panel.position = Vector3(0, h * 0.5, -0.05)
	else:
		pivot.position = Vector3(-w * 0.5, 0, 0)
		bs.size = Vector3(w - 0.03, h - 0.02, 0.05)
		bm.size = bs.size
		panel.position = Vector3(w * 0.5, h * 0.5, 0)
		var knob := MeshInstance3D.new()
		var km := BoxMesh.new()
		km.size = Vector3(0.05, 0.05, 0.14)
		km.material = Body.mat(Color(0.75, 0.68, 0.45), 0.3)
		knob.mesh = km
		knob.position = Vector3(w * 0.38, 0.0, 0)
		panel.add_child(knob)
	bm.material = Body.mat(col, 0.6)
	shape.shape = bs
	mi.mesh = bm
	panel.add_child(shape)
	panel.add_child(mi)
	pivot.add_child(panel)

func fill() -> void:
	grid = InvGrid.new(6, 4)
	for row in TABLES.get(table, []):
		if randf() < row[1]:
			for i in randi_range(row[2], row[3]):
				grid.add(Items.make(row[0], true))
	if grid.items.is_empty():
		grid.add(Items.make("cash_roll", true))

# ---- doors -------------------------------------------------------------------------

func set_open(o: bool) -> void:
	if o == is_open or pivot == null:
		return
	is_open = o
	var tw := create_tween()
	if kind == "garage_door":
		var mi: MeshInstance3D = panel.get_child(1)
		var dh: float = (mi.mesh as BoxMesh).size.y
		panel.get_child(0).set_deferred("disabled", o)
		tw.set_parallel(true)
		tw.tween_property(mi, "scale:y", 0.06 if o else 1.0, 0.8)
		tw.tween_property(mi, "position:y", dh * 0.47 if o else 0.0, 0.8)
	else:
		tw.tween_property(pivot, "rotation:y", deg_to_rad(100.0) if o else 0.0, 0.35)

func _physics_process(delta: float) -> void:
	if kind == "door":
		agent_t -= delta
		if agent_t <= 0.0:
			agent_t = 0.25
			if not is_open and not special in ["reinforced", "private", "home"]:
				for c in get_tree().get_nodes_in_group("cops"):
					if c.global_position.distance_to(global_position) < 1.8:
						locked = false
						set_open(true)
						break
	if flash_t > 0.0 and car_node != null:
		flash_t -= delta
		for n in car_node.find_children("*Lights*", "MeshInstance3D", true, false):
			n.visible = flash_t <= 0.0 or fmod(flash_t, 0.6) < 0.3
	if touched_t >= 0.0:
		touched_t += delta
		if touched_t > RESTOCK and world.player.global_position.distance_to(global_position) > 30.0:
			_restock()

func _touch() -> void:
	if touched_t < 0.0:
		touched_t = 0.0

func _restock() -> void:
	touched_t = -1.0
	searched = false
	cracked = false
	grid = null
	match kind:
		"car":
			if car_node == null or not car_node.get("mine"):
				locked = true
				if car_node != null and car_node.driver == null:
					car_node.hotwired = false
		"door":
			if special == "" and building != null and not building.public:
				set_open(false)
				locked = true
		"alarm":
			if building.alarmed:
				building.alarm = "armed"

# ---- prompts -----------------------------------------------------------------------

func _opt(text: String, time: float, action: String, crime := true) -> Dictionary:
	return {"text": text, "time": time, "action": action, "crime": crime}

## {"e": option or null, "f": option or null, "info": text}
func prompt(_p) -> Dictionary:
	var out := {"e": null, "f": null, "info": ""}
	var has_pick := Game.find_tool("lockpick") != null
	var has_bar := Game.find_tool("crowbar") != null
	match kind:
		"door":
			if special == "reinforced":
				out.info = "Reinforced door. Needs a drill. Mid-tier jobs come in a later build."
			elif special == "police":
				out.info = "Police station. Not today."
			elif special == "private":
				out.info = info_text
			elif special == "home":
				if not Game.has_home(home_id):
					out.info = info_text
				elif is_open:
					out.e = _opt("Close your door", 0.0, "close", false)
				elif Game.heat > 0:
					out.info = "Your door. Lose the heat first: you'd lead them straight here."
				else:
					out.e = _opt("Open your door", 0.0, "open", false)
			elif is_open:
				out.e = _opt("Close door", 0.0, "close", false)
			elif not locked:
				out.e = _opt("Open door", 0.0, "open", false)
			else:
				_lock_options(out, has_pick, has_bar, "Pick the lock  (quiet, no alarm)", "Force the door  (loud, trips alarms)", 3.0, 1.3)
		"garage_door":
			if home_id != "" and Game.heat > 0 and not is_open:
				out.info = "Your garage. Not with heat on you: you'd lead them right to your land."
			else:
				out.e = _opt("Close the garage" if is_open else "Open the garage", 0.0, "close" if is_open else "open", false)
		"bay":
			var v = world.car_in_bay(home_id)
			if v == null:
				out.info = "The bay. Drive a stolen car in: hand over a contract car, or strip any other for parts."
			elif v.mine:
				out.info = "Your own car. Not this one."
			elif not v.stolen:
				out.info = "That car isn't yours to strip."
			elif Game.heat > 0:
				out.info = "Lose the heat first. Nobody touches a car with cops looking for it."
			else:
				var c = world.contract_for(v)
				if c != null:
					out.e = _opt("Hand it over  (contract, %s)" % Items.money(int(c.pay)), 2.0, "deliver", false)
					out.f = _opt("Strip it for parts instead", 6.0, "strip", false)
				else:
					out.e = _opt("Strip it for parts", 6.0, "strip", false)
		"board":
			out.e = _opt("Contracts board", 0.0, "contracts", false)
		"alarm":
			match building.alarm:
				"entry":
					out.e = _opt("Cut the alarm wires  (%ds left)" % ceili(building.entry_t), 2.5, "disarm")
				"ringing":
					out.e = _opt("Smash the siren", 2.0, "disarm")
				"armed":
					out.info = "Alarm armed. A picked lock won't trip it; a forced door starts a 12 second countdown."
				_:
					out.info = "Alarm panel: off."
		"loot", "register":
			if not searched:
				out.e = _opt(("Empty the register" if kind == "register" else "Search the " + label), 1.8 if kind == "register" else 1.3, "search")
			elif grid != null and not grid.items.is_empty():
				out.e = _opt("Open the " + label, 0.0, "view")
			else:
				out.info = label.capitalize() + ": empty."
		"safe":
			if not cracked:
				out.e = _opt("Crack the safe  (quiet, slow)", 8.0, "crack")
			elif grid != null and not grid.items.is_empty():
				out.e = _opt("Open the safe", 0.0, "view")
			else:
				out.info = "Safe: empty."
		"car":
			var v = car_node
			var drive = null
			if v != null and v.has_method("abs_speed"):
				if v.wrecked():
					out.info = "The engine's dead."
					return out
				drive = _opt("Get in your car" if v.mine else "Get in", 0.0, "drive", false) if v.hotwired else _opt("Hotwire it", 2.5, "hotwire")
			if v != null and v.get("mine"):
				out.e = drive
			elif locked:
				_lock_options(out, has_pick, has_bar, "Pick the car door  (quiet)", "Smash the window  (loud%s)" % (", car alarm" if car_alarm else ""), 2.5, 0.9)
			elif not searched:
				out.e = _opt("Search the car", 1.2, "search")
				out.f = drive
			elif grid != null and not grid.items.is_empty():
				out.e = _opt("Open the car", 0.0, "view")
				out.f = drive
			else:
				out.e = drive
				if drive == null:
					out.info = "Car: nothing left."
		"stash":
			if Game.heat > 0:
				out.info = "Stash: lose the heat first. You'd lead them straight here."
			else:
				out.e = _opt("Open the stash", 0.0, "stash", false)
		"upgrades":
			if not Game.has_home(home_id):
				out.info = ("The home panel" if label == "home panel" else "A laptop") + ". It's not your place."
			else:
				out.e = _opt("Home panel  (add-ons and upgrades)" if label == "home panel" else "Add-ons and upgrades  (laptop)", 0.0, "upgrades", false)
		"rack":
			var a = Game._addon(home_id, "crypto_rack", slot)
			if a == null:
				return out
			var cards := Game.rack_cards(a)
			out.info = "Crypto rack  ·  %.2f coins  ·  %d/4 cards%s  ·  power flag %d%%" % [a.coins, cards, "  ·  quiet" if a.quiet else "", int(Game.homes[home_id].flag)]
			if a.coins >= 0.01:
				out.e = _opt("Take the coins  (%.2f, about %s)" % [a.coins, Items.money(int(a.coins * Game.coin_price))], 0.0, "coins", false)
			if cards < 4 and Game._find_for_home(home_id, "gpu") != null:
				out.f = _opt("Swap in a graphics card", 2.0, "swap_card", false)
			else:
				out.f = _opt("Full speed" if a.quiet else "Quiet mode  (half the coins, half the power)", 0.0, "quiet", false)
		"grow":
			var a = Game._addon(home_id, "grow_table", slot)
			if a == null:
				return out
			var live := Game.table_live(a)
			var light := "  ·  light turned down" if a.quiet else ""
			if a.bags > 0:
				out.info = "Grow table  ·  %d bags waiting" % a.bags
				out.e = _opt("Take the bags  (%d)" % a.bags, 0.0, "harvest", false)
			elif a.plants.is_empty():
				var has_seeds: bool = Game._find_for_home(home_id, "seeds") != null
				out.info = "Grow table  ·  empty" + ("" if has_seeds else "  ·  seed packs are in the phone shop")
				if has_seeds:
					out.e = _opt("Plant seeds", 2.0, "plant", false)
			elif live == 0:
				out.info = "Grow table  ·  the plants are dead"
				out.e = _opt("Pull the dead plants", 1.5, "clear_table", false)
			else:
				var g := Game.table_growth(a)
				var stage := "ready" if g >= 1.0 else ("flowering" if g >= 0.6 else ("growing" if g >= 0.15 else "seedlings"))
				out.info = "Grow table  ·  %d plants %s %d%%  ·  water %d%%%s  ·  power flag %d%%" % [live, stage, int(g * 100), int(a.water * 100), light, int(Game.homes[home_id].flag)]
				if g >= 1.0:
					out.e = _opt("Harvest  (about %d bags)" % Game.table_yield(a, home_id), 3.0, "harvest", false)
				elif a.water < 0.9:
					out.e = _opt("Water the plants", 1.5, "water", false)
				out.f = _opt("Grow light to full" if a.quiet else "Turn the light down  (half the growth, half the power)", 0.0, "table_light", false)
		"coin_atm":
			if Game.heat > 0:
				out.info = "Coin ATM. There's a camera on it: not with heat on you."
			else:
				var coins := 0.0
				for it in Game.carry.items:
					if it.id == "cold_wallet":
						coins += float(it.coins)
				if coins > 0.0:
					out.e = _opt("Cash out %.2f coins  (%s each, 5%% fee)" % [coins, Items.money(int(Game.coin_price))], 1.5, "cash_out", false)
				else:
					out.info = "Coin ATM  ·  1 coin = %s today. Bring a cold wallet." % Items.money(int(Game.coin_price))
		"buyer":
			var bd: Dictionary = Game.BUYERS[buyer_id]
			if Game.heat > int(bd.max_heat):
				out.info = bd.no_heat
			else:
				out.e = _opt("Deal with %s" % bd.who, 0.0, "deal", false)
		"bench":
			out.e = _opt("Phone: jobs, buyers and the shop", 0.0, "phone", false)
		"desk":
			_desk_prompt(out)
		"unit":
			out.info = info_text
		"home_stash":
			out.e = _opt("Open the stash  (cash put here is banked)", 0.0, "home_stash", false)
			if not Game.HOMES[home_id].get("land", false):
				out.f = _opt("Change your look", 0.0, "wardrobe", false)
		"bed":
			if Game.spawn_home == home_id:
				out.info = "Your bed. You wake up here after a bust or a death."
			else:
				out.e = _opt("Sleep here  (wake up here after a bust)", 0.0, "sleep", false)
		"listing":
			out.info = info_text
			if call_text != "":
				out.e = _opt("Call the number on the sign", 0.0, "call", false)
	return out

func _desk_prompt(out: Dictionary) -> void:
	if home_id == "land":
		out.e = _opt("Land and building permits", 0.0, "listings", false)
		out.info = "Pine County land is sold by the county, for clean money."
		return
	var d: Dictionary = Game.HOMES[home_id]
	if not Game.has_home(home_id):
		out.e = _opt("Rent %s  (%s a week)" % [d.short, Items.money(d.rent)], 0.0, "rent", false)
		if d.buy > 0:
			out.f = _opt("Buy %s  (%s)" % [d.short, Items.money(d.buy)], 0.0, "buy", false)
	elif not Game.home_owned(home_id) and d.buy > 0:
		out.info = "You rent %s." % d.short
		out.f = _opt("Buy %s  (%s)" % [d.short, Items.money(d.buy)], 0.0, "buy", false)
	else:
		out.info = "%s is yours. %s" % [d.short.capitalize(), "You own it." if Game.home_owned(home_id) else "Rent's paid."]

func _lock_options(out: Dictionary, pick: bool, bar: bool, quiet: String, loud: String, tq: float, tl: float) -> void:
	if pick:
		out.e = _opt(quiet, tq, "pick")
	if bar:
		if out.e == null:
			out.e = _opt(loud, tl, "force")
		else:
			out.f = _opt(loud, tl, "force")
	if not pick and not bar:
		out.info = "Locked. Bring a lockpick (quiet) or a crowbar (loud)."

# ---- actions -----------------------------------------------------------------------

func finish(p, action: String) -> void:
	_touch()
	match action:
		"open":
			set_open(true)
		"close":
			set_open(false)
		"pick":
			Game.use_tool("lockpick")
			locked = false
			if kind == "door":
				set_open(true)
			else:
				Game.message.emit("Car unlocked.", "info")
		"force":
			locked = false
			if kind == "door":
				set_open(true)
				world.noise(global_position, 20.0, true)
				if building != null:
					building.trip_entry()
			else:
				world.noise(global_position, 30.0 if car_alarm else 16.0, true)
				if car_alarm:
					flash_t = 10.0
					Game.message.emit("Car alarm!", "bad")
		"disarm":
			building.disarm()
		"search":
			searched = true
			fill()
			world.inv_ui.open_loot(self)
		"crack":
			cracked = true
			searched = true
			fill()
			world.inv_ui.open_loot(self)
		"view":
			world.inv_ui.open_loot(self)
		"stash":
			world.inv_ui.open_stash()
		"deal":
			world.phone.open_deal(buyer_id)
		"upgrades":
			world.phone.open_upgrades(home_id)
		"coins":
			Game.take_coins(home_id, slot)
		"quiet":
			Game.toggle_quiet(home_id, slot)
		"swap_card":
			Game.swap_card(home_id, slot)
		"cash_out":
			Game.cash_out_wallets()
		"deliver":
			world.deliver_car(home_id)
		"strip":
			world.strip_car(home_id)
		"contracts":
			world.refresh_contracts()
			world.phone.open_screen("contracts")
		"plant":
			Game.plant_seeds(home_id, slot)
		"water":
			Game.water_table(home_id, slot)
		"harvest":
			Game.harvest_table(home_id, slot)
		"clear_table":
			Game.clear_table(home_id, slot)
		"table_light":
			Game.toggle_quiet(home_id, slot, "grow_table")
		"hotwire":
			car_node.hotwired = true
			car_node.stolen = true
			# a car alarm already told the whole street
			if car_alarm and flash_t > 0.0:
				car_node.reported = true
			p.enter_vehicle(car_node)
		"drive":
			p.enter_vehicle(car_node)
		"phone":
			world.phone.open_phone()
		"rent":
			Game.take_home(home_id, false)
		"buy":
			Game.take_home(home_id, true)
		"home_stash":
			world.inv_ui.open_home_stash(home_id)
		"wardrobe":
			world.creator.open(false)
		"sleep":
			Game.spawn_home = home_id
			Game.save_game()
			Game.message.emit("You'll wake up here after a bust or a death.", "good")
		"listings":
			world.land_listings()
		"call":
			Game.message.emit(call_text, "info")
