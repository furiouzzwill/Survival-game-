extends SceneTree
## Contact sheets of every character option, for checking the body parts by eye.
##   xvfb-run -a godot --path . --rendering-method gl_compatibility -s res://tools/look_preview.gd -- <out_dir>
const Body = preload("res://scripts/body.gd")
var out := "/tmp/cr/looks"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not args[0].begins_with("--"):
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()

func _stage() -> Node3D:
	var s := Node3D.new()
	root.add_child(s)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("33424a")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	s.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.6, 0.5, 0)
	sun.light_energy = 1.2
	s.add_child(sun)
	return s

func _row(s: Node3D, looks: Array, labels: Array, head_only: bool, name: String) -> void:
	var n := looks.size()
	var step := 0.55 if head_only else 1.0
	var cam := Camera3D.new()
	s.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var width := n * step + 0.3
	cam.size = width * 9.0 / 16.0 if not head_only else maxf(0.75, width * 9.0 / 16.0)
	for i in n:
		var b := Body.new()
		s.add_child(b)
		b.setup_look(looks[i])
		b.position = Vector3((i - (n - 1) * 0.5) * step, 0, 0)
		b.rotation.y = 0.3
		b.pose = "pose"
		b.animate(0.016, 0.0)
		var l := Label3D.new()
		l.text = labels[i]
		l.font_size = 40 if head_only else 64
		l.pixel_size = 0.0018 if head_only else 0.003
		l.position = b.position + Vector3(0, 1.5 if head_only else -0.12, -0.3)
		l.rotation.y = PI
		l.modulate = Color(1, 1, 1)
		l.outline_size = 8
		s.add_child(l)
	if head_only:
		cam.size = maxf(0.75, width * 9.0 / 16.0) * 0.75
		cam.position = Vector3(0, 1.72, -3.0)
		cam.look_at(Vector3(0, 1.7, 0))
	else:
		cam.position = Vector3(0, 1.0, -5.0)
		cam.look_at(Vector3(0, 0.95, 0))
	cam.current = true
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)
	s.remove_child(cam)
	for c in s.get_children():
		if c is Body or c is Label3D:
			c.queue_free()
	await process_frame

func _with(base: Dictionary, k: String, v) -> Dictionary:
	var d := base.duplicate()
	d[k] = v
	return d

func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var s := _stage()
	var base := Body.DEFAULT_LOOK.duplicate()
	base.hat = "none"
	var looks: Array = []
	var labels: Array = []
	for i in 7:
		var h = Body.HAIRS[i]
		looks.append(_with(base, "hair", h[0]))
		labels.append(h[1])
	await _row(s, looks, labels, true, "hair_a")
	looks = []
	labels = []
	for i in range(7, Body.HAIRS.size()):
		var h = Body.HAIRS[i]
		var l := _with(base, "hair", h[0])
		l.hair_c = [5, 4, 6, 0, 3, 9][i - 7]
		looks.append(l)
		labels.append(h[1])
	await _row(s, looks, labels, true, "hair_b")
	looks = []
	labels = []
	for b in Body.BEARDS:
		var l := _with(base, "beard", b[0])
		l.hair = "buzz"
		looks.append(l)
		labels.append(b[1])
	await _row(s, looks, labels, true, "beards")
	looks = []
	labels = []
	for h in Body.HATS:
		var l := _with(base, "hat", h[0])
		l.hat_c = 8
		looks.append(l)
		labels.append(h[1])
	for g in Body.GLASSES.slice(1):
		looks.append(_with(base, "glasses", g[0]))
		labels.append(g[1])
	await _row(s, looks, labels, true, "hats_glasses")
	looks = []
	labels = []
	for i in Body.FACES.size():
		var l := _with(base, "face", i)
		l.skin = [0, 2, 4, 6, 1, 7][i]
		looks.append(l)
		labels.append("Face %d" % (i + 1))
	await _row(s, looks, labels, true, "faces")
	looks = []
	labels = []
	for i in Body.TOPS.size():
		var t = Body.TOPS[i]
		var l := _with(base, "top", t[0])
		l.top_c = [3, 12, 8, 0, 1, 7][i]
		l.bottom = Body.BOTTOMS[i % Body.BOTTOMS.size()][0]
		l.shoes = Body.SHOES[i % Body.SHOES.size()][0]
		l.frame = "slim" if i % 2 == 1 else "broad"
		looks.append(l)
		labels.append("%s · %s" % [t[1], Body.BOTTOMS[i % Body.BOTTOMS.size()][1]])
	await _row(s, looks, labels, false, "outfits")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	looks = []
	labels = []
	for i in 7:
		looks.append(Body.random_look(rng))
		labels.append("Random %d" % (i + 1))
	await _row(s, looks, labels, false, "random")
	quit()
