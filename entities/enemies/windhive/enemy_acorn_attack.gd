extends State

## Бокс: замах и два быстрых удара. После первого чуть доворачивается; промахнулся — открыт.

@export var windup_time: float = 0.6 ## Замах до первого удара, с
@export var second_delay: float = 0.45 ## Через столько после первого бьёт второй раз, с
@export var recovery_time: float = 0.7 ## Отдых после серии: окно для ответа, с
@export var reach: float = 1.75 ## Докуда достаёт перчатка от середины тела, м
@export_range(10.0, 90.0) var half_angle: float = 50.0 ## Бьёт в стороны не шире этого, градусы
@export var step_speed: float = 4.0 ## Скорость подшага под удар, м/с
@export var lock_time: float = 0.14 ## За столько до удара больше не доворачивается, с
@export_range(0.0, 1.0) var evade_chance: float = 0.4 ## Как часто после серии отскакивает

const HIT_FRAME := 0.53 # Удар в клипе attack
const SECOND_FROM := 0.18 # Второй раз клип идёт с этой секунды: короткий замах
const FOLLOW := 0.1 # Столько рука ещё впереди после удара
const STEP_LEAD := 0.12
const REACH_UP := 1.1 # Кто подпрыгнул выше, не задет
const UNSEEN_WINDUP := 1.35

var enemy: Enemy
var _time := 0.0
var _blow := 0
var _hit_at := 0.6
var _windup := 0.6
var _warned := false
var _reset := false


func enter() -> void:
	enemy = entity as Enemy
	_time = 0.0
	_blow = 0
	_warned = false
	_reset = false
	_windup = windup_time * (1.0 if AIDirector.is_in_player_view(enemy) else UNSEEN_WINDUP)
	if AIDirector.is_partner(enemy):
		_windup = clampf(AIDirector.get_partner_hit_in(), _windup, _windup * 2.0)
	_hit_at = _windup
	enemy.nav_agent.set_velocity(Vector3.ZERO)
	enemy.play_action(&"attack")
	enemy.anim_player.speed_scale = HIT_FRAME / _windup
	enemy.say(enemy.sfx_attack_voice, true)
	enemy.attack_component.register_attack()
	AIDirector.on_attack_started(enemy, _windup)


func physics_update(delta: float) -> void:
	_time += delta
	if is_instance_valid(enemy.player) and _time < _hit_at - lock_time:
		enemy.handle_rotation(delta, enemy.player.global_position, enemy.attack_rotation_speed)
	if not _warned and _time > _windup - 0.4:
		_warned = true
		enemy.alert_indicator.play_attack_warning(0.4 + second_delay)

	var stepping := _blow < 2 and _time > _hit_at - STEP_LEAD
	var step: Vector3 = enemy.global_basis.z * step_speed if stepping and _has_ground_ahead() else Vector3.ZERO
	enemy.velocity.x = move_toward(enemy.velocity.x, step.x, 40.0 * delta)
	enemy.velocity.z = move_toward(enemy.velocity.z, step.z, 40.0 * delta)

	if _blow == 1 and not _reset and _time > _windup + FOLLOW:
		_reset = true
		enemy.anim_player.seek(SECOND_FROM)
		enemy.anim_player.speed_scale = (HIT_FRAME - SECOND_FROM) / (second_delay - FOLLOW)
	if _blow < 2 and _time >= _hit_at:
		_blow += 1
		_hit_at += second_delay
		_strike()
		if _blow == 2:
			enemy.anim_player.speed_scale = 1.0
			AIDirector.return_attack_token(enemy)
	elif _blow == 2 and _time > _windup + second_delay + recovery_time:
		var evades: bool = randf() < evade_chance and AIDirector.may_withdraw(enemy)
		transitioned.emit(self, "evade" if evades else GameConstants.STATE_CHASE)


func _strike() -> void:
	enemy.say(enemy.sfx_strike, true)
	if not is_instance_valid(enemy.player):
		return
	var gap: Vector3 = enemy.player.global_position - enemy.global_position
	var side: Vector3 = enemy.flat(gap)
	if side.length() > reach or absf(gap.y) > REACH_UP:
		return
	if side.length() > 0.5 and rad_to_deg(enemy.global_basis.z.angle_to(side)) > half_angle:
		return
	if enemy.combat_component._has_line_of_sight(enemy.player):
		enemy.combat_component._apply_hit(enemy.player, false, enemy.global_position + side * 0.7 + Vector3.UP * 0.7)


func _has_ground_ahead() -> bool:
	return enemy.ground_ahead(enemy.global_basis.z, 0.9)


func on_damage_taken(is_heavy: bool = false) -> void:
	if is_heavy and not enemy.is_dead():
		transitioned.emit(self, GameConstants.STATE_CHASE)


func exit() -> void:
	enemy.anim_player.speed_scale = 1.0
	AIDirector.return_attack_token(enemy)
