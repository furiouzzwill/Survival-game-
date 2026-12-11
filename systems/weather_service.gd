extends Node
## Autoload "WeatherService": owns the WeatherModel. The server simulates it and
## broadcasts snapshots; clients only advance the clock between snapshots.
## UE5: replicated AWeatherManager actor (state as replicated properties).

signal state_received
signal weather_changed(state: String)

const BROADCAST_INTERVAL := 2.0

var model: WeatherModel
var running := false
var _broadcast_timer := 0.0


func _ready() -> void:
	model = WeatherModel.new(DataRegistry.shared())
	model.weather_changed.connect(func(s: String) -> void: weather_changed.emit(s))


func start_server(seed_value: int, start_hour: float, time_scale: float, season: String) -> void:
	model.setup(seed_value, start_hour, time_scale, season)
	running = true
	_broadcast_timer = 0.0


func stop() -> void:
	running = false


func _process(delta: float) -> void:
	if not running:
		return
	var authoritative := multiplayer.is_server()
	model.step(delta, authoritative)
	if authoritative and Net.is_online():
		_broadcast_timer -= delta
		if _broadcast_timer <= 0.0:
			_broadcast_timer = BROADCAST_INTERVAL
			client_receive_state.rpc(model.to_dict())


func send_state_to(peer_id: int) -> void:
	client_receive_state.rpc_id(peer_id, model.to_dict())


@rpc("authority", "call_remote", "reliable")
func client_receive_state(state: Dictionary) -> void:
	var previous := model.state
	model.from_dict(state)
	running = true
	if previous != model.state:
		weather_changed.emit(model.state)
	state_received.emit()
