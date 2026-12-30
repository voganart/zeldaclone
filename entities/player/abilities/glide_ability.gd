extends Node

## Планирование: на спуске держишь прыжок — плащ раскрывается, Тико медленно опускается и летит вперёд.
## В восходящем потоке (updraft.gd) раскрытый плащ поднимает.

@export_group("Glide")
@export var fall_speed: float = 2.0 ## Скорость снижения, м/с
@export var forward_speed: float = 6.0 ## Скорость вперёд, м/с
@export var drift_speed: float = 3.0 ## То же без ввода: летит, куда смотрит
@export var acceleration: float = 9.0
@export var brake: float = 45.0 ## Как быстро плащ гасит падение
@export var wind_acceleration: float = 22.0

const RISE_GRAVITY := 12.0 # Вылетел из потока вверх: дуга, а не остановка

var is_unlocked: bool = false
var is_gliding: bool = false

var _winds: Array[Node3D] = []

@onready var _player := get_node("../..") as Player


func enter_wind(wind: Node3D) -> void:
	_winds.append(wind)


func exit_wind(wind: Node3D) -> void:
	_winds.erase(wind)


func stop() -> void:
	if not is_gliding:
		return
	is_gliding = false
	# Дальше обычный полёт держит набранную скорость
	_player.movement_component.air_speed = maxf(
		Vector2(_player.velocity.x, _player.velocity.z).length(), _player.movement_component.walk_speed)


## Один тик полёта. false — плащ закрыт, действует обычная гравитация
func update(delta: float, held: bool) -> bool:
	if not is_unlocked or not held or _player.is_on_floor() or (not is_gliding and _player.velocity.y > 0.0):
		stop()
		return false
	if not is_gliding:
		is_gliding = true
		_player.movement_component.air_carry = Vector2.ZERO

	var lift := -INF
	for wind in _winds:
		lift = maxf(lift, wind.get_lift(_player.global_position.y))
	var in_wind := lift > -INF
	var vertical := _player.velocity.y
	if in_wind:
		vertical = move_toward(vertical, maxf(lift, -fall_speed), wind_acceleration * delta)
	else:
		vertical = move_toward(vertical, -fall_speed, (brake if vertical < -fall_speed else RISE_GRAVITY) * delta)
	_player.velocity.y = vertical

	var input := _player.get_movement_vector()
	var target := input * forward_speed
	if input == Vector2.ZERO and not in_wind:
		var forward := _player.global_basis.z
		target = Vector2(forward.x, forward.z).normalized() * drift_speed
	var flat := Vector2(_player.velocity.x, _player.velocity.z).move_toward(target, acceleration * delta)
	_player.velocity.x = flat.x
	_player.velocity.z = flat.y
	return true
