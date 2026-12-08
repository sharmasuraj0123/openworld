# Builds the island offline and saves it as normal project data, so the editor can open and
# hand-sculpt it with Terrain3D's tools afterwards:
#   world/terrain/*.res          Terrain3D regions (height, control, foliage instances)
#   world/terrain_assets.tres    textures + foliage meshes
#   world/terrain_material.tres  auto-shader settings
#   world/props/*.tscn           low-poly tree meshes used by the instancer
#   world/world_info.json        spawn, camp and beacon locations read by main.gd
# Run:  godot --headless --path . --script res://tools/build_world.gd
extends SceneTree

const SIZE := 2048            # metres per side, 1 m per vertex
const HALF := SIZE / 2
const SEED := 20261208
const SEA_FLOOR := -26.0
const DATA_DIR := "res://world/terrain"
const BEACON_COUNT := 12

# Texture ids
const TEX_CLIFF := 0
const TEX_GRASS := 1
const TEX_SAND := 2
# Foliage mesh ids
const MESH_GRASS := 0
const MESH_PINE := 1
const MESH_OAK := 2
const MESH_ROCK_A := 3
const MESH_ROCK_B := 4
const MESH_ROCK_C := 5

var heights := PackedFloat32Array()
# Trunks and big rocks as [x, y, z, radius, kind(0 tree / 1 rock)]. The instancer has no
# collision, so main.gd streams pooled colliders from this list around the player.
var colliders := PackedFloat32Array()
var spawn := Vector3.ZERO
var beacons: Array[Vector3] = []
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_run()


func _run() -> void:
	rng.seed = SEED
	var t := Time.get_ticks_msec()
	_generate_heights()
	_log("heightmap", t)

	t = Time.get_ticks_msec()
	spawn = _find_spawn()
	_flatten(Vector2(spawn.x, spawn.z), 38.0, 95.0)
	spawn.y = h_at(spawn.x, spawn.z)
	beacons = _pick_beacons()
	_log("spawn + beacons", t)

	t = Time.get_ticks_msec()
	_build_props()
	var terrain := Terrain3D.new()
	terrain.name = "Terrain3D"
	terrain.vertex_spacing = 1.0  # default 256 m regions -> 8 x 8 grid
	terrain.material = _make_material()
	terrain.assets = _make_assets()
	terrain.free_editor_textures = false
	root.add_child(terrain)
	# Terrain3D finishes setting up its data and instancer on the next frames.
	for i in 3:
		await process_frame
	var height_img := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, heights.to_byte_array())
	var control_img := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, _control_map().to_byte_array())
	terrain.data.import_images([height_img, control_img, null], Vector3(-HALF, 0, -HALF), 0.0, 1.0)
	_log("terrain import", t)

	t = Time.get_ticks_msec()
	var counts := _scatter_foliage(terrain)
	_log("foliage %s" % [counts], t)

	t = Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DATA_DIR))
	for f in DirAccess.get_files_at(DATA_DIR):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DATA_DIR.path_join(f)))
	terrain.data.save_directory(DATA_DIR)
	ResourceSaver.save(terrain.material, "res://world/terrain_material.tres")
	ResourceSaver.save(terrain.assets, "res://world/terrain_assets.tres")
	_save_info()
	_log("save", t)
	print("build_world: done. spawn=%s, beacons=%d, height range=%s" % [spawn, beacons.size(), terrain.data.get_height_range()])
	quit()


func _log(what: String, t0: int) -> void:
	print("  %-28s %6d ms" % [what, Time.get_ticks_msec() - t0])


# ---------------------------------------------------------------- heights

func _noise(seed_off: int, freq: float, octaves: int, kind := FastNoiseLite.FRACTAL_FBM) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = SEED + seed_off
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_type = kind
	n.fractal_octaves = octaves
	return n


func _generate_heights() -> void:
	var hills := _noise(1, 0.0018, 5)
	var ridges := _noise(2, 0.0012, 5, FastNoiseLite.FRACTAL_RIDGED)
	var ranges := _noise(3, 0.0008, 2)
	var coast := _noise(4, 0.0030, 3)
	heights.resize(SIZE * SIZE)
	var radius := HALF * 0.92
	for z in SIZE:
		var wz := float(z - HALF)
		for x in SIZE:
			var wx := float(x - HALF)
			var d := sqrt(wx * wx + wz * wz) / radius + coast.get_noise_2d(wx, wz) * 0.13
			var island := smoothstep(1.0, 0.6, d)
			var hill := 0.5 + 0.5 * hills.get_noise_2d(wx, wz)
			var r := 0.5 + 0.5 * ridges.get_noise_2d(wx, wz)
			var mtn := smoothstep(-0.05, 0.45, ranges.get_noise_2d(wx, wz))
			var land := 16.0 + hill * 52.0 + pow(r, 2.4) * mtn * 210.0
			heights[z * SIZE + x] = lerpf(SEA_FLOOR, land, island)


