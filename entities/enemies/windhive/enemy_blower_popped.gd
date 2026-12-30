extends State

## Лопнула на вдохе: носится по воздуху, как отпущенный шарик, сбивает других врагов и падает.

@export var time: float = 1.7 ## Сколько носится, с
@export var speed_start: float = 11.0 ## Скорость в начале, м/с
@export var speed_end: float = 5.0
@export var wobble: float = 5.0 ## Как круто петляет, рад/с
@export var homing: float = 3.5 ## Как сильно её заносит к другим врагам, рад/с; 0 — летит куда попало
@export var homing_distance: float = 9.0 ## Дальше этого врагов не ищет, м
@export var spin: float = 16.0 ## Как быстро крутится сама, рад/с
@export var hit_radius: float = 1.35 ## Врагов ближе этого сбивает, м
@export var hit_damage: float = 2.0 ## Урон другим врагам
@export var hit_push: float = 9.0 ## С какой силой их отбрасывает

const PUFF := 8 # Пыль кувырка — клубы воздуха за шариком
const PUFF_TIME := 0.11

var direction := Vector3.ZERO ## Куда ударили
var enemy: Enemy
var _time := 0.0
var _puff := 0.0
var _side := 1.0
var _hit: Array[Node] = []


func enter() -> void:
	enemy = entity as Enemy
	_time = 0.0
	_puff = 0.0
	_hit.clear()
	_side = 1.0 if randf() < 0.5 else -1.0
	direction = -enemy.global_basis.z if direction.length() < 0.1 else direction
	direction = enemy.flat(direction).normalized()
	enemy.play_loop(&"deflated", 2.5)
	enemy.play_sound("deflate", 3.0)


func physics_update(delta: float) -> void:
	_time += delta
	if enemy.is_on_wall():
		direction = enemy.flat(direction.bounce(enemy.get_wall_normal())).normalized()
	direction = direction.rotated(Vector3.UP, _side * wobble * cos(_time * 5.0) * delta)
	_turn_to_others(delta)
	var rise := sin(_time * 9.0) * 2.0 + clampf(enemy.flight_y(0.8) - enemy.global_position.y, -1.0, 1.0) * 3.0
	enemy.velocity = direction * lerpf(speed_start, speed_end, _time / time) + Vector3.UP * rise
	enemy.rotation.y += spin * delta
	_knock_others()
	_puff -= delta
	if _puff <= 0.0:
		_puff = PUFF_TIME
		VfxPool.spawn_effect(PUFF, enemy.global_position + Vector3.UP * 0.5)
	if _time >= time:
		enemy.health_component.current_health = 0.0


func _turn_to_others(delta: float) -> void:
	var nearest := homing_distance
	var way := Vector3.ZERO
	for other: Node3D in get_tree().get_nodes_in_group(GameConstants.GROUP_ENEMIES):
		if other == enemy or other in _hit or other.is_dead():
			continue
		var gap: Vector3 = enemy.flat(other.global_position - enemy.global_position)
		if gap.length() < nearest:
			nearest = gap.length()
			way = gap
	if way != Vector3.ZERO:
		var turn := direction.signed_angle_to(way, Vector3.UP)
		direction = direction.rotated(Vector3.UP, clampf(turn, -homing * delta, homing * delta))


func _knock_others() -> void:
	for other: Node3D in get_tree().get_nodes_in_group(GameConstants.GROUP_ENEMIES):
		if other == enemy or other in _hit or other.is_dead():
			continue
		if other.global_position.distance_to(enemy.global_position) > hit_radius:
			continue
		_hit.append(other)
		var push: Vector3 = enemy.flat(other.global_position - enemy.global_position).normalized()
		VfxPool.spawn_effect(7, other.global_position + Vector3.UP * 0.6)
		other.take_damage(hit_damage, push * hit_push + Vector3.UP * 4.0, true)
