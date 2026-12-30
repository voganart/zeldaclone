extends State

## Удирает с добычей: низко и петляя, чтобы можно было догнать. Не догнали — улетает совсем.

@export var speed: float = 3.8 ## Скорость бегства, м/с. Герой бежит быстрее
@export var escape_time: float = 8.0 ## Сколько есть у героя, чтобы его сбить, с
@export var height: float = 0.35 ## Высота полёта с добычей, м: кулак достаёт
@export var weave: float = 0.6 ## Как сильно петляет, рад
@export var climb_speed: float = 6.0 ## Не догнали: с такой скоростью уходит вверх, м/с

const CLIMB_TIME := 1.6

var enemy: Enemy
var _time := 0.0
var _heading := Vector3.FORWARD


func enter() -> void:
	enemy = entity as Enemy
	_time = 0.0
	_heading = enemy.flat(enemy.global_basis.z).normalized()
	enemy.play_loop(&"fly", 1.4)
	enemy.say(enemy.sfx_taunt, true)


func physics_update(delta: float) -> void:
	_time += delta
	if is_instance_valid(enemy.player):
		var away: Vector3 = enemy.flat(enemy.global_position - enemy.player.global_position).normalized()
		_heading = _heading.slerp(away, minf(3.0 * delta, 1.0)).normalized() if _heading.dot(away) > -0.95 \
				else _heading.rotated(Vector3.UP, 3.0 * delta)
	if enemy.is_on_wall():
		_heading = enemy.flat(_heading + enemy.get_wall_normal() * 1.2).normalized()
	var way := _heading.rotated(Vector3.UP, sin(_time * 3.0) * weave)
	var climb: float = clampf(enemy.flight_y(height) - enemy.global_position.y, -1.0, 1.0) * 4.0
	if _time > escape_time:
		climb = climb_speed
	enemy.velocity = enemy.velocity.lerp(way * speed + Vector3.UP * climb, minf(6.0 * delta, 1.0))
	enemy.handle_rotation(delta, enemy.global_position + way, 8.0)
	if _time > escape_time + CLIMB_TIME:
		enemy.escape()
