extends Control
## North-up minimap: streets, buildings, your garage and car, the buyers, the police
## (squares are cruisers) and,
## while you're wanted, the circle they're searching.
const S = preload("res://ui/style.gd")

const K := 1.55   # pixels per metre

var world

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_d: float) -> void:
	queue_redraw()

func _m(p: Vector3, c: Vector3) -> Vector2:
	return size * 0.5 + Vector2(p.x - c.x, p.z - c.z) * K

func _draw() -> void:
	if world == null or world.player == null:
		return
	var c: Vector3 = world.player.global_position
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.22, 0.27, 0.21, 0.92))
	for r in world.ROADS + [world.HIGHWAY, world.RIDGE_RD]:
		var rc: Vector3 = r[0]
		var rs: Vector2 = r[1]
		var a := _m(rc - Vector3(rs.x * 0.5, 0, rs.y * 0.5), c)
		draw_rect(Rect2(a, Vector2(rs.x, rs.y) * K), Color(0.5, 0.46, 0.38) if r == world.RIDGE_RD else Color(0.36, 0.37, 0.38))
	for pl in world.PLOTS:
		var pr: Rect2 = pl.rect
		var a := _m(Vector3(pr.position.x, 0, pr.position.y), c)
		draw_rect(Rect2(a, pr.size * K), Color(0.8, 0.75, 0.5, 0.5) if pl.has("price") else Color(1, 1, 1, 0.22), false, 1.0)
	for b in world.buildings:
		var pts := PackedVector2Array()
		for l in [Vector3(b.cx - b.half_w, 0, 0), Vector3(b.cx + b.half_w, 0, 0), Vector3(b.cx + b.half_w, 0, -b.depth), Vector3(b.cx - b.half_w, 0, -b.depth)]:
			pts.append(_m(b.to_global(l), c))
		var col: Color = {"house": Color(0.6, 0.57, 0.52), "store": Color(0.35, 0.6, 0.42), "jeweler": Color(0.75, 0.62, 0.3), "police": Color(0.3, 0.45, 0.8), "safehouse": S.ACCENT,
			"motel": Color(0.82, 0.6, 0.42), "apartments": Color(0.72, 0.45, 0.38), "office": Color(0.55, 0.65, 0.5), "county": Color(0.62, 0.55, 0.45)}.get(b.kind, Color.GRAY)
		draw_colored_polygon(pts, col)
	if Game.heat > 0:
		var lk := _m(Game.last_known, c)
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 200.0)
		draw_circle(lk, 16.0 * K, Color(1, 0.2, 0.15, 0.14 + 0.08 * pulse))
		draw_arc(lk, 16.0 * K, 0, TAU, 40, Color(1, 0.3, 0.2, 0.6), 1.5)
	var font: Font = S.F_BOLD
	if world.safehouse != null:
		var h := _m(world.safehouse.global_position + world.safehouse.global_basis.z * -3.5, c)
		draw_circle(h, 9, Color(0.07, 0.08, 0.06))
		draw_circle(h, 7.5, S.ACCENT)
		draw_string(font, h + Vector2(-5, 5), "H", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.07, 0.08, 0.05))
	for id in world.home_doors:
		if Game.has_home(id):
			var hp := _m(world.home_doors[id].global_position, c)
			draw_circle(hp, 9, Color(0.07, 0.08, 0.06))
			draw_circle(hp, 7.5, Color(0.95, 0.8, 0.45))
			draw_string(font, hp + Vector2(-5, 5), "R", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.07, 0.08, 0.05))
	for n in get_tree().get_nodes_in_group("interact"):
		if n.kind == "buyer":
			var f := _m(n.global_position, c)
			draw_circle(f, 9, Color(0.07, 0.08, 0.06))
			draw_circle(f, 7.5, Color(0.3, 0.75, 0.4))
			draw_string(font, f + Vector2(-4, 5), "$", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.05, 0.1, 0.05))
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.25
	if world.my_car != null and is_instance_valid(world.my_car) and world.player.vehicle != world.my_car:
		var mc := _m(world.my_car.global_position, c)
		draw_circle(mc, 9, Color(0.07, 0.08, 0.06))
		draw_circle(mc, 7.5, Color(0.45, 0.78, 0.82))
		draw_string(font, mc + Vector2(-5, 5), "C", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.05, 0.08, 0.1))
	var tgt = world.contract_target
	if tgt != null and is_instance_valid(tgt) and world.player.vehicle != tgt:
		var tp := _m(tgt.global_position, c)
		draw_circle(tp, 9, Color(0.07, 0.08, 0.06))
		draw_circle(tp, 7.5, Color(1.0, 0.62, 0.2))
		draw_string(font, tp + Vector2(-4, 5), "$", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.12, 0.06, 0.02))
	for c2 in world.chop:
		var gb = world.chop[c2].b
		if is_instance_valid(gb):
			var gp := _m(world.chop[c2].bay, c)
			draw_rect(Rect2(gp - Vector2(7, 7), Vector2(14, 14)), Color(0.07, 0.08, 0.06))
			draw_rect(Rect2(gp - Vector2(5.5, 5.5), Vector2(11, 11)), Color(1.0, 0.62, 0.2))
	for cr in world.police.cruisers:
		if is_instance_valid(cr):
			var cp := _m(cr.global_position, c)
			draw_rect(Rect2(cp - Vector2(5, 5), Vector2(10, 10)), Color(1, 0.25, 0.2) if blink else Color(0.3, 0.5, 1))
	for cop in world.police.cops:
		if is_instance_valid(cop) and cop.state != "dead":
			draw_circle(_m(cop.global_position, c), 4.0, Color(1, 0.25, 0.2) if blink else Color(0.3, 0.5, 1))
	var yaw: float = world.player.yaw.rotation.y
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(-fwd.y, fwd.x)
	var o := size * 0.5
	draw_colored_polygon(PackedVector2Array([o + fwd * 9, o - fwd * 6 + side * 6, o - fwd * 3, o - fwd * 6 - side * 6]), Color.WHITE)
	var edge := Color(1, 0.3, 0.2, 0.9) if Game.heat > 0 else Color(1, 1, 1, 0.18)
	draw_rect(Rect2(Vector2.ZERO, size), edge, false, 2.0)
