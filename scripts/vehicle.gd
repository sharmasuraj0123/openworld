class_name Vehicle
extends VehicleBody3D
## 4x4 off-roader on Godot's VehicleBody3D (simulated by Jolt). Forward is +Z.

@export var max_engine := 2400.0   # newtons per driven wheel
@export var top_speed := 33.0      # m/s (~120 km/h)
@export var max_brake := 40.0
@export var max_steer := 0.5

var driving := false
var lights_on := false
var dust: Array[GPUParticles3D] = []
var engine_audio: AudioStreamPlayer3D
var skid_audio: AudioStreamPlayer3D
var skid := 0.0          # 0..1, how hard the rear tyres are sliding
var _engine_on := 0.0    # 0 off .. 1 running (fades on enter/exit)
var _prev_vel := Vector3.ZERO
var _in_water := false

@onready var rear_wheels: Array[VehicleWheel3D] = [$WheelRL, $WheelRR]
@onready var headlights: Array[SpotLight3D] = [$HeadlightL, $HeadlightR]

const WHEEL_MESHES := {
	"wheel-front-left": "WheelFL", "wheel-front-right": "WheelFR",
	"wheel-back-left": "WheelRL", "wheel-back-right": "WheelRR",
}


func _ready() -> void:
	# The Kenney truck ships its wheels as separate meshes: hand each one to its VehicleWheel3D so
	# it spins, steers and rides the suspension with the physics wheel.
	var model := $Model as Node3D
	for mesh_name in WHEEL_MESHES:
		var mesh := model.get_node_or_null(mesh_name) as Node3D
		if mesh:
			mesh.reparent(get_node(WHEEL_MESHES[mesh_name]), false)
			mesh.transform = Transform3D(Basis.from_scale(model.scale), Vector3.ZERO)
	for w in rear_wheels:
		dust.append(_make_dust(w.position + Vector3(0, -0.35, -0.25)))
	engine_audio = Sfx.loop_3d(self, Sfx.ENGINE, 10.0, 150.0, -80.0, false)
	skid_audio = Sfx.loop_3d(self, Sfx.SKID, 8.0, 100.0, -80.0)
	for l in headlights:
		l.look_at(l.global_position + global_basis.z * 10.0 - global_basis.y * 1.3)
	set_lights(false)


func forward_speed() -> float:
	return linear_velocity.dot(global_basis.z)


func _physics_process(dt: float) -> void:
	var speed := forward_speed()
	var steer_in := 0.0
	var throttle := 0.0
	if driving:
		throttle = Input.get_action_strength("move_forward")
		var reverse := Input.get_action_strength("move_back")
		steer_in = Input.get_axis("move_right", "move_left")
		var power := 1.0 - clampf(absf(speed) / top_speed, 0.0, 1.0)
		if reverse > 0.0 and speed > 1.5:
			engine_force = 0.0
			brake = reverse * max_brake
		elif reverse > 0.0:
			engine_force = -reverse * max_engine * 0.6 * (1.0 - clampf(-speed / 10.0, 0.0, 1.0))
			brake = 0.0
		else:
			engine_force = throttle * max_engine * power
			brake = 0.0 if throttle > 0.0 else 1.5
		var hand := Input.is_action_pressed("jump")
		for w in rear_wheels:
			w.wheel_friction_slip = 0.9 if hand else 1.35
			if hand:
				w.brake = max_brake * 1.5
	else:
		engine_force = 0.0
		brake = 6.0
	var steer_limit := max_steer * lerpf(1.0, 0.22, clampf(absf(speed) / top_speed, 0.0, 1.0))
	steering = move_toward(steering, steer_in * steer_limit, dt * 1.8)

	# Water: heavy drag, weak engine, splash on entry.
	var submerged := global_position.y < -0.5
	if submerged != _in_water:
		_in_water = submerged
		if submerged and linear_velocity.length() > 3.0:
			Fx.spawn(Fx.SPLASH, get_parent(), global_position + Vector3.UP * 0.5, 1.5)
	linear_damp = 2.5 if submerged else 0.05
	angular_damp = 2.0 if submerged else 0.1
	if submerged:
		engine_force *= 0.3

	# Knocks and hard landings: a thud scaled by the jolt, plus an impact burst for big ones.
	var jolt := (linear_velocity - _prev_vel).length()
	if jolt > 3.5:
		Sfx.at(Sfx.IMPACT, get_parent(), global_position + Vector3.UP, linear_to_db(clampf(jolt / 14.0, 0.25, 1.0)), randf_range(0.8, 1.05))
	if driving and jolt > 6.0:
		Fx.spawn(Fx.HIT, get_parent(), global_position + global_basis.z * 2.0 + Vector3.UP, 1.0)
	_prev_vel = linear_velocity
	_update_audio(dt, speed, throttle)

	var kick := driving and absf(speed) > 6.0 and not submerged
	for i in dust.size():
		dust[i].emitting = kick and rear_wheels[i].is_in_contact()
		dust[i].amount_ratio = clampf(absf(speed) / top_speed * 1.5, 0.2, 1.0)


