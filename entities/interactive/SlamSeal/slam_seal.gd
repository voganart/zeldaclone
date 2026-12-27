extends Node3D

## Печать: каменная плита, которую вдавливают Ударом о землю.

signal activated

enum State { DORMANT, AVAILABLE, DONE }

const PLATE_RAISED := 0.25
const PLATE_DORMANT := 0.17
const PLATE_PRESSED := 0.115

@export var persistent_id: StringName
@export var radius := 2.2 ## Удар не дальше этого расстояния от центра засчитывается
@export var start_available := false
@export var press_sound: AudioStream
@export var light_sound: AudioStream

@export_group("Look")
@export var available_light := 1.1
@export var done_light := 0.7
@export var available_beacon := 0.9

@onready var frame: MeshInstance3D = $Frame
@onready var plate: MeshInstance3D = $Plate
@onready var beacon: MeshInstance3D = $Beacon
@onready var light: OmniLight3D = $OmniLight3D
@onready var motes: GPUParticles3D = $Motes
@onready var wave: GPUParticles3D = $Wave
@onready var burst: GPUParticles3D = $Burst
@onready var dust: GPUParticles3D = $Dust

var _state := State.DORMANT
var _tween: Tween
var _time := 0.0


func _ready() -> void:
	_apply_state()
	if start_available and _state == State.DORMANT:
		set_available(true)


func _process(delta: float) -> void:
	# Приглашающий пульс: руны разгораются от кулака к краю
	_time += delta
	var pulse := 0.5 + 0.5 * sin(_time * 2.6)
	_set_power(lerpf(0.45, 1.15, pulse))
	_set_wave(fmod(_time * 0.55, 1.5) - 0.15)
	light.light_energy = available_light * lerpf(0.6, 1.1, pulse)
	plate.position.y = PLATE_RAISED + 0.012 * pulse


func is_available() -> bool:
	return _state == State.AVAILABLE


func is_done() -> bool:
	return _state == State.DONE


func set_available(value: bool) -> void:
	if _state == State.DONE:
		return
	_state = State.AVAILABLE if value else State.DORMANT
	if is_node_ready():
		_apply_state()


## Сразу в нажатое состояние, без анимации (например, после загрузки).
func set_done() -> void:
	_state = State.DONE
	if is_node_ready():
		_apply_state()


func on_ground_slam() -> void:
	if _state != State.AVAILABLE:
		return
	_state = State.DONE
	set_process(false)
	motes.emitting = false
	_play_press()
	activated.emit()


func _apply_state() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	var available := _state == State.AVAILABLE
	set_process(available)
	motes.emitting = available
	_set_wave(-1.0)
	_set_fill(1.0)
	_set_power(0.8 if _state == State.DONE else 0.0)
	beacon.strength = available_beacon if available else 0.0
	light.light_energy = done_light if _state == State.DONE else 0.0
	light.visible = _state != State.DORMANT
	plate.position.y = {
		State.DORMANT: PLATE_DORMANT,
		State.AVAILABLE: PLATE_RAISED,
		State.DONE: PLATE_PRESSED,
	}[_state]


# Плита проваливается с отскоком, свет бежит от кулака к краю, столб схлопывается
func _play_press() -> void:
	AudioManager.play_sfx_3d(press_sound, global_position)
	dust.restart()
	wave.restart()
	_set_fill(0.0)
	_set_power(1.8)
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_property(plate, "position:y", PLATE_PRESSED - 0.04, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_property(plate, "position:y", PLATE_PRESSED, 0.45).set_delay(0.07).set_trans(Tween.TRANS_ELASTIC)
	_tween.tween_property(beacon, "strength", 2.4, 0.1)
	_tween.tween_property(beacon, "strength", 0.0, 0.6).set_delay(0.1)
	_tween.tween_property(light, "light_energy", 5.0, 0.12)
	_tween.tween_property(light, "light_energy", done_light, 0.9).set_delay(0.3)
	_tween.tween_method(_set_fill, 0.0, 1.0, 0.55).set_delay(0.08)
	_tween.tween_method(_set_wave, -0.1, 1.3, 0.7).set_delay(0.08)
	_tween.tween_callback(_play_light_up).set_delay(0.5)
	_tween.tween_method(_set_power, 1.8, 0.8, 0.8).set_delay(0.6)


func _play_light_up() -> void:
	AudioManager.play_sfx_3d(light_sound, global_position, false)
	burst.restart()
	wave.restart()


func _set_power(value: float) -> void:
	plate.set_instance_shader_parameter("power", value)


func _set_fill(value: float) -> void:
	plate.set_instance_shader_parameter("fill", value)


func _set_wave(value: float) -> void:
	plate.set_instance_shader_parameter("wave", value)
