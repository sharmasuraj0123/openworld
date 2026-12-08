# Generates the procedural textures the terrain needs that we don't ship as photos:
#   world/textures/sand_alb_ht.png, sand_nrm_rgh.png  (Terrain3D-packed, 1024², matches ambientCG set)
#   world/textures/grass_card.png                     (alpha-cut grass blades for the foliage cards)
# Run (then re-import):  godot --headless --path . --script res://tools/make_textures.gd
extends SceneTree

const OUT := "res://world/textures/"
const SIZE := 1024


func _initialize() -> void:
	_make_sand()
	_make_grass_card()
	print("make_textures: done")
	quit()


func _make_sand() -> void:
	var fine := FastNoiseLite.new()
	fine.seed = 11
	fine.frequency = 0.08
	fine.fractal_octaves = 3
	var low := FastNoiseLite.new()
	low.seed = 12
	low.frequency = 0.006
	low.fractal_octaves = 2
	var fine_img: Image = fine.get_seamless_image(SIZE, SIZE, false, false, 0.1, true)
	var low_img: Image = low.get_seamless_image(SIZE, SIZE, false, false, 0.1, true)

	var alb := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var bump := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var base := Color(0.80, 0.71, 0.53)
	for y in SIZE:
		for x in SIZE:
			var f: float = fine_img.get_pixel(x, y).r
			var l: float = low_img.get_pixel(x, y).r
			# Wind ripples: periodic across the tile so it stays seamless.
			var ripple := sin(TAU * (float(x) / SIZE * 20.0 + l * 2.5))
			var h := clampf(0.5 + ripple * 0.22 + (f - 0.5) * 0.35, 0.0, 1.0)
			var c := base * (0.86 + 0.18 * f + 0.06 * ripple)
			c.a = h
			alb.set_pixel(x, y, c)
			bump.set_pixel(x, y, Color(h, h, h, 1.0))
	alb.save_png(OUT + "sand_alb_ht.png")

	bump.bump_map_to_normal_map(3.0)
	var nrm := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var n := bump.get_pixel(x, y)
			n.a = 0.92 # roughness
			nrm.set_pixel(x, y, n)
	nrm.save_png(OUT + "sand_nrm_rgh.png")

	# Same import settings as the ambientCG textures so Terrain3D's texture array formats match.
	# Keep only the [params]-relevant lines; Godot assigns fresh UIDs and output paths.
	var lines := FileAccess.get_file_as_string(OUT + "ground037_alb_ht.png.import").split("\n")
	var kept := PackedStringArray()
	for l in lines:
		if not (l.begins_with("uid=") or l.begins_with("path") or l.begins_with("dest_files") or l.begins_with("source_file")):
			kept.append(l)
	for n in ["sand_alb_ht", "sand_nrm_rgh"]:
		var f := FileAccess.open(OUT + n + ".png.import", FileAccess.WRITE)
		f.store_string("\n".join(kept))


func _make_grass_card() -> void:
	var s := 256
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.22, 0.33, 0.12, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var dark := Color(0.16, 0.27, 0.08)
	var light := Color(0.55, 0.68, 0.28)
	for i in 26:
		var x0 := rng.randf_range(20, s - 20)
		var h := rng.randf_range(0.45, 0.97) * s
		var w := rng.randf_range(5.0, 11.0)
		var bend := rng.randf_range(-40.0, 40.0)
		for row in int(h):
			var t := float(row) / h
			var cx := x0 + bend * t * t
			var hw := w * (1.0 - t) * 0.5 + 0.6
			var y := s - 1 - row
			for x in range(int(cx - hw), int(cx + hw) + 1):
				if x >= 0 and x < s:
					var c := dark.lerp(light, t)
					c.a = 1.0
					img.set_pixel(x, y, c)
	img.save_png(OUT + "grass_card.png")
	var f := FileAccess.open(OUT + "grass_card.png.import", FileAccess.WRITE)
	f.store_string("""[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=0
mipmaps/generate=true
process/fix_alpha_border=true
detect_3d/compress_to=0
""")
