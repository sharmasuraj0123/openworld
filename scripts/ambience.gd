class_name Ambience
extends Node
## Ambient beds mixed from where the listener is: wind grows with altitude and speed, surf with
## how much sea is nearby, crickets come out at night on land.

var terrain: Terrain3D
var day_night: DayNight
var listener: Node3D   # the player or the truck
var shore := 0.0       # 0 = inland, 1 = on the beach / in the water (exposed for the tour log)

var _wind: AudioStreamPlayer
var _surf: AudioStreamPlayer
var _crickets: AudioStreamPlayer
var _timer := 0.0


func _ready() -> void:
	_wind = Sfx.loop_2d(self, Sfx.WIND)
	_surf = Sfx.loop_2d(self, Sfx.SURF)
	_crickets = Sfx.loop_2d(self, Sfx.CRICKETS)


func _process(dt: float) -> void:
	if not listener or not terrain:
		return
	_timer -= dt
	if _timer <= 0.0:
		_timer = 0.25
		shore = _sea_nearby(listener.global_position)
	var p := listener.global_position
	var speed := 0.0
	if listener is RigidBody3D:
		speed = (listener as RigidBody3D).linear_velocity.length()
	var wind := clampf(smoothstep(10.0, 200.0, p.y) * 0.8 + 0.2 + speed / 60.0, 0.0, 1.0)
	var night := 1.0 if day_night and day_night.is_night() else 0.0
	var k := 1.0 - exp(-2.0 * dt)
	_wind.volume_db = lerpf(_wind.volume_db, linear_to_db(wind * 0.7), k)
	_wind.pitch_scale = lerpf(_wind.pitch_scale, 0.9 + wind * 0.25, k)
	_surf.volume_db = lerpf(_surf.volume_db, linear_to_db(maxf(shore, 0.0001)), k)
	_crickets.volume_db = lerpf(_crickets.volume_db, linear_to_db(maxf(night * (1.0 - shore) * 0.45, 0.0001)), k * 0.5)


func _sea_nearby(p: Vector3) -> float:
	# Fraction of probe points that are open water, weighting close probes more.
	if p.y < 0.5:
		return 1.0
	var wet := 0.0
	var total := 0.0
	for r: float in [25.0, 60.0, 120.0]:
		var w := 120.0 / r
		for i in 8:
			var a := TAU * i / 8.0
			var h := terrain.data.get_height(p + Vector3(cos(a), 0.0, sin(a)) * r)
			if is_nan(h) or h < 0.0:
				wet += w
			total += w
	var height_fade := 1.0 - smoothstep(15.0, 70.0, p.y)
	return clampf(wet / total * 2.2, 0.0, 1.0) * height_fade
