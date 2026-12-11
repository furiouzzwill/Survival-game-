class_name LootRoller
extends RefCounted
## Weighted loot rolls from data/loot_tables.json.
## UE5: a static function library (UBlueprintFunctionLibrary) reading the LootTables DataTable.


## Returns an array of { "item": String, "qty": int }.
static func roll(table_row: Dictionary, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var entries: Array = table_row.get("Entries", [])
	if entries.is_empty():
		return out
	var total := 0.0
	for e: Dictionary in entries:
		total += float(e.get("Weight", 0.0))
	if total <= 0.0:
		return out
	var rolls := rng.randi_range(int(table_row.get("RollsMin", 1)), int(table_row.get("RollsMax", 1)))
	for _i in rolls:
		var r := rng.randf() * total
		for e: Dictionary in entries:
			r -= float(e.get("Weight", 0.0))
			if r <= 0.0:
				var qty := rng.randi_range(int(e.get("MinQty", 1)), int(e.get("MaxQty", 1)))
				out.append({"item": String(e.get("Item")), "qty": qty})
				break
	return out


## Deterministic seed from integers (world seed, coordinates, respawn cycle...).
static func hash_seed(values: Array) -> int:
	var h := 2166136261
	for v in values:
		h = int((h ^ int(v)) * 16777619) & 0x7fffffff
	return h
