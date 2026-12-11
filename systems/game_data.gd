extends Node
## Autoload "GameData": the shared DataRegistry (data/*.json tables).
## UE5: UGameInstanceSubsystem holding the DataTables.

var registry: DataRegistry


func _init() -> void:
	registry = DataRegistry.shared()
	var problems := registry.validate()
	for p in problems:
		push_error("Data problem: " + p)


func item(item_id: String) -> Dictionary:
	return registry.item(item_id)


func item_name(item_id: String) -> String:
	return String(registry.item(item_id).get("DisplayName", item_id))
