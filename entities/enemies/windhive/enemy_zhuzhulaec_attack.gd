extends State

## Пике по дорожке: сначала доворачивается, потом дорожка ложится и больше не двигается.
## Есть что украсть — хватает, нет — клюёт. Любой удар на замахе сбивает.

enum Phase { WINDUP, DIVE, CLIMB }

@export var windup_time: float = 0.9 ## Замах: отлетает назад и краснеет, с
@export var lock_time: float = 0.45 ## За столько до броска дорожка ложится на землю, с
@export var dive_speed: float = 11.0 ## Скорость пике, м/с
@export var dive_past: float = 1.1 ## На сколько пролетает дальше героя, м
@export var dive_length: float = 7.5 ## Длиннее этого не пикирует, м
@export var dive_height: float = 0.25 ## Высота в нижней точке, м
@export var half_width: float = 0.6 ## Половина ширины дорожки: она и есть зона удара, м
@export var climb_time: float = 0.6 ## Набирает высоту после промаха: можно догнать и ударить, с

const TELEGRAPH := preload("res://vfx/attack_telegraph/attack_telegraph.gd")
const GRAB_FRAME := 0.4 # До этой секунды в клипах attack и grab замах
const TOUCH := 1.1 # Урон — когда малыш долетел, а не когда легла дорожка
const LANE_START := 0.3

var enemy: Enemy
var _phase := Phase.WINDUP
var _time := 0.0
var _clip := &"attack"
var _windup := 0.9
var _dive_time := 0.3
var _heading := Vector3.FORWARD
var _target := Vector3.ZERO
var _marked := false
var _struck := false
var _grabbed := false
var _telegraph: TELEGRAPH


func enter() -> void:
	enemy = entity as Enemy
	if not _telegraph:
		_telegraph = TELEGRAPH.new()
		add_child(_telegraph)
	_phase = Phase.WINDUP
	_time = 0.0
	_marked = false
	_struck = false
	_grabbed = false
	_windup = windup_time * (1.0 if AIDirector.is_in_player_view(enemy) else 1.35)
	_clip = &"grab" if enemy.can_steal() else &"attack"
	enemy.play_action(_clip)
	enemy.anim_player.speed_scale = GRAB_FRAME / _windup
	enemy.say(enemy.sfx_attack_voice, true)
	enemy.attack_component.register_attack()
	AIDirector.on_attack_started(enemy, _windup + 0.25)


func physics_update(delta: float) -> void:
	if not is_instance_valid(enemy.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	_time += delta
	match _phase:
		Phase.WINDUP:
			_wind_up(delta)
		Phase.DIVE:
			_dive()
		Phase.CLIMB:
			enemy.velocity = enemy.velocity.lerp(_heading * 1.5 + Vector3.UP * 2.0, minf(6.0 * delta, 1.0))
			if _grabbed and _time > 0.2:
				transitioned.emit(self, "carry")
			elif _time > climb_time:
				transitioned.emit(self, GameConstants.STATE_COMBAT_STANCE)


func _wind_up(delta: float) -> void:
	if not _marked:
		enemy.handle_rotation(delta, enemy.player.global_position, 10.0)
		if _time >= _windup - lock_time:
			_lay_lane()
	else:
		_telegraph.set_progress((_time - _windup + lock_time) / lock_time)
	_heading = enemy.flat(enemy.global_basis.z).normalized()
	enemy.velocity = enemy.velocity.lerp(-_heading * 0.9 + Vector3.UP * 0.3, minf(6.0 * delta, 1.0))
	enemy.glow(_time / _windup * (0.45 + 0.25 * sin(_time * 30.0)))
	if _time < _windup:
		return
	_phase = Phase.DIVE
	_time = 0.0
	enemy.anim_player.speed_scale = 1.0
	enemy.velocity = _target - enemy.global_position
	_dive_time = maxf(enemy.velocity.length() / dive_speed, 0.15)
	enemy.velocity /= _dive_time
	enemy.say(enemy.sfx_strike, true)
	_telegraph.strike()


func _lay_lane() -> void:
	_marked = true
	enemy.alert_indicator.play_attack_warning(lock_time)
	_heading = enemy.flat(enemy.global_basis.z).normalized()
	var hero: Vector3 = enemy.player.global_position
	var length: float = minf(enemy.flat(hero - enemy.global_position).length() + dive_past, dive_length)
	var floor_y: float = enemy.flight_y(0.0)
	var ground: Vector3 = enemy.ground_below(hero)
	if ground != Vector3.INF:
		floor_y = ground.y
	var origin := Vector3(enemy.global_position.x, floor_y, enemy.global_position.z)
	_target = origin + _heading * length + Vector3.UP * dive_height
	_telegraph.aim(Transform3D(Basis(Vector3.UP.cross(_heading), Vector3.UP, _heading), origin), LANE_START, length, half_width)
	_telegraph.appear()


func _dive() -> void:
	if not _struck and enemy.flat(enemy.player.global_position - enemy.global_position).length() < TOUCH \
			and _telegraph.contains(enemy.player.global_position):
		_struck = true
		_strike()
	if _time < _dive_time and not enemy.is_on_wall():
		enemy.velocity = (_target - enemy.global_position) / maxf(_dive_time - _time, 0.05)
		enemy.velocity = enemy.velocity.limit_length(dive_speed * 1.3)
		return
	_phase = Phase.CLIMB
	_time = 0.0
	enemy.glow(0.0)
	AIDirector.return_attack_token(enemy)


func _strike() -> void:
	var hero: Player = enemy.player
	if _clip == &"attack" or hero.is_rolling or hero.is_invincible or hero.ground_slam_ability.is_slamming:
		# Увернулся кувырком — это честный уворот, его засчитает сам герой
		enemy.combat_component._apply_hit(hero, false, enemy.global_position + Vector3.UP * 0.6)
	elif not hero.is_respawning and not hero.in_cutscene:
		enemy.steal()
		hero.show_pain()
		enemy.sfx_attack_hit.play_random()
		_grabbed = true


func on_damage_taken(is_heavy: bool = false) -> void:
	if not is_heavy and not enemy.is_dead() and _phase == Phase.WINDUP:
		enemy.trigger_hit_oneshot()
		transitioned.emit(self, GameConstants.STATE_COMBAT_STANCE)


func exit() -> void:
	enemy.anim_player.speed_scale = 1.0
	enemy.glow(0.0)
	_telegraph.cancel()
	AIDirector.return_attack_token(enemy)
