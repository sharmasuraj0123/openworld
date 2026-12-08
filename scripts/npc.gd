class_name Npc
extends CharacterBody3D
## Camp villager. Wanders the Recast-baked navmesh around home; stops to face the player.

const SPEED := 1.6

var home := Vector3.ZERO
var wander_radius := 30.0
var npc_name := "Villager"
var line := ""
var color := Color.WHITE
var player: Node3D
var travelled := 0.0
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _wait := 0.0
var _rng := RandomNumberGenerator.new()

@onready var agent: NavigationAgent3D = $NavigationAgent3D
@onready var body: Node3D = $Body


func _ready() -> void:
	_rng.randomize()
	_wait = _rng.randf_range(0.5, 3.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	($Body/Torso as MeshInstance3D).material_override = mat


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
	var want := Vector3.ZERO
	if is_near_player():
		_face(player.global_position - global_position, dt)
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
	var k := 1.0 - exp(-8.0 * dt)
	velocity.x = lerpf(velocity.x, want.x, k)
	velocity.z = lerpf(velocity.z, want.z, k)
	velocity.y = 0.0 if is_on_floor() else velocity.y - gravity * dt
	move_and_slide()
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	travelled += flat.length() * dt
	if flat.length() > 0.2:
		_face(flat, dt)


func _face(dir: Vector3, dt: float) -> void:
	body.rotation.y = lerp_angle(body.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-8.0 * dt))
