extends State

## Бой издали: отходит от героя, кружит на своём расстоянии и ждёт очереди на бросок

@export var near: float = 5.5 ## Герой ближе — пятится
@export var far: float = 9.0 ## Дальше — подходит
@export var throw_range: float = 11.0 ## Докуда добрасывает
@export var shove_range: float = 2.0 ## С такого расстояния пихает пузом
@export var shove_cooldown: float = 2.5
@export var circle_speed: float = 1.8 ## Скорость, пока кружит
@export var lose_sight_time: float = 1.0

var enemy: Enemy
var _unseen := 0.0
var _think := 0.0
var _shove_ready_at := 0.0
var _side := 1.0
var _speed := 0.0
var _striking := false


func enter() -> void:
	enemy = entity as Enemy
	_unseen = 0.0
	_think = 0.0
	_striking = false
	_side = 1.0 if randf() < 0.5 else -1.0
	enemy.set_combat_music(true)


func physics_update(delta: float) -> void:
	if not is_instance_valid(enemy.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	if enemy.sees_player():
		_unseen = 0.0
		AIDirector.report_player(enemy.player)
	else:
		_unseen += delta
	var distance: float = enemy.flat_distance_to_player()
	if _unseen > lose_sight_time or distance > throw_range + 1.0:
		transitioned.emit(self, GameConstants.STATE_CHASE)
		return
	if _unseen == 0.0 and _wants_attack(distance):
		return

	_think -= delta
	if _think <= 0.0:
		_think = 0.4
		_choose_place(distance)
	enemy.nav_agent.max_speed = _speed
	enemy.move_toward_path()
	# Удирает — спиной к герою, иначе следит за ним
	if _speed > circle_speed and distance < near and enemy.velocity.length() > 1.5:
		enemy.handle_rotation(delta, Vector3.ZERO, 9.0)
	else:
		enemy.handle_rotation(delta, enemy.player.global_position, 8.0)
	enemy.update_movement_animation(delta)


func _wants_attack(distance: float) -> bool:
	var shove := distance < shove_range
	if shove:
		if _now() < _shove_ready_at or not AIDirector.request_attack_token(enemy):
			return false
		_shove_ready_at = _now() + shove_cooldown
	elif not AIDirector.is_partner(enemy):
		if enemy.retreat_time > 0.0 or distance < shove_range + 0.8 \
				or not enemy.attack_component.is_attack_ready(AIDirector.get_tempo(enemy)) or not AIDirector.request_attack_token(enemy):
			return false
	_striking = true
	state_machine.states[GameConstants.STATE_ATTACK].shoving = shove
	transitioned.emit(self, GameConstants.STATE_ATTACK)
	return true


func _choose_place(distance: float) -> void:
	var player_pos: Vector3 = enemy.player.global_position
	var away: Vector3 = (enemy.global_position - player_pos).slide(Vector3.UP).normalized()
	if distance < near or enemy.retreat_time > 0.0:
		_speed = enemy.run_speed
		enemy.nav_agent.target_position = _escape(player_pos, away)
	elif distance > far:
		_speed = enemy.run_speed * 0.7
		enemy.nav_agent.target_position = player_pos
	else:
		_speed = circle_speed
		if randf() < 0.12:
			_side = -_side
		enemy.nav_agent.target_position = _on_mesh(player_pos + away.rotated(Vector3.UP, 0.3 * _side) * distance)


# Куда удрать: из нескольких сторон — та, где до героя дальше всего. В углу обегает сбоку
func _escape(player_pos: Vector3, away: Vector3) -> Vector3:
	var best: Vector3 = enemy.global_position
	var best_score := -INF
	for turn: float in [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9]:
		var place := _on_mesh(enemy.global_position + away.rotated(Vector3.UP, turn) * 4.0)
		var score := place.distance_to(player_pos) + minf(place.distance_to(enemy.global_position), 3.0) * 0.6
		if score > best_score:
			best_score = score
			best = place
	return best


func _on_mesh(place: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(enemy.nav_agent.get_navigation_map(), place)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func exit() -> void:
	if not _striking:
		AIDirector.return_attack_token(enemy)
