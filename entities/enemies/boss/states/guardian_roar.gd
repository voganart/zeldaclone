extends State

@export var duration: float = 2.3 ## Без подготовки щита
@export var gather_time: float = 1.5 ## Собирает щит от ног к голове; удары в это время не проходят
@export var roar_time: float = 0.75 ## Кадр 24 анимации: грудь раскрыта

var boss # ancient_guardian.gd
var _time := 0.0
var _roared := false
var _gather := 0.0

const SPEED := "parameters/RoarSpeed/scale"

func enter() -> void:
	boss = entity
	boss.nav_agent.set_velocity(Vector3.ZERO)
	boss.set_tree_state("roar")
	_time = 0.0
	_gather = 0.0
	if boss.guard == boss.Guard.DOWN or not boss.shield.is_raised(): # время оглушки вышло или бой только начался
		if boss.tuning.shield:
			_gather = gather_time
			boss.sfx_windup.play_random()
			boss.flare_core(gather_time)
		boss.raise_shield(_gather)
	# Подготовка — тот же замах рёва, только растянутый: грудь раскроется, когда щит дорастёт
	boss.anim_tree.set(SPEED, roar_time / _gather if _gather > 0.0 else 1.0)
	boss.window_spent = false
	_roared = false

func physics_update(delta: float) -> void:
	_time += delta
	if _gather > 0.0:
		_gather -= delta
		if _gather > 0.0:
			_time = 0.0
		else:
			_time = roar_time
			boss.anim_tree.set(SPEED, 1.0)
	boss.update_movement_animation(delta)
	if is_instance_valid(boss.player):
		boss.turn_toward(boss.player.global_position, delta, 90.0)
	if not _roared and _time >= roar_time:
		_roared = true
		boss.sfx_roar.play_random()
		GameEvents.camera_shake_requested.emit(0.45, 0.9)
		boss.roar_wave()
		if boss.wants_minions():
			boss.call_minions()
	if _time >= duration:
		transitioned.emit(self, GameConstants.STATE_CHASE)

func exit() -> void:
	boss.anim_tree.set(SPEED, 1.0)
	boss.set_tree_state("alive")
