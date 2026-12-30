extends State

## Бросок кома навесом (метка на полу заранее) или толчок пузом, если герой подошёл вплотную

const MUD_BALL := preload("res://entities/enemies/garden/garden_mud_ball.gd")

@export_group("Throw")
@export var throw_windup: float = 1.3 ## От начала замаха до броска, с
@export var mark_before: float = 0.3 ## За столько до броска метка ложится на пол
@export var flight_time: float = 0.95 ## Сколько ком летит
@export var lead: float = 0.85 ## Насколько бросает на опережение: 0 — под ноги, 1 — точно туда, куда добежит
@export var lead_max: float = 4.0
@export var hit_radius: float = 1.3
@export var throw_recovery: float = 0.8

@export_group("Puddle")
@export var puddle_radius: float = 1.8
@export var puddle_time: float = 6.0 ## Бегом через неё нельзя: герой поскользнётся
@export_range(0.1, 1.0) var puddle_slow: float = 0.4 ## Доля скорости бега в грязи

@export_group("Shove")
@export var shove_windup: float = 0.55
@export var shove_reach: float = 2.3
@export var shove_half_width: float = 0.95
@export var shove_push: float = 13.0 ## С какой скоростью герой отлетает
@export var shove_time: float = 0.45 ## Сколько летит, не управляя собой, с
@export var shove_damage: float = 0.0 ## Пузом не больно, только далеко
@export var retreat_time: float = 1.6 ## Сколько потом удирает

var shoving := false
var hit_time := 1.0
var enemy: Enemy
var _time := 0.0
var _marked := false
var _done := false
var _left := 0.0
var _ball
var _mark


func enter() -> void:
	enemy = entity as Enemy
	_mark = _mark if _mark else enemy.new_telegraph(self)
	_time = 0.0
	_marked = false
	_done = false
	_ball = null
	enemy.nav_agent.set_velocity(Vector3.ZERO)
	hit_time = shove_windup if shoving else throw_windup
	if not AIDirector.is_in_player_view(enemy):
		hit_time *= 1.3
	AIDirector.on_attack_started(enemy, hit_time)
	enemy.say(enemy.sfx_attack_voice, true)
	if shoving:
		enemy.pose(&"idle", 2.0)
		enemy.lean(Vector3(-0.35, 0.0, 0.0), Vector3(1.1, 1.0, 1.15), hit_time * 0.7)
	else:
		enemy.attack_component.register_attack()
		enemy.play_strike(hit_time)


func physics_update(delta: float) -> void:
	_time += delta
	enemy.nav_agent.set_velocity(Vector3.ZERO)
	if _done:
		_left -= delta
		if _left <= 0.0:
			transitioned.emit(self, GameConstants.STATE_COMBAT_STANCE if is_instance_valid(enemy.player) else GameConstants.STATE_PATROL)
		return
	if not is_instance_valid(enemy.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	if not _marked:
		enemy.handle_rotation(delta, enemy.player.global_position, 7.0)
	if shoving:
		_shove()
	else:
		_throw()


func _throw() -> void:
	if not _marked and _time >= hit_time - mark_before:
		_marked = true
		enemy.alert_indicator.play_attack_warning(0.4)
		_ball = MUD_BALL.new()
		_ball.setup(enemy, self, _aim())
		enemy.get_parent().add_child(_ball)
	if _time < hit_time:
		return
	enemy.say(enemy.sfx_strike, true)
	_ball.launch(_hand(), flight_time)
	_ball = null
	_finish(throw_recovery)


# Куда герой добежит, пока ком летит
func _aim() -> Vector3:
	var player: Player = enemy.player
	var run := Vector3(player.velocity.x, 0.0, player.velocity.z) * (mark_before + flight_time) * lead
	var target := player.global_position + run.limit_length(lead_max)
	var ground: Dictionary = enemy.raycast(target + Vector3.UP * 1.0, target + Vector3.DOWN * 4.0, enemy.GROUND)
	return ground.position if ground else player.global_position


func _hand() -> Vector3:
	return enemy.global_position + Vector3.UP * 2.5 + enemy.global_basis.z * 0.9


func _shove() -> void:
	var lock := hit_time * 0.6
	if not _marked and _time >= hit_time - lock:
		_marked = true
		enemy.alert_indicator.play_attack_warning(0.3)
		_mark.aim(Transform3D(Basis(Vector3.UP, enemy.rotation.y), enemy.global_position), 0.3, shove_reach, shove_half_width)
		_mark.appear()
	if _marked:
		_mark.set_progress((_time - hit_time + lock) / lock)
	if _time < hit_time:
		return
	_mark.strike()
	enemy.lean(Vector3(0.3, 0.0, 0.0), Vector3(1.15, 0.95, 1.3), 0.12, Tween.TRANS_BACK)
	enemy.leap(enemy.global_basis.z * 3.0, 0.15)
	enemy.say(enemy.sfx_strike, true)
	var player: Player = enemy.player
	if _mark.contains(player.global_position) and enemy.combat_component._has_line_of_sight(player, enemy.WALLS):
		var caught := not player.is_invincible
		player.take_damage(shove_damage, enemy.global_basis.z * shove_push + Vector3.UP * 3.0)
		if caught:
			player.current_knockback_timer = shove_time
			enemy.sfx_attack_hit.play_random()
	enemy.retreat_time = retreat_time
	_finish(0.35)


func _finish(time: float) -> void:
	_done = true
	_left = time
	AIDirector.return_attack_token(enemy)


# Бросок сбивается любым ударом, пока ком в руках
func on_damage_taken(is_heavy: bool = false) -> void:
	if enemy.is_dead() or enemy.pending_death:
		return
	if is_heavy or (not _done and not shoving):
		if not is_heavy:
			enemy.trigger_hit_oneshot()
		enemy.retreat_time = retreat_time
		transitioned.emit(self, GameConstants.STATE_COMBAT_STANCE)


func exit() -> void:
	if is_instance_valid(_ball):
		_ball.drop()
	_ball = null
	_mark.cancel()
	enemy.straighten()
	AIDirector.return_attack_token(enemy)
