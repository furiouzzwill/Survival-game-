class_name ServerPersistence
extends RefCounted
## Saves characters on the server (DayZ-style: log out in the woods, log back in
## there with the same gear). Keyed by player name for now; swap for a platform
## ID (Steam/EOS) before any public server.
## UE5: USaveGame subclass written by the GameMode, or a backend (Supabase/EOS) later.

var path: String
var _players: Dictionary = {}


func _init(world_seed: int) -> void:
	path = "user://saves/world_%d.json" % world_seed


func load_file() -> void:
	_players.clear()
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		_players = parsed.get("players", {})


func save_file() -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("Could not write save file " + path)
		return
	f.store_string(JSON.stringify({"version": 1, "players": _players}, "\t"))


func get_player(player_name: String) -> Dictionary:
	return _players.get(player_name, {})


func set_player(player_name: String, data: Dictionary) -> void:
	_players[player_name] = data
