extends SceneTree
## Review screenshots of the character creator and the look in the world.
##   xvfb-run -a godot --path . --rendering-method gl_compatibility -s res://tools/creator_shots.gd -- <out_dir> --no-save
var out := "/tmp/cr/creator"
var w
var G

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not args[0].begins_with("--"):
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()

func _shot(name: String) -> void:
	for i in 8:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)

func _run() -> void:
	G = root.get_node("Game")
	G.save_enabled = false
	G.look = {}
	G.new_game()
	w = load("res://main.tscn").instantiate()
	root.add_child(w)
	for i in 10:
		await process_frame
	var cr = w.creator
	cr.open(true)
	cr.look = {"frame": "broad", "skin": 3, "face": 2, "hair": "slick", "hair_c": 0, "beard": "horseshoe",
		"top": "leather", "top_c": 0, "bottom": "jeans", "bottom_c": 8, "shoes": "boots", "shoes_c": 0,
		"hat": "none", "hat_c": 0, "glasses": "aviators", "name": ""}
	cr._show_look(cr.look, "")
	cr.mouse = Vector2(-50, -50)
	await _shot("creator_body")
	cr.tab = "hair"
	for i in 40:
		await process_frame
	await _shot("creator_hair")
	# hovering a hairstyle tries it on
	var tile = null
	for z in cr.zones:
		if z.id == "pick" and z.arg[0] == "hair" and z.arg[1] == "afro":
			tile = z
	cr.mouse = tile.rect.get_center()
	await _shot("creator_hover")
	cr.mouse = Vector2(-50, -50)
	cr.tab = "top"
	cr.look.name = "Rook"
	cr.name_edit.text = "Rook"
	cr._update_board()
	for i in 40:
		await process_frame
	await _shot("creator_top")
	cr.tab = "beard"
	var lk: Dictionary = cr.look.duplicate()
	lk.frame = "slim"
	lk.skin = 1
	lk.face = 4
	lk.hair = "ponytail"
	lk.hair_c = 4
	lk.beard = "none"
	lk.top = "track"
	lk.top_c = 7
	lk.glasses = "none"
	lk.hat = "cap_back"
	lk.hat_c = 1
	cr.look = lk
	cr._show_look(lk, "")
	for i in 40:
		await process_frame
	await _shot("creator_second")
	cr.confirm()
	# out in Elm Hollow wearing it
	var p = w.player
	p.input_locked = true
	for i in 30:
		await physics_frame
	await _shot("in_world")
	quit()