func h_at(wx: float, wz: float) -> float:
	var x := clampi(int(round(wx)) + HALF, 0, SIZE - 1)
	var z := clampi(int(round(wz)) + HALF, 0, SIZE - 1)
	return heights[z * SIZE + x]


func normal_at(wx: float, wz: float) -> Vector3:
	return Vector3(h_at(wx - 1, wz) - h_at(wx + 1, wz), 2.0, h_at(wx, wz - 1) - h_at(wx, wz + 1)).normalized()


func _find_spawn() -> Vector3:
	# Gentle, mid-height ground within 600 m of the centre, away from big slopes.
	var best := Vector3.ZERO
	var best_score := INF
	for z in range(-600, 601, 24):
		for x in range(-600, 601, 24):
			var h := h_at(x, z)
			if h < 22.0:
				continue
			var rough := 0.0
			for o in [Vector2(30, 0), Vector2(-30, 0), Vector2(0, 30), Vector2(0, -30)]:
				rough += absf(h_at(x + o.x, z + o.y) - h)
			var score := rough * 2.0 + absf(h - 40.0) + Vector2(x, z).length() * 0.02
			if score < best_score:
				best_score = score
				best = Vector3(x, h, z)
	return best


func _flatten(c: Vector2, inner: float, outer: float) -> void:
	var target := 0.0
	var n := 0
	for z in range(-int(inner), int(inner) + 1, 4):
		for x in range(-int(inner), int(inner) + 1, 4):
			target += h_at(c.x + x, c.y + z)
			n += 1
	target /= n
	for z in range(int(c.y - outer), int(c.y + outer) + 1):
		for x in range(int(c.x - outer), int(c.x + outer) + 1):
			var d := Vector2(x, z).distance_to(c)
			var f := smoothstep(outer, inner, d)
			if f > 0.0:
				var i := (z + HALF) * SIZE + (x + HALF)
				heights[i] = lerpf(heights[i], target, f)


func _pick_beacons() -> Array[Vector3]:
	var out: Array[Vector3] = []
	# Three on the highest summits, so the mountains are worth climbing.
	var peaks: Array = []
	for z in range(-HALF + 64, HALF - 64, 16):
		for x in range(-HALF + 64, HALF - 64, 16):
			peaks.append(Vector3(x, h_at(x, z), z))
	peaks.sort_custom(func(a, b): return a.y > b.y)
	for p in peaks:
		if out.size() >= 3:
			break
		if out.all(func(o): return Vector2(o.x, o.z).distance_to(Vector2(p.x, p.z)) > 420.0):
			out.append(p)
	# The rest scattered over reachable land.
	var cands: Array = []
	for z in range(-HALF + 80, HALF - 80, 36):
		for x in range(-HALF + 80, HALF - 80, 36):
			var h := h_at(x, z)
			if h > 4.0 and h < 140.0 and normal_at(x, z).y > 0.86 and Vector2(x, z).distance_to(Vector2(spawn.x, spawn.z)) > 160.0:
				cands.append(Vector3(x, h, z))
	_shuffle(cands)
	for c in cands:
		if out.size() >= BEACON_COUNT:
			break
		if out.all(func(o): return Vector2(o.x, o.z).distance_to(Vector2(c.x, c.z)) > 260.0):
			out.append(c)
	return out


func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = a[i]
		a[i] = a[j]
		a[j] = tmp


# ---------------------------------------------------------------- control map

func _control_map() -> PackedInt32Array:
	# Land: auto-shader (grass on flats, cliff on slopes) + navigable.
	# Shore: sand base with grass blended in above the waterline. Seabed: sand.
	var shore := _noise(5, 0.02, 2)
	var land_px := Terrain3DUtil.enc_auto(true) | Terrain3DUtil.enc_nav(true)
	var sand_base := Terrain3DUtil.enc_base(TEX_SAND) | Terrain3DUtil.enc_overlay(TEX_GRASS)
	var blend_lut := PackedInt32Array()
	for b in 256:
		blend_lut.append(Terrain3DUtil.enc_blend(b))
	var nav := Terrain3DUtil.enc_nav(true)
	var ctrl := PackedInt32Array()
	ctrl.resize(SIZE * SIZE)
	for z in SIZE:
		for x in SIZE:
			var i := z * SIZE + x
			var h := heights[i]
			var line := 2.4 + shore.get_noise_2d(x, z) * 1.2
			if h > line + 2.0:
				ctrl[i] = land_px
			else:
				var b := int(clampf((h - line) / 2.0, 0.0, 1.0) * 255.0)
				ctrl[i] = sand_base | blend_lut[b] | (nav if h > 0.4 else 0)
	return ctrl


