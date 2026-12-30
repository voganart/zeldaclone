extends State

## Вместо погони: повернулся туда, где видел героя, и ждёт. Увидел — в бой, не дождался — дремлет

@export var lose_track_time: float = 6.0

var enemy: Enemy
var _time := 0.0


func enter() -> void:
	enemy = entity as Enemy
	_time = 0.0
	if is_instance_valid(enemy.player) and (enemy.sees_player() or AIDirector.is_player_trail_cold()):
		AIDirector.report_player(enemy.player)
	if not enemy.is_in_combat():
		enemy.alert_indicator.play_aggro()
	enemy.set_combat_music(true)


func physics_update(delta: float) -> void:
	if not is_instance_valid(enemy.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	_time += delta
	enemy.update_movement_animation(delta)
	enemy.handle_rotation(delta, AIDirector.last_seen_position, 4.0)
	if enemy.sees_player():
		transitioned.emit(self, GameConstants.STATE_COMBAT_STANCE)
	elif _time > lose_track_time:
		transitioned.emit(self, GameConstants.STATE_PATROL)
