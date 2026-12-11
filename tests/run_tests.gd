extends SceneTree
## Headless unit tests for the engine-agnostic core.
## Run:  godot --headless --path . -s tests/run_tests.gd
## Exit code 0 = all passed.

var _passed := 0
var _failed := 0
var _current := ""


func _initialize() -> void:
	var tests := [
		"test_data_tables_valid",
		"test_data_tables_are_unreal_datatable_shaped",
		"test_starvation_hurts",
		"test_bleeding_and_bandage",
		"test_cold_and_clothing",
		"test_rain_makes_you_wet_shelter_keeps_you_dry",
		"test_infection_turns_you",
		"test_inventory_stacking_and_weight",
		"test_inventory_equip_and_reload",
		"test_inventory_roundtrip",
		"test_weather_deterministic",
		"test_weather_winter_brings_snow",
		"test_weather_day_cycle",
		"test_loot_rolls_deterministic_and_valid",
		"test_world_deterministic",
		"test_world_has_every_biome",
		"test_world_coast_is_south",
		"test_towns_and_spawns",
		"test_units_conversion",
	]
	for t: String in tests:
		_current = t
		call(t)
	print("\n%d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func check(cond: bool, what: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL [%s] %s" % [_current, what])


func approx(a: float, b: float, eps: float = 0.001) -> bool:
	return absf(a - b) <= eps


func data() -> DataRegistry:
	return DataRegistry.shared()


func simulate(m: SurvivalModel, seconds: float, env: Dictionary, activity := SurvivalModel.Activity.IDLE) -> void:
	var t := 0.0
	while t < seconds and not m.is_dead:
		m.tick(0.5, env, activity)
		t += 0.5


const MILD := {"air_temp_c": 20.0, "wind": 0.0, "precipitation": 0.0, "sheltered": false}


# --- Data ----------------------------------------------------------------------

func test_data_tables_valid() -> void:
	var problems := data().validate()
	check(problems.is_empty(), "data problems: %s" % [problems])
	for t: String in DataRegistry.TABLE_PATHS:
		check(not data().table(t).is_empty(), "table %s is empty" % t)


func test_data_tables_are_unreal_datatable_shaped() -> void:
	# UE DataTable JSON: an array of objects, unique "Name", and every row of a
	# table has the same set of fields (they all map to one USTRUCT).
	for t: String in DataRegistry.TABLE_PATHS:
		var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(DataRegistry.TABLE_PATHS[t]))
		var keys: Array = (rows[0] as Dictionary).keys()
		keys.sort()
		var names := {}
		for r: Dictionary in rows:
			var k: Array = r.keys()
			k.sort()
			check(k == keys, "%s row %s has different fields" % [t, r.get("Name")])
			check(not names.has(r.Name), "%s duplicate row %s" % [t, r.Name])
			names[r.Name] = true


# --- Survival ------------------------------------------------------------------

func test_starvation_hurts() -> void:
	var m := SurvivalModel.new()
	m.hunger = 0.0
	m.thirst = 0.0
	simulate(m, 60.0, MILD)
	check(m.health < 75.0, "starving + dehydrated for a minute should hurt (health %.1f)" % m.health)
	var fed := SurvivalModel.new()
	simulate(fed, 60.0, MILD)
	check(approx(fed.health, 100.0, 0.01), "a fed survivor in mild weather stays healthy")


func test_bleeding_and_bandage() -> void:
	var m := SurvivalModel.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	m.apply_damage(10.0, "test", 1.0, 0.0, rng)
	check(m.bleeding == 1, "bleed chance 1.0 opens a wound")
	simulate(m, 30.0, MILD)
	check(m.blood < 95.0, "bleeding drains blood (blood %.1f)" % m.blood)
	m.consume(data().item("Bandage"))
	check(m.bleeding == 0, "bandage stops bleeding")
	var blood_after := m.blood
	simulate(m, 30.0, MILD)
	check(m.blood >= blood_after, "no more blood loss after bandaging")


func test_cold_and_clothing() -> void:
	var winter_night := {"air_temp_c": -8.0, "wind": 6.0, "precipitation": 0.0, "sheltered": false}
	var naked := SurvivalModel.new()
	simulate(naked, 240.0, winter_night)
	check(naked.body_temp < 35.0, "4 min of winter night with no clothes -> hypothermia (%.2f)" % naked.body_temp)
	check(naked.health < 100.0, "hypothermia hurts")
	var dressed := SurvivalModel.new()
	dressed.insulation = 0.4 + 0.15   # jacket + hat
	simulate(dressed, 240.0, winter_night)
	check(dressed.body_temp > naked.body_temp + 1.0, "clothing slows cooling (%.2f vs %.2f)" % [dressed.body_temp, naked.body_temp])
	var sheltered := SurvivalModel.new()
	simulate(sheltered, 240.0, {"air_temp_c": -8.0, "wind": 6.0, "precipitation": 0.0, "sheltered": true})
	check(sheltered.body_temp > naked.body_temp, "shelter blocks wind chill")


