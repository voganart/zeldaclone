extends State

## Следит за героем и стреляет, как только отдохнёт. Общей очереди врагов не ждёт,
## но две тыквы разом не начинают

const SALVO_GAP := 900 ## Пауза между очередями разных тыкв, мс

static var _next_salvo := 0

@export var turn_speed: float = 4.0
@export var shoot_range: float = 18.0
@export var lose_sight_time: float = 0.8

var enemy: Enemy
var _unseen := 0.0


func enter() -> void:
	enemy = entity as Enemy
	_unseen = 0.0
	enemy.set_combat_music(true)


func physics_update(delta: float) -> void:
	if not is_instance_valid(enemy.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	enemy.update_movement_animation(delta)
	enemy.handle_rotation(delta, enemy.player.global_position, turn_speed)
	if enemy.sees_player():
		_unseen = 0.0
		AIDirector.report_player(enemy.player)
	else:
		_unseen += delta
		if _unseen > lose_sight_time:
			transitioned.emit(self, GameConstants.STATE_CHASE)
		return
	if enemy.flat_distance_to_player() > shoot_range:
		return
	var now := Time.get_ticks_msec()
	if now >= _next_salvo and enemy.attack_component.is_attack_ready(AIDirector.get_tempo(enemy)):
		_next_salvo = now + SALVO_GAP
		transitioned.emit(self, GameConstants.STATE_ATTACK)

