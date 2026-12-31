@tool
extends Node3D

## Катушка на стене. Попал клубком — намоталась и завелась. stay_time — сколько держится; 0 — навсегда.

signal wound
signal unwound

const LOOK := preload("res://entities/player/yarn/yarn_look.gd")

@export var stay_time := 0.0

var is_wound := false

var _left := 0.0
var _spin := 0.0
var _coil: MeshInstance3D
var _tween: Tween

@onready var _reel: Node3D = $Reel
@onready var _light: OmniLight3D = $Light


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	add_to_group(&"yarn_target")
	_coil = LOOK.add_mesh(_reel, LOOK.make_coil(0.27, 0.42, 7.0, 0.05))
	_light.light_energy = 0.0
	_grow(0.0)


func aim_point() -> Vector3:
	return _reel.global_position


func can_wind() -> bool:
	return not is_wound


func wind() -> void:
	if is_wound:
		return
	is_wound = true
	_left = stay_time
	_spin = 16.0
	_animate(1.0, 0.35)
	wound.emit()


## Замок открыт: больше не разматывается
func keep() -> void:
	_left = 0.0
	_animate(1.0, 0.1)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_spin = move_toward(_spin, 1.2 if is_wound else 0.0, delta * 14.0)
	_reel.rotate_object_local(Vector3.UP, _spin * delta)
	if _left <= 0.0:
		return
	_left -= delta
	_grow(clampf(_left / stay_time, 0.0, 1.0)) # Нить убывает: видно, сколько осталось
	if _left <= 0.0:
		is_wound = false
		_animate(0.0, 0.2)
		unwound.emit()


func _animate(light: float, time: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel()
	_tween.tween_property(_light, "light_energy", light, time)
	if light > 0.0:
		_tween.tween_method(_grow, 0.0, 1.0, time)


func _grow(value: float) -> void:
	_coil.set_instance_shader_parameter(&"grow", value)
