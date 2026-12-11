extends Node3D
## One placed building: its footprint, its alarm, and who's home.
## Kit buildings face +Z: the front wall sits on local z = 0 and the rooms run toward -Z.

var kind := "house"
var label := "House"
var half_w := 6.0
var cx := 0.0              # footprint centre along local x, for kits that aren't centred
var depth := 9.0
var height := 3.0
var alarmed := false
var alarm := "off"         # off, armed, entry, ringing, disarmed
var entry_t := 0.0
var ring_t := 0.0
var residents: Array = []
var public := false        # stores are open: being inside isn't trespassing
var back_rooms_z := 0.0    # for public buildings: local z past which you're trespassing
var siren: OmniLight3D
var world

const ENTRY_DELAY := 12.0

func contains(p: Vector3, margin := 0.0) -> bool:
	var l := to_local(p)
	return absf(l.x - cx) < half_w + margin and l.z < margin and l.z > -depth - margin and l.y > -0.5 and l.y < height + 0.5

func trespassing(p: Vector3) -> bool:
	if not contains(p):
		return false
	if not public:
		return true
	return to_local(p).z < back_rooms_z

func arm() -> void:
	alarmed = true
	alarm = "armed"
	siren = OmniLight3D.new()
	siren.light_color = Color(1, 0.1, 0.05)
	siren.omni_range = 12.0
	siren.light_energy = 0.0
	siren.position = Vector3(0, height + 0.6, 0.6)
	add_child(siren)

## A forced door starts the entry countdown on an armed alarm.
func trip_entry() -> void:
	if alarm == "armed":
		alarm = "entry"
		entry_t = ENTRY_DELAY
		world.hud.alarm_banner(self)

func disarm() -> void:
	if alarm == "entry" or alarm == "armed":
		alarm = "disarmed"
		Game.message.emit("Alarm wires cut.", "good")
	elif alarm == "ringing":
		alarm = "disarmed"
		siren.light_energy = 0.0
		Game.message.emit("Siren smashed. The call already went out.", "info")

func _process(delta: float) -> void:
	if alarm == "entry":
		entry_t -= delta
		if entry_t <= 0.0:
			alarm = "ringing"
			ring_t = 45.0
			var masked: bool = world.player.masked
			world.noise(global_position, 45.0, false)
			Game.add_heat(2, global_position + global_basis.z * 2.0, masked, "Alarm at the %s" % label.to_lower())
	elif alarm == "ringing":
		ring_t -= delta
		siren.light_energy = 6.0 if fmod(ring_t, 0.5) < 0.25 else 0.0
		if ring_t <= 0.0:
			alarm = "disarmed"
			siren.light_energy = 0.0
