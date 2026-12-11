class_name SurvivalModel
extends RefCounted
## Pure survival simulation for one character: health, blood, food, water,
## stamina, body temperature, wetness, bleeding and infection.
##
## No nodes, no scene tree: the server owns one of these per player and ticks it.
## UE5: USurvivalComponent (UActorComponent) with these fields as replicated
## UPROPERTYs and tick() as TickComponent on the server.

signal died(cause: String)

enum Activity { IDLE, WALK, SPRINT, CROUCH }

const MAX_STAT := 100.0
const NORMAL_BODY_TEMP := 37.0

# --- Tuning (per real second). Kept here so a designer can find them in one place.
const HUNGER_DRAIN := 0.022          # 100 -> 0 in ~75 min idle
const THIRST_DRAIN := 0.033          # 100 -> 0 in ~50 min idle
const SPRINT_STAMINA_COST := 12.0
const STAMINA_REGEN := 9.0
const BLEED_RATE := 0.35             # blood % lost per second, per open wound
const BLOOD_REGEN := 0.06
const HEALTH_REGEN := 0.05
const STARVING_DAMAGE := 0.15
const DEHYDRATED_DAMAGE := 0.3
const INFECTION_GROWTH := 0.03       # an untreated bite turns you in roughly an hour
const HYPOTHERMIA_TEMP := 35.0
const SEVERE_HYPOTHERMIA_TEMP := 33.0
const HYPERTHERMIA_TEMP := 39.5

var health := MAX_STAT
var blood := MAX_STAT
var hunger := 80.0          # 100 = full, 0 = starving
var thirst := 80.0          # 100 = hydrated, 0 = dehydrated
var stamina := MAX_STAT
var body_temp := NORMAL_BODY_TEMP
var wetness := 0.0          # 0 = dry, 1 = soaked
var bleeding := 0           # number of open wounds
var infection := 0.0        # 0 = clean, 100 = turned
var is_dead := false
var death_cause := ""

## Set from equipped clothing by the owner of this model.
var insulation := 0.0       # 0..1
var waterproofing := 0.0    # 0..1


## env keys: air_temp_c (float), wind (m/s), precipitation (0..1), sheltered (bool)
func tick(dt: float, env: Dictionary, activity: Activity) -> void:
	if is_dead or dt <= 0.0:
		return
	var air_temp: float = env.get("air_temp_c", 18.0)
	var sheltered: bool = env.get("sheltered", false)
	var wind: float = 0.0 if sheltered else float(env.get("wind", 0.0))
	var precipitation: float = 0.0 if sheltered else float(env.get("precipitation", 0.0))

	_tick_food_water(dt, activity, air_temp)
	_tick_stamina(dt, activity)
	_tick_wetness(dt, precipitation, air_temp)
	_tick_temperature(dt, activity, air_temp, wind)
	_tick_blood(dt)
	_tick_infection(dt)
	_tick_health(dt)

	if health <= 0.0:
		_die(_most_likely_cause())


func _tick_food_water(dt: float, activity: Activity, air_temp: float) -> void:
	var effort := 1.0
	match activity:
		Activity.WALK: effort = 1.3
		Activity.SPRINT: effort = 2.5
	var cold_mult := 1.5 if body_temp < 36.0 else 1.0
	var heat_mult := 1.6 if air_temp > 28.0 else 1.0
	hunger = maxf(0.0, hunger - HUNGER_DRAIN * effort * cold_mult * dt)
	thirst = maxf(0.0, thirst - THIRST_DRAIN * effort * heat_mult * dt)


func _tick_stamina(dt: float, activity: Activity) -> void:
	if activity == Activity.SPRINT:
		stamina = maxf(0.0, stamina - SPRINT_STAMINA_COST * dt)
		return
	var regen := STAMINA_REGEN
	if hunger < 10.0 or thirst < 10.0:
		regen *= 0.35
	if body_temp < HYPOTHERMIA_TEMP or infection > 30.0:
		regen *= 0.5
	stamina = minf(MAX_STAT, stamina + regen * dt)


func _tick_wetness(dt: float, precipitation: float, air_temp: float) -> void:
	if precipitation > 0.01:
		wetness = minf(1.0, wetness + precipitation * (1.0 - waterproofing) * 0.02 * dt)
	else:
		var dry_rate := 0.004 * (1.0 + maxf(air_temp, 0.0) / 20.0)
		wetness = maxf(0.0, wetness - dry_rate * dt)


## Body temperature drifts toward comfort, or away from it when it's too cold/hot.
## Clothing widens the comfortable range; wind and wet clothes make air feel colder.
func _tick_temperature(dt: float, activity: Activity, air_temp: float, wind: float) -> void:
	var feels_like := air_temp - wind * 0.6 - wetness * 10.0
	var comfort_low := 14.0 - insulation * 22.0
	var comfort_high := 30.0 - insulation * 6.0
	var exertion_heat := 0.0
	match activity:
		Activity.WALK: exertion_heat = 0.0015
		Activity.SPRINT: exertion_heat = 0.005
	var delta := 0.0
	if feels_like < comfort_low:
		delta = -(comfort_low - feels_like) * 0.0006 * (1.0 - insulation * 0.7) + exertion_heat
	elif feels_like > comfort_high:
		delta = (feels_like - comfort_high) * 0.0005 + exertion_heat
	else:
		delta = (NORMAL_BODY_TEMP - body_temp) * 0.01
	body_temp = clampf(body_temp + delta * dt, 28.0, 42.0)


