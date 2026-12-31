extends State

const STEER := 5.0 ## После рывка падать недолго: повернуть надо успеть сразу

var player: Player

func enter() -> void:
	player = entity as Player
	# Логика рывка (физика, звук)
	player.air_dash_ability.perform_dash()
	player.sfx_dash.play_random()
	VfxPool.spawn_effect(9, player.global_position + Vector3(0, 1.0, 0), Vector3(0, player.rotation.y, 0))
	
	# Анимацию запускает сам компонент Ability через вызов trigger_air_dash()
	# Но так как State изолирован, убедимся, что вызов идет корректно:
	player.trigger_air_dash()

func physics_update(_delta: float) -> void:
	# Если компонент закончил дэш (is_dashing стало false)
	if not player.air_dash_ability.is_dashing:
		transitioned.emit(self, GameConstants.STATE_AIR)
		return

func exit() -> void:
	player.movement_component.air_steer = STEER
