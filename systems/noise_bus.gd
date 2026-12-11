extends Node
## Autoload "NoiseBus": server-side sound events the infected react to.
## Gunshots, sprinting, melee hits... Rain and storms shrink how far sounds carry.
## UE5: UAISense_Hearing via UAISense_Hearing::ReportNoiseEvent + AIPerception on the infected.

signal noise_emitted(position: Vector3, radius: float, source: Node)


func emit_noise(position: Vector3, base_radius: float, source: Node = null) -> void:
	if not multiplayer.is_server() or base_radius <= 0.0:
		return
	var masking := 1.0
	if WeatherService.model != null:
		masking = WeatherService.model.noise_masking()
	noise_emitted.emit(position, base_radius * masking, source)
