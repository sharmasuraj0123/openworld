class_name CameraRig
extends Node3D
## Third-person orbit camera. Mouse orbits; in a vehicle it drifts back behind the car.

@export var mouse_sensitivity := 0.0025

var target: Node3D
var vehicle_mode := false
var yaw := 0.0
var pitch := -0.22
var distance := 4.5
var _idle := 10.0

@onready var arm: SpringArm3D = $Arm
@onready var camera: Camera3D = $Arm/Camera3D


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * mouse_sensitivity
		pitch = clampf(pitch - event.relative.y * mouse_sensitivity, -1.35, 0.6)
		_idle = 0.0
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(2.0, distance * 0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(30.0, distance * 1.1)


func set_target(t: Node3D, is_vehicle: bool) -> void:
	target = t
	vehicle_mode = is_vehicle
	distance = 8.5 if is_vehicle else 4.5
	_idle = 10.0
	if is_vehicle:
		yaw = heading_of(t)


func snap() -> void:
	if target:
		global_position = _target_point()
		rotation = Vector3(pitch, yaw, 0.0)
		arm.spring_length = distance


static func heading_of(n: Node3D) -> float:
	# Yaw that makes the camera look along the node's +Z (vehicle forward).
	var f := n.global_basis.z
	return atan2(-f.x, -f.z)


func _target_point() -> Vector3:
	return target.get_global_transform_interpolated().origin + Vector3.UP * (1.9 if vehicle_mode else 1.5)


func _process(dt: float) -> void:
	if not target:
		return
	_idle += dt
	global_position = global_position.lerp(_target_point(), 1.0 - exp(-dt * 14.0))
	if vehicle_mode and _idle > 1.2 and target is RigidBody3D:
		var spd: float = (target as RigidBody3D).linear_velocity.length()
		yaw = lerp_angle(yaw, heading_of(target), 1.0 - exp(-dt * clampf(spd * 0.15, 0.0, 3.0)))
		pitch = lerpf(pitch, -0.2, 1.0 - exp(-dt * 1.5))
	rotation = Vector3(pitch, yaw, 0.0)
	arm.spring_length = lerpf(arm.spring_length, distance, 1.0 - exp(-dt * 6.0))
	# Keep the lens above the sea surface.
	if camera.global_position.y < 0.5:
		global_position.y += 0.5 - camera.global_position.y
