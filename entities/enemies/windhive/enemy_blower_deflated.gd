extends State

## Выдохлась: отдача унесла назад, висит сдутая низко над полом. Окно для удара.

@export var time: float = 3.5 ## Сколько висит сдутая, с
@export var recoil_speed: float = 4.5 ## С какой скоростью отлетает в начале, м/с
@export var height: float = 0.1 ## Высота, пока сдута, м: кулак достаёт

const DRIFT_TIME := 0.7

var enemy: Enemy
var _time := 0.0
var _back := Vector3.ZERO


func enter() -> void:
	enemy = entity as Enemy
	_time = 0.0
	_back = -enemy.flat(enemy.global_basis.z).normalized()
	enemy.play_loop(&"deflated")
	enemy.play_sound("deflate")


func physics_update(delta: float) -> void:
	_time += delta
	var fade := clampf(1.0 - _time / DRIFT_TIME, 0.0, 1.0)
	var climb: float = clampf(enemy.flight_y(height) - enemy.global_position.y, -1.0, 1.0) * 2.5
	enemy.velocity = enemy.recoil(_back, recoil_speed * fade) + Vector3.UP * climb
	if _time >= time:
		transitioned.emit(self, GameConstants.STATE_CHASE)
