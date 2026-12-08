class_name Player
extends CharacterBody3D
## On-foot explorer: camera-relative movement, sprint, jump, and swimming at sea level.

const WALK := 4.5
const RUN := 9.5
const JUMP := 5.2
const SWIM_DEPTH := 1.25

var rig: CameraRig
var controllable := true
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _bob := 0.0

@onready var body: Node3D = $Body


func _physics_process(dt: float) -> void:
	if not controllable:
		return
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := Basis(Vector3.UP, rig.yaw if rig else 0.0) * Vector3(input.x, 0.0, input.y)
	var swimming := global_position.y < -SWIM_DEPTH
	var speed := (RUN if Input.is_action_pressed("sprint") else WALK) * (0.45 if swimming else 1.0)
	var k := 1.0 - exp(-(10.0 if is_on_floor() or swimming else 3.0) * dt)
	velocity.x = lerpf(velocity.x, dir.x * speed, k)
	velocity.z = lerpf(velocity.z, dir.z * speed, k)
	if swimming:
		velocity.y = lerpf(velocity.y, (-SWIM_DEPTH - global_position.y) * 3.0, 1.0 - exp(-4.0 * dt))
	elif not is_on_floor():
		velocity.y -= gravity * dt
	elif Input.is_action_just_pressed("jump"):
		velocity.y = JUMP
	move_and_slide()

	var flat := Vector2(velocity.x, velocity.z)
	if flat.length() > 0.3:
		body.rotation.y = lerp_angle(body.rotation.y, atan2(-velocity.x, -velocity.z), 1.0 - exp(-12.0 * dt))
	_bob += flat.length() * dt * 2.2
	body.position.y = absf(sin(_bob)) * 0.06 * clampf(flat.length() / RUN, 0.0, 1.0) if is_on_floor() else 0.0


func set_active(on: bool) -> void:
	controllable = on
	visible = on
	collision_layer = 2 if on else 0
	collision_mask = 7 if on else 0
	velocity = Vector3.ZERO