func _tick_blood(dt: float) -> void:
	if bleeding > 0:
		blood = maxf(0.0, blood - BLEED_RATE * bleeding * dt)
	elif hunger > 40.0 and thirst > 40.0:
		blood = minf(MAX_STAT, blood + BLOOD_REGEN * dt)


func _tick_infection(dt: float) -> void:
	if infection > 0.0:
		infection = minf(MAX_STAT, infection + INFECTION_GROWTH * dt)
		if infection >= MAX_STAT:
			health = 0.0


func _tick_health(dt: float) -> void:
	var damage := 0.0
	if hunger <= 0.0:
		damage += STARVING_DAMAGE
	if thirst <= 0.0:
		damage += DEHYDRATED_DAMAGE
	if blood < 20.0:
		damage += 1.0
	elif blood < 40.0:
		damage += 0.25
	if body_temp < SEVERE_HYPOTHERMIA_TEMP:
		damage += 0.6
	elif body_temp < HYPOTHERMIA_TEMP:
		damage += 0.2
	elif body_temp > HYPERTHERMIA_TEMP:
		damage += 0.2
	if infection > 60.0:
		damage += 0.05
	if damage > 0.0:
		health = maxf(0.0, health - damage * dt)
	elif hunger > 60.0 and thirst > 60.0 and blood > 80.0 and infection < 30.0:
		health = minf(MAX_STAT, health + HEALTH_REGEN * dt)


## Applies a hit. rng decides bleeding/infection so the server can seed it.
func apply_damage(amount: float, cause: String, bleed_chance: float = 0.0,
		infect_chance: float = 0.0, rng: RandomNumberGenerator = null) -> void:
	if is_dead:
		return
	var roll := rng if rng != null else RandomNumberGenerator.new()
	health = maxf(0.0, health - amount)
	if bleed_chance > 0.0 and roll.randf() < bleed_chance:
		bleeding += 1
	if infect_chance > 0.0 and roll.randf() < infect_chance:
		infection = maxf(infection, 1.0) + 10.0
	if health <= 0.0:
		_die(cause)


## Applies a consumable item row from data/items.json. Returns true if it had any effect.
func consume(item_row: Dictionary) -> bool:
	if is_dead or item_row.is_empty():
		return false
	hunger = clampf(hunger + float(item_row.get("Hunger", 0.0)), 0.0, MAX_STAT)
	thirst = clampf(thirst + float(item_row.get("Thirst", 0.0)), 0.0, MAX_STAT)
	health = clampf(health + float(item_row.get("Health", 0.0)), 0.0, MAX_STAT)
	blood = clampf(blood + float(item_row.get("Blood", 0.0)), 0.0, MAX_STAT)
	var infection_change := float(item_row.get("Infection", 0.0))
	if infection_change != 0.0 and infection > 0.0:
		infection = clampf(infection + infection_change, 0.0, MAX_STAT)
	if bool(item_row.get("StopsBleeding", false)):
		bleeding = 0
	return true


func _die(cause: String) -> void:
	if is_dead:
		return
	is_dead = true
	health = 0.0
	death_cause = cause
	died.emit(cause)


func _most_likely_cause() -> String:
	if infection >= MAX_STAT:
		return "Turned"
	if blood < 20.0:
		return "Blood loss"
	if body_temp < HYPOTHERMIA_TEMP:
		return "Hypothermia"
	if thirst <= 0.0:
		return "Dehydration"
	if hunger <= 0.0:
		return "Starvation"
	return "Injuries"


func status_flags() -> PackedStringArray:
	var flags := PackedStringArray()
	if bleeding > 0: flags.append("Bleeding")
	if infection > 0.0: flags.append("Infected")
	if hunger < 20.0: flags.append("Hungry")
	if thirst < 20.0: flags.append("Thirsty")
	if body_temp < 35.8: flags.append("Cold")
	if body_temp > 38.5: flags.append("Overheating")
	if wetness > 0.35: flags.append("Wet")
	if stamina < 15.0: flags.append("Exhausted")
	return flags


func to_dict() -> Dictionary:
	return {
		"health": health, "blood": blood, "hunger": hunger, "thirst": thirst,
		"stamina": stamina, "body_temp": body_temp, "wetness": wetness,
		"bleeding": bleeding, "infection": infection, "is_dead": is_dead,
		"death_cause": death_cause,
	}


func from_dict(d: Dictionary) -> void:
	health = float(d.get("health", health))
	blood = float(d.get("blood", blood))
	hunger = float(d.get("hunger", hunger))
	thirst = float(d.get("thirst", thirst))
	stamina = float(d.get("stamina", stamina))
	body_temp = float(d.get("body_temp", body_temp))
	wetness = float(d.get("wetness", wetness))
	bleeding = int(d.get("bleeding", bleeding))
	infection = float(d.get("infection", infection))
	is_dead = bool(d.get("is_dead", is_dead))
	death_cause = String(d.get("death_cause", death_cause))
