class_name Hud
extends CanvasLayer
## Compass with beacon markers, stats, context prompt, toasts and a help panel.

const HELP := """WASD  move / drive        Mouse  look        Wheel  zoom
Shift  sprint   Space  jump / handbrake   E  enter / exit truck
R  flip truck   L  headlights   F  firework   T  fast time   H  help
Esc  free mouse   F11  fullscreen"""

var total := 0
var found := 0
var compass: Compass
var _stats: Label
var _prompt: Label
var _toast: Label
var _help: Label
var _toast_tw: Tween


class Compass extends Control:
	var heading := 0.0              # bearing the camera faces, radians (0 = north/-Z)
	var origin := Vector3.ZERO
	var markers: Array[Vector3] = []

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var font := get_theme_default_font()
		var fov := deg_to_rad(120.0)
		draw_rect(Rect2(0, 0, w, h), Color(0, 0, 0, 0.35))
		for deg in range(0, 360, 15):
			var rel := wrapf(deg_to_rad(deg) - heading, -PI, PI)
			if absf(rel) > fov * 0.5:
				continue
			var x := w * 0.5 + rel / (fov * 0.5) * w * 0.5
			var major := deg % 45 == 0
			draw_line(Vector2(x, h - 3), Vector2(x, h - (11 if major else 6)), Color(1, 1, 1, 0.7), 2.0)
			if deg % 90 == 0:
				draw_string(font, Vector2(x - 5, 17), "NESW"[deg / 90], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
		var nearest := INF
		for m in markers:
			nearest = minf(nearest, Vector2(m.x - origin.x, m.z - origin.z).length())
		for m in markers:
			var d := Vector2(m.x - origin.x, m.z - origin.z)
			var rel := wrapf(atan2(d.x, -d.y) - heading, -PI, PI)
			var x := w * 0.5 + clampf(rel / (fov * 0.5), -1.0, 1.0) * w * 0.5
			var is_near := is_equal_approx(d.length(), nearest)
			var r := 7.0 if is_near else 5.0
			var c := Color(1.0, 0.78, 0.3) if is_near else Color(1.0, 0.78, 0.3, 0.55)
			draw_colored_polygon(PackedVector2Array([Vector2(x, h * 0.5 - r), Vector2(x + r, h * 0.5), Vector2(x, h * 0.5 + r), Vector2(x - r, h * 0.5)]), c)
			if is_near:
				draw_string(font, Vector2(x + 10, h * 0.5 + 5), "%d m" % int(d.length()), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, c)
		draw_line(Vector2(w * 0.5, 0), Vector2(w * 0.5, 5), Color.WHITE, 2.0)


func _ready() -> void:
	var ls := LabelSettings.new()
	ls.font_size = 16
	ls.outline_size = 6
	ls.outline_color = Color(0, 0, 0, 0.75)

	compass = Compass.new()
	add_child(compass)
	compass.custom_minimum_size = Vector2(560, 30)
	compass.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 14)

	_stats = _label(ls, Control.PRESET_TOP_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT)
	_stats.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_help = _label(ls, Control.PRESET_BOTTOM_LEFT, HORIZONTAL_ALIGNMENT_LEFT)
	_help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_help.text = HELP
	_help.modulate.a = 0.85

	var big := ls.duplicate() as LabelSettings
	big.font_size = 20
	_prompt = _label(big, Control.PRESET_CENTER_BOTTOM, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.offset_bottom = -70

	var huge := ls.duplicate() as LabelSettings
	huge.font_size = 30
	huge.font_color = Color(1.0, 0.85, 0.45)
	_toast = _label(huge, Control.PRESET_CENTER_TOP, HORIZONTAL_ALIGNMENT_CENTER)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_top = 70
	_toast.modulate.a = 0.0


func _label(ls: LabelSettings, preset: int, align: int) -> Label:
	var l := Label.new()
	l.label_settings = ls
	l.horizontal_alignment = align
	add_child(l)
	l.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 18)
	return l


func set_stats(text: String) -> void:
	_stats.text = text


func set_prompt(text: String) -> void:
	_prompt.text = text


func toast(text: String) -> void:
	_toast.text = text
	if _toast_tw:
		_toast_tw.kill()
	_toast_tw = create_tween()
	_toast_tw.tween_property(_toast, "modulate:a", 1.0, 0.2)
	_toast_tw.tween_interval(2.5)
	_toast_tw.tween_property(_toast, "modulate:a", 0.0, 0.8)


func toggle_help() -> void:
	_help.visible = not _help.visible
