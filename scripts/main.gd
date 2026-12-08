extends Node3D
## Wires the island together: spawn, camp, villagers, beacons, input, HUD.
## Run with `-- --tour` to play a scripted check that saves screenshots to res://shots/.

const NPC_SCENE := preload("res://scenes/npc.tscn")
const BEACON_SCENE := preload("res://scenes/beacon.tscn")
const NPC_NAMES := ["Ada", "Bram", "Cleo", "Dov", "Esme", "Finn"]
const NPC_LINES := [
	"Three of the beacons sit on the highest summits.",
	"Take the truck. The peaks are a long climb.",
	"The beacon pillars glow brightest after dusk.",
	"Mind the cliffs, the truck rolls if you push it.",
	"I saw a light out past the eastern beach.",
	"Press L for headlights once the sun goes down.",
]
const NPC_MODELS := [
	preload("res://art/kaykit/Barbarian.glb"), preload("res://art/kaykit/Knight.glb"),
	preload("res://art/kaykit/Mage.glb"), preload("res://art/kaykit/Rogue.glb"),
]
const NPC_SITTERS := [1, 4]   # these two sit by the fire instead of wandering

var info: Dictionary
var spawn := Vector3.ZERO
var beacons: Array[Beacon] = []
var npcs: Array[Npc] = []
var found := 0
var driving := false
var tour := false
var ambience: Ambience
var _fire_light: OmniLight3D

@onready var terrain: Terrain3D = $Terrain3D
@onready var player: Player = $Player
@onready var vehicle: Vehicle = $Vehicle
@onready var rig: CameraRig = $CameraRig
@onready var hud: Hud = $HUD
@onready var day_night: DayNight = $DayNight
@onready var nav: NavBaker = $NavRegion
@onready var camp: Node3D = $Camp
@onready var world_colliders: WorldColliders = $WorldColliders


func _ready() -> void:
	_setup_input()
	Sfx.ensure_buses()
	info = JSON.parse_string(FileAccess.get_file_as_string("res://world/world_info.json"))
	spawn = _v(info.spawn)
	terrain.set_camera(rig.camera)
	world_colliders.load_file("res://world/colliders.bin")
	world_colliders.focus = player

	_build_camp(spawn)
	player.rig = rig
	player.global_position = ground(spawn + Vector3(0, 0, 18)) + Vector3.UP * 0.2
	vehicle.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), ground(spawn + Vector3(12, 0, 14)) + Vector3.UP * 0.6)
	rig.yaw = 0.0
	rig.set_target(player, false)
	rig.snap()

	for p in info.beacons:
		var b: Beacon = BEACON_SCENE.instantiate()
		$Beacons.add_child(b)
		b.global_position = ground(_v(p))
		b.collected.connect(_on_beacon_collected)
		beacons.append(b)

	for i in NPC_NAMES.size():
		var n: Npc = NPC_SCENE.instantiate()
		var a := TAU * i / NPC_NAMES.size()
		n.home = spawn
		n.npc_name = NPC_NAMES[i]
		n.line = NPC_LINES[i]
		n.model_scene = NPC_MODELS[i % NPC_MODELS.size()]
		n.sitter = i in NPC_SITTERS
		n.player = player
		$NPCs.add_child(n)
		var r := 2.4 if n.sitter else 7.0
		n.global_position = ground(spawn + Vector3(cos(a), 0, sin(a)) * r) + Vector3.UP * 0.05
		n.face_point(spawn)
		npcs.append(n)

	nav.terrain = terrain
	nav.bake_around(spawn, camp)
	hud.total = beacons.size()

	ambience = Ambience.new()
	ambience.name = "Ambience"
	add_child(ambience)
	ambience.terrain = terrain
	ambience.day_night = day_night
	ambience.listener = player

	tour = "--tour" in OS.get_cmdline_user_args()
	if tour:
		_run_tour()
	elif "--clip" in OS.get_cmdline_user_args():
		tour = true   # no mouse capture
		_run_clip()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		hud.toast("Find the %d beacons" % beacons.size())
		get_tree().create_timer(20.0).timeout.connect(func(): if hud._help.visible: hud.toggle_help())


func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func ground(p: Vector3) -> Vector3:
	var h := terrain.data.get_height(p)
	return Vector3(p.x, p.y if is_nan(h) else h, p.z)


func focus_node() -> Node3D:
	return vehicle if driving else player


# ---------------------------------------------------------------- input