# ---------------------------------------------------------------- assets

func _make_material() -> Terrain3DMaterial:
	var m := Terrain3DMaterial.new()
	m.world_background = Terrain3DMaterial.NONE
	m.auto_shader_enabled = true
	m.dual_scaling_enabled = true
	m.macro_variation_enabled = true
	m.set_shader_param("auto_base_texture", TEX_CLIFF)
	m.set_shader_param("auto_overlay_texture", TEX_GRASS)
	m.set_shader_param("auto_slope", 0.55)
	m.set_shader_param("auto_height_reduction", 0.05)
	m.set_shader_param("blend_sharpness", 0.6)
	m.set_shader_param("dual_scale_texture", TEX_CLIFF)
	m.set_shader_param("dual_scale_reduction", 0.3)
	m.set_shader_param("macro_variation1", Color(0.86, 0.87, 0.9))
	m.set_shader_param("macro_variation2", Color(0.92, 0.89, 0.8))
	return m


func _tex(asset_name: String, file: String, uv: float) -> Terrain3DTextureAsset:
	var t := Terrain3DTextureAsset.new()
	t.name = asset_name
	t.albedo_texture = load("res://world/textures/%s_alb_ht.png" % file)
	t.normal_texture = load("res://world/textures/%s_nrm_rgh.png" % file)
	t.uv_scale = uv
	t.ao_strength = 1.0
	return t


func _make_assets() -> Terrain3DAssets:
	var a := Terrain3DAssets.new()
	var cliff := _tex("Cliff", "rock023", 0.1)
	cliff.normal_depth = 1.5
	cliff.displacement_scale = 0.65
	var grass := _tex("Grass", "ground037", 0.1)
	grass.albedo_color = Color(0.68, 0.76, 0.66)
	grass.normal_depth = 1.4
	grass.detiling_rotation = 0.16
	var sand := _tex("Sand", "sand", 0.15)
	a.set_texture_asset(TEX_CLIFF, cliff)
	a.set_texture_asset(TEX_GRASS, grass)
	a.set_texture_asset(TEX_SAND, sand)

	var card_mat := StandardMaterial3D.new()
	card_mat.albedo_texture = load("res://world/textures/grass_card.png")
	card_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	card_mat.alpha_scissor_threshold = 0.4
	card_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	card_mat.vertex_color_use_as_albedo = true
	card_mat.backlight_enabled = true
	card_mat.backlight = Color(0.35, 0.4, 0.2)
	card_mat.roughness = 1.0
	var card := Terrain3DMeshAsset.new()
	card.name = "Grass"
	card.generated_type = Terrain3DMeshAsset.TYPE_TEXTURE_CARD
	card.generated_size = Vector2(1.1, 0.8)
	card.height_offset = 0.4
	card.material_override = card_mat
	card.cast_shadows = RenderingServer.SHADOW_CASTING_SETTING_OFF
	card.lod0_range = 90.0
	a.set_mesh_asset(MESH_GRASS, card)

	a.set_mesh_asset(MESH_PINE, _mesh_asset("Pine", "res://world/props/pine.tscn", 750.0))
	a.set_mesh_asset(MESH_OAK, _mesh_asset("Oak", "res://world/props/oak.tscn", 750.0))
	a.set_mesh_asset(MESH_ROCK_A, _mesh_asset("RockA", "res://world/props/rock_a.tscn", 400.0))
	a.set_mesh_asset(MESH_ROCK_B, _mesh_asset("RockB", "res://world/props/rock_b.tscn", 400.0))
	a.set_mesh_asset(MESH_ROCK_C, _mesh_asset("RockC", "res://world/props/rock_c.tscn", 400.0))
	return a


func _mesh_asset(asset_name: String, scene: String, range_m: float) -> Terrain3DMeshAsset:
	var m := Terrain3DMeshAsset.new()
	m.name = asset_name
	m.scene_file = load(scene)
	m.lod0_range = range_m
	return m


# ---------------------------------------------------------------- props (low-poly meshes)

