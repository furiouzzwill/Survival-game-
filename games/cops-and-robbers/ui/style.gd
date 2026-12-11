extends RefCounted
## Shared look for every screen: Barlow Condensed, dark glass panels, a lime accent,
## rarity-colored item tiles with rendered icons, key-cap hints.
const Items = preload("res://scripts/items.gd")

const F_HEAD := preload("res://art/fonts/BarlowCondensed-BoldItalic.ttf")
const F_BOLD := preload("res://art/fonts/BarlowCondensed-Bold.ttf")
const F_SEMI := preload("res://art/fonts/BarlowCondensed-SemiBold.ttf")
const F_MED := preload("res://art/fonts/BarlowCondensed-Medium.ttf")

const ACCENT := Color("c8f031")
const ACCENT_DIM := Color("8fae1f")
const RED := Color("ff4d3d")
const AMBER := Color("ffb02e")
const TEXT := Color(0.95, 0.96, 0.94)
const MUTED := Color(1, 1, 1, 0.55)
const PANEL := Color(0.16, 0.17, 0.18, 0.93)
const PANEL_HEAD := Color(0.11, 0.115, 0.125, 0.97)
const CELL_EMPTY := Color(0.215, 0.225, 0.235, 0.95)
const CELL_LINE := Color(1, 1, 1, 0.05)
## common, uncommon, rare, epic, cash
const RARITY := [Color("4a514b"), Color("2f6a3a"), Color("2f4f8f"), Color("6a2e8c"), Color("3d6b35")]
const RARITY_NAME := ["Common", "Uncommon", "Rare", "Epic", "Cash"]

static var _icons := {}

static func icon(id: String) -> Texture2D:
	if not _icons.has(id):
		var p := "res://art/icons/%s.png" % id
		_icons[id] = load(p) if ResourceLoader.exists(p) else null
	return _icons[id]

static func rarity(it: Dictionary) -> int:
	var d: Dictionary = Items.def(it)
	var v: int = Items.value(it)
	match d.cat:
		"cash":
			return 4
		"loot":
			return 0 if v < 150 else (1 if v < 400 else (2 if v < 700 else 3))
		"gear":
			return 0 if v < 150 else (1 if v < 300 else (2 if v < 600 else 3))
	return 0

static func text(ci: CanvasItem, font: Font, pos: Vector2, s: String, size: int, col := TEXT, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, outline := 0) -> void:
	if outline > 0:
		ci.draw_string_outline(font, pos, s, align, width, size, outline, Color(0, 0, 0, 0.7 * col.a))
	ci.draw_string(font, pos, s, align, width, size, col)

static func text_w(font: Font, s: String, size: int) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

## Trims a string with an ellipsis so it fits a width.
static func fit(font: Font, s: String, size: int, w: float) -> String:
	if text_w(font, s, size) <= w:
		return s
	var t := s
	while t.length() > 1 and text_w(font, t + "…", size) > w:
		t = t.substr(0, t.length() - 1)
	return t.strip_edges() + "…"

static func gradient_rect(ci: CanvasItem, r: Rect2, top: Color, bottom: Color) -> void:
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top.lerp(bottom, 0.35), bottom, bottom.lerp(top, 0.2)]))

static func panel(ci: CanvasItem, r: Rect2, title: String, right := "", head_h := 46.0) -> void:
	ci.draw_rect(Rect2(r.position + Vector2(0, 6), r.size), Color(0, 0, 0, 0.25))
	ci.draw_rect(r, PANEL)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, head_h)), PANEL_HEAD)
	text(ci, F_HEAD, r.position + Vector2(16, head_h * 0.5 + 11), title.to_upper(), 30)
	if right != "":
		text(ci, F_SEMI, r.position + Vector2(0, head_h * 0.5 + 7), right, 19, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 16)

## A lime (on) or dark (off) tab pill like Rob Run's TRUNK / CARGO.
static func pill(ci: CanvasItem, r: Rect2, label: String, count: String, on: bool) -> void:
	var skew := 8.0
	var pts := PackedVector2Array([r.position + Vector2(skew, 0), Vector2(r.end.x, r.position.y), r.end - Vector2(skew, 0), Vector2(r.position.x, r.end.y)])
	ci.draw_colored_polygon(pts, ACCENT if on else Color(0.09, 0.095, 0.1, 0.95))
	var col := Color(0.08, 0.09, 0.05) if on else TEXT
	text(ci, F_HEAD, r.position + Vector2(14, r.size.y * 0.5 + 9), label.to_upper(), 24, col)
	if count != "":
		text(ci, F_BOLD, r.position + Vector2(0, r.size.y * 0.5 + 8), count, 22, col, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 16)

