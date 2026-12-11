class_name WeatherModel
extends RefCounted
## Time of day, seasons and weather states, driven by data/weather.json and
## data/seasons.json. The server runs this; clients receive to_dict() snapshots.
##
## Weather is a weighted state machine: each state lasts a random number of
## in-game minutes, then picks its next state from its Transitions, scaled by
## the current season's WeatherBias. Rain becomes Snow when it's cold enough.
## UE5: AWeatherManager (replicated actor) or a UWorldSubsystem + replicated state actor.

signal weather_changed(new_state: String)
signal day_changed(day: int)
signal season_changed(season: String)

const SNOW_BELOW_C := 1.5
const TRANSITION_MINUTES := 20.0

var time_of_day := 8.0       # hours, 0..24
var day := 0
var season_index := 0
var day_in_season := 0
var state := "Clear"
var prev_state := "Clear"
var blend := 1.0             # 0..1, transition from prev_state to state
var minutes_left := 120.0    # in-game minutes until the next state change
var wind_dir := 0.0          # radians
var wind_speed := 1.0        # m/s
var time_scale := 8.0        # in-game seconds per real second

var rng := RandomNumberGenerator.new()
var _data: DataRegistry
var _seasons: Array[String] = []
var _target_wind := 1.0


func _init(data: DataRegistry = null) -> void:
	_data = data if data != null else DataRegistry.shared()
	_seasons = _data.row_names("seasons")


func setup(seed_value: int, start_hour: float, p_time_scale: float, start_season: String = "") -> void:
	rng.seed = seed_value
	time_of_day = fposmod(start_hour, 24.0)
	time_scale = p_time_scale
	if not start_season.is_empty() and start_season in _seasons:
		season_index = _seasons.find(start_season)
	state = "Clear"
	prev_state = "Clear"
	blend = 1.0
	minutes_left = _roll_duration(state)
	wind_dir = rng.randf() * TAU
	_target_wind = _roll_wind(state)
	wind_speed = _target_wind


## Advance by real seconds. Clients pass simulate_states=false: they only move the
## clock forward and wait for the server to tell them when the weather changes.
func step(real_dt: float, simulate_states: bool = true) -> void:
	var game_minutes := real_dt * time_scale / 60.0
	time_of_day += game_minutes / 60.0
	while time_of_day >= 24.0:
		time_of_day -= 24.0
		if simulate_states:
			_advance_day()
	blend = minf(1.0, blend + game_minutes / TRANSITION_MINUTES)
	minutes_left -= game_minutes
	if simulate_states and minutes_left <= 0.0:
		_set_state(_pick_next_state())
	wind_speed = move_toward(wind_speed, _target_wind, 0.2 * real_dt)
	wind_dir = fposmod(wind_dir + rng.randf_range(-0.02, 0.02) * real_dt, TAU)


func _advance_day() -> void:
	day += 1
	day_in_season += 1
	day_changed.emit(day)
	var season_len := int(season_row().get("LengthDays", 7))
	if day_in_season >= season_len and _seasons.size() > 0:
		day_in_season = 0
		season_index = mini(season_index + 1, _seasons.size() - 1)  # the last season (Winter) holds until the server wipes
		season_changed.emit(season_name())


func _set_state(new_state: String) -> void:
	prev_state = state
	state = new_state
	blend = 0.0 if prev_state != state else 1.0
	minutes_left = _roll_duration(state)
	_target_wind = _roll_wind(state)
	if prev_state != state:
		weather_changed.emit(state)


func force_state(new_state: String) -> void:
	if _data.has_row("weather", new_state):
		_set_state(new_state)
		blend = 1.0


func _pick_next_state() -> String:
	var transitions: Array = _data.row("weather", state).get("Transitions", [])
	var bias := _season_bias()
	var total := 0.0
	var weights: Array[float] = []
	for tr: Dictionary in transitions:
		var w := float(tr.get("Weight", 0.0)) * float(bias.get(String(tr.get("To")), 1.0))
		weights.append(w)
		total += w
	var picked := state
	if total > 0.0:
		var r := rng.randf() * total
		for i in transitions.size():
			r -= weights[i]
			if r <= 0.0:
				picked = String(transitions[i].get("To"))
				break
	# Precipitation type follows temperature.
	var base_temp := base_air_temp_c()
	if picked == "Rain" and base_temp < SNOW_BELOW_C:
		picked = "Snow"
	elif picked == "Snow" and base_temp >= SNOW_BELOW_C + 2.0:
		picked = "Rain"
	elif picked == "Storm" and base_temp < SNOW_BELOW_C:
		picked = "Snow"
	return picked