func _update_audio(dt: float, speed: float, throttle: float) -> void:
	# Engine: fades in when someone gets in, pitch follows road speed with a faked 3-gear climb.
	_engine_on = move_toward(_engine_on, 1.0 if driving else 0.0, dt * (1.5 if driving else 0.5))
	if _engine_on > 0.0 and not engine_audio.playing:
		engine_audio.play()
	elif _engine_on <= 0.0 and engine_audio.playing:
		engine_audio.stop()
	var rev := clampf(absf(speed) / top_speed, 0.0, 1.0)
	var gear := fmod(minf(rev, 0.999) * 3.0, 1.0)
	var pitch := (0.65 + rev * 0.55 + gear * 0.35 + throttle * 0.1) * lerpf(0.6, 1.0, _engine_on)
	engine_audio.pitch_scale = lerpf(engine_audio.pitch_scale, pitch, 1.0 - exp(-8.0 * dt))
	engine_audio.volume_db = linear_to_db(maxf(lerpf(0.35, 0.85, maxf(throttle, rev)) * _engine_on, 0.0001))

	# Tyres: rear-wheel grip loss or sideways slide while touching the ground.
	var grounded := rear_wheels[0].is_in_contact() or rear_wheels[1].is_in_contact()
	var grip := minf(rear_wheels[0].get_skidinfo(), rear_wheels[1].get_skidinfo())
	var lateral := absf(linear_velocity.dot(global_basis.x))
	var corner := absf(angular_velocity.y) * absf(speed)   # centripetal accel, m/s²
	var want := 0.0
	if grounded and not _in_water:
		want = maxf((1.0 - grip) * clampf(absf(speed) / 8.0, 0.0, 1.0), clampf((lateral - 2.5) / 6.0, 0.0, 1.0))
		want = maxf(want, clampf((corner - 8.0) / 14.0, 0.0, 1.0) * 0.8)   # squeal in hard corners
	skid = lerpf(skid, want, 1.0 - exp(-10.0 * dt))
	skid_audio.volume_db = linear_to_db(maxf(skid * 0.6, 0.0001))
	skid_audio.pitch_scale = 0.9 + skid * 0.2


func set_lights(on: bool) -> void:
	lights_on = on
	for l in headlights:
		l.visible = on


func reset_upright() -> void:
	var f := global_basis.z
	f.y = 0.0
	f = f.normalized() if f.length() > 0.1 else Vector3.BACK
	global_transform = Transform3D(Basis.looking_at(-f, Vector3.UP), global_position + Vector3.UP * 2.0)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()


func _make_dust(at: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 28
	p.lifetime = 1.3
	p.local_coords = false
	p.emitting = false
	p.position = at
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3(0, 1, -1)
	m.spread = 35.0
	m.initial_velocity_min = 0.6
	m.initial_velocity_max = 2.0
	m.gravity = Vector3(0, 0.4, 0)
	m.damping_min = 1.0
	m.damping_max = 2.0
	m.scale_min = 0.8
	m.scale_max = 1.6
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.3))
	curve.add_point(Vector2(1, 1.0))
	var ct := CurveTexture.new()
	ct.curve = curve
	m.scale_curve = ct
	var g := Gradient.new()
	g.set_color(0, Color(0.55, 0.47, 0.36, 0.28))
	g.set_color(1, Color(0.62, 0.57, 0.47, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	p.process_material = m
	p.draw_pass_1 = _soft_quad(Vector2(1.4, 1.4), false)
	add_child(p)
	return p


static func _soft_quad(size: Vector2, additive: bool) -> QuadMesh:
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = tex
	var q := QuadMesh.new()
	q.size = size
	q.material = mat
	return q
