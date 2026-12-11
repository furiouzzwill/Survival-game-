extends RefCounted
## A grid inventory. Items take w x h cells, can be rotated, and the grid
## can cap total weight (bags do; the stash doesn't).
const Items = preload("res://scripts/items.gd")

signal changed

var w := 6
var h := 4
var max_kg := 0.0
var items: Array = []

func _init(width := 6, height := 4, cap := 0.0) -> void:
	w = width
	h = height
	max_kg = cap

func kg() -> float:
	var t := 0.0
	for it in items:
		t += Items.kg(it)
	return t

func value(hot_only := false) -> int:
	var t := 0
	for it in items:
		if not hot_only or it.hot:
			t += Items.value(it)
	return t

func fits(it: Dictionary, x: int, y: int, rot: bool) -> bool:
	var d: Dictionary = Items.ITEMS[it.id]
	var s := Vector2i(d.h, d.w) if rot else Vector2i(d.w, d.h)
	if x < 0 or y < 0 or x + s.x > w or y + s.y > h:
		return false
	for o in items:
		if is_same(o, it):
			continue
		var od := Items.dims(o)
		if x < o.x + od.x and o.x < x + s.x and y < o.y + od.y and o.y < y + s.y:
			return false
	return true

func weight_ok(it: Dictionary) -> bool:
	if max_kg <= 0.0 or has(it):
		return true
	return kg() + Items.kg(it) <= max_kg + 0.001

func has(it: Dictionary) -> bool:
	for o in items:
		if is_same(o, it):
			return true
	return false

func place(it: Dictionary, x: int, y: int, rot := false) -> bool:
	if not fits(it, x, y, rot) or not weight_ok(it):
		return false
	it.x = x
	it.y = y
	it.rot = rot
	if not has(it):
		items.append(it)
	changed.emit()
	return true

func add(it: Dictionary) -> bool:
	if not weight_ok(it):
		return false
	for rot in [false, true]:
		for y in h:
			for x in w:
				if fits(it, x, y, rot):
					it.x = x
					it.y = y
					it.rot = rot
					items.append(it)
					changed.emit()
					return true
	return false

func remove(it: Dictionary) -> void:
	for i in items.size():
		if is_same(items[i], it):
			items.remove_at(i)
			changed.emit()
			return

func item_at(x: int, y: int):
	for o in items:
		var d := Items.dims(o)
		if x >= o.x and x < o.x + d.x and y >= o.y and y < o.y + d.y:
			return o
	return null

func clear() -> void:
	items.clear()
	changed.emit()

func to_data() -> Dictionary:
	return {"w": w, "h": h, "kg": max_kg, "items": items.duplicate(true)}

func load_data(d: Dictionary) -> void:
	w = int(d.w)
	h = int(d.h)
	max_kg = float(d.kg)
	items = []
	for it in d.items:
		if Items.ITEMS.has(it.id):
			items.append(Items.normalize(it))
	changed.emit()
