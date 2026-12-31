extends State

# Секунды на скорости 1.0 (gen_ancient_guardian.py, 30 к/с)
const SLAM := {"index": 0, "hit": 34.0 / 30.0, "end": 78.0 / 30.0, "link": 78.0 / 30.0}
const SWEEP := {"index": 1, "hit": 25.0 / 30.0, "active": 7.0 / 30.0, "end": 58.0 / 30.0, "link": 44.0 / 30.0}
const JAB := {"index": 2, "hit": 16.0 / 30.0, "active": 4.0 / 30.0, "end": 41.0 / 30.0, "link": 34.0 / 30.0} # gen_guardian_jab.py
const SWAT := {"index": 1, "hit": 25.0 / 30.0, "active": 7.0 / 30.0, "end": 58.0 / 30.0, "link": 44.0 / 30.0, "speed": 1.3} # Отмах: щит долбили не вовремя
const TWIN := {"index": 0, "hit": 34.0 / 30.0, "end": 78.0 / 30.0, "link": 54.0 / 30.0, "speed": 1.12} # Удар о землю, за которым сразу другой
const QUAKE := {"index": 0, "hit": 34.0 / 30.0, "end": 78.0 / 30.0, "link": 48.0 / 30.0, "speed": 1.15, "mark": 0.5, "settle": 0.1} # Удары по кругу, Эхо II
const REJAB := {"index": 2, "hit": 16.0 / 30.0, "active": 4.0 / 30.0, "end": 41.0 / 30.0, "link": 34.0 / 30.0} # Бросок с разворотом, Эхо I
const KINDS := {
	"slam": SLAM, "sweep": SWEEP, "jab": JAB,
	"swat": SWAT, "twin": TWIN, "quake": QUAKE, "rejab": REJAB, "tide": SLAM, # tide — кольцо туда и обратно, Эхо III
}
const TIDE_TIME := 2.2 # Возвратное кольцо уходит и приходит обратно
const SWAT_FORGIVES := 3
const FISTS_UP := 56.0 / 30.0 # До этого кадра кулаки лежат на земле
const JAB_WINDUP := 0.62 # Во столько раз медленнее замах прямого: успевает довернуться и показать полосу
const JAB_LUNGE_TIME := 0.14
const SETTLE_TIME := 0.18 # Перед меткой корпус гасит поворот: метка ложится уже под неподвижного Стража

@export_group("Slam")
@export var slam_damage: float = 1.0
@export var slam_offset: float = 2.4 ## Кулаки падают на столько впереди босса
@export var slam_radius: float = 2.5
@export var slam_mark_time: float = 0.6 ## За столько до удара круг ложится на землю и больше не двигается
@export var ring_interval: float = 1.3 ## Не меньше времени прыжка (0.62), иначе второе кольцо не перепрыгнуть

@export_group("Stuck")
@export var quake_turn: float = 65.0 ## На столько градусов каждый удар по кругу забегает вперёд героя

@export_group("Sweep")
@export var sweep_damage: float = 1.0
@export var sweep_reach: float = 4.2
@export var sweep_from: float = -110.0 ## Градусы: минус — правая сторона босса
@export var sweep_to: float = 85.0
@export var sweep_lunge: float = 1.1 ## Шаг вперёд перед махом, м

@export_group("Jab")
@export var jab_damage: float = 1.0
@export var jab_reach: float = 4.0 ## Кулак вытянутой руки, м от центра босса
@export var jab_half_width: float = 0.9
@export var jab_lunge: float = 1.5 ## Дальше этого за игроком не прыгает
@export var jab_aim_speed: float = 260.0 ## Градусов в секунду, пока не легла полоса
@export var jab_mark_time: float = 0.46 ## За столько до удара полоса ложится на землю и больше не двигается

@export_group("Aim")
@export var aim_speed: float = 170.0 ## Градусов в секунду
@export var aim_acceleration: float = 700.0
@export var aim_lock_time: float = 0.25 ## Мах рукой: за столько до удара перестаёт доворачиваться

var queue: Array = []
var boss # ancient_guardian.gd
var _kind := ""
var _data: Dictionary
var _time := 0.0
var _speed := 1.0
var _hit_done := false
var _locked := false
var _lunge := 0.0
var _center: Vector3 # Куда упадут кулаки
var _strike_open := false
var _swung := false
var _stuck := false
var _circle_side := 1.0 # Куда бежит герой: туда и забегает следующий удар по кругу
var _circle_from := 0.0
var _quake_yaw := 0.0

