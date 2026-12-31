extends State

## Надувала удирает: герой взял её в прицел и подходит. Ищет, куда лететь, не покидая площадку.
## Загнали в угол — коротко отпихивает выдохом и уходит вбок.

enum Phase { RUN, PUFF_WARN, PUFF }

@export_group("Run")
@export var speed: float = 7.4 ## Скорость побега, м/с. Герой бежит около 5
@export var max_time: float = 2.2 ## Дольше не бежит: запыхалась, с
@export var safe_distance: float = 5.5 ## Оторвалась на столько — снова дует, м
@export var calm_time: float = 0.35 ## Прицел снят столько секунд — снова дует
@export var rest_time: float = 1.6 ## Столько после побега снова не убегает: успевает подуть, с
@export var tired_rest: float = 3.0 ## То же, если не оторвалась: можно догнать и лопнуть, с

@export_group("Puff")
@export var puff_distance: float = 2.3 ## Герой висит на хвосте ближе этого — отпихивает, м
@export var tail_time: float = 0.5 ## Столько терпит его на хвосте, с
@export var puff_warn: float = 0.4 ## Предупреждение перед коротким выдохом, с
@export var puff_time: float = 0.35 ## Сколько отпихивает, с
@export var puff_length: float = 3.6 ## Докуда достаёт, м
@export var puff_push: float = 15.0 ## С какой скоростью отпихивает героя, м/с
@export var puff_cooldown: float = 5.0 ## Чаще не отпихивает, с

const AFTER_PUFF := 1.3 # Отпихнула — столько ещё удирает, с
const PUFF_ANGLE := 60.0
const WAYS := 16
const NEAR := 1.3 # Пол нужен и рядом, и дальше по пути
const FAR := 2.6
const THINK := 0.12
const JET_START := 0.27 # Струя в клипе blow

var enemy: Enemy
var _phase := Phase.RUN
var _time := 0.0
var _total := 0.0
var _calm := 0.0
var _think := 0.0
var _tail := 0.0
var _way := Vector3.ZERO
var _aim := Vector3.FORWARD
var _ready_at := 0.0
var _puff_at := 0.0


func is_rested() -> bool:
	return _now() >= _ready_at


func enter() -> void:
	enemy = entity as Enemy
	_total = 0.0
	_calm = 0.0
	_way = Vector3.ZERO
	_run()


func physics_update(delta: float) -> void:
	if not is_instance_valid(enemy.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	_time += delta
	_total += delta
	match _phase:
		Phase.RUN:
			_run_away(delta)
		Phase.PUFF_WARN:
			_hover(delta)
			enemy.handle_rotation(delta, enemy.player.global_position, 14.0)
			if _time >= puff_warn:
				_start_puff()
		Phase.PUFF:
			_hover(delta)
			_blow(delta)


func _run() -> void:
	_phase = Phase.RUN
	_time = 0.0
	_think = 0.0
	_tail = 0.0
	enemy.play_loop(&"fly", 1.7)


func _run_away(delta: float) -> void:
	var gap: Vector3 = enemy.flat(enemy.global_position - enemy.player.global_position)
	_calm = 0.0 if enemy.is_aimed_at() else _calm + delta
	if gap.length() > safe_distance or _calm > calm_time:
		_finish(rest_time)
		return
	if _total > max_time:
		_finish(tired_rest)
		return
	_think -= delta
	if _think <= 0.0:
		_think = THINK
		_way = _find_way(gap.normalized())
	_tail = _tail + delta if gap.length() < puff_distance else 0.0
	var can_puff := _now() >= _puff_at
	if _way == Vector3.ZERO or _tail > tail_time and can_puff:
		if can_puff:
			_phase = Phase.PUFF_WARN
			_time = 0.0
			enemy.play_action(&"inhale", puff_warn)
			enemy.play_sound("inhale")
			enemy.alert_indicator.play_attack_warning(puff_warn)
		else:
			_finish(tired_rest)
		return
	enemy.fly_to(_spot(_way * 3.0), speed, delta * 2.0) # Удирает резче, чем летает обычно
	enemy.handle_rotation(delta, enemy.global_position + _way * 3.0, 9.0)


func _start_puff() -> void:
	_phase = Phase.PUFF
	_time = 0.0
	_puff_at = _now() + puff_cooldown
	_aim = enemy.flat(enemy.global_basis.z).normalized()
	enemy.play_action(&"blow")
	enemy.anim_player.seek(JET_START, true)
	enemy.play_sound("blow")


func _blow(delta: float) -> void:
	var power := 1.0 - smoothstep(puff_time * 0.6, puff_time, _time)
	enemy.set_wind(power, _aim, 1.0, puff_length, PUFF_ANGLE * 0.6)
	if enemy.wind_reaches(_aim, puff_length, PUFF_ANGLE):
		enemy.push_hero(_aim * puff_push * power, delta)
	if _time >= puff_time:
		enemy.set_wind(0.0)
		_total = minf(_total, max_time - AFTER_PUFF)
		_run()


## Туда, где есть пол и нет стены: лучше от героя, у края — вдоль него
func _find_way(away: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var best_score := -INF
	var here: Vector3 = enemy.global_position
	var chest := here + Vector3.UP * 0.8
	for i in WAYS:
		var way := away.rotated(Vector3.UP, TAU * i / WAYS)
		var straight := way.dot(away)
		if straight < -0.3 or not enemy.has_floor(here + way * NEAR) or enemy.ray(chest, chest + way * FAR, enemy.WIND_WALLS):
			continue
		var score := straight + way.dot(_way) * 0.35
		if not enemy.has_floor(here + way * FAR):
			score -= 0.8
		if score > best_score:
			best_score = score
			best = way
	return best


func _spot(offset: Vector3) -> Vector3:
	var spot: Vector3 = enemy.global_position + offset
	spot.y = enemy.flight_y()
	return spot


func _hover(delta: float) -> void:
	enemy.fly_to(_spot(Vector3.ZERO), 2.0, delta)


func _finish(rest: float) -> void:
	_ready_at = _now() + rest
	enemy.attack_component.hurry()
	transitioned.emit(self, GameConstants.STATE_COMBAT_STANCE)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func exit() -> void:
	enemy.set_wind(0.0)
