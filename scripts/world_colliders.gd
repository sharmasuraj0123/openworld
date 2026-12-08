class_name WorldColliders
extends Node3D
## Terrain3D's foliage instancer renders trees and rocks but gives them no collision.
## This keeps a pool of static colliders on the trunks and big rocks near the player.

const CELL := 32.0
const RADIUS := 48.0
const POOL := 192

var focus: Node3D
var _data := PackedFloat32Array()
var _grid := {}
var _pool: Array[CollisionShape3D] = []
var _cyl: Array[CylinderShape3D] = []
var _sph: Array[SphereShape3D] = []
var _last := Vector3(INF, 0, INF)


func load_file(path: String) -> void:
	_data = FileAccess.get_file_as_bytes(path).to_float32_array()
	for i in range(0, _data.size(), 5):
		var key := Vector2i(floori(_data[i] / CELL), floori(_data[i + 2] / CELL))
		if not _grid.has(key):
			_grid[key] = PackedInt32Array()
		_grid[key].append(i)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	for n in POOL:
		var cs := CollisionShape3D.new()
		cs.disabled = true
		body.add_child(cs)
		_pool.append(cs)
		_cyl.append(CylinderShape3D.new())
		_sph.append(SphereShape3D.new())


func count() -> int:
	return _data.size() / 5


func _physics_process(_dt: float) -> void:
	if not focus or _pool.is_empty():
		return
	var p := focus.global_position
	if Vector2(p.x - _last.x, p.z - _last.z).length() < 4.0:
		return
	_last = p
	var used := 0
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	var reach := ceili(RADIUS / CELL)
	for gz in range(c.y - reach, c.y + reach + 1):
		for gx in range(c.x - reach, c.x + reach + 1):
			var key := Vector2i(gx, gz)
			if not _grid.has(key):
				continue
			for i in _grid[key]:
				if used >= POOL:
					break
				var x := _data[i]
				var z := _data[i + 2]
				if Vector2(x - p.x, z - p.z).length() > RADIUS:
					continue
				var cs := _pool[used]
				var r := _data[i + 3]
				if _data[i + 4] < 0.5:
					_cyl[used].radius = r
					_cyl[used].height = 6.0
					cs.shape = _cyl[used]
					cs.position = Vector3(x, _data[i + 1] + 2.5, z)
				else:
					_sph[used].radius = r
					cs.shape = _sph[used]
					cs.position = Vector3(x, _data[i + 1], z)
				cs.disabled = false
				used += 1
	for j in range(used, POOL):
		_pool[j].disabled = true