func enter() -> void:
	boss = entity
	boss.nav_agent.set_velocity(Vector3.ZERO)
	AIDirector.request_attack_token(boss) # свита не лезет под удар толпой
	boss.body.active_look = 0.3 # плечи смещать нельзя: удар целит корпусом
	_data = {}
	_next()

func _next() -> void:
	var last_index: int = _data.get("index", -1)
	var previous := _kind if last_index >= 0 else ""
	_kind = queue.pop_front() if not queue.is_empty() else "slam"
	_data = KINDS[_kind]
	_speed = boss.tuning.attack_speed * _data.get("speed", 1.0) * (JAB_WINDUP if _is_jab() else 1.0)
	if _kind == "swat":
		boss.calm_down(SWAT_FORGIVES)
	if _kind == "quake":
		_aim_quake(previous == "quake")
	_stuck = false
	_time = 0.0
	_hit_done = false
	_locked = false
	_swung = false
	boss.mend_shield()
	boss.slam_marker.visible = false
	boss.anim_controller.set_attack_speed(_speed)
	if last_index < 0 or last_index == _data.index:
		boss.anim_controller.trigger_attack(_data.index)
	else: # из одного замаха прямо в другой, без возврата в стойку
		boss.anim_tree.set(boss.anim_controller.P_ATTACK_IDX, "Attack%d" % (_data.index + 1))
	boss.alert_indicator.play_attack_warning(0.6)
	if _is_jab() or _kind == "swat":
		boss.sfx_windup.play_random()
		boss.flare_core(0.35)
	else:
		boss.say(boss.sfx_attack_voice, true)

