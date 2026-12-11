extends Node3D
## A cartoon humanoid built from primitives, facing -Z, with walk, aim, phone and hands-up
## poses. Its look (frame, skin, face, hair, facial hair, clothes, hat, glasses) comes from a
## look dictionary, so the player's character creator, townspeople and cops all use it.

const SKINS := ["#f7dcc8", "#ecc3a4", "#dba37f", "#c48862", "#a66d48", "#835234", "#613c27", "#3f281b"]
const HAIR_COLORS := ["#17120f", "#3b2619", "#6a4024", "#9a5a2c", "#c4682d", "#d9b36a", "#efe2b8", "#8f8f8f", "#ececec", "#2f6fd8", "#e0559b", "#3fbf6a"]
const CLOTH := ["#1c1d20", "#e8e6df", "#8c1f1f", "#d0462e", "#e8a23a", "#e8d23a", "#3c7a3a", "#1f6f6a", "#2a4f9a", "#5b3a8c", "#c0587e", "#7a5a3c", "#4a4f57", "#a7aeb6"]
const FRAMES := [["broad", "Broad"], ["slim", "Slim"]]
const HAIRS := [["bald", "Bald"], ["buzz", "Buzz cut"], ["crew", "Crew cut"], ["slick", "Slick back"], ["side", "Side part"],
	["mohawk", "Mohawk"], ["curly", "Curly top"], ["afro", "Afro"], ["bob", "Bob"], ["long", "Long"], ["ponytail", "Ponytail"],
	["bun", "Top bun"], ["dreads", "Dreads"]]
const BEARDS := [["none", "Clean"], ["stubble", "Stubble"], ["mustache", "Mustache"], ["handlebar", "Handlebar"],
	["goatee", "Goatee"], ["horseshoe", "Horseshoe"], ["full", "Full beard"]]
const TOPS := [["tee", "T-shirt"], ["hoodie", "Hoodie"], ["track", "Track jacket"], ["leather", "Leather jacket"], ["tank", "Tank top"], ["shirt", "Button shirt"]]
const BOTTOMS := [["jeans", "Jeans"], ["sweats", "Sweatpants"], ["cargo", "Cargo pants"], ["shorts", "Shorts"]]
const SHOES := [["sneakers", "Sneakers"], ["hightops", "High-tops"], ["boots", "Boots"]]
const HATS := [["none", "None"], ["cap", "Cap"], ["cap_back", "Cap, backwards"], ["beanie", "Beanie"], ["bucket", "Bucket hat"], ["bandana", "Bandana"]]
const GLASSES := [["none", "None"], ["shades", "Shades"], ["round", "Round"], ["aviators", "Aviators"]]
## Faces: eye size and spacing, brow tilt and height, nose size and length, mouth width and
## tilt, and the head's width and height.
const FACES := [
	{"eye": 1.0, "gap": 0.062, "tilt": 0.0, "browy": 0.0, "nose": 0.026, "nlen": 1.0, "mw": 0.06, "mt": 0.0, "hx": 1.0, "hy": 1.0},
	{"eye": 1.15, "gap": 0.066, "tilt": -0.12, "browy": 0.01, "nose": 0.022, "nlen": 0.9, "mw": 0.05, "mt": 0.0, "hx": 0.96, "hy": 1.04},
	{"eye": 0.9, "gap": 0.058, "tilt": 0.3, "browy": -0.008, "nose": 0.03, "nlen": 1.3, "mw": 0.07, "mt": -0.08, "hx": 1.06, "hy": 0.96},
	{"eye": 1.0, "gap": 0.07, "tilt": 0.15, "browy": 0.0, "nose": 0.034, "nlen": 1.0, "mw": 0.075, "mt": 0.12, "hx": 1.08, "hy": 1.0},
	{"eye": 1.25, "gap": 0.06, "tilt": -0.25, "browy": 0.014, "nose": 0.02, "nlen": 0.8, "mw": 0.045, "mt": 0.0, "hx": 0.94, "hy": 1.06},
	{"eye": 0.85, "gap": 0.064, "tilt": 0.42, "browy": -0.012, "nose": 0.028, "nlen": 1.5, "mw": 0.065, "mt": -0.15, "hx": 1.02, "hy": 0.98},
]
const DEFAULT_LOOK := {"frame": "broad", "skin": 2, "face": 0, "hair": "crew", "hair_c": 1, "beard": "none",
	"top": "hoodie", "top_c": 12, "bottom": "jeans", "bottom_c": 8, "shoes": "sneakers", "shoes_c": 1,
	"hat": "none", "hat_c": 0, "glasses": "none", "name": ""}

