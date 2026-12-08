class_name DayNight
extends Node
## Moves the sun (and a dim moon after dusk) and recolours sky, fog and ambient light.

@export var sun: DirectionalLight3D
@export var env: WorldEnvironment
@export var hours := 16.5
@export var minutes_per_day := 24.0

var speed_mult := 1.0
var _sky: ProceduralSkyMaterial

const NIGHT_TOP := Color(0.01, 0.015, 0.04)
const NIGHT_HORIZON := Color(0.03, 0.045, 0.09)
const DAY_TOP := Color(0.2, 0.4, 0.74)
const DAY_HORIZON := Color(0.68, 0.78, 0.9)
const SUNSET := Color(0.98, 0.56, 0.32)


func _ready() -> void:
	_sky = env.environment.sky.sky_material
	_apply()


func _process(dt: float) -> void:
	hours = fmod(hours + dt * speed_mult * 24.0 / (minutes_per_day * 60.0), 24.0)
	_apply()


func is_night() -> bool:
	return hours < 5.8 or hours > 19.3


func clock() -> String:
	return "%02d:%02d" % [int(hours), int(fmod(hours, 1.0) * 60.0)]


func _apply() -> void:
	var t := (hours - 6.0) / 12.0 * PI   # 0 sunrise, PI sunset
	var elev := sin(t)
	var day := smoothstep(-0.12, 0.25, elev)
	var horizon_glow := clampf(1.0 - absf(elev) * 3.5, 0.0, 1.0) * smoothstep(-0.2, 0.0, elev)

	if elev > -0.03:
		sun.rotation = Vector3(-t, deg_to_rad(-35.0), 0.0)
		sun.light_energy = 1.6 * smoothstep(-0.03, 0.2, elev)
		sun.light_color = SUNSET.lerp(Color(1.0, 0.96, 0.9), smoothstep(0.0, 0.45, elev))
	else:
		sun.rotation = Vector3(-(fposmod(t, TAU) - PI), deg_to_rad(-35.0), 0.0)
		sun.light_energy = 0.25 * smoothstep(-0.03, -0.25, elev)
		sun.light_color = Color(0.55, 0.65, 1.0)

	var horizon := NIGHT_HORIZON.lerp(DAY_HORIZON, day).lerp(SUNSET, horizon_glow * 0.75)
	_sky.sky_top_color = NIGHT_TOP.lerp(DAY_TOP, day)
	_sky.sky_horizon_color = horizon
	_sky.ground_horizon_color = horizon
	_sky.ground_bottom_color = horizon * 0.8   # seen past the ocean edge from high up
	var e := env.environment
	e.ambient_light_energy = lerpf(0.45, 1.0, day)
	e.fog_light_color = horizon
	e.background_energy_multiplier = lerpf(0.6, 1.0, day)