func physics_update(delta: float) -> void:
	boss.update_movement_animation(delta)
	if not is_instance_valid(boss.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	_time += delta * _speed
	if _is_jab():
		_update_jab(delta)
	else:
		var is_sweep := _kind == "sweep" or _kind == "swat"
		var lock: float = aim_lock_time if is_sweep else _mark_time() + float(_data.get("settle", SETTLE_TIME))
		if _time < _data.hit - lock * _speed:
			if _kind == "quake":
				boss.turn_toward(boss.global_position + Vector3(sin(_quake_yaw), 0.0, cos(_quake_yaw)), delta, 420.0, 3000.0)
			else:
				boss.turn_toward(boss.player.global_position, delta, aim_speed, aim_acceleration)
		if is_sweep:
			_update_sweep()
		else:
			_update_slam()

	# Разозлили — отмахивается сразу после удара, застревать не станет
	if boss.provoked and _hit_done and queue.is_empty():
		queue.append("swat")
	if _time >= (_data.link if not queue.is_empty() else _data.end):
		if queue.is_empty():
			transitioned.emit(self, GameConstants.STATE_CHASE)
		else:
			_next()

func _is_jab() -> bool:
	return _kind == "jab" or _kind == "rejab"

# Первый удар по герою, следующие забегают вперёд по ходу его бега: спасает разворот
func _aim_quake(is_next: bool) -> void:
	var to_player: Vector3 = boss.player.global_position - boss.global_position
	var yaw := atan2(to_player.x, to_player.z)
	if is_next:
		var run := angle_difference(_circle_from, yaw)
		if absf(run) > 0.1:
			_circle_side = signf(run)
		_quake_yaw = yaw + _circle_side * deg_to_rad(quake_turn) * 0.5
	else:
		_circle_side = 1.0 if randf() < 0.5 else -1.0
		_quake_yaw = yaw
	_circle_from = yaw

# В серии по кругу метка живёт чуть меньше: остальное время уходит на разворот
func _mark_time() -> float:
	return _data.get("mark", slam_mark_time)

func _update_slam() -> void:
	var mark_at: float = _data.hit - _mark_time() * _speed
	if _time < mark_at:
		return
	if not _locked:
		_locked = true
		boss.lock_turn()
		_center = boss.global_position + boss.global_transform.basis.z.normalized() * slam_offset
	if _time < _data.hit:
		boss.show_slam_marker(_center, slam_radius, (_time - mark_at) / (_data.hit - mark_at))
		return
	if not _hit_done:
		_hit_done = true
		boss.slam_marker.visible = false
		var to_player: Vector3 = boss.player.global_position - _center
		var caught: bool = Vector2(to_player.x, to_player.z).length() <= slam_radius and absf(to_player.y) < 1.2 \
				and not boss.player.is_invincible and not boss.player.ground_slam_ability.is_slamming
		if _kind == "tide":
			boss.slam_impact(_center, 1, ring_interval, true)
		else:
			boss.slam_impact(_center, boss.tuning.rings if queue.is_empty() else 0, ring_interval)
		if caught:
			boss.hit_player(slam_damage, 9.0, 5.0)
		elif queue.is_empty() and not boss.provoked:
			_get_stuck()
	if _stuck and _time >= FISTS_UP:
		_stuck = false
		boss.mend_shield()
		_set_speed(boss.tuning.attack_speed)

# Промахнулся: кулаки ушли в землю, анимация еле ползёт, пока он их вытаскивает
func _get_stuck() -> void:
	_stuck = true
	_set_speed((FISTS_UP - _data.hit) / (boss.tuning.stuck_time + _waves_time()))
	boss.crack_shield()

# Пока идут волны, к нему не подойти: это время в окно для удара не входит
func _waves_time() -> float:
	return TIDE_TIME if _kind == "tide" else ring_interval * maxi(boss.tuning.rings - 1, 0)

func _set_speed(value: float) -> void:
	_speed = value
	boss.anim_controller.set_attack_speed(value)

# Рука идёт по дуге: достаёт игрока в тот момент, когда проходит его угол
func _update_sweep() -> void:
	var t: float = (_time - _data.hit) / _data.active
	if not _swung and _time > _data.hit - 0.1:
		_swung = true
		boss.sfx_swing.play_random()
	var stepping: bool = _time > _data.hit - 0.2 and _time < _data.hit + 0.1
	if stepping:
		boss.lunge(sweep_lunge / 0.3 * _speed)
	elif t > 0.4:
		boss.velocity.x = 0.0
		boss.velocity.z = 0.0
	if _hit_done or t < 0.0 or t > 1.0:
		return
	var local: Vector3 = boss.global_transform.affine_inverse() * boss.player.global_position
	var angle := rad_to_deg(atan2(local.x, local.z))
	var arm := lerpf(sweep_from, sweep_to, t)
	if angle < sweep_from or angle > arm or absf(local.y) > 2.2:
		return
	if Vector2(local.x, local.z).length() <= sweep_reach:
		_hit_done = true
		boss.hit_player(sweep_damage, 10.0, 4.0)

# Доворачивается весь замах, потом полоса ложится на землю, и удар идёт ровно по ней
func _update_jab(delta: float) -> void:
	var mark_at: float = _data.hit - jab_mark_time * _speed
	if _time < mark_at:
		if _time < mark_at - SETTLE_TIME * 0.5 * _speed:
			boss.turn_toward(boss.player.global_position, delta, jab_aim_speed * (1.6 if _kind == "rejab" else 1.0), 1600.0)
		return
	if not _locked:
		_locked = true
		boss.lock_turn()
		_lunge = clampf(boss.global_position.distance_to(boss.player.global_position) - jab_reach + 0.9, 0.0, jab_lunge)
	if _time < _data.hit - JAB_LUNGE_TIME * _speed:
		boss.show_jab_marker(jab_reach + _lunge, jab_half_width * 2.0, (_time - mark_at) / (_data.hit - mark_at), false)
		return
	if not _swung:
		_swung = true
		boss.sfx_swing.play_random()
		boss.show_jab_marker(jab_reach + _lunge, jab_half_width * 2.0, 1.0, true)
		VfxPool.spawn_effect(boss.LUNGE_DUST, boss.global_position, Vector3(0, boss.rotation.y, 0))
	if _time < _data.hit:
		boss.lunge(_lunge / JAB_LUNGE_TIME)
		return
	boss.velocity.x = 0.0
	boss.velocity.z = 0.0
	if not _hit_done:
		_hit_done = true
		_strike_open = true
		_set_speed(boss.tuning.attack_speed)
		boss.burn_jab_marker()
		GameEvents.camera_shake_requested.emit(0.35, 0.18)
	if not _strike_open or _time > _data.hit + _data.active:
		return
	var local: Vector3 = boss.global_transform.affine_inverse() * boss.player.global_position
	if absf(local.x) <= jab_half_width and local.z > 0.0 and local.z <= jab_reach and absf(local.y) < 2.0:
		_strike_open = false
		boss.hit_player(jab_damage, 11.0, 4.0)

func exit() -> void:
	queue.clear()
	boss.body.active_look = 1.0
	boss.mend_shield()
	boss.slam_marker.visible = false
	if not _hit_done:
		boss.hide_jab_marker()
	boss.anim_controller.abort_attack()
	AIDirector.return_attack_token(boss)
