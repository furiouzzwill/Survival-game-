class_name SkyController
extends Node3D
## Client-side look of time and weather: sun/moon, sky colors, fog, rain/snow,
## lightning and the ocean plane. Reads WeatherService.model; never changes it.
## UE5: BP_SkyController driving SkyAtmosphere, DirectionalLight, ExponentialHeightFog,
## VolumetricCloud and Niagara rain/snow (Lumen handles the night ambient).

var follow_target: Node3D

var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _rain: GPUParticles3D
var _snow: GPUParticles3D
var _water: MeshInstance3D
var _flash := 0.0
var _next_lightning := 10.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_env = Environment.new()
	_sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.fog_enabled = true
	_env.fog_sky_affect = 0.6
	_env.fog_aerial_perspective = 0.4
	_env.ssao_enabled = true
	_env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 140.0
	add_child(_sun)

	_rain = _make_precip(false)
	_snow = _make_precip(true)
	add_child(_rain)
	add_child(_snow)

	_water = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4000, 4000)
	_water.mesh = plane
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.13, 0.27, 0.34, 0.82)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.08
	wm.metallic = 0.3
	_water.material_override = wm
	_water.position.y = WorldGenerator.SEA_LEVEL - 0.2
	add_child(_water)


func _make_precip(snow: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 3000 if snow else 5000
	p.lifetime = 4.0 if snow else 1.2
	p.visibility_aabb = AABB(Vector3(-30, -25, -30), Vector3(60, 50, 60))
	p.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(28, 2, 28)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 8.0 if snow else 2.0
	pm.initial_velocity_min = 1.2 if snow else 16.0
	pm.initial_velocity_max = 2.0 if snow else 20.0
	pm.gravity = Vector3(0, -1.0 if snow else -9.8, 0)
	if snow:
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 0.6
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.06, 0.06) if snow else Vector2(0.015, 0.55)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1, 1, 1, 0.9) if snow else Color(0.75, 0.82, 0.9, 0.45)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED if snow else BaseMaterial3D.BILLBOARD_FIXED_Y
	quad.material = m
	p.draw_pass_1 = quad
	p.position.y = 18.0
	return p


func _process(delta: float) -> void:
	var w := WeatherService.model
	if w == null:
		return
	var elev := w.sun_elevation()
	var daylight := w.daylight()
	var clouds := w.cloud_cover()
	var precip := w.precipitation()

	# Sun by day, a dim blue moon by night (same light, opposite side of the sky).
	var azimuth := (w.time_of_day / 24.0) * TAU
	if elev > -0.05:
		_sun.rotation = Vector3(-asin(clampf(elev, 0.05, 1.0)), azimuth, 0.0)
		_sun.light_color = Color(1.0, 0.92, 0.8).lerp(Color(1.0, 0.6, 0.35), 1.0 - clampf(elev * 3.0, 0.0, 1.0))
		_sun.light_energy = lerpf(0.15, 1.25, daylight) * (1.0 - clouds * 0.6)
	else:
		_sun.rotation = Vector3(-asin(clampf(-elev, 0.05, 1.0)) * 0.8, azimuth + PI, 0.0)
		_sun.light_color = Color(0.55, 0.65, 1.0)
		_sun.light_energy = 0.07 * (1.0 - clouds * 0.7)
	_sun.shadow_enabled = _sun.light_energy > 0.12

	var day_top := Color(0.3, 0.5, 0.8).lerp(Color(0.48, 0.5, 0.53), clouds)
	var day_horizon := Color(0.65, 0.72, 0.8).lerp(Color(0.58, 0.6, 0.62), clouds)
	var night := Color(0.012, 0.016, 0.03)
	_sky_mat.sky_top_color = night.lerp(day_top, daylight)
	_sky_mat.sky_horizon_color = night.lerp(day_horizon, daylight)
	_sky_mat.ground_horizon_color = _sky_mat.sky_horizon_color
	_sky_mat.ground_bottom_color = night.lerp(Color(0.2, 0.22, 0.2), daylight)
	_sky_mat.sun_angle_max = 30.0
	_env.ambient_light_energy = lerpf(0.06, 0.7, daylight) * (1.0 - clouds * 0.3)
	_env.fog_light_color = _sky_mat.sky_horizon_color
	_env.fog_density = 0.0032 + w.fog_density() + precip * 0.004 + (1.0 - daylight) * 0.004

	# Lightning: a sharp flash during storms.
	if w.has_lightning():
		_next_lightning -= delta
		if _next_lightning <= 0.0:
			_next_lightning = _rng.randf_range(6.0, 25.0)
			_flash = 1.0
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 4.0)
		_env.ambient_light_energy += _flash * 3.0

	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var p := cam.global_position
		_rain.global_position = p + Vector3(0, 16, 0)
		_snow.global_position = p + Vector3(0, 16, 0)
		_water.global_position = Vector3(snappedf(p.x, 50.0), WorldGenerator.SEA_LEVEL - 0.2, snappedf(p.z, 50.0))
	var snowing := w.is_snowing()
	_rain.emitting = precip > 0.05 and not snowing
	_snow.emitting = precip > 0.05 and snowing
	_rain.amount_ratio = clampf(precip, 0.0, 1.0)
	_snow.amount_ratio = clampf(precip, 0.0, 1.0)
	var wind := Vector3(cos(w.wind_dir), 0.0, sin(w.wind_dir)) * w.wind_speed
	(_rain.process_material as ParticleProcessMaterial).gravity = Vector3(wind.x, -9.8, wind.z)
	(_snow.process_material as ParticleProcessMaterial).gravity = Vector3(wind.x * 0.4, -1.0, wind.z * 0.4)
