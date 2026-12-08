class_name KayKit
extends RefCounted
## Helpers for the KayKit Adventurers characters (art/kaykit, CC0): scale, looping clips, hidden weapons.

const SCALE := 1.1   # ~1.7 m tall
const LOOPS := ["Idle", "Walking_A", "Walking_B", "Running_A", "Running_B", "Jump_Idle",
	"Sit_Floor_Idle", "Sit_Chair_Idle", "Lie_Idle"]


## Instance a character under `parent`, facing the parent's -Z (our forward). Returns its AnimationPlayer.
static func spawn(scene: PackedScene, parent: Node3D) -> AnimationPlayer:
	var m: Node3D = scene.instantiate()
	m.name = "Model"
	m.scale = Vector3.ONE * SCALE
	m.rotation.y = PI   # glTF characters face +Z
	parent.add_child(m)
	# Explorers and villagers, not fighters: hide the weapons and shields held in the hand slots.
	for slot in m.find_children("handslot*", "BoneAttachment3D", true, false):
		for c in slot.get_children():
			c.visible = false
	var ap: AnimationPlayer = m.find_child("AnimationPlayer", true, false)
	for n in LOOPS:
		if ap.has_animation(n):
			ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	return ap


static func play(ap: AnimationPlayer, clip: String, speed := 1.0, blend := 0.2) -> void:
	if ap.current_animation != clip:
		ap.play(clip, blend)
	ap.speed_scale = speed