var look := {}
var legs: Array = []
var arms: Array = []
var head: MeshInstance3D
var head_root: Node3D
var extras: Node3D          # face, hair, beard, hat, glasses: hidden under the ski mask
var mask_node: MeshInstance3D
var bag_node: MeshInstance3D
var gun_node: MeshInstance3D
var phone_node: MeshInstance3D
var vest_node: MeshInstance3D
var phase := 0.0
var pose := "idle"
var _bag := ""

static var _mats := {}

static func mat(c: Color, rough := 0.85) -> StandardMaterial3D:
	var key := "%s/%.2f" % [c.to_html(true), rough]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		if c.a < 0.99:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mats[key] = m
	return _mats[key]

## A whole random look, for townspeople or the creator's dice button.
static func random_look(rng: RandomNumberGenerator) -> Dictionary:
	var lk := DEFAULT_LOOK.duplicate()
	lk.frame = FRAMES[rng.randi() % FRAMES.size()][0]
	lk.skin = rng.randi() % SKINS.size()
	lk.face = rng.randi() % FACES.size()
	lk.hair = HAIRS[rng.randi() % HAIRS.size()][0]
	lk.hair_c = rng.randi() % 9 if rng.randf() < 0.9 else rng.randi() % HAIR_COLORS.size()
	lk.beard = BEARDS[rng.randi() % BEARDS.size()][0] if rng.randf() < (0.55 if lk.frame == "broad" else 0.12) else "none"
	lk.top = TOPS[rng.randi() % TOPS.size()][0]
	lk.top_c = rng.randi() % CLOTH.size()
	lk.bottom = BOTTOMS[rng.randi() % BOTTOMS.size()][0]
	lk.bottom_c = [0, 8, 11, 12, 13, 6].pick_random() if rng.randf() < 0.7 else rng.randi() % CLOTH.size()
	lk.shoes = SHOES[rng.randi() % SHOES.size()][0]
	lk.shoes_c = rng.randi() % CLOTH.size()
	lk.hat = HATS[rng.randi() % HATS.size()][0] if rng.randf() < 0.35 else "none"
	lk.hat_c = rng.randi() % CLOTH.size()
	lk.glasses = GLASSES[rng.randi() % GLASSES.size()][0] if rng.randf() < 0.2 else "none"
	return lk

## A look with every key present and every value one that exists.
static func clean_look(lk: Dictionary) -> Dictionary:
	var out := DEFAULT_LOOK.duplicate()
	for k in lk:
		if out.has(k):
			out[k] = lk[k]
	var lists := {"frame": FRAMES, "hair": HAIRS, "beard": BEARDS, "top": TOPS, "bottom": BOTTOMS, "shoes": SHOES, "hat": HATS, "glasses": GLASSES}
	for k in lists:
		if not lists[k].any(func(o): return o[0] == String(out[k])):
			out[k] = DEFAULT_LOOK[k]
	for k in ["skin", "face", "hair_c", "top_c", "bottom_c", "shoes_c", "hat_c"]:
		var n: int = [SKINS, FACES, HAIR_COLORS, CLOTH, CLOTH, CLOTH, CLOTH][["skin", "face", "hair_c", "top_c", "bottom_c", "shoes_c", "hat_c"].find(k)].size()
		out[k] = clampi(int(out[k]), 0, n - 1)
	out.name = String(out.name)
	return out

