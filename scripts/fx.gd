class_name Fx
extends RefCounted
## Effekseer one-shots. Effects are the CC0 samples shipped with the Effekseer editor.

const FIREWORKS := preload("res://effects/00_Basic/Simple_Turbulence_Fireworks.efkefc")
const HIT := preload("res://effects/02_Tktk03/ToonHit.efkefc")
const SPLASH := preload("res://effects/02_Tktk03/ToonWater.efkefc")
const AURA := preload("res://effects/00_Version16/Aura01.efkefc")


static func spawn(effect: Resource, parent: Node, pos: Vector3, size := 1.0) -> EffekseerEmitter3D:
	var e := EffekseerEmitter3D.new()
	e.effect = effect
	e.autoplay = true
	e.autofree = true
	parent.add_child(e)
	e.global_position = pos
	e.scale = Vector3.ONE * size
	# Matching sound for effects that always have one.
	if effect == FIREWORKS:
		Sfx.at(Sfx.FIREWORK, parent, pos, 0.0, randf_range(0.9, 1.1), 25.0)
	elif effect == SPLASH:
		Sfx.at(Sfx.SPLASH, parent, pos, 0.0)
	return e