func _build_props() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://world/props"))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	var bark := Color(0.32, 0.22, 0.14)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	_cone(st, Vector3(0, -0.4, 0), 0.32, 0.16, 3.4, 7, bark)
	_cone(st, Vector3(0, 1.6, 0), 2.4, 0.0, 3.6, 8, Color(0.13, 0.30, 0.16))
	_cone(st, Vector3(0, 3.5, 0), 1.9, 0.0, 3.1, 8, Color(0.15, 0.34, 0.18))
	_cone(st, Vector3(0, 5.2, 0), 1.3, 0.0, 2.7, 8, Color(0.18, 0.38, 0.2))
	_save_prop(st, mat, "pine")

	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	_cone(st, Vector3(0, -0.4, 0), 0.38, 0.22, 3.6, 7, bark)
	_blob(st, Vector3(0, 4.4, 0), Vector3(2.7, 2.2, 2.7), Color(0.27, 0.42, 0.16))
	_blob(st, Vector3(1.1, 5.4, 0.5), Vector3(1.7, 1.5, 1.7), Color(0.31, 0.47, 0.18))
	_blob(st, Vector3(-0.9, 5.0, -0.8), Vector3(1.6, 1.4, 1.6), Color(0.24, 0.39, 0.15))
	_save_prop(st, mat, "oak")

	var rock_mat := StandardMaterial3D.new()
	rock_mat.vertex_color_use_as_albedo = true
	rock_mat.roughness = 0.95
	var noise := _noise(9, 0.9, 2)
	for i in 3:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		_blob(st, Vector3(0, 0.3, 0), Vector3(1.6 + i * 0.4, 1.0 + i * 0.25, 1.3 + i * 0.3), Color(0.45, 0.44, 0.42), noise, i * 10.0)
		_save_prop(st, rock_mat, "rock_" + "abc"[i])


func _save_prop(st: SurfaceTool, mat: Material, prop_name: String) -> void:
	st.generate_normals()
	st.set_material(mat)
	var mesh := st.commit()
	ResourceSaver.save(mesh, "res://world/props/%s_mesh.res" % prop_name)
	mesh = load("res://world/props/%s_mesh.res" % prop_name)
	var root_node := Node3D.new()
	root_node.name = prop_name.capitalize().replace(" ", "")
	var mi := MeshInstance3D.new()
	mi.name = "MeshInstance3D_LOD0"
	mi.mesh = mesh
	root_node.add_child(mi)
	mi.owner = root_node
	var ps := PackedScene.new()
	ps.pack(root_node)
	ResourceSaver.save(ps, "res://world/props/%s.tscn" % prop_name)
	root_node.free()


func _cone(st: SurfaceTool, base: Vector3, r0: float, r1: float, h: float, seg: int, c: Color) -> void:
	st.set_color(c)
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var b0 := base + Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var b1 := base + Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var t0 := base + Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var t1 := base + Vector3(cos(a1) * r1, h, sin(a1) * r1)
		st.add_vertex(b0); st.add_vertex(t1); st.add_vertex(b1)
		if r1 > 0.0:
			st.add_vertex(b0); st.add_vertex(t0); st.add_vertex(t1)
		st.add_vertex(base); st.add_vertex(b0); st.add_vertex(b1)


func _blob(st: SurfaceTool, c: Vector3, r: Vector3, col: Color, noise: FastNoiseLite = null, off := 0.0) -> void:
	# Low-poly UV sphere, optionally lumpy.
	st.set_color(col)
	var lon := 9
	var lat := 6
	var pts := []
	for j in lat + 1:
		var row := []
		var phi := PI * j / lat
		for i in lon:
			var th := TAU * i / lon
			var d := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th))
			var k := 1.0 + (noise.get_noise_3d(d.x + off, d.y, d.z) * 0.35 if noise else rng.randf_range(-0.08, 0.08))
			row.append(c + d * r * k)
		pts.append(row)
	for j in lat:
		for i in lon:
			var a: Vector3 = pts[j][i]
			var b: Vector3 = pts[j][(i + 1) % lon]
			var cc: Vector3 = pts[j + 1][i]
			var dd: Vector3 = pts[j + 1][(i + 1) % lon]
			st.add_vertex(a); st.add_vertex(b); st.add_vertex(cc)
			st.add_vertex(b); st.add_vertex(dd); st.add_vertex(cc)


# ---------------------------------------------------------------- foliage