## The old call: a plain shirt, pants and skin (and a uniform cap for cops). Faces and hair
## are picked at random so a crowd doesn't look like clones.
func setup(shirt: Color, pants: Color, skin: Color, hat := Color(0, 0, 0, 0)) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = get_instance_id()
	var lk := random_look(rng)
	lk.top = "shirt" if hat.a > 0.0 else ["tee", "hoodie", "shirt", "track"][rng.randi() % 4]
	lk.top_c = shirt
	lk.bottom = "jeans" if hat.a <= 0.0 else "cargo"
	lk.bottom_c = pants
	lk.skin = skin
	lk.hat = "cap" if hat.a > 0.0 else lk.hat
	lk.hat_c = hat if hat.a > 0.0 else lk.hat_c
	if hat.a > 0.0:
		lk.glasses = "none"
	setup_look(lk)

func _col(v, palette: Array) -> Color:
	if v is Color:
		return v
	return Color(palette[clampi(int(v), 0, palette.size() - 1)])

## Build (or rebuild) the body from a look.
func setup_look(lk: Dictionary) -> void:
	var keep_mask := mask_node != null and mask_node.visible
	for c in get_children():
		remove_child(c)
		c.queue_free()
	legs.clear()
	arms.clear()
	look = DEFAULT_LOOK.duplicate()
	look.merge(lk, true)
	var skin := _col(look.skin, SKINS)
	var hair_c := _col(look.hair_c, HAIR_COLORS)
	var top_c := _col(look.top_c, CLOTH)
	var bot_c := _col(look.bottom_c, CLOTH)
	var shoe_c := _col(look.shoes_c, CLOTH)
	var slim: bool = look.frame == "slim"
	var top: String = look.top
	var long_sleeves := top in ["hoodie", "track", "leather", "shirt"]
	# legs
	var hip := 0.115 if slim else 0.11
	for sx in [-hip, hip]:
		var p := Node3D.new()
		p.position = Vector3(sx, 0.92, 0)
		add_child(p)
		if look.bottom == "shorts":
			_cap_mesh(0.105, 0.46, bot_c, p, Vector3(0, -0.2, 0))
			_cap_mesh(0.075, 0.46, skin, p, Vector3(0, -0.6, 0))
		else:
			_cap_mesh(0.1 if look.bottom != "sweats" else 0.108, 0.88, bot_c, p, Vector3(0, -0.43, 0))
			if look.bottom == "sweats":
				_cyl(0.085, 0.085, 0.06, bot_c.darkened(0.25), p, Vector3(0, -0.8, 0))
			if look.bottom == "cargo":
				_box(Vector3(0.05, 0.14, 0.12), bot_c.darkened(0.15), p, Vector3(signf(sx) * 0.1, -0.33, 0))
			if look.bottom == "jeans":
				_box(Vector3(0.2, 0.012, 0.21), bot_c.darkened(0.3), p, Vector3(0, -0.02, 0))
		_shoe(String(look.shoes), shoe_c, p)
		legs.append(p)
	# torso
	var tw := 1.12 if slim else 1.32
	var torso := _cap_mesh(0.2, 0.7, top_c, self, Vector3(0, 1.25, 0))
	torso.scale = Vector3(tw, 1.0, 0.72)
	if slim:
		_cap_mesh(0.2, 0.3, bot_c, self, Vector3(0, 0.98, 0)).scale = Vector3(1.18, 1.0, 0.74)
	else:
		_cyl(0.205 * 1.25, 0.2 * 1.25, 0.08, bot_c.darkened(0.15), self, Vector3(0, 0.96, 0)).scale = Vector3(1.0, 1.0, 0.68)
	_top_details(top, top_c, skin, tw)
	_cyl(0.062, 0.066, 0.14, skin, self, Vector3(0, 1.6, 0))
	# arms
	var sh := 0.27 if slim else 0.32
	for sx in [-sh, sh]:
		var p := Node3D.new()
		p.position = Vector3(sx, 1.53, 0)
		add_child(p)
		var sleeve := top_c if top != "tank" else skin
		_cap_mesh(0.072, 0.36, sleeve, p, Vector3(0, -0.15, 0))
		_cap_mesh(0.064, 0.34, top_c if long_sleeves else skin, p, Vector3(0, -0.43, 0))
		if top == "track":
			_box(Vector3(0.012, 0.62, 0.03), Color("efefef"), p, Vector3(signf(sx) * 0.07, -0.3, 0))
		if long_sleeves:
			_cyl(0.068, 0.068, 0.05, top_c.darkened(0.2), p, Vector3(0, -0.58, 0))
		var hand := _sphere(0.074, skin, p, Vector3(0, -0.66, 0))
		hand.scale = Vector3(0.9, 1.0, 1.05)
		arms.append(p)
	# head
	head_root = Node3D.new()
	head_root.position = Vector3(0, 1.79, 0)
	add_child(head_root)
	var f: Dictionary = FACES[clampi(int(look.face), 0, FACES.size() - 1)]
	head = _sphere(0.17, skin, head_root, Vector3.ZERO)
	head.scale = Vector3(f.hx, f.hy, 1.0)
	for sx in [-1.0, 1.0]:
		_sphere(0.036, skin, head_root, Vector3(sx * 0.165 * f.hx, 0.0, 0.01)).scale = Vector3(0.5, 1.0, 0.8)
	extras = Node3D.new()
	head_root.add_child(extras)
	_face(f, skin, hair_c)
	_hair(String(look.hair), hair_c, String(look.hat) != "none")
	_beard(String(look.beard), hair_c, f)
	_hat(String(look.hat), _col(look.hat_c, CLOTH))
	_glasses(String(look.glasses))
	# the ski mask, worn on jobs
	mask_node = MeshInstance3D.new()
	var mm := SphereMesh.new()
	mm.radius = 0.19
	mm.height = 0.4
	mm.material = mat(Color(0.07, 0.07, 0.08))
	mask_node.mesh = mm
	mask_node.position = head_root.position
	mask_node.visible = keep_mask
	add_child(mask_node)
	_box(Vector3(0.21, 0.045, 0.02), Color(0.85, 0.75, 0.62), mask_node, Vector3(0, 0.03, -0.18))
	vest_node = _box(Vector3(0.6, 0.5, 0.36), Color(0.16, 0.17, 0.16), self, Vector3(0, 1.3, 0))
	vest_node.visible = false
	bag_node = _box(Vector3(0.5, 0.36, 0.3), Color(0.12, 0.13, 0.12), self, Vector3(0, 1.22, 0.3))
	set_bag(_bag)
	gun_node = _box(Vector3(0.05, 0.11, 0.24), Color(0.08, 0.08, 0.09), arms[1], Vector3(0, -0.72, -0.08))
	gun_node.visible = false
	phone_node = _box(Vector3(0.07, 0.14, 0.02), Color(0.05, 0.05, 0.06), arms[1], Vector3(0, -0.7, -0.07))
	phone_node.visible = false

