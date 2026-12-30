extends State

## Вблизи — два кулака об землю и кольцо, которое перепрыгивают. Издали — разбег плечом по дорожке:
## увернулся у стены — он врежется, потеряет горшок и оглушится.

const RING := preload("res://entities/enemies/garden/garden_ring.gd")

const CONTACT := 1.35 ## Плечо достаёт героя чуть раньше, чем упрутся капсулы

@export_group("Slam")
@export var slam_reach: float = 2.6 ## Герой ближе — бьёт кулаками, дальше — разбегается
@export var slam_windup: float = 1.15 ## От начала замаха до удара, с
@export var slam_lock: float = 0.45 ## За столько до удара метка ложится и больше не двигается
@export var slam_forward: float = 1.1
@export var slam_radius: float = 1.7
@export var slam_recovery: float = 1.0 ## Сколько стоит открытым после удара
@export var ring_radius: float = 6.0 ## Докуда бежит кольцо
@export var ring_speed: float = 6.0

@export_group("Charge")
@export var charge_from: float = 6.5 ## С такого расстояния начинает разбег
@export_range(0.0, 1.0) var charge_chance: float = 0.55 ## Как часто готовит разбег, а не кулаки
@export var charge_windup: float = 1.0
@export var charge_lock: float = 0.5
@export var charge_length: float = 9.0
@export var charge_half_width: float = 0.75
@export var charge_speed: float = 11.0
@export var charge_recovery: float = 0.8

@export_group("Common")
@export var turn_speed: float = 4.0 ## Как быстро доворачивается в замахе
@export var unseen_windup: float = 1.35 ## Бьёт из-за кадра — замах во столько раз длиннее

var hit_time := 1.0
var enemy: Enemy
var _charging := false
var _time := 0.0
var _phase := 0 # 0 замах, 1 бежит, 2 отходит
var _marked := false
var _warned := false
var _hit := false
var _lane := {}
var _start := Vector3.ZERO
var _left := 0.0
var _mark


func enter() -> void:
	enemy = entity as Enemy
	_mark = _mark if _mark else enemy.new_telegraph(self)
	_time = 0.0
	_phase = 0
	_marked = false
	_warned = false
	_hit = false
	enemy.nav_agent.set_velocity(Vector3.ZERO)
	enemy.attack_component.register_attack()
	_charging = is_instance_valid(enemy.player) and enemy.flat_distance_to_player() > slam_reach
	hit_time = (charge_windup if _charging else slam_windup) * enemy.tempo
	if AIDirector.is_partner(enemy):
		hit_time = clampf(AIDirector.get_partner_hit_in(), hit_time, hit_time * 1.6)
	if not AIDirector.is_in_player_view(enemy):
		hit_time *= unseen_windup
	AIDirector.on_attack_started(enemy, hit_time)
	enemy.say(enemy.sfx_attack_voice, true)
	if _charging:
		enemy._hold = 0.0
		enemy.lean(Vector3(-0.2, 0.0, 0.0), Vector3(1.05, 0.95, 1.05), hit_time * 0.4)
	else:
		enemy.play_strike(hit_time)


func physics_update(delta: float) -> void:
	_time += delta
	match _phase:
		0: _wind_up(delta)
		1: _run(delta)
		2:
			enemy.nav_agent.set_velocity(Vector3.ZERO)
			_left -= delta
			if _charging:
				enemy.pose(&"idle")
			if _left <= 0.0:
				transitioned.emit(self, GameConstants.STATE_CHASE)


func _wind_up(delta: float) -> void:
	enemy.nav_agent.set_velocity(Vector3.ZERO)
	var lock := charge_lock if _charging else slam_lock
	if _charging:
		enemy.pose(&"move", 1.8) # Топчется на месте
	if not _warned and _time >= hit_time - 0.6:
		_warned = true
		enemy.alert_indicator.play_attack_warning(0.4)
	if _time < hit_time - lock:
		if is_instance_valid(enemy.player):
			enemy.handle_rotation(delta, enemy.player.global_position, turn_speed)
		return
	if not _marked:
		_marked = true
		if _charging:
			_lane = enemy.aim_lane(_mark, charge_length, 0.9, charge_half_width)
			enemy.lean(Vector3(0.3, -0.6, 0.0), Vector3.ONE, 0.25) # Плечом вперёд
		else:
			var center: Vector3 = enemy.global_position + enemy.global_basis.z * slam_forward
			enemy.aim_circle(_mark, center, slam_radius)
	_mark.set_progress((_time - hit_time + lock) / lock)
	if _time < hit_time:
		return
	enemy.say(enemy.sfx_strike, true)
	if _charging:
		_phase = 1
		_time = 0.0
		_start = enemy.global_position
	else:
		_slam()


func _slam() -> void:
	_mark.strike()
	var center: Vector3 = _mark.global_position
	var caught: bool = is_instance_valid(enemy.player) and _mark.contains(enemy.player.global_position)
	if caught:
		enemy.strike_player(enemy.attack_component.attack_damage, center + Vector3.UP * 0.5)
	RING.launch(enemy.get_parent(), center, slam_radius * 0.6, ring_radius, ring_speed, enemy.attack_component.attack_damage, caught)
	enemy.sfx_heavy_hit.play_random()
	GameEvents.camera_shake_requested.emit(0.35, 0.2)
	VfxPool.spawn_effect(enemy.VFX_DUST, center)
	_recover(slam_recovery * enemy.tempo)


func _run(_delta: float) -> void:
	enemy.pose(&"move", 2.6)
	var direction: Vector3 = _lane.direction
	var passed := (enemy.global_position - _start).slide(Vector3.UP).length()
	_mark.set_progress(1.0)
	if not _hit and is_instance_valid(enemy.player):
		var gap: Vector3 = enemy.player.global_position - enemy.global_position
		var ahead := gap.dot(direction)
		var aside := (gap - direction * ahead).slide(Vector3.UP).length()
		if ahead > -0.3 and ahead < CONTACT and aside < charge_half_width + 0.15 and absf(gap.y) < 1.0:
			_hit = true
			enemy.strike_player(enemy.attack_component.attack_damage, enemy.global_position + direction * 0.6 + Vector3.UP * 0.8)
	var blocked: bool = _time > 0.15 and enemy.get_real_velocity().slide(Vector3.UP).length() < charge_speed * 0.25
	if passed < _lane.distance and not blocked and _time < charge_length / charge_speed + 0.4:
		enemy.drive(direction * charge_speed)
		return
	_mark.strike()
	if _lane.wall and passed > 1.0:
		enemy.crash(direction)
		return
	enemy.straighten()
	_recover(charge_recovery * enemy.tempo)


func _recover(time: float) -> void:
	_phase = 2
	_left = time
	AIDirector.return_attack_token(enemy)


# Тяжёлый удар сбивает любую атаку, обычный — нет
func on_damage_taken(is_heavy: bool = false) -> void:
	if is_heavy and not enemy.is_dead():
		transitioned.emit(self, GameConstants.STATE_CHASE)


func exit() -> void:
	_mark.cancel()
	enemy.straighten()
	AIDirector.return_attack_token(enemy)
	enemy.attack_component.attack_range = charge_from if randf() < charge_chance else slam_reach - 0.2
