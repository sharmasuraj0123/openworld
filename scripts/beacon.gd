class_name Beacon
extends Area3D
## Collectible. Drive or walk into it: Effekseer aura while waiting, fireworks when found.

signal collected(beacon: Beacon)

var found := false
var aura: EffekseerEmitter3D
var hum: AudioStreamPlayer3D

@onready var pillar: MeshInstance3D = $Pillar
@onready var orb: MeshInstance3D = $Orb
@onready var light: OmniLight3D = $Light


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	aura = EffekseerEmitter3D.new()
	aura.effect = Fx.AURA
	aura.autoplay = true
	add_child(aura)
	aura.position.y = 0.4
	aura.finished.connect(func(): if not found: aura.play())
	hum = Sfx.loop_3d(self, Sfx.HUM, 4.0, 70.0, -4.0)
	hum.position.y = 1.6
	hum.pitch_scale = randf_range(0.94, 1.06)   # so two nearby beacons don't phase


func _process(_dt: float) -> void:
	orb.position.y = 1.6 + sin(Time.get_ticks_msec() * 0.002 + global_position.x) * 0.15


func _on_body_entered(b: Node3D) -> void:
	if not found and (b is Player or b is Vehicle):
		collect()


func collect() -> void:
	found = true
	Fx.spawn(Fx.FIREWORKS, get_parent(), global_position + Vector3.UP * 2.0, 1.5)
	aura.stop()
	var tw := create_tween().set_parallel()
	tw.tween_method(func(v: float): pillar.set_instance_shader_parameter("strength", v), 1.0, 0.0, 1.5)
	tw.tween_property(light, "light_energy", 0.0, 1.5)
	tw.tween_property(orb, "scale", Vector3.ONE * 0.01, 0.8)
	tw.tween_property(hum, "volume_db", -60.0, 1.5)
	tw.chain().tween_callback(hum.stop)
	Sfx.ui(Sfx.CHIME, self, -3.0)
	Sfx.ui(Sfx.COIN, self, -10.0)
	collected.emit(self)
