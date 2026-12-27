extends State

@export var sweep_range: float = 3.4
@export var slam_range: float = 4.4
@export var phase_gap: Array[float] = [1.1, 0.9, 0.55] ## Пауза между связками
@export var ranged_slam_delay: float = 3.0 ## Фаза 2+: не догнал — бьёт кольцом издалека
@export var turn_speed: float = 3.5

var boss # ancient_guardian.gd
var _gap := 0.0
var _far_time := 0.0
var _combo_index := 0
var _path_timer := 0.0

# Связки по фазам; короткие и предсказуемые
const COMBOS := [
	[["sweep"], ["slam"]],
	[["slam"], ["sweep"], ["sweep", "slam"]],
	[["sweep", "slam"], ["slam"], ["sweep", "sweep", "slam"]],
]

func enter() -> void:
	boss = entity
	boss.set_tree_state("alive")
	_gap = boss.phase_value(phase_gap)
	_far_time = 0.0
	_path_timer = 0.0

func physics_update(delta: float) -> void:
	if not is_instance_valid(boss.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	var target: Vector3 = boss.player.global_position
	var dist: float = boss.global_position.distance_to(target)
	_gap -= delta
	_far_time += delta

	var combos: Array = COMBOS[boss.phase - 1]
	var combo: Array = combos[_combo_index % combos.size()]
	var reach := slam_range if combo[0] == "slam" else sweep_range
	if _gap <= 0.0:
		if dist <= reach:
			_combo_index += 1
			_attack(combo)
			return
		if boss.phase >= 2 and _far_time >= ranged_slam_delay:
			_attack(["slam"])
			return

	if dist > sweep_range * 0.8:
		_path_timer -= delta
		if _path_timer <= 0.0:
			_path_timer = 0.2
			boss.nav_agent.target_position = target
		boss.nav_agent.max_speed = boss.phase_value(boss.phase_walk_speed)
		boss.move_toward_path()
	else:
		boss.nav_agent.set_velocity(Vector3.ZERO)
	boss.handle_rotation(delta, target, turn_speed)
	boss.update_movement_animation(delta)

func _attack(combo: Array) -> void:
	state_machine.states[GameConstants.STATE_ATTACK].queue = combo.duplicate()
	transitioned.emit(self, GameConstants.STATE_ATTACK)
