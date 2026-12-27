extends State

# Секунды на скорости 1.0 (gen_ancient_guardian.py, 30 к/с)
const SLAM := {"index": 0, "hit": 34.0 / 30.0, "end": 78.0 / 30.0, "link": 78.0 / 30.0}
const SWEEP := {"index": 1, "hit": 25.0 / 30.0, "active": 7.0 / 30.0, "end": 58.0 / 30.0, "link": 44.0 / 30.0}
const SLAM_EXPOSED_UNTIL := 72.0 / 30.0

@export_group("Slam")
@export var slam_damage: float = 1.0
@export var slam_offset: float = 2.4 ## Кулаки падают на столько впереди босса
@export var slam_radius: float = 2.5
@export var ring_interval: float = 0.95 ## Не меньше времени прыжка (0.62), иначе второе кольцо не перепрыгнуть

@export_group("Sweep")
@export var sweep_damage: float = 1.0
@export var sweep_reach: float = 4.2
@export var sweep_from: float = -110.0 ## Градусы: минус — правая сторона босса
@export var sweep_to: float = 85.0
@export var sweep_lunge: float = 1.1 ## Шаг вперёд перед махом, м

@export_group("Aim")
@export var aim_speed: float = 4.0
@export var aim_lock_time: float = 0.25 ## За столько до удара перестаёт доворачиваться

var queue: Array = []
var boss # ancient_guardian.gd
var _kind := ""
var _data: Dictionary
var _time := 0.0
var _speed := 1.0
var _hit_done := false

func enter() -> void:
	boss = entity
	boss.nav_agent.set_velocity(Vector3.ZERO)
	AIDirector.request_attack_token(boss) # свита не лезет под удар толпой
	_next()

func _next() -> void:
	_kind = queue.pop_front() if not queue.is_empty() else "slam"
	_data = SLAM if _kind == "slam" else SWEEP
	_speed = boss.phase_value(boss.phase_attack_speed)
	_time = 0.0
	_hit_done = false
	boss.core_exposed = false
	boss.anim_controller.set_attack_speed(_speed)
	boss.anim_controller.trigger_attack(_data.index)
	boss.alert_indicator.play_attack_warning(0.6)

func physics_update(delta: float) -> void:
	boss.update_movement_animation(delta)
	if not is_instance_valid(boss.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	_time += delta * _speed
	if _time < _data.hit - aim_lock_time * _speed:
		boss.handle_rotation(delta, boss.player.global_position, aim_speed)
	if _kind == "slam":
		_update_slam()
	else:
		_update_sweep()

	if _time >= (_data.link if not queue.is_empty() else _data.end):
		if queue.is_empty():
			transitioned.emit(self, GameConstants.STATE_CHASE)
		else:
			_next()

func _update_slam() -> void:
	var center: Vector3 = boss.global_position + boss.global_transform.basis.z.normalized() * slam_offset
	if _time < _data.hit:
		boss.show_slam_marker(center, slam_radius, _time / _data.hit)
		return
	if not _hit_done:
		_hit_done = true
		boss.slam_marker.visible = false
		boss.core_exposed = true
		boss.slam_impact(center, boss.phase - 1, ring_interval)
		var to_player: Vector3 = boss.player.global_position - center
		if Vector2(to_player.x, to_player.z).length() <= slam_radius and absf(to_player.y) < 1.2:
			boss.hit_player(slam_damage, 9.0, 5.0)
	if _time >= SLAM_EXPOSED_UNTIL:
		boss.core_exposed = false

# Рука идёт по дуге: достаёт игрока в тот момент, когда проходит его угол
func _update_sweep() -> void:
	var t: float = (_time - _data.hit) / _data.active
	var stepping: bool = _time > _data.hit - 0.2 and _time < _data.hit + 0.1
	if stepping:
		var forward: Vector3 = boss.global_transform.basis.z.normalized() * (sweep_lunge / 0.3 * _speed)
		boss.velocity.x = forward.x
		boss.velocity.z = forward.z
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

func exit() -> void:
	queue.clear()
	boss.core_exposed = false
	boss.slam_marker.visible = false
	boss.anim_controller.abort_attack()
	AIDirector.return_attack_token(boss)