func _scatter_foliage(terrain: Terrain3D) -> Dictionary:
	var forest := _noise(6, 0.004, 3)
	var meadow := _noise(7, 0.012, 2)
	var keep_out: Array[Vector3] = beacons.duplicate()
	var camp := Vector2(spawn.x, spawn.z)
	var xf := {}
	var cols := {}
	for id in 6:
		var arr: Array[Transform3D] = []
		xf[id] = arr
		cols[id] = PackedColorArray()

	var clear_of := func(x: float, z: float, camp_r: float) -> bool:
		if Vector2(x, z).distance_to(camp) < camp_r:
			return false
		for b in keep_out:
			if Vector2(x - b.x, z - b.z).length() < 9.0:
				return false
		return true

	# Trees
	for z in range(-HALF + 8, HALF - 8, 7):
		for x in range(-HALF + 8, HALF - 8, 7):
			var px := x + rng.randf_range(-3.0, 3.0)
			var pz := z + rng.randf_range(-3.0, 3.0)
			var h := h_at(px, pz)
			if h < 5.0 or h > 175.0:
				continue
			var f := smoothstep(0.0, 0.35, forest.get_noise_2d(px, pz))
			if rng.randf() > f * 0.9 + 0.015:
				continue
			if normal_at(px, pz).y < 0.84 or not clear_of.call(px, pz, 60.0):
				continue
			var id := MESH_PINE if (h > 70.0 or rng.randf() < 0.45) else MESH_OAK
			var s := rng.randf_range(0.75, 1.45)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.15), s))
			xf[id].append(Transform3D(basis, Vector3(px, h - 0.15, pz)))
			cols[id].append(Color.from_hsv(rng.randf_range(0.0, 0.08), 0.15, rng.randf_range(0.85, 1.1)))
			colliders.append_array([px, h, pz, 0.3 * s, 0.0])

	# Rocks: mostly on slopes and high ground
	for z in range(-HALF + 8, HALF - 8, 17):
		for x in range(-HALF + 8, HALF - 8, 17):
			var px := x + rng.randf_range(-8.0, 8.0)
			var pz := z + rng.randf_range(-8.0, 8.0)
			var h := h_at(px, pz)
			if h < 1.0:
				continue
			var ny := normal_at(px, pz).y
			var p := 0.04 + (0.35 if ny < 0.9 else 0.0) + (0.15 if h > 90.0 else 0.0)
			if rng.randf() > p or not clear_of.call(px, pz, 30.0):
				continue
			var id: int = [MESH_ROCK_A, MESH_ROCK_B, MESH_ROCK_C][rng.randi() % 3]
			var s := rng.randf_range(0.4, 2.2)
			var basis := Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4)).scaled(Vector3.ONE * s)
			xf[id].append(Transform3D(basis, Vector3(px, h - 0.3 * s, pz)))
			cols[id].append(Color.from_hsv(0.08, 0.1, rng.randf_range(0.75, 1.1)))
			if s > 0.8:
				colliders.append_array([px, h, pz, (1.3 + (id - MESH_ROCK_A) * 0.4) * s * 0.75, 1.0])

	# Grass: patchy meadows, denser close to camp
	for z in range(-HALF + 4, HALF - 4, 2):
		for x in range(-HALF + 4, HALF - 4, 2):
			var px := x + rng.randf_range(-1.0, 1.0)
			var pz := z + rng.randf_range(-1.0, 1.0)
			var h := h_at(px, pz)
			if h < 4.0 or h > 110.0:
				continue
			var near_camp := Vector2(px, pz).distance_to(camp)
			var m := smoothstep(-0.15, 0.3, meadow.get_noise_2d(px, pz)) * 0.7
			m = maxf(m, smoothstep(140.0, 40.0, near_camp) * 0.8)
			if near_camp < 22.0 or rng.randf() > m:
				continue
			if normal_at(px, pz).y < 0.9:
				continue
			var s := rng.randf_range(0.7, 1.3)
			xf[MESH_GRASS].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s)), Vector3(px, h, pz)))
			cols[MESH_GRASS].append(Color.from_hsv(rng.randf_range(0.17, 0.24), rng.randf_range(0.1, 0.35), rng.randf_range(0.8, 1.05)))

	var counts := {}
	for id in xf:
		if xf[id].size() > 0:
			terrain.instancer.add_transforms(id, xf[id], cols[id])
		counts[["grass", "pine", "oak", "rockA", "rockB", "rockC"][id]] = xf[id].size()
	return counts


# ---------------------------------------------------------------- info

func _save_info() -> void:
	var b := []
	for p in beacons:
		b.append([snappedf(p.x, 0.1), snappedf(p.y, 0.1), snappedf(p.z, 0.1)])
	var info := {
		"size": SIZE,
		"spawn": [spawn.x, spawn.y, spawn.z],
		"beacons": b,
	}
	var f := FileAccess.open("res://world/world_info.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(info, "  "))
	var c := FileAccess.open("res://world/colliders.bin", FileAccess.WRITE)
	c.store_buffer(colliders.to_byte_array())
