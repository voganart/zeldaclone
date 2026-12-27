extends Node3D

## Врата Хранителей в конце уровня. Лицевая сторона — +Z, но врата симметричны.

signal opened

const PORTAL_FLASH := 0.6

@export var is_open := false:
	set(value):
		is_open = value
		if is_node_ready():
			_apply_state()
@export var open_sound: AudioStream
@export var ignite_sound: AudioStream
@export var enter_sound: AudioStream

@export_group("Look")
@export var open_light := 1.6
@export var open_beacon := 1.0
@export var shard_speed := 0.22 ## Скорость облёта больших осколков, рад/с

## Куда разлетелись обломки арки, пока врата спят: сдвиг и поворот на каждый
@export var fragment_offsets: Array[Vector3] = [
	Vector3(1.5, -0.35, 0.6), Vector3(1.55, 0.35, -0.35), Vector3(0.95, 1.25, 0.45), Vector3(0.1, 1.15, -0.4),
]
@export var fragment_turns: Array[Vector3] = [
	Vector3(0.35, 0.5, -0.75), Vector3(-0.3, -0.45, -0.5), Vector3(0.45, 0.35, 0.55), Vector3(-0.35, 0.3, 0.45),
]

@onready var platform: MeshInstance3D = $Platform
@onready var ring: MeshInstance3D = $Ring
@onready var fragments: Array[Node] = $Fragments.get_children()
@onready var portal: MeshInstance3D = $Portal
@onready var shards: Node3D = $Shards
@onready var light: OmniLight3D = $OmniLight3D
@onready var beacon: MeshInstance3D = $Beacon
@onready var motes: GPUParticles3D = $Motes
@onready var sparks: GPUParticles3D = $Sparks
@onready var burst: GPUParticles3D = $Burst
@onready var wave: GPUParticles3D = $Wave
@onready var exit_point: Marker3D = $ExitPoint

var _tween: Tween
var _time := 0.0
var _power := 0.0
var _spin := 0.0
var _homes: Array[Vector3] = []
var _assembled := PackedFloat32Array() # 0 - обломок в стороне, 1 - на своём месте в арке


func _ready() -> void:
	for fragment: Node3D in fragments:
		_homes.append(fragment.position)
	_assembled.resize(fragments.size())
	_apply_state()


func _process(delta: float) -> void:
	_time += delta
	for i in fragments.size():
		var apart := 1.0 - _assembled[i]
		var drift := lerpf(0.035, 0.13, clampf(apart, 0.0, 1.0))
		var phase := _time * 0.8 + i * 1.9
		var fragment: Node3D = fragments[i]
		fragment.position = _homes[i] + fragment_offsets[i] * apart + Vector3(0.0, sin(phase), cos(phase * 0.7) * 0.5) * drift
		fragment.rotation = fragment_turns[i] * apart + Vector3(sin(phase * 0.6), cos(phase * 0.5), 0.0) * drift * 0.5
	shards.rotate_y((shard_speed * lerpf(0.35, 1.0, minf(_power, 1.0)) + _spin) * delta)
	shards.position.y = 3.9 + sin(_time * 0.7) * 0.15
	for shard: Node3D in shards.get_children():
		shard.rotate_object_local(Vector3.UP, 0.5 * delta)


## Открывает врата с анимацией (~2 с). Уже открытые не трогает.
func open() -> void:
	if is_open:
		return
	is_open = true
	_play_opening()


## Короткая вспышка, когда игрок входит в поверхность.
func play_enter(_body: Node = null) -> void:
	AudioManager.play_sfx_3d(enter_sound, portal.global_position, false)
	burst.restart()
	wave.restart()
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_portal_flash, 0.0, PORTAL_FLASH, 0.1)
	tween.tween_method(_set_portal_flash, PORTAL_FLASH, 0.0, 0.6).set_delay(0.1)
	tween.tween_property(light, "light_energy", open_light * 3.0, 0.1)
	tween.tween_property(light, "light_energy", open_light, 0.6).set_delay(0.1)


