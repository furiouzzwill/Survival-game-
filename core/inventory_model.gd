class_name InventoryModel
extends RefCounted
## Weight-limited inventory plus equipment slots. Server-owned; clients get snapshots.
##
## A stack is { "item": String, "qty": int, "ammo": int } where "ammo" is the
## number of rounds loaded in a firearm.
## UE5: UInventoryComponent with a replicated TArray<FInventoryStack> (FastArraySerializer).

signal changed

const SLOTS: Array[String] = ["Hands", "Torso", "Head", "Back"]
const BASE_CAPACITY_KG := 12.0

var stacks: Array[Dictionary] = []
var equipped: Dictionary = {}   # slot -> stack (empty Dictionary = nothing)

var _data: DataRegistry


func _init(data: DataRegistry = null) -> void:
	_data = data if data != null else DataRegistry.shared()
	for slot in SLOTS:
		equipped[slot] = {}


# --- Queries -----------------------------------------------------------------

func capacity_kg() -> float:
	var cap := BASE_CAPACITY_KG
	for slot in SLOTS:
		var st: Dictionary = equipped[slot]
		if not st.is_empty():
			cap += float(_data.item(st.item).get("Capacity", 0.0))
	return cap


func total_weight_kg() -> float:
	var w := 0.0
	for st in stacks:
		w += float(_data.item(st.item).get("Weight", 0.0)) * int(st.qty)
	for slot in SLOTS:
		var st: Dictionary = equipped[slot]
		if not st.is_empty():
			w += float(_data.item(st.item).get("Weight", 0.0)) * int(st.qty)
	return w


func count(item_id: String) -> int:
	var n := 0
	for st in stacks:
		if st.item == item_id:
			n += int(st.qty)
	return n


func equipped_item(slot: String) -> String:
	var st: Dictionary = equipped.get(slot, {})
	return "" if st.is_empty() else String(st.item)


func insulation() -> float:
	var total := 0.0
	for slot in SLOTS:
		var st: Dictionary = equipped[slot]
		if not st.is_empty():
			total += float(_data.item(st.item).get("Warmth", 0.0))
	return clampf(total, 0.0, 0.9)


func waterproofing() -> float:
	var best := 0.0
	for slot in SLOTS:
		var st: Dictionary = equipped[slot]
		if not st.is_empty():
			best = maxf(best, float(_data.item(st.item).get("Waterproof", 0.0)))
	return best


## How many of item_id would fit right now (weight-limited).
func fit_count(item_id: String, qty: int) -> int:
	var unit_weight := float(_data.item(item_id).get("Weight", 0.0))
	if unit_weight <= 0.0:
		return qty
	var free := capacity_kg() - total_weight_kg()
	return clampi(int(floor((free + 0.0001) / unit_weight)), 0, qty)


# --- Mutations ---------------------------------------------------------------

## Adds up to qty items (stacking first). Returns how many were actually added.
func add(item_id: String, qty: int, ammo: int = 0) -> int:
	if not _data.has_item(item_id) or qty <= 0:
		return 0
	var to_add := fit_count(item_id, qty)
	if to_add <= 0:
		return 0
	var max_stack := maxi(1, int(_data.item(item_id).get("MaxStack", 1)))
	var remaining := to_add
	for st in stacks:
		if remaining <= 0:
			break
		if st.item == item_id and int(st.qty) < max_stack:
			var space := max_stack - int(st.qty)
			var n := mini(space, remaining)
			st.qty = int(st.qty) + n
			remaining -= n
	while remaining > 0:
		var n := mini(max_stack, remaining)
		stacks.append({"item": item_id, "qty": n, "ammo": ammo})
		ammo = 0
		remaining -= n
	changed.emit()
	return to_add


## Removes up to qty items. Returns how many were removed.
func remove(item_id: String, qty: int) -> int:
	var removed := 0
	for i in range(stacks.size() - 1, -1, -1):
		if removed >= qty:
			break
		var st := stacks[i]
		if st.item != item_id:
			continue
		var n := mini(int(st.qty), qty - removed)
		st.qty = int(st.qty) - n
		removed += n
		if int(st.qty) <= 0:
			stacks.remove_at(i)
	if removed > 0:
		changed.emit()
	return removed


## Takes a whole stack out by index (for dropping). Returns the stack or {}.
func take_stack(index: int) -> Dictionary:
	if index < 0 or index >= stacks.size():
		return {}
	var st := stacks[index]
	stacks.remove_at(index)
	changed.emit()
	return st


## Moves one item from stacks[index] into its equipment slot, swapping out what was there.
func equip(index: int) -> bool:
	if index < 0 or index >= stacks.size():
		return false
	var st := stacks[index]
	var slot := String(_data.item(st.item).get("EquipSlot", "None"))
	if not slot in SLOTS:
		return false
	var single := {"item": st.item, "qty": 1, "ammo": int(st.get("ammo", 0))}
	st.qty = int(st.qty) - 1
	st.ammo = 0
	if int(st.qty) <= 0:
		stacks.remove_at(index)
	var previous: Dictionary = equipped[slot]
	equipped[slot] = single
	if not previous.is_empty():
		stacks.append(previous)
	changed.emit()
	return true


func unequip(slot: String) -> bool:
	var st: Dictionary = equipped.get(slot, {})
	if st.is_empty():
		return false
	equipped[slot] = {}
	stacks.append(st)
	changed.emit()
	return true


## Loads the equipped firearm from carried ammo. Returns rounds loaded.
func reload_hands() -> int:
	var hands: Dictionary = equipped["Hands"]
	if hands.is_empty():
		return 0
	var weapon := _data.item(hands.item)
	var ammo_id := String(weapon.get("AmmoItem", ""))
	if ammo_id.is_empty():
		return 0
	var need := int(weapon.get("MagSize", 0)) - int(hands.get("ammo", 0))
	if need <= 0:
		return 0
	var got := remove(ammo_id, need)
	hands.ammo = int(hands.get("ammo", 0)) + got
	if got > 0:
		changed.emit()
	return got


## Uses one round from the equipped firearm. Returns false if empty.
func consume_round() -> bool:
	var hands: Dictionary = equipped["Hands"]
	if hands.is_empty() or int(hands.get("ammo", 0)) <= 0:
		return false
	hands.ammo = int(hands.ammo) - 1
	changed.emit()
	return true


func clear() -> void:
	stacks.clear()
	for slot in SLOTS:
		equipped[slot] = {}
	changed.emit()


## Everything carried, as stacks (for dropping on death).
func all_stacks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append_array(stacks)
	for slot in SLOTS:
		var st: Dictionary = equipped[slot]
		if not st.is_empty():
			out.append(st)
	return out


func to_dict() -> Dictionary:
	return {"stacks": stacks.duplicate(true), "equipped": equipped.duplicate(true),
		"weight": total_weight_kg(), "capacity": capacity_kg()}


func from_dict(d: Dictionary) -> void:
	stacks.clear()
	for st: Dictionary in d.get("stacks", []):
		if _data.has_item(String(st.get("item", ""))):
			stacks.append({"item": String(st.item), "qty": int(st.get("qty", 1)), "ammo": int(st.get("ammo", 0))})
	var eq: Dictionary = d.get("equipped", {})
	for slot in SLOTS:
		var st: Dictionary = eq.get(slot, {})
		if not st.is_empty() and _data.has_item(String(st.get("item", ""))):
			equipped[slot] = {"item": String(st.item), "qty": 1, "ammo": int(st.get("ammo", 0))}
		else:
			equipped[slot] = {}
	changed.emit()
