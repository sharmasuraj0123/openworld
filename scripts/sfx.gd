class_name Sfx
extends RefCounted
## Sound library + helpers. Kenney samples (CC0) in audio/kenney, synthesized loops in audio/synth
## (regenerate with tools/make_audio.gd).

const ENGINE := preload("res://audio/kenney/engine.ogg")
const SKID := preload("res://audio/kenney/skid.ogg")
const IMPACT := preload("res://audio/kenney/impact.ogg")
const STEPS := preload("res://audio/kenney/walking.ogg")
const JUMP := preload("res://audio/kenney/jump.ogg")
const LAND := preload("res://audio/kenney/land.ogg")
const COIN := preload("res://audio/kenney/coin.ogg")
const WIND := preload("res://audio/synth/wind.wav")
const SURF := preload("res://audio/synth/surf.wav")
const FIRE := preload("res://audio/synth/fire.wav")
const CRICKETS := preload("res://audio/synth/crickets.wav")
const HUM := preload("res://audio/synth/beacon_hum.wav")
const FIREWORK := preload("res://audio/synth/firework.wav")
const SPLASH := preload("res://audio/synth/splash.wav")
const CHIME := preload("res://audio/synth/chime.wav")

const BUS_SFX := &"SFX"
const BUS_AMBIENCE := &"Ambience"


static func ensure_buses() -> void:
	for b in [BUS_SFX, BUS_AMBIENCE]:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, &"Master")
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(BUS_AMBIENCE), -3.0)
	# Stacked one-shots (collect chime + coin + fireworks) can sum past 0 dBFS; keep the master clean.
	if AudioServer.get_bus_effect_count(0) == 0:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -1.0
		AudioServer.add_bus_effect(0, limiter)


## A looping positional source parented to `parent` (starts playing unless autoplay is false).
static func loop_3d(parent: Node3D, stream: AudioStream, unit_size := 8.0, max_distance := 120.0,
		volume_db := 0.0, autoplay := true) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.bus = BUS_SFX
	p.unit_size = unit_size
	p.max_distance = max_distance
	p.volume_db = volume_db
	p.autoplay = autoplay
	parent.add_child(p)
	return p


## A looping non-positional bed on the Ambience bus.
static func loop_2d(parent: Node, stream: AudioStream, volume_db := -80.0) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = BUS_AMBIENCE
	p.volume_db = volume_db
	p.autoplay = true
	parent.add_child(p)
	return p


## Fire-and-forget positional sound that frees itself.
static func at(stream: AudioStream, parent: Node, pos: Vector3, volume_db := 0.0, pitch := 1.0, unit_size := 10.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.bus = BUS_SFX
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.unit_size = unit_size
	p.max_distance = 400.0
	parent.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


## Fire-and-forget non-positional sound (UI-ish feedback).
static func ui(stream: AudioStream, parent: Node, volume_db := 0.0, pitch := 1.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = BUS_SFX
	p.volume_db = volume_db
	p.pitch_scale = pitch
	parent.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