func test_rain_makes_you_wet_shelter_keeps_you_dry() -> void:
	var rain := {"air_temp_c": 12.0, "wind": 3.0, "precipitation": 1.0, "sheltered": false}
	var m := SurvivalModel.new()
	simulate(m, 60.0, rain)
	check(m.wetness > 0.5, "a minute in a storm soaks you (%.2f)" % m.wetness)
	var coat := SurvivalModel.new()
	coat.waterproofing = 0.8
	simulate(coat, 60.0, rain)
	check(coat.wetness < m.wetness * 0.5, "rain coat keeps you drier")
	var roof := SurvivalModel.new()
	simulate(roof, 60.0, {"air_temp_c": 12.0, "wind": 3.0, "precipitation": 1.0, "sheltered": true})
	check(approx(roof.wetness, 0.0), "under a roof you stay dry")


func test_infection_turns_you() -> void:
	var m := SurvivalModel.new()
	var rng := RandomNumberGenerator.new()
	m.apply_damage(5.0, "bite", 0.0, 1.0, rng)
	check(m.infection > 0.0, "infect chance 1.0 infects")
	m.consume(data().item("Antibiotics"))
	check(m.infection == 0.0, "antibiotics clear an early infection")
	m.apply_damage(5.0, "bite", 0.0, 1.0, rng)
	m.infection = 99.0
	simulate(m, 60.0, MILD)
	check(m.is_dead and m.death_cause == "Turned", "untreated infection kills (%s)" % m.death_cause)


# --- Inventory -----------------------------------------------------------------

func test_inventory_stacking_and_weight() -> void:
	var inv := InventoryModel.new(data())
	check(inv.add("CannedBeans", 6) == 6, "add 6 beans")
	check(inv.stacks.size() == 2, "beans stack 4 + 2 (got %d stacks)" % inv.stacks.size())
	check(inv.count("CannedBeans") == 6, "count beans")
	check(inv.remove("CannedBeans", 5) == 5 and inv.count("CannedBeans") == 1, "remove 5")
	var heavy := inv.add("HuntingRifle", 10)
	check(heavy == 3, "weight limit: 12 kg fits 3 rifles at 3.6 kg (got %d)" % heavy)
	check(inv.total_weight_kg() <= inv.capacity_kg() + 0.001, "never over capacity")
	check(inv.add("NotARealItem", 1) == 0, "unknown items rejected")


func test_inventory_equip_and_reload() -> void:
	var inv := InventoryModel.new(data())
	inv.add("Pistol", 1)
	inv.add("Ammo9mm", 20)
	check(inv.equip(0), "equip pistol")
	check(inv.equipped_item("Hands") == "Pistol", "pistol in hands")
	check(inv.reload_hands() == 12, "reload fills the 12-round magazine")
	check(inv.count("Ammo9mm") == 8, "8 rounds left in reserve")
	for i in 12:
		inv.consume_round()
	check(not inv.consume_round(), "empty after 12 shots")
	inv.add("HikingBackpack", 1)
	var cap_before := inv.capacity_kg()
	inv.equip(inv.stacks.size() - 1)
	check(inv.capacity_kg() > cap_before + 10.0, "backpack adds capacity")
	inv.add("WinterJacket", 1)
	inv.equip(inv.stacks.size() - 1)
	check(inv.insulation() > 0.3, "jacket insulates")


func test_inventory_roundtrip() -> void:
	var inv := InventoryModel.new(data())
	inv.add("Apple", 3)
	inv.add("FireAxe", 1)
	inv.equip(1)
	var copy := InventoryModel.new(data())
	copy.from_dict(JSON.parse_string(JSON.stringify(inv.to_dict())))
	check(copy.count("Apple") == 3 and copy.equipped_item("Hands") == "FireAxe", "save/load keeps items")


# --- Weather -------------------------------------------------------------------

func _run_weather(seed_value: int, hours: float, season: String = "LateSummer") -> Array[String]:
	var w := WeatherModel.new(data())
	w.setup(seed_value, 8.0, 60.0, season)
	var seen: Array[String] = []
	var steps := int(hours * 60.0)  # 1 real second = 1 game minute at time_scale 60
	for i in steps:
		w.step(1.0)
		if seen.is_empty() or seen[-1] != w.state:
			seen.append(w.state)
	return seen


func test_weather_deterministic() -> void:
	check(_run_weather(42, 72.0) == _run_weather(42, 72.0), "same seed, same weather")
	check(_run_weather(42, 72.0).size() > 3, "weather changes over three days")


