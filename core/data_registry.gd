class_name DataRegistry
extends RefCounted
## Loads the game's data tables from res://data.
##
## Every table is a JSON array of rows, each with a unique "Name" field. That is
## exactly the JSON layout Unreal's DataTable importer expects, so the same files
## import into UE5 as DataTables (row struct definitions: docs/PORTING_UE5.md).
##
## UE5: UDataTable assets + a UGameInstanceSubsystem that hands them out.

const TABLE_PATHS := {
	"items": "res://data/items.json",
	"loot_tables": "res://data/loot_tables.json",
	"infected": "res://data/infected.json",
	"biomes": "res://data/biomes.json",
	"weather": "res://data/weather.json",
	"seasons": "res://data/seasons.json",
}

static var _shared: DataRegistry

## table name -> { row name -> row Dictionary }
var _tables: Dictionary = {}
## table name -> Array of row names, in file order
var _order: Dictionary = {}


static func shared() -> DataRegistry:
	if _shared == null:
		_shared = DataRegistry.new()
		_shared.reload()
	return _shared


func reload() -> void:
	_tables.clear()
	_order.clear()
	for table_name: String in TABLE_PATHS:
		_load_table(table_name, TABLE_PATHS[table_name])


func _load_table(table_name: String, path: String) -> void:
	var rows_by_name: Dictionary = {}
	var names: Array[String] = []
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_ARRAY:
		push_error("DataRegistry: %s is not a JSON array of rows" % path)
	else:
		for row: Dictionary in parsed:
			var row_name := String(row.get("Name", ""))
			if row_name.is_empty():
				push_error("DataRegistry: row without Name in %s" % path)
				continue
			rows_by_name[row_name] = row
			names.append(row_name)
	_tables[table_name] = rows_by_name
	_order[table_name] = names


func table(table_name: String) -> Dictionary:
	return _tables.get(table_name, {})


func row_names(table_name: String) -> Array[String]:
	var names: Array[String] = []
	names.assign(_order.get(table_name, []))
	return names


func row(table_name: String, row_name: String) -> Dictionary:
	return table(table_name).get(row_name, {})


func has_row(table_name: String, row_name: String) -> bool:
	return table(table_name).has(row_name)


func item(item_id: String) -> Dictionary:
	return row("items", item_id)


func has_item(item_id: String) -> bool:
	return has_row("items", item_id)


## Cross-checks references between tables. Returns a list of problems (empty = OK).
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	for loot_name: String in table("loot_tables"):
		for entry: Dictionary in row("loot_tables", loot_name).get("Entries", []):
			if not has_item(String(entry.get("Item", ""))):
				problems.append("Loot table %s references unknown item %s" % [loot_name, entry.get("Item")])
	for item_id: String in table("items"):
		var it := item(item_id)
		var ammo := String(it.get("AmmoItem", ""))
		if not ammo.is_empty() and not has_item(ammo):
			problems.append("Item %s uses unknown ammo %s" % [item_id, ammo])
		if it.get("WeaponType") == "Firearm" and int(it.get("MagSize", 0)) <= 0:
			problems.append("Firearm %s has no MagSize" % item_id)
	for biome_name: String in table("biomes"):
		var loot := String(row("biomes", biome_name).get("LootTable", ""))
		if not has_row("loot_tables", loot):
			problems.append("Biome %s uses unknown loot table %s" % [biome_name, loot])
	for weather_name: String in table("weather"):
		for tr: Dictionary in row("weather", weather_name).get("Transitions", []):
			if not has_row("weather", String(tr.get("To", ""))):
				problems.append("Weather %s transitions to unknown state %s" % [weather_name, tr.get("To")])
	for season_name: String in table("seasons"):
		for bias: Dictionary in row("seasons", season_name).get("WeatherBias", []):
			if not has_row("weather", String(bias.get("State", ""))):
				problems.append("Season %s biases unknown weather %s" % [season_name, bias.get("State")])
	return problems
