class_name AssetLibrary
extends RefCounted
## Loads the Blender-made models in res://art/models by their Unreal-style names
## (SM_Tree_Pine, SM_Cabin...). Missing models fall back to grey boxes so the game
## always runs, even before an asset exists.
##
## Collision convention: meshes named UCX_<anything> inside a model are collision
## hulls (the same convention Unreal uses on FBX/glTF import). Here they become
## StaticBody3D convex shapes and are hidden.

const MODEL_DIR := "res://art/models/"

static var _scenes: Dictionary = {}   # name -> PackedScene (or null if missing)
static var _meshes: Dictionary = {}   # name -> Mesh


static func has_model(model_name: String) -> bool:
	return _scene(model_name) != null


static func _scene(model_name: String) -> PackedScene:
	if not _scenes.has(model_name):
		var path := MODEL_DIR + model_name + ".glb"
		_scenes[model_name] = load(path) if ResourceLoader.exists(path) else null
	return _scenes[model_name]


## A new instance of a model, with UCX_ collision converted. Never returns null.
static func instantiate(model_name: String, with_collision: bool = true) -> Node3D:
	var packed := _scene(model_name)
	if packed == null:
		return _placeholder(model_name)
	var node: Node3D = packed.instantiate()
	node.name = model_name
	apply_ucx_collisions(node, with_collision)
	return node


## The model's render mesh (first non-collision mesh), for MultiMesh instancing.
static func mesh(model_name: String) -> Mesh:
	if _meshes.has(model_name):
		return _meshes[model_name]
	var found: Mesh = null
	var packed := _scene(model_name)
	if packed != null:
		var node := packed.instantiate()
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			if not String(mi.name).begins_with("UCX_"):
				found = mi.mesh
				break
		node.free()
	if found == null:
		var box := BoxMesh.new()
		box.size = Vector3(0.6, 3.0, 0.6) if model_name.begins_with("SM_Tree") else Vector3(1, 1, 1)
		found = box
	_meshes[model_name] = found
	return found


static func apply_ucx_collisions(root: Node, with_collision: bool) -> void:
	var hulls: Array[MeshInstance3D] = []
	for mi: MeshInstance3D in root.find_children("UCX_*", "MeshInstance3D", true, false):
		hulls.append(mi)
	if hulls.is_empty():
		return
	var body: StaticBody3D = null
	if with_collision:
		body = StaticBody3D.new()
		body.name = "Collision"
		body.collision_layer = 1
		body.collision_mask = 0
		root.add_child(body)
	for mi in hulls:
		if body != null and mi.mesh != null:
			var shape := CollisionShape3D.new()
			shape.shape = mi.mesh.create_convex_shape(true, false)
			# Hull transform relative to the model root.
			var xform := Transform3D.IDENTITY
			var n: Node = mi
			while n != null and n != root:
				if n is Node3D:
					xform = (n as Node3D).transform * xform
				n = n.get_parent()
			shape.transform = xform
			body.add_child(shape)
		mi.get_parent().remove_child(mi)
		mi.queue_free()


static func _placeholder(model_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = model_name
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.3, 0.3, 0.3)
	if model_name.begins_with("SM_Cabin"):
		box.size = Vector3(6, 3, 8)
	mi.mesh = box
	mi.position.y = box.size.y * 0.5
	root.add_child(mi)
	return root
