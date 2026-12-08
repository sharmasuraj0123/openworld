extends MeshInstance3D
## The ocean plane follows the camera so it always reaches the horizon.


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		global_position = Vector3(snappedf(cam.global_position.x, 64.0), 0.0, snappedf(cam.global_position.z, 64.0))