func test_weather_winter_brings_snow() -> void:
	var states := _run_weather(7, 24.0 * 6.0, "Winter")
	check("Snow" in states, "winter has snow: %s" % [states])
	check(not "Rain" in states, "no rain when it's freezing")
	var summer := _run_weather(7, 24.0 * 5.0, "LateSummer")
	check(not "Snow" in summer, "no snow in late summer")


func test_weather_day_cycle() -> void:
	var w := WeatherModel.new(data())
	w.setup(1, 12.0, 60.0)
	check(not w.is_night() and w.daylight() > 0.9, "noon is bright")
	var noon := w.base_air_temp_c()
	w.time_of_day = 2.0
	check(w.is_night() and w.daylight() < 0.1, "2am is dark")
	check(w.base_air_temp_c() < noon, "nights are colder")
	check(w.air_temp_c(0.0, 400.0) < w.air_temp_c(0.0, 0.0), "mountains are colder")
	var start_day := w.day
	for i in 24 * 60:
		w.step(1.0)
	check(w.day == start_day + 1, "a day passes")


# --- Loot ----------------------------------------------------------------------

func test_loot_rolls_deterministic_and_valid() -> void:
	for table_name: String in data().table("loot_tables"):
		var row := data().row("loot_tables", table_name)
		var a := RandomNumberGenerator.new()
		var b := RandomNumberGenerator.new()
		a.seed = 99
		b.seed = 99
		var ra := LootRoller.roll(row, a)
		check(ra == LootRoller.roll(row, b), "%s deterministic" % table_name)
		for i in 50:
			for drop in LootRoller.roll(row, a):
				check(data().has_item(drop.item) and int(drop.qty) >= 1, "%s rolled valid item" % table_name)


# --- World ---------------------------------------------------------------------

func test_world_deterministic() -> void:
	var g1 := WorldGenerator.new(1337, 8192.0)
	var g2 := WorldGenerator.new(1337, 8192.0)
	var g3 := WorldGenerator.new(4242, 8192.0)
	var same := true
	var differs := false
	for i in 50:
		var x := -4000.0 + i * 160.0
		var z := 3000.0 - i * 120.0
		same = same and g1.height_at(x, z) == g2.height_at(x, z) and g1.biome_at(x, z) == g2.biome_at(x, z)
		differs = differs or not approx(g1.height_at(x, z), g3.height_at(x, z), 0.5)
	check(same, "same seed -> same terrain and biomes (server and clients agree)")
	check(differs, "different seed -> different terrain")
	check(g1.scatter_for_chunk(Vector2i(-10, 4), 64.0) == g2.scatter_for_chunk(Vector2i(-10, 4), 64.0), "vegetation deterministic")


func test_world_has_every_biome() -> void:
	var g := WorldGenerator.new(1337, 8192.0)
	var seen := {}
	var z := -4000.0
	while z < 4000.0:
		var x := -4000.0
		while x < 4000.0:
			seen[g.biome_at(x, z)] = true
			x += 96.0
		z += 96.0
	for biome: String in data().table("biomes"):
		check(seen.has(biome), "biome %s appears on the map" % biome)


func test_world_coast_is_south() -> void:
	var g := WorldGenerator.new(1337, 8192.0)
	check(g.height_at(0.0, 4000.0) < 0.0, "south edge is ocean")
	check(g.height_at(-3500.0, -3800.0) > 50.0, "north edge is high ground")


func test_towns_and_spawns() -> void:
	var g := WorldGenerator.new(1337, 8192.0)
	var towns := g.all_towns()
	check(towns.size() >= 15, "enough towns (%d)" % towns.size())
	var military := towns.filter(func(t: Dictionary) -> bool: return t.military)
	check(military.size() >= 1, "at least one military checkpoint in The Burn")
	for t in towns:
		check(t.buildings.size() >= 2, "%s has buildings" % t.name)
		for b: Dictionary in t.buildings:
			check(g.height_at(b.pos.x, b.pos.z) > 0.5, "%s building on land" % t.name)
	var rng := RandomNumberGenerator.new()
	for i in 10:
		rng.seed = i
		var p := g.coast_spawn_point(rng)
		check(p.y > 0.5 and p.z > 1000.0, "spawn %d on land near the south coast %s" % [i, p])


func test_units_conversion() -> void:
	var p := Vector3(1.5, 2.0, -3.0)
	var ue := Units.godot_to_unreal_position(p)
	check(ue.is_equal_approx(Vector3(300.0, 150.0, 200.0)), "godot -> unreal position %s" % ue)
	check(Units.unreal_to_godot_position(ue).is_equal_approx(p), "round trip")
	check(approx(Units.godot_yaw_to_unreal_yaw(PI * 0.5), -90.0), "yaw conversion")
