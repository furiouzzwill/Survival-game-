class_name WorldItem
extends StaticBody3D
## An item lying in the world. Spawned and removed only by the server.
## UE5: AWorldItem (replicated AActor, bReplicates, item row handle + quantity).

var item_id := ""
var qty := 1
var ammo := 0
## Server only: which town spawned it ("" = dropped by a player).
var town_id := ""

var _visual: Node3D


func _ready() -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 0.35, 0.5)
	cs.shape = box
	cs.position.y = 0.17
	add_child(cs)
	if DisplayServer.get_name() != "headless":
		_build_visual()


func _build_visual() -> void:
	var row: Dictionary = GameData.item(item_id)
	var model := String(row.get("Model", ""))
	_visual = AssetLibrary.instantiate(model, false) if not model.is_empty() else AssetLibrary.instantiate("missing", false)
	add_child(_visual)
	var label := Label3D.new()
	label.text = display_text()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 0.6
	label.pixel_size = 0.0025
	label.modulate = Color(1, 1, 1, 0.9)
	label.outline_size = 6
	label.visibility_range_end = 6.0
	add_child(label)


func display_text() -> String:
	var n := GameData.item_name(item_id)
	return n if qty <= 1 else "%s x%d" % [n, qty]


## Server: hand as many as fit to the player's inventory. Returns how many were taken.
func server_pickup(inventory: InventoryModel) -> int:
	if not multiplayer.is_server():
		return 0
	var taken := inventory.add(item_id, qty, ammo)
	qty -= taken
	if qty <= 0:
		queue_free()
	return taken
