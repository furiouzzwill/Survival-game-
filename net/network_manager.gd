extends Node
## Autoload "Net": hosting, joining, dedicated servers and the join handshake.
##
## Topology: one authoritative server (dedicated or a player hosting "listen
## server" co-op), up to MaxPlayers clients over ENet/UDP.
## RPC naming convention (maps straight onto Unreal):
##   server_*  -> UFUNCTION(Server, Reliable)    sent by a client, runs on the server
##   client_*  -> UFUNCTION(Client, Reliable)    sent by the server to one client
##   multicast_* -> UFUNCTION(NetMulticast)      sent by the server to everyone
## UE5: AGameModeBase (server rules / login), AGameSession, UNetDriver handle this.
##
## Command line (after "--"):
##   --server            run a headless dedicated server
##   --port=24680        port to host on / join
##   --seed=1337         world seed (server)
##   --pvp=on|off        PvP rule (server)
##   --host              start a listen server immediately (co-op host)
##   --join=127.0.0.1    join a server immediately
##   --name=Will         player name
##   --autotest=20       smoke test: play automatically for N seconds, then quit

signal hosting_started
signal joined
signal connection_failed(reason: String)
signal server_disconnected
signal player_registered(peer_id: int, info: Dictionary)   # server only
signal player_left(peer_id: int)                            # server only

const PROTOCOL_VERSION := 1
const CONFIG_PATH := "res://config/server_config.json"
const USER_CONFIG_PATH := "user://server_config.json"

var config: Dictionary = {}
var player_name := "Survivor"
var is_dedicated := false
var cli: Dictionary = {}
## Server: peer_id -> { "name": String }
var players: Dictionary = {}


func _ready() -> void:
	config = _load_config()
	_parse_cli()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _load_config() -> Dictionary:
	var cfg: Dictionary = {}
	var base: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
	if base is Dictionary:
		cfg = base
	if FileAccess.file_exists(USER_CONFIG_PATH):
		var user: Variant = JSON.parse_string(FileAccess.get_file_as_string(USER_CONFIG_PATH))
		if user is Dictionary:
			cfg.merge(user, true)
	return cfg


func _parse_cli() -> void:
	for arg in OS.get_cmdline_user_args():
		var key := arg.trim_prefix("--")
		var value := "true"
		if "=" in key:
			value = key.get_slice("=", 1)
			key = key.get_slice("=", 0)
		cli[key] = value
	if cli.has("server"):
		is_dedicated = true
	if cli.has("port"):
		config["Port"] = int(cli.port)
	if cli.has("seed"):
		config["WorldSeed"] = int(cli.seed)
	if cli.has("pvp"):
		config["PvpEnabled"] = String(cli.pvp) in ["on", "true", "1"]
	if cli.has("name"):
		player_name = String(cli.name)


func port() -> int:
	return int(config.get("Port", 24680))


func is_online() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and not (peer is OfflineMultiplayerPeer) \
		and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Start a server. dedicated=true means no local player (headless box).
func host(p_port: int, dedicated: bool) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(p_port, int(config.get("MaxPlayers", 32)))
	if err != OK:
		connection_failed.emit("Could not open port %d (%s)" % [p_port, error_string(err)])
		return err
	multiplayer.multiplayer_peer = peer
	is_dedicated = dedicated
	players.clear()
	if not dedicated:
		players[1] = {"name": player_name}
	print("[Net] Server listening on UDP %d (dedicated=%s)" % [p_port, dedicated])
	hosting_started.emit()
	return OK


func join(address: String, p_port: int) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, p_port)
	if err != OK:
		connection_failed.emit("Could not connect (%s)" % error_string(err))
		return err
	multiplayer.multiplayer_peer = peer
	print("[Net] Connecting to %s:%d..." % [address, p_port])
	return OK


func leave() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()


# --- Handshake ---------------------------------------------------------------

func _on_connected_to_server() -> void:
	print("[Net] Connected as peer %d" % multiplayer.get_unique_id())
	server_register.rpc_id(1, player_name, PROTOCOL_VERSION)


@rpc("any_peer", "call_remote", "reliable")
func server_register(requested_name: String, version: int) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if version != PROTOCOL_VERSION:
		client_rejected.rpc_id(id, "Version mismatch (server %d, you %d)" % [PROTOCOL_VERSION, version])
		return
	var clean := _sanitize_name(requested_name)
	var taken: Array = players.values().map(func(p: Dictionary) -> String: return String(p.name))
	if clean in taken:
		client_rejected.rpc_id(id, "Name '%s' is already in use on this server" % clean)
		return
	players[id] = {"name": clean}
	print("[Net] %s joined (peer %d)" % [clean, id])
	player_registered.emit(id, players[id])


@rpc("authority", "call_remote", "reliable")
func client_rejected(reason: String) -> void:
	push_warning("[Net] Rejected: " + reason)
	connection_failed.emit(reason)
	leave()


func _sanitize_name(n: String) -> String:
	var out := ""
	for ch in n.strip_edges():
		if ch.is_valid_identifier() or ch in "0123456789 -_.":
			out += ch
	out = out.strip_edges().substr(0, 20)
	return out if not out.is_empty() else "Survivor"


func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		print("[Net] Peer %d connected" % id)


func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server() and players.has(id):
		print("[Net] %s left (peer %d)" % [players[id].name, id])
		player_left.emit(id)
		players.erase(id)


func _on_connection_failed() -> void:
	connection_failed.emit("Could not reach the server")
	leave()


func _on_server_disconnected() -> void:
	print("[Net] Server closed the connection")
	leave()
	server_disconnected.emit()