func _apply_state() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	var value := 1.0 if is_open else 0.0
	for i in fragments.size():
		_assembled[i] = value
	_spin = 0.0
	_set_power(value)
	_set_fill(1.0)
	_set_wave(-1.0)
	_set_portal_open(value)
	_set_portal_flash(0.0)
	light.light_energy = open_light * value
	light.visible = is_open
	beacon.strength = open_beacon * value
	motes.amount_ratio = 1.0 if is_open else 0.25
	sparks.emitting = is_open


# Руны бегут по ступеням и вверх по арке, обломки встают на места, поверхность вспыхивает
func _play_opening() -> void:
	AudioManager.play_sfx_3d(open_sound, global_position, false)
	for i in fragments.size():
		_assembled[i] = 0.0
	_set_fill(0.0)
	_set_portal_open(0.0)
	light.light_energy = 0.0
	beacon.strength = 0.0
	sparks.emitting = false
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_set_fill, 0.0, 1.0, 1.2).set_trans(Tween.TRANS_LINEAR)
	_tween.tween_method(_set_wave, -0.1, 1.4, 1.5).set_trans(Tween.TRANS_LINEAR)
	_tween.tween_method(_set_power, 0.1, 1.0, 0.8)
	_tween.tween_property(self, "_spin", 3.5, 1.0).set_ease(Tween.EASE_IN)
	_tween.tween_property(self, "_spin", 0.0, 1.2).set_delay(1.0)
	for i in fragments.size():
		var start := 0.35 + 0.13 * i
		_tween.tween_method(_set_assembled.bind(i), 0.0, 1.0, 0.65).set_delay(start).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(light, "light_energy", open_light * 0.5, 0.9)
	_tween.tween_callback(_play_ignition).set_delay(1.25)
	_tween.tween_method(_set_power, 1.0, 2.6, 0.12).set_delay(1.25)
	_tween.tween_method(_set_power, 2.6, 1.0, 0.8).set_delay(1.4)
	_tween.tween_method(_set_portal_open, 0.0, 1.0, 0.8).set_delay(1.25).set_trans(Tween.TRANS_BACK)
	_tween.tween_method(_set_portal_flash, PORTAL_FLASH, 0.0, 0.6).set_delay(1.3)
	_tween.tween_property(light, "light_energy", open_light * 3.0, 0.15).set_delay(1.25)
	_tween.tween_property(light, "light_energy", open_light, 0.7).set_delay(1.4)
	_tween.tween_property(beacon, "strength", 2.2, 0.25).set_delay(1.25)
	_tween.tween_property(beacon, "strength", open_beacon, 0.9).set_delay(1.5)
	_tween.tween_callback(opened.emit).set_delay(2.1)


func _play_ignition() -> void:
	AudioManager.play_sfx_3d(ignite_sound, portal.global_position, false)
	burst.restart()
	wave.restart()
	sparks.emitting = true


func _set_assembled(value: float, index: int) -> void:
	_assembled[index] = value


func _set_power(value: float) -> void:
	_power = value
	platform.set_instance_shader_parameter("power", value)
	ring.set_instance_shader_parameter("power", value)
	for fragment: MeshInstance3D in fragments:
		fragment.set_instance_shader_parameter("power", value)
	for shard: MeshInstance3D in shards.get_children():
		shard.set_instance_shader_parameter("power", value)


func _set_fill(value: float) -> void:
	platform.set_instance_shader_parameter("fill", value)
	ring.set_instance_shader_parameter("fill", value)
	for fragment: MeshInstance3D in fragments:
		fragment.set_instance_shader_parameter("fill", value)


func _set_wave(value: float) -> void:
	platform.set_instance_shader_parameter("wave", value)
	ring.set_instance_shader_parameter("wave", value)
	for fragment: MeshInstance3D in fragments:
		fragment.set_instance_shader_parameter("wave", value)


func _set_portal_open(value: float) -> void:
	portal.visible = value > 0.01
	portal.set_instance_shader_parameter("open", value)


func _set_portal_flash(value: float) -> void:
	portal.set_instance_shader_parameter("flash", value)
