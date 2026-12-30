extends State

## Летун догоняет героя или летит туда, где его видели.

@export var fight_distance: float = 7.0 ## Ближе этого начинает кружить и нападать, м
@export var lose_time: float = 5.0 ## Не видит героя столько секунд — возвращается к себе

const ARRIVED := 1.6

var enemy: Enemy
var _unseen := 0.0


func enter() -> void:
	enemy = entity as Enemy
	_unseen = 0.0
	enemy.set_combat_music(true)
	enemy.play_loop(&"fly")
	if is_instance_valid(enemy.player) and (enemy.sees_player() or AIDirector.is_player_trail_cold()):
		AIDirector.report_player(enemy.player)
	if state_machine.current_state and state_machine.current_state.name == &"Patrol":
		enemy.alert_indicator.play_aggro()


func physics_update(delta: float) -> void:
	if not is_instance_valid(enemy.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	if enemy.is_too_far():
		enemy.frustrated_cooldown = 4.0
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	var goal: Vector3 = enemy.player.global_position
	if enemy.sees_player():
		_unseen = 0.0
		AIDirector.report_player(enemy.player)
		if enemy.flat(goal - enemy.global_position).length() < fight_distance:
			transitioned.emit(self, GameConstants.STATE_COMBAT_STANCE)
			return
	else:
		_unseen += delta
		goal = AIDirector.last_seen_position
		if _unseen > lose_time or _unseen > 1.0 and enemy.flat(goal - enemy.global_position).length() < ARRIVED:
			enemy.alert_indicator.play_search()
			transitioned.emit(self, GameConstants.STATE_PATROL)
			return
	goal.y = enemy.flight_y()
	enemy.fly_to(goal, enemy.chase_speed, delta)
	enemy.handle_rotation(delta, goal, 6.0)
