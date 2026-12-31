@tool
extends StaticBody3D

## Поющий кристалл: ударили — звенит своей нотой.

signal struck(crystal: Node3D)

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")
const RATE := 22050

@export var color := Color(0.4, 0.9, 1.0)
@export var note := 440.0 ## Гц
@export var height := 2.0

var _paint: StandardMaterial3D
var _tone: AudioStreamWAV


func _ready() -> void:
	collision_layer = 16
	collision_mask = 0
	_paint = LOOK.paint(color, 0.25)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.12
	cone.bottom_radius = 0.55
	cone.height = height
	cone.radial_segments = 6
	LOOK.add(self, cone, Vector3.UP * height * 0.5, _paint)
	LOOK.solid(self, Vector3(0.9, height, 0.9), Vector3.UP * height * 0.5)
	if not Engine.is_editor_hint():
		_tone = _make_tone()


func take_damage(_amount: float, _force: Vector3, _heavy: bool = false) -> void:
	struck.emit(self)


func sing() -> void:
	AudioManager.play_sfx_3d(_tone, global_position, false)
	var tween := create_tween()
	tween.tween_property(_paint, "emission_energy_multiplier", 3.5, 0.08)
	tween.tween_property(_paint, "emission_energy_multiplier", 0.25, 0.55)


func _make_tone() -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(RATE * 2)
	for i in RATE:
		var time := float(i) / RATE
		var wave := sin(TAU * note * time) + 0.3 * sin(TAU * note * 2.0 * time)
		data.encode_s16(i * 2, int(wave * exp(-time * 4.0) * minf(time * 200.0, 1.0) * 14000.0))
	var tone := AudioStreamWAV.new()
	tone.format = AudioStreamWAV.FORMAT_16_BITS
	tone.mix_rate = RATE
	tone.data = data
	return tone