func _setup_input() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE], "sprint": [KEY_SHIFT], "interact": [KEY_E],
		"reset_vehicle": [KEY_R], "headlights": [KEY_L], "flare": [KEY_F],
		"time_skip": [KEY_T], "toggle_help": [KEY_H], "fullscreen": [KEY_F11],
	}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact"):
		_interact()
	elif event.is_action_pressed("reset_vehicle") and driving:
		vehicle.reset_upright()
	elif event.is_action_pressed("headlights"):
		vehicle.set_lights(not vehicle.lights_on)
	elif event.is_action_pressed("flare"):
		Fx.spawn(Fx.FIREWORKS, self, focus_node().global_position + Vector3.UP * 3.0, 1.5)
	elif event.is_action_pressed("time_skip"):
		day_night.speed_mult = 1.0 if day_night.speed_mult > 1.0 else 60.0
	elif event.is_action_pressed("toggle_help"):
		hud.toggle_help()
	elif event.is_action_pressed("fullscreen"):
		var fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fs else DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and not tour:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _interact() -> void:
	if driving:
		driving = false
		vehicle.driving = false
		# Driver door is on the truck's left, which is +X when facing +Z.
		player.global_position = ground(vehicle.global_position + vehicle.global_basis.x * 2.6) + Vector3.UP * 0.3
		player.reset_physics_interpolation()
		player.set_active(true)
		rig.set_target(player, false)
		world_colliders.focus = player
		ambience.listener = player
	elif player.global_position.distance_to(vehicle.global_position) < 4.5:
		driving = true
		vehicle.driving = true
		player.set_active(false)
		rig.set_target(vehicle, true)
		world_colliders.focus = vehicle
		ambience.listener = vehicle


func _on_beacon_collected(_b: Beacon) -> void:
	found += 1
	if found == beacons.size():
		hud.toast("All %d beacons found!" % found)
		for i in 5:
			Fx.spawn(Fx.FIREWORKS, self, focus_node().global_position + Vector3(randf_range(-8, 8), 6, randf_range(-8, 8)), 2.0)
	else:
		hud.toast("Beacon %d / %d" % [found, beacons.size()])


# ---------------------------------------------------------------- per frame

func _physics_process(_dt: float) -> void:
	if driving:
		player.global_position = vehicle.global_position
	for n in [player, vehicle]:
		if n.global_position.y < -80.0:   # fell out of the world
			n.global_position = ground(spawn + Vector3(0, 0, 18)) + Vector3.UP * 2.0
			n.reset_physics_interpolation()


func _process(_dt: float) -> void:
	var f := focus_node()
	var remaining: Array[Vector3] = []
	for b in beacons:
		if not b.found:
			remaining.append(b.global_position)
	hud.compass.heading = -rig.yaw
	hud.compass.origin = f.global_position
	hud.compass.markers = remaining
	hud.compass.queue_redraw()

	var lines := ["Beacons  %d / %d" % [found, beacons.size()],
		"%s%s" % [day_night.clock(), "  x60" if day_night.speed_mult > 1.0 else ""]]
	if driving:
		lines.append("%d km/h" % int(absf(vehicle.forward_speed()) * 3.6))
	if Engine.get_write_movie_path().is_empty():   # meaningless while Movie Maker records
		lines.append("%d fps" % Engine.get_frames_per_second())
	hud.set_stats("\n".join(lines))

	var prompt := ""
	if driving:
		prompt = ""
	elif player.global_position.distance_to(vehicle.global_position) < 4.5:
		prompt = "E  Drive"
	else:
		for n in npcs:
			if n.is_near_player():
				prompt = "%s: \"%s\"" % [n.npc_name, n.line]
				break
	hud.set_prompt(prompt)

	if _fire_light:
		_fire_light.light_energy = 2.4 + sin(Time.get_ticks_msec() * 0.023) * 0.3 + randf() * 0.25


# ---------------------------------------------------------------- camp

