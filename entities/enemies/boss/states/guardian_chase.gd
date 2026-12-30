extends State

@export var sweep_range: float = 3.4
@export var slam_range: float = 4.4
@export var jab_range: float = 5.0
@export var swat_range: float = 4.2
@export var jab_delay: float = 2.0 ## Игрок держится на шаг дальше кулака — достаёт его прямым
@export var ranged_slam_delay: float = 3.0 ## Есть волны: не догнал — бьёт кольцом издалека

var boss # ancient_guardian.gd
var _gap := 0.0
var _far_time := 0.0
var _attacks := 0
var _bag: Array = []
var _last_combo: Array = []
var _bag_phase := 0
var _path_timer := 0.0

# Все связки. Фаза берёт из них те, что разрешены её галочками (guardian_phase.gd). Тянутся из мешка
# вразнобой: порядок не выучить, но каждая придёт в свой черёд. Чаще всего в конце удар о землю
const COMBOS := [
	["sweep"], ["slam"], ["jab"], ["slam"], ["sweep", "slam"], ["twin", "slam"], ["jab", "slam"],
	["sweep", "jab"], ["sweep", "sweep", "slam"], ["quake", "quake", "quake"],
]
# Каждая ступень Эха добавляет связку во все фазы
const ECHO_COMBOS := [
	["jab", "rejab", "slam"], # I: бросок, разворот и второй бросок
	["quake", "quake", "quake"], # II: удары о землю по кругу, наперерез герою
	["tide"], # III: кольцо уходит и возвращается
]

func enter() -> void:
	boss = entity
	boss.set_tree_state("alive")
	_gap = boss.tuning.pause * GameSettings.enemy_pause_factor()
	_far_time = 0.0
	_path_timer = 0.0
	if _bag_phase != boss.phase:
		_bag_phase = boss.phase
		_bag.clear()
	if _bag.is_empty():
		_refill_bag()

func _refill_bag() -> void:
	_bag = COMBOS.filter(boss.tuning.allows)
	_bag.append_array(ECHO_COMBOS.slice(0, PlayerData.echo_rank))
	_bag.shuffle()
	# Одно и то же дважды подряд не бьёт, а бой не начинает с быстрого удара
	for i in _bag.size():
		if _bag[0] != _last_combo and (_attacks > 0 or _bag[0][0] != "jab"):
			break
		_bag.push_back(_bag.pop_front())

func physics_update(delta: float) -> void:
	if not is_instance_valid(boss.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	var target: Vector3 = boss.player.global_position
	var dist: float = boss.global_position.distance_to(target)
	_gap -= delta
	_far_time += delta

	if boss.provoked and dist <= swat_range:
		_attack(["swat"])
		return
	if boss.wants_minions():
		transitioned.emit(self, "roar")
		return

	var combo: Array = _bag[0]
	var reach: float = {"sweep": sweep_range, "jab": jab_range}.get(combo[0], slam_range)
	if _gap <= 0.0:
		if dist <= reach:
			_bag.pop_front()
			_attack(combo)
			return
		if boss.tuning.jab and _attacks > 0 and _far_time >= jab_delay and dist <= jab_range:
			_attack(["jab"])
			return
		if boss.tuning.rings > 0 and _far_time >= ranged_slam_delay:
			_attack(["slam"])
			return

	if dist > sweep_range * 0.8:
		_path_timer -= delta
		if _path_timer <= 0.0:
			_path_timer = 0.2
			boss.nav_agent.target_position = target
		boss.nav_agent.max_speed = boss.tuning.walk_speed
		boss.move_toward_path()
	else:
		boss.nav_agent.set_velocity(Vector3.ZERO)
	boss.turn_toward(target, delta, boss.tuning.turn_speed)
	boss.update_movement_animation(delta)

func _attack(combo: Array) -> void:
	_attacks += 1
	_last_combo = combo
	state_machine.states[GameConstants.STATE_ATTACK].queue = combo.duplicate()
	transitioned.emit(self, GameConstants.STATE_ATTACK)
