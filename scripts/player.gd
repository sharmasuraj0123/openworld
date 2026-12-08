class_name Player
extends CharacterBody3D
## On-foot explorer (KayKit Rogue_Hooded): camera-relative movement, sprint, jump, swimming at sea level.

const WALK := 4.5
const RUN := 9.5
const JUMP := 5.2
const SWIM_DEPTH := 1.25
const MODEL := preload("res://art/kaykit/Rogue_Hooded.glb")

var rig: CameraRig
var controllable := true
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var anim: AnimationPlayer
var _air := 0.0
var _land_lock := 0.0

@onready var body: Node3D = $Body


func _ready() -> void:
	anim = KayKit.spawn(MODEL, body)
	KayKit.play(anim, "Idle")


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
		KayKit.play(anim, "Jump_Start", 1.5, 0.05)
	move_and_slide()

	var flat := Vector2(velocity.x, velocity.z)
	if flat.length() > 0.3:
		body.rotation.y = lerp_angle(body.rotation.y, atan2(-velocity.x, -velocity.z), 1.0 - exp(-12.0 * dt))
	_animate(flat.length(), swimming, dt)


func _animate(spd: float, swimming: bool, dt: float) -> void:
	var grounded := is_on_floor() or swimming
	if grounded:
		if _air > 0.45:
			_land_lock = 0.25
			KayKit.play(anim, "Jump_Land", 1.4, 0.05)
		_air = 0.0
	else:
		_air += dt
	if _land_lock > 0.0:
		_land_lock -= dt
	elif _air > 0.12:
		KayKit.play(anim, "Jump_Idle")
	elif swimming:
		KayKit.play(anim, "Walking_B", 0.7)
	elif spd > 6.5:
		KayKit.play(anim, "Running_A", spd / 7.5)
	elif spd > 3.0:
		KayKit.play(anim, "Running_B", spd / 5.0)
	elif spd > 0.3:
		KayKit.play(anim, "Walking_A", maxf(spd / 1.8, 0.5))
	elif anim.current_animation != "Jump_Start":
		KayKit.play(anim, "Idle")


func set_active(on: bool) -> void:
	controllable = on
	visible = on
	collision_layer = 2 if on else 0
	collision_mask = 7 if on else 0
	velocity = Vector3.ZERO