func _build_camp(c: Vector3) -> void:
	var canvas := [Color(0.82, 0.74, 0.58), Color(0.55, 0.62, 0.45), Color(0.72, 0.45, 0.3)]
	var center := ground(c)
	# Fire pit
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.4, 0.39, 0.37)
	for i in 9:
		var a := TAU * i / 9.0
		var s := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.22
		sm.height = 0.3
		sm.material = stone
		s.mesh = sm
		camp.add_child(s)
		s.global_position = center + Vector3(cos(a), 0.05, sin(a)) * 0.85
	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color(1.0, 0.55, 0.2)
	_fire_light.omni_range = 16.0
	_fire_light.shadow_enabled = true
	camp.add_child(_fire_light)
	_fire_light.global_position = center + Vector3.UP * 1.1
	var fire := _make_fire()
	camp.add_child(fire)
	fire.global_position = center + Vector3.UP * 0.2
	Sfx.loop_3d(fire, Sfx.FIRE, 5.0, 45.0, 6.0)

	# Tents facing the fire, plus some crates. Static colliders also feed the navmesh bake.
	for i in 5:
		var a := TAU * i / 5.0 + 0.3
		var pos := ground(c + Vector3(cos(a), 0, sin(a)) * 12.0)
		var tent := StaticBody3D.new()
		var mesh := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(2.8, 1.9, 3.4)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = canvas[i % canvas.size()]
		mat.roughness = 0.95
		pm.material = mat
		mesh.mesh = pm
		mesh.position.y = 0.95
		tent.add_child(mesh)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.6, 1.8, 3.4)
		cs.shape = box
		cs.position.y = 0.9
		tent.add_child(cs)
		camp.add_child(tent)
		tent.global_position = pos
		tent.look_at(Vector3(center.x, pos.y, center.z), Vector3.UP)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.31, 0.18)
	for i in 4:
		var crate := StaticBody3D.new()
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE * 0.9
		bm.material = wood
		mi.mesh = bm
		crate.add_child(mi)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3.ONE * 0.9
		cs.shape = box
		crate.add_child(cs)
		camp.add_child(crate)
		crate.global_position = ground(c + Vector3(-5.5 + i * 0.95, 0, -16.0 + (i % 2) * 0.5)) + Vector3.UP * 0.45
		crate.rotation.y = i * 0.4


func _make_fire() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 60
	p.lifetime = 0.9
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.3
	m.direction = Vector3.UP
	m.spread = 12.0
	m.initial_velocity_min = 0.6
	m.initial_velocity_max = 1.4
	m.gravity = Vector3(0, 1.6, 0)
	m.scale_min = 0.6
	m.scale_max = 1.1
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1.0))
	curve.add_point(Vector2(1, 0.2))
	var ct := CurveTexture.new()
	ct.curve = curve
	m.scale_curve = ct
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	g.set_color(1, Color(0.6, 0.1, 0.05, 0.0))
	g.add_point(0.4, Color(1.0, 0.45, 0.1, 0.9))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	p.process_material = m
	p.draw_pass_1 = Vehicle._soft_quad(Vector2(0.9, 0.9), true)
	return p


# ---------------------------------------------------------------- scripted check

func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shot(dir: String, shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join(shot_name + ".png"))
	print("[tour] saved %s.png" % shot_name)


