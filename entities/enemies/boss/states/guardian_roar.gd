extends State

@export var duration: float = 2.3
@export var roar_time: float = 0.75 ## Кадр 24 анимации: грудь раскрыта

var boss # ancient_guardian.gd
var _time := 0.0
var _roared := false

func enter() -> void:
	boss = entity
	boss.nav_agent.set_velocity(Vector3.ZERO)
	boss.set_tree_state("roar")
	_time = 0.0
	_roared = false

func physics_update(delta: float) -> void:
	_time += delta
	boss.update_movement_animation(delta)
	if is_instance_valid(boss.player):
		boss.handle_rotation(delta, boss.player.global_position, 3.0)
	if not _roared and _time >= roar_time:
		_roared = true
		boss.sfx_roar.play_random()
		GameEvents.camera_shake_requested.emit(0.45, 0.9)
	if _time >= duration:
		transitioned.emit(self, GameConstants.STATE_CHASE)

func exit() -> void:
	boss.set_tree_state("alive")