# ---- parts --------------------------------------------------------------------------

func _box(size: Vector3, c: Color, parent: Node3D, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat(c)
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _sphere(r: float, c: Color, parent: Node3D, pos: Vector3, rough := 0.85) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 16
	sm.rings = 8
	sm.material = mat(c, rough)
	mi.mesh = sm
	mi.position = pos
	parent.add_child(mi)
	return mi

## A dome: the top half of a sphere, its rim at pos, tilted back by tilt so the front edge
## clears the brows. Hair, hats and (flipped) beards are made of these.
func _dome(r: float, c: Color, parent: Node3D, pos: Vector3, tilt: float, sc := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r
	sm.is_hemisphere = true
	sm.radial_segments = 20
	sm.rings = 6
	sm.material = mat(c)
	mi.mesh = sm
	mi.position = pos
	mi.rotation.x = tilt
	mi.scale = sc
	parent.add_child(mi)
	return mi

func _cap_mesh(r: float, h: float, c: Color, parent: Node3D, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = maxf(h, r * 2.0)
	cm.radial_segments = 12
	cm.rings = 4
	cm.material = mat(c)
	mi.mesh = cm
	mi.position = pos
	parent.add_child(mi)
	return mi

func _cyl(top: float, bottom: float, h: float, c: Color, parent: Node3D, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = h
	cm.radial_segments = 16
	cm.material = mat(c)
	mi.mesh = cm
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _shoe(kind: String, c: Color, leg: Node3D) -> void:
	match kind:
		"boots":
			_box(Vector3(0.19, 0.2, 0.29), Color("3a2a1e"), leg, Vector3(0, -0.8, -0.04))
			_box(Vector3(0.2, 0.05, 0.3), Color("1a1410"), leg, Vector3(0, -0.9, -0.045))
		"hightops":
			_box(Vector3(0.18, 0.17, 0.29), c, leg, Vector3(0, -0.81, -0.045))
			_box(Vector3(0.19, 0.045, 0.31), Color("f2f2ee"), leg, Vector3(0, -0.9, -0.05))
			_box(Vector3(0.185, 0.02, 0.04), Color("f2f2ee"), leg, Vector3(0, -0.74, 0.0))
		_:
			_box(Vector3(0.18, 0.1, 0.3), c, leg, Vector3(0, -0.84, -0.05))
			_box(Vector3(0.19, 0.045, 0.31), Color("f2f2ee"), leg, Vector3(0, -0.9, -0.05))
			_box(Vector3(0.1, 0.012, 0.1), Color("f2f2ee"), leg, Vector3(0, -0.785, -0.12))

func _top_details(top: String, c: Color, skin: Color, tw: float) -> void:
	var fz := -0.145
	match top:
		"hoodie":
			_sphere(0.16, c.darkened(0.12), self, Vector3(0, 1.55, 0.1)).scale = Vector3(1.5, 0.75, 0.9)
			_box(Vector3(0.28, 0.12, 0.02), c.darkened(0.12), self, Vector3(0, 1.08, fz + 0.005))
			for sx in [-0.04, 0.04]:
				_box(Vector3(0.012, 0.16, 0.012), Color("f0f0ea"), self, Vector3(sx, 1.42, fz - 0.005))
		"track":
			_box(Vector3(0.016, 0.6, 0.012), Color("f0f0ea"), self, Vector3(0, 1.25, fz - 0.004))
			_box(Vector3(0.2, 0.06, 0.2), c, self, Vector3(0, 1.58, -0.005))
		"leather":
			for sx in [-1.0, 1.0]:
				_box(Vector3(0.1, 0.14, 0.03), c.darkened(0.2), self, Vector3(sx * 0.08, 1.52, fz + 0.01), Vector3(0, 0, sx * 0.35))
			_box(Vector3(0.012, 0.58, 0.012), Color("9aa0a6"), self, Vector3(0.03, 1.24, fz - 0.004))
		"tank":
			for sx in [-1.0, 1.0]:
				_box(Vector3(0.06, 0.04, 0.2), c, self, Vector3(sx * 0.17 * tw / 1.32, 1.56, 0))
		"shirt":
			for sx in [-1.0, 1.0]:
				_box(Vector3(0.09, 0.06, 0.03), c.lightened(0.25), self, Vector3(sx * 0.06, 1.55, fz + 0.03), Vector3(0, 0, sx * 0.5))
			for i in 4:
				_sphere(0.009, c.lightened(0.4), self, Vector3(0, 1.45 - i * 0.12, fz - 0.002))
		"tee":
			_cyl(0.07, 0.075, 0.03, c.darkened(0.2), self, Vector3(0, 1.585, 0))

func _face(f: Dictionary, skin: Color, hair_c: Color) -> void:
	var e: float = f.eye
	var gap: float = f.gap * f.hx
	for s in [-1.0, 1.0]:
		var w := _sphere(0.034 * e, Color("fbfbf8"), extras, Vector3(s * gap, 0.025, -0.142), 0.4)
		w.scale = Vector3(1.0, 1.15, 0.55)
		_sphere(0.017 * e, Color("1b1b1d"), extras, Vector3(s * gap, 0.02, -0.16), 0.3)
		_sphere(0.006 * e, Color.WHITE, extras, Vector3(s * gap + 0.006, 0.03, -0.17), 0.2)
		_box(Vector3(0.072, 0.017, 0.022), hair_c.darkened(0.25), extras, Vector3(s * gap, 0.074 + f.browy, -0.152), Vector3(0, 0, -s * f.tilt))
	var n := _sphere(f.nose, skin.darkened(0.08), extras, Vector3(0, -0.02, -0.168))
	n.scale = Vector3(1.0, f.nlen, 1.0)
	var mz := -0.178 if look.beard == "full" else -0.158
	_box(Vector3(f.mw, 0.013, 0.012), Color("6b2f2a"), extras, Vector3(0, -0.078, mz), Vector3(0, 0, f.mt))

func _hair(style: String, c: Color, hatted: bool) -> void:
	var top := not hatted   # most of the top of a hairstyle sits under a hat
	match style:
		"buzz":
			if top:
				_dome(0.174, c.lerp(Color("2a221d"), 0.15), extras, Vector3(0, 0.01, 0), 0.42)
		"crew":
			if top:
				_dome(0.182, c, extras, Vector3(0, 0.01, 0), 0.42)
				_sphere(0.075, c, extras, Vector3(0, 0.15, -0.09)).scale = Vector3(1.5, 0.55, 1.0)
		"slick":
			if top:
				_dome(0.183, c, extras, Vector3(0, 0.0, 0.015), 0.5, Vector3(1.0, 0.92, 1.12))
			_cap_mesh(0.05, 0.3, c, extras, Vector3(0, 0.02, 0.15)).rotation.z = PI * 0.5
		"side":
			if top:
				_dome(0.185, c, extras, Vector3(0, 0.01, 0), 0.45)
				_sphere(0.09, c, extras, Vector3(0.06, 0.15, -0.05)).scale = Vector3(1.4, 0.6, 1.3)
		"mohawk":
			_dome(0.172, c.darkened(0.35), extras, Vector3(0, 0.01, 0), 0.42)
			if top:
				_box(Vector3(0.05, 0.14, 0.34), c, extras, Vector3(0, 0.19, 0.0), Vector3(0.15, 0, 0))
		"curly":
			if top:
				_dome(0.178, c, extras, Vector3(0, 0.01, 0), 0.42)
				for i in 9:
					var a := i * TAU / 9.0
					var rr := 0.1 if i % 2 == 0 else 0.06
					_sphere(0.06, c, extras, Vector3(cos(a) * rr, 0.16 - rr * 0.25, sin(a) * rr + 0.01))
		"afro":
			if top:
				_dome(0.25, c, extras, Vector3(0, 0.03, 0.04), 0.5, Vector3(1.06, 1.0, 1.0))
		"bob":
			if top:
				_dome(0.185, c, extras, Vector3(0, 0.01, 0), 0.42)
			for s in [-1.0, 1.0]:
				_box(Vector3(0.05, 0.2, 0.24), c, extras, Vector3(s * 0.168, -0.04, 0.02))
			_box(Vector3(0.32, 0.2, 0.06), c, extras, Vector3(0, -0.04, 0.155))
		"long":
			if top:
				_dome(0.185, c, extras, Vector3(0, 0.01, 0), 0.42)
			_box(Vector3(0.32, 0.44, 0.07), c, extras, Vector3(0, -0.14, 0.15))
			for s in [-1.0, 1.0]:
				_box(Vector3(0.05, 0.38, 0.1), c, extras, Vector3(s * 0.168, -0.12, 0.0))
		"ponytail":
			if top:
				_dome(0.182, c, extras, Vector3(0, 0.01, 0), 0.45)
			_sphere(0.035, c.darkened(0.3), extras, Vector3(0, 0.03, 0.18))
			_cap_mesh(0.05, 0.3, c, extras, Vector3(0, -0.12, 0.22)).rotation.x = 0.3
		"bun":
			if top:
				_dome(0.182, c, extras, Vector3(0, 0.01, 0), 0.42)
				_sphere(0.085, c, extras, Vector3(0, 0.2, 0.07))
		"dreads":
			if top:
				_dome(0.182, c, extras, Vector3(0, 0.01, 0), 0.42)
			for i in 11:
				var a := lerpf(-1.9, 1.9, i / 10.0)
				var d := _cap_mesh(0.026, 0.32, c, extras, Vector3(sin(a) * 0.165, -0.1, cos(a) * 0.15))
				d.rotation = Vector3(cos(a) * 0.15, 0, -sin(a) * 0.15)

func _beard(style: String, c: Color, f: Dictionary) -> void:
	if style == "none":
		return
	match style:
		"stubble":
			var s := c
			s.a = 0.4
			_dome(0.176, s, extras, Vector3(0, -0.035, -0.035), PI, Vector3(1.0, 0.95, 0.72))
			return
		"full":
			_dome(0.181 * f.hx, c, extras, Vector3(0, -0.035, -0.03), PI, Vector3(1.02, 1.15, 0.78))
	# a mustache under every beard but stubble
	_box(Vector3(0.1, 0.026, 0.032), c, extras, Vector3(0, -0.052, -0.168))
	for s in [-1.0, 1.0]:
		_box(Vector3(0.032, 0.024, 0.026), c, extras, Vector3(s * 0.055, -0.062, -0.161), Vector3(0, 0, s * 0.6))
	match style:
		"handlebar":
			for s in [-1.0, 1.0]:
				_cap_mesh(0.011, 0.06, c, extras, Vector3(s * 0.078, -0.045, -0.156)).rotation.z = -s * 0.9
		"goatee":
			_sphere(0.04, c, extras, Vector3(0, -0.135, -0.135)).scale = Vector3(1.0, 1.4, 0.8)
		"horseshoe":
			for s in [-1.0, 1.0]:
				_box(Vector3(0.022, 0.09, 0.026), c, extras, Vector3(s * 0.056, -0.105, -0.152))

func _hat(style: String, c: Color) -> void:
	match style:
		"cap", "cap_back":
			_dome(0.19, c, extras, Vector3(0, 0.02, 0), 0.3)
			_sphere(0.016, c.darkened(0.2), extras, Vector3(0, 0.205, 0.05))
			var back := style == "cap_back"
			_box(Vector3(0.21, 0.018, 0.15), c.darkened(0.15), extras, Vector3(0, 0.08 if not back else 0.1, -0.2 if not back else 0.21), Vector3(-0.12 if not back else 0.12, 0, 0))
		"beanie":
			_dome(0.19, c, extras, Vector3(0, 0.03, 0), 0.35, Vector3(1.0, 1.18, 1.0))
			_cyl(0.192, 0.192, 0.055, c.darkened(0.18), extras, Vector3(0, 0.05, 0.015), Vector3(0.35, 0, 0))
			_sphere(0.04, c.lightened(0.2), extras, Vector3(0, 0.24, 0.07))
		"bucket":
			_cyl(0.15, 0.188, 0.15, c, extras, Vector3(0, 0.15, 0.01), Vector3(0.12, 0, 0))
			_cyl(0.27, 0.27, 0.016, c.darkened(0.12), extras, Vector3(0, 0.078, 0.01), Vector3(0.12, 0, 0))
		"bandana":
			_dome(0.181, c, extras, Vector3(0, 0.02, 0), 0.35)
			_box(Vector3(0.06, 0.05, 0.05), c.darkened(0.15), extras, Vector3(0, 0.0, 0.18))
			for s in [-1.0, 1.0]:
				_box(Vector3(0.035, 0.1, 0.015), c.darkened(0.15), extras, Vector3(s * 0.03, -0.06, 0.2), Vector3(0, 0, s * 0.3))

func _glasses(style: String) -> void:
	var y := 0.028
	var z := -0.176
	match style:
		"shades":
			for s in [-1.0, 1.0]:
				_box(Vector3(0.075, 0.048, 0.012), Color("101012"), extras, Vector3(s * 0.062, y, z))
			_box(Vector3(0.05, 0.012, 0.01), Color("101012"), extras, Vector3(0, y + 0.012, z))
		"round":
			for s in [-1.0, 1.0]:
				var r := MeshInstance3D.new()
				var tm := TorusMesh.new()
				tm.inner_radius = 0.028
				tm.outer_radius = 0.035
				tm.material = mat(Color("2a2420"))
				r.mesh = tm
				r.position = Vector3(s * 0.062, y, z)
				r.rotation.x = PI * 0.5
				extras.add_child(r)
				var lens := Color("cfe6f2")
				lens.a = 0.35
				_cyl(0.029, 0.029, 0.004, lens, extras, Vector3(s * 0.062, y, z), Vector3(PI * 0.5, 0, 0))
			_box(Vector3(0.05, 0.008, 0.008), Color("2a2420"), extras, Vector3(0, y + 0.01, z))
		"aviators":
			for s in [-1.0, 1.0]:
				_box(Vector3(0.078, 0.058, 0.01), Color("3b2a1a"), extras, Vector3(s * 0.064, y - 0.004, z), Vector3(0, 0, s * 0.14))
			_box(Vector3(0.18, 0.01, 0.012), Color("c9a24a"), extras, Vector3(0, y + 0.03, z - 0.002))
	if style != "none":
		for s in [-1.0, 1.0]:
			_box(Vector3(0.01, 0.01, 0.16), Color("101012"), extras, Vector3(s * 0.158, y + 0.01, -0.09))

# ---- pose and props -----------------------------------------------------------------

func set_bag(kind: String) -> void:
	_bag = kind
	if bag_node == null:
		return
	bag_node.visible = kind != ""
	if kind == "duffel_large":
		bag_node.scale = Vector3(1.25, 1.3, 1.15)
	else:
		bag_node.scale = Vector3.ONE

func animate(delta: float, speed: float) -> void:
	if extras != null:
		extras.visible = not mask_node.visible
	phase += delta * clampf(speed, 0.0, 8.0) * 2.4
	var amt := clampf(speed / 5.0, 0.0, 1.0) * 0.75
	var s := sin(phase) * amt
	legs[0].rotation.x = s
	legs[1].rotation.x = -s
	arms[0].rotation = Vector3(-s * 0.8, 0, 0.06)
	arms[1].rotation = Vector3(s * 0.8, 0, -0.06)
	phone_node.visible = pose == "phone"
	match pose:
		"hands_up":
			arms[0].rotation = Vector3(PI * 0.95, 0, -0.2)
			arms[1].rotation = Vector3(PI * 0.95, 0, 0.2)
		"aim":
			arms[1].rotation = Vector3(PI * 0.5, 0, 0)
			arms[0].rotation = Vector3(PI * 0.42, 0, -0.35)
		"draw":
			arms[1].rotation = Vector3(PI * 0.2, 0, 0)
		"phone":
			arms[1].rotation = Vector3(PI * 0.78, 0, 0.55)
		"work":
			arms[0].rotation = Vector3(PI * 0.35 + sin(phase * 3.0) * 0.1, 0, 0)
			arms[1].rotation = Vector3(PI * 0.35 - sin(phase * 3.0) * 0.1, 0, 0)
		"pose":
			# the creator's lineup stance: weight on one leg, a slow breath
			var b := sin(Time.get_ticks_msec() * 0.0018)
			arms[0].rotation = Vector3(0.05, 0, 0.12 + b * 0.02)
			arms[1].rotation = Vector3(0.05, 0, -0.12 - b * 0.02)
			if head_root != null:
				head_root.position.y = 1.79 + b * 0.004
	if pose == "down":
		rotation.x = lerpf(rotation.x, -PI * 0.5, minf(1.0, delta * 6.0))
		position.y = lerpf(position.y, 0.15, minf(1.0, delta * 6.0))