func _run_tour() -> void:
	var dir := ProjectSettings.globalize_path("res://shots")
	DirAccess.make_dir_recursive_absolute(dir)
	FileAccess.open(dir.path_join(".gdignore"), FileAccess.WRITE)
	var rec := AudioEffectRecord.new()   # the whole mix goes to shots/tour_audio.wav
	var record := not "--no-record" in OS.get_cmdline_user_args()
	if "--mute" in OS.get_cmdline_user_args():
		AudioServer.set_bus_volume_db(0, -80.0)   # silent output; record taps before the master fader
	if record:
		AudioServer.add_bus_effect(0, rec)
		rec.set_recording_active(true)
	print("[tour] physics engine setting: ", ProjectSettings.get_setting("physics/3d/physics_engine"))
	print("[tour] terrain: %d regions, height range %s, colliders streamed from %d trees/rocks" % [terrain.data.get_region_count(), terrain.data.get_height_range(), world_colliders.count()])
	await _wait(3.0)
	await _shot(dir, "01_spawn")
	_audio_report("camp")
	# Close-up of the camp: wandering villagers and the two sitting at the fire.
	rig.target = null
	rig.global_position = ground(spawn + Vector3(6.0, 0, 6.0)) + Vector3.UP * 2.4
	rig.rotation = Vector3(-0.28, PI * 0.25, 0.0)
	rig.arm.spring_length = 0.0
	await _wait(0.5)
	await _shot(dir, "01b_camp")
	rig.set_target(player, false)
	rig.snap()

	var p0 := player.global_position
	Input.action_press("move_forward")
	await _wait(2.0)
	Input.action_release("move_forward")
	print("[tour] walked %.1f m in 2 s" % p0.distance_to(player.global_position))

	player.global_position = vehicle.global_position + vehicle.global_basis.x * 2.6
	_interact()
	print("[tour] driving=%s" % driving)
	await _wait(0.5)
	var v0 := vehicle.global_position
	var yaw0 := CameraRig.heading_of(vehicle)
	Input.action_press("move_forward")
	await _wait(4.0)
	print("[tour] truck covered %.1f m in 4 s, now %d km/h" % [v0.distance_to(vehicle.global_position), int(vehicle.forward_speed() * 3.6)])
	await _shot(dir, "02_driving")
	_audio_report("driving")
	Input.action_press("move_right")
	var peak_skid := 0.0
	var turn_end := Time.get_ticks_msec() + 1500
	while Time.get_ticks_msec() < turn_end:
		await get_tree().physics_frame
		peak_skid = maxf(peak_skid, vehicle.skid)
	_audio_report("hard turn")
	print("[tour]   peak tyre squeal during the turn: %.2f, truck upright %.2f (1 = level, <0.5 = rolled)" % [peak_skid, vehicle.global_basis.y.dot(Vector3.UP)])
	Input.action_release("move_right")
	Input.action_release("move_forward")
	print("[tour] steering right turned heading by %.0f deg (negative = clockwise/right)" % rad_to_deg(wrapf(CameraRig.heading_of(vehicle) - yaw0, -PI, PI)))
	await _wait(1.5)

	var walked := []
	for n in npcs:
		walked.append(snappedf(n.travelled, 0.1))
	print("[tour] navmesh ready=%s (%d ms), villagers walked (m): %s" % [nav.ready_for_agents, nav.bake_ms, walked])

	# Park facing a lowland beacon, then drive through it.
	var target: Beacon = beacons[beacons.size() - 1]
	var dir_xz := Vector3(1, 0, 0.3).normalized()
	var park := ground(target.global_position - dir_xz * 22.0) + Vector3.UP * 1.0
	vehicle.global_transform = Transform3D(Basis.looking_at(-dir_xz, Vector3.UP), park)
	vehicle.linear_velocity = Vector3.ZERO
	vehicle.angular_velocity = Vector3.ZERO
	vehicle.reset_physics_interpolation()
	rig.set_target(vehicle, true)
	rig.pitch = -0.15
	rig.snap()
	await _wait(1.5)
	await _shot(dir, "03_beacon")
	_audio_report("beacon/coast")
	vehicle.global_position = target.global_position + Vector3.UP * 1.0
	vehicle.reset_physics_interpolation()
	await _wait(0.7)
	await _shot(dir, "04_collect")
	_audio_report("collect")
	print("[tour] beacons found: %d" % found)

	rig.target = null
	rig.global_position = spawn + Vector3(0, 260, 520)
	rig.rotation = Vector3(-0.42, 0.0, 0.0)
	rig.arm.spring_length = 0.0
	ambience.listener = rig
	await _wait(2.0)
	await _shot(dir, "05_aerial")
	_audio_report("aerial")
	ambience.listener = vehicle

	day_night.hours = 21.0
	vehicle.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), ground(spawn + Vector3(12, 0, 14)) + Vector3.UP * 0.6)
	vehicle.reset_physics_interpolation()
	vehicle.set_lights(true)
	rig.set_target(vehicle, true)
	rig.yaw += PI * 0.75
	rig.snap()
	await _wait(2.0)
	await _shot(dir, "06_night")
	_audio_report("night camp")
	print("[tour] fps at end: %d" % Engine.get_frames_per_second())
	if record:
		rec.set_recording_active(false)
		rec.get_recording().save_to_wav(dir.path_join("tour_audio.wav"))
		print("[tour] saved tour_audio.wav")
	get_tree().quit()


## 5-second scripted drive past the camp toward the mountain, for recording with
## `--write-movie` (see run.ps1 -Clip). Movie Maker steps time per frame, so timing is exact.
func _run_clip() -> void:
	hud.toggle_help()
	var start := ground(spawn + Vector3(-20.0, 0.0, 48.0)) + Vector3.UP * 0.6
	vehicle.global_transform = Transform3D(Basis(Vector3.UP, PI), start)   # facing north (-Z)
	vehicle.reset_physics_interpolation()
	player.global_position = vehicle.global_position + vehicle.global_basis.x * 2.6
	_interact()
	rig.pitch = -0.18
	rig.snap()
	Input.action_press("move_forward")
	await _wait(2.2)
	Input.action_press("move_right", 0.45)   # ease toward the camp
	await _wait(1.3)
	Input.action_release("move_right")
	await _wait(1.5)
	Input.action_release("move_forward")
	print("[clip] end: %d km/h, truck upright %.2f" % [int(vehicle.forward_speed() * 3.6), vehicle.global_basis.y.dot(Vector3.UP)])
	get_tree().quit()


func _audio_report(label: String) -> void:
	var peaks := []
	for b in ["Master", "SFX", "Ambience"]:
		var i := AudioServer.get_bus_index(b)
		peaks.append("%s %.0f" % [b, maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0))])
	print("[tour] audio @ %-12s peak dB: %s | engine %s pitch %.2f | skid %.2f | shore %.2f | %d fps" % [label, ", ".join(peaks),
		"on" if vehicle.engine_audio.playing else "off", vehicle.engine_audio.pitch_scale, vehicle.skid, ambience.shore,
		Engine.get_frames_per_second()])
	print("[tour]   frame cost: process %.1f ms, physics %.1f ms" % [Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
