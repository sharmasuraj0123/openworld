class_name NavBaker
extends NavigationRegion3D
## Bakes a navmesh (Godot's Recast-based baker) from Terrain3D faces + camp obstacles.

signal baked

@export var size := Vector3(220, 400, 220)

var terrain: Terrain3D
var ready_for_agents := false
var bake_ms := 0


func bake_around(center: Vector3, obstacles: Node) -> void:
	var nm := NavigationMesh.new()
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_height = 1.75
	nm.agent_radius = 0.5
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 38.0
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.filter_baking_aabb = AABB(-size * 0.5, size)
	nm.filter_baking_aabb_offset = center

	var map := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, nm.cell_size)
	NavigationServer3D.map_set_cell_height(map, nm.cell_height)

	var geo := NavigationMeshSourceGeometryData3D.new()
	if obstacles:
		NavigationServer3D.parse_source_geometry_data(nm, geo, obstacles)
	# require_nav = true: only ground flagged navigable (land, not seabed) by build_world.gd.
	geo.add_faces(terrain.generate_nav_mesh_source_geometry(AABB(center - size * 0.5, size), true), Transform3D.IDENTITY)

	var t0 := Time.get_ticks_msec()
	NavigationServer3D.bake_from_source_geometry_data_async(nm, geo, func():
		navigation_mesh = nm
		ready_for_agents = true
		bake_ms = Time.get_ticks_msec() - t0
		print("navmesh baked in %d ms: %d polygons" % [bake_ms, nm.get_polygon_count()])
		baked.emit())