func _season_bias() -> Dictionary:
	var out := {}
	for b: Dictionary in season_row().get("WeatherBias", []):
		out[String(b.get("State"))] = float(b.get("Multiplier", 1.0))
	return out


func _roll_duration(state_name: String) -> float:
	var r := _data.row("weather", state_name)
	return rng.randf_range(float(r.get("MinDurationMin", 60.0)), float(r.get("MaxDurationMin", 120.0)))


func _roll_wind(state_name: String) -> float:
	var r := _data.row("weather", state_name)
	return rng.randf_range(float(r.get("WindMin", 0.0)), float(r.get("WindMax", 3.0)))


# --- Queries -----------------------------------------------------------------

func season_name() -> String:
	return _seasons[season_index] if season_index < _seasons.size() else ""


func season_row() -> Dictionary:
	return _data.row("seasons", season_name())


## Numeric weather parameter blended between previous and current state.
func param(key: String) -> float:
	var a := float(_data.row("weather", prev_state).get(key, 0.0))
	var b := float(_data.row("weather", state).get(key, 0.0))
	return lerpf(a, b, blend)


func precipitation() -> float: return param("Precipitation")
func fog_density() -> float: return param("FogDensity")
func cloud_cover() -> float: return param("CloudCover")
## 0..1, multiplies how far eyes (players' and infected) can see.
func visibility() -> float: return param("Visibility") * lerpf(0.45, 1.0, daylight())
## 0..1, multiplies how far sounds carry (rain and storms hide footsteps).
func noise_masking() -> float: return param("NoiseMasking")
func is_snowing() -> bool: return state == "Snow" or (prev_state == "Snow" and blend < 0.5)
func has_lightning() -> bool: return bool(_data.row("weather", state).get("Lightning", false)) and blend > 0.5


## 0 at night, 1 at midday.
func daylight() -> float:
	var sun := sun_elevation()
	return clampf(sun / 0.35 + 0.15, 0.0, 1.0)


## Sine of the sun's elevation: -1 midnight, +1 noon. Sunrise ~6:00, sunset ~18:00.
func sun_elevation() -> float:
	return sin((time_of_day - 6.0) / 24.0 * TAU)


func is_night() -> bool:
	return sun_elevation() < -0.05


## Season's air temperature at sea level for the current hour, before weather.
func base_air_temp_c() -> float:
	var s := season_row()
	var day_t := float(s.get("DayTempC", 20.0))
	var night_t := float(s.get("NightTempC", 10.0))
	var f := 0.5 - 0.5 * cos((time_of_day - 4.0) / 24.0 * TAU)   # coldest 04:00, warmest 16:00
	return lerpf(night_t, day_t, f)


## Air temperature at a place: season + time + weather + biome + altitude lapse rate.
func air_temp_c(biome_offset_c: float = 0.0, altitude_m: float = 0.0) -> float:
	return base_air_temp_c() + param("TempModC") + biome_offset_c - maxf(altitude_m, 0.0) * 0.0065


func clock_string() -> String:
	var h := int(time_of_day)
	var m := int((time_of_day - h) * 60.0)
	return "%02d:%02d" % [h, m]


func to_dict() -> Dictionary:
	return {
		"time_of_day": time_of_day, "day": day, "season_index": season_index,
		"day_in_season": day_in_season, "state": state, "prev_state": prev_state,
		"blend": blend, "minutes_left": minutes_left, "wind_dir": wind_dir,
		"wind_speed": wind_speed, "time_scale": time_scale,
	}


func from_dict(d: Dictionary) -> void:
	time_of_day = float(d.get("time_of_day", time_of_day))
	day = int(d.get("day", day))
	season_index = int(d.get("season_index", season_index))
	day_in_season = int(d.get("day_in_season", day_in_season))
	state = String(d.get("state", state))
	prev_state = String(d.get("prev_state", prev_state))
	blend = float(d.get("blend", blend))
	minutes_left = float(d.get("minutes_left", minutes_left))
	wind_dir = float(d.get("wind_dir", wind_dir))
	wind_speed = float(d.get("wind_speed", wind_speed))
	_target_wind = wind_speed
	time_scale = float(d.get("time_scale", time_scale))