## A key cap and its action, e.g. [E] TAKE ALL. Returns the width used.
static func keyhint(ci: CanvasItem, pos: Vector2, key: String, action: String, right_align := false) -> float:
	var kw := maxf(26.0, text_w(F_BOLD, key, 15) + 14.0)
	var aw := text_w(F_BOLD, action.to_upper(), 17)
	var total := kw + 8.0 + aw
	var x := pos.x - total if right_align else pos.x
	var kr := Rect2(x, pos.y - 13, kw, 24)
	ci.draw_rect(kr, Color(0.07, 0.075, 0.08))
	ci.draw_rect(kr, Color(1, 1, 1, 0.25), false, 1.0)
	text(ci, F_BOLD, Vector2(x, pos.y + 5), key, 15, TEXT, HORIZONTAL_ALIGNMENT_CENTER, kw)
	text(ci, F_BOLD, Vector2(x + kw + 8, pos.y + 6), action.to_upper(), 17, Color(1, 1, 1, 0.85))
	return total

static func empty_cell(ci: CanvasItem, r: Rect2, crossed := false) -> void:
	ci.draw_rect(r, CELL_EMPTY)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Color(0, 0, 0, 0.18))
	if crossed:
		var c := r.get_center()
		var s := minf(r.size.x, r.size.y) * 0.18
		ci.draw_line(c - Vector2(s, s), c + Vector2(s, s), Color(1, 1, 1, 0.35), 2.0)
		ci.draw_line(c + Vector2(-s, s), c + Vector2(s, -s), Color(1, 1, 1, 0.35), 2.0)

## An item tile: rarity background, rendered icon, value, count or wear, hot and lock marks.
static func tile(ci: CanvasItem, r: Rect2, it: Dictionary, alpha := 1.0, show_value := true) -> void:
	var rc: Color = RARITY[rarity(it)]
	var top := rc.lightened(0.12)
	var bot := rc.darkened(0.35)
	top.a = alpha * 0.97
	bot.a = alpha * 0.97
	gradient_rect(ci, r, top, bot)
	var tex := icon(it.id)
	if tex != null:
		var pad := r.size * 0.1
		var area := Rect2(r.position + pad, r.size - pad * 2.0 - Vector2(0, 10 if show_value else 0))
		var ts := tex.get_size()
		if it.get("rot", false):
			ts = Vector2(ts.y, ts.x)
		var k := minf(area.size.x / ts.x, area.size.y / ts.y)
		var dsz := ts * k
		var c := area.get_center()
		if it.get("rot", false):
			ci.draw_set_transform(c, PI * 0.5, Vector2.ONE)
			ci.draw_texture_rect(tex, Rect2(-Vector2(dsz.y, dsz.x) * 0.5, Vector2(dsz.y, dsz.x)), false, Color(1, 1, 1, alpha))
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			ci.draw_texture_rect(tex, Rect2(c - dsz * 0.5, dsz), false, Color(1, 1, 1, alpha))
	var white := Color(1, 1, 1, alpha)
	var d: Dictionary = Items.def(it)
	if it.has("count"):
		text(ci, F_BOLD, r.position + Vector2(0, r.size.y - 6), str(it.count), 18, white, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 6, 4)
	elif it.has("ammo"):
		text(ci, F_BOLD, r.position + Vector2(0, r.size.y - 6), "%d" % it.ammo, 18, white, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 6, 4)
	elif show_value and d.cat in ["cash", "loot"]:
		text(ci, F_BOLD, r.position + Vector2(0, r.size.y - 5), Items.money(Items.value(it)), 16, white, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 4)
	var wear := -1.0
	if it.has("uses"):
		wear = float(it.uses) / float(d.uses)
	elif d.has("armor") and it.has("dur"):
		wear = float(it.dur) / float(d.armor)
	if wear >= 0.0:
		var br := Rect2(r.position + Vector2(6, r.size.y - 7), Vector2((r.size.x - 12), 3))
		ci.draw_rect(br, Color(0, 0, 0, 0.5 * alpha))
		ci.draw_rect(Rect2(br.position, Vector2(br.size.x * wear, 3)), Color(0.55, 0.8, 1.0, alpha))
	if it.get("hot", false):
		var p := r.position + Vector2(5, 5)
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(5, 0), p + Vector2(10, 7), p + Vector2(8, 13), p + Vector2(2, 13), p + Vector2(0, 7)]), Color(1, 0.38, 0.15, alpha))
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(5, 5), p + Vector2(7, 9), p + Vector2(6, 12), p + Vector2(4, 12), p + Vector2(3, 9)]), Color(1, 0.85, 0.3, alpha))
	if it.get("locked", false):
		var lp := r.position + Vector2(r.size.x - 17, 6)
		ci.draw_arc(lp + Vector2(5.5, 5), 3.8, PI, TAU, 10, Color(1, 0.9, 0.45, alpha), 2.0)
		ci.draw_rect(Rect2(lp + Vector2(0, 5), Vector2(11, 8)), Color(1, 0.9, 0.45, alpha))
