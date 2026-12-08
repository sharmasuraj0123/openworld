class_name Npc
extends CharacterBody3D
## Camp villager (KayKit character). Wanders the Recast-baked navmesh around home, or sits by
## the fire; turns to face and cheers when the player walks up.

const SPEED := 1.6

var home := Vector3.ZERO
var wander_radius := 30.0
var npc_name := "Villager"
var line := ""
var model_scene: PackedScene
var sitter := false
var player: Node3D
var travelled := 0.0
var anim: AnimationPlayer
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _wait := 0.0
var _greeted := false
var _rng := RandomNumberGenerator.new()

@onready var agent: NavigationAgent3D = $NavigationAgent3D
@onready var body: Node3D = $Body


func _ready() -> void:
	_rng.randomize()
	_wait = _rng.randf_range(0.5, 3.0)
	anim = KayKit.spawn(model_scene, body)
	KayKit.play(anim, "Sit_Floor_Idle" if sitter else "Idle")
	anim.seek(_rng.randf() * 2.0, true)


func face_point(p: Vector3) -> void:
	var d := p - global_position
	body.rotation.y = atan2(-d.x, -d.z)


func is_near_player(d := 4.0) -> bool:
	return player and player.visible and global_position.distance_to(player.global_position) < d


func _pick_target() -> bool:
	var map := agent.get_navigation_map()
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return false
	var off := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)) * wander_radius
	agent.target_position = NavigationServer3D.map_get_closest_point(map, home + off)
	return true


func _physics_process(dt: float) -> void:
	velocity.y = 0.0 if is_on_floor() else velocity.y - gravity * dt
	if sitter:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	var want := Vector3.ZERO
	var near := is_near_player()
	if near:
		_face(player.global_position - global_position, dt)
		if not _greeted:
			_greeted = true
			anim.play("Cheer", 0.2)
			anim.speed_scale = 1.0
	elif _wait > 0.0:
		_wait -= dt
		if _wait <= 0.0 and not _pick_target():
			_wait = 1.0
	elif agent.is_navigation_finished():
		_wait = _rng.randf_range(2.0, 6.0)
	else:
		want = agent.get_next_path_position() - global_position
		want.y = 0.0
		want = want.normalized() * SPEED
	if not is_near_player(6.0):
		_greeted = false

	var k := 1.0 - exp(-8.0 * dt)
	velocity.x = lerpf(velocity.x, want.x, k)
	velocity.z = lerpf(velocity.z, want.z, k)
	move_and_slide()
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	travelled += flat.length() * dt
	if flat.length() > 0.2:
		_face(flat, dt)

	if anim.current_animation == "Cheer":
		return
	if flat.length() > 0.3:
		KayKit.play(anim, "Walking_A", flat.length() / 1.8)
	else:
		KayKit.play(anim, "Idle")


func _face(dir: Vector3, dt: float) -> void:
	body.rotation.y = lerp_angle(body.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-8.0 * dt))
