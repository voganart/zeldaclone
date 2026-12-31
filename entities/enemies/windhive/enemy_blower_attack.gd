extends State

## Вдох и выдох Надувалы. На вдохе она снижается так, что до неё достаёт кулак.

enum Phase { INHALE, BLOW }

@export_group("Inhale")
@export var inhale_time: float = 1.25 ## Сколько раздувается: время, чтобы ударить или спрятаться, с
@export var lead_time: float = 0.25 ## Целится с упреждением: где герой будет через столько секунд
@export var turn_speed: float = 8.0 ## Как быстро доворачивается за героем
@export var inhale_height: float = 0.45 ## Высота на вдохе, м. Выше 0,8 кулак с земли не достанет
@export var pull_near: float = 4.6 ## С какой скоростью тянет героя к себе у клюва, м/с. Шагом не уйти, бегом — еле-еле
@export var pull_far: float = 2.6 ## То же на дальнем краю
@export_range(5.0, 80.0) var pull_angle: float = 34.0 ## Половина угла конуса на вдохе, градусы

@export_group("Blow")
@export var wind_length: float = 12.0 ## Докуда дует, м
@export_range(5.0, 60.0) var wind_angle: float = 34.0 ## Половина угла конуса, градусы
@export var blow_turn_speed: float = 1.6 ## Как быстро ведёт струю за героем, когда уже дует
@export var push_near: float = 16.0 ## Скорость, с которой сдувает у самого клюва, м/с
@export var push_far: float = 10.0 ## То же на дальнем краю
@export var cape_factor: float = 1.8 ## Во сколько раз дальше уносит с раскрытым плащом
@export var cape_angle: float = 40.0 ## Плащ ловит ветер и сбоку: с ним конус шире, половина угла, градусы
@export_range(0.0, 1.0) var roll_factor: float = 0.35 ## Доля ветра, которая действует на кувырок
@export var recoil: float = 1.2 ## С какой скоростью отдача несёт саму птицу назад, м/с

const JET_START := 0.27 # Струя в клипе blow
const JET_END := 1.33
const LEAD_SPEED := 6.0 # Рывок дальше этого не упреждает, м/с
const PITCH_LIMIT := 0.5 # Не дует круче этого вверх или вниз

var enemy: Enemy
var _phase := Phase.INHALE
var _time := 0.0
var _aim := Vector3.FORWARD
var _push := Vector3.ZERO
var _spot := Vector3.ZERO


func is_inhaling() -> bool:
	return _phase == Phase.INHALE


func enter() -> void:
	enemy = entity as Enemy
	_phase = Phase.INHALE
	_time = 0.0
	_push = Vector3.ZERO
	_spot = enemy.global_position
	enemy.attack_component.register_attack()
	enemy.play_action(&"inhale", inhale_time)
	enemy.play_sound("inhale")
	_turn(1.0, turn_speed)


func physics_update(delta: float) -> void:
	if not is_instance_valid(enemy.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	var before := _time
	_time += delta
	if _phase == Phase.INHALE:
		_inhale(delta, before)
	else:
		_blow(delta)


func _inhale(delta: float, before: float) -> void:
	_turn(delta, turn_speed)
	_spot.y = enemy.flight_y(inhale_height)
	enemy.fly_to(_spot, 2.5, delta)
	var power := smoothstep(0.0, 0.4, _time)
	enemy.set_wind(power * 0.85, _aim, -1.0, wind_length, pull_angle)
	if enemy.wind_reaches(_aim, wind_length, pull_angle):
		var gap: Vector3 = enemy.flat(enemy.global_position - enemy.player.global_position)
		if gap.length() > 1.4:
			enemy.push_hero(gap.normalized() * lerpf(pull_near, pull_far, clampf(gap.length() / wind_length, 0.0, 1.0)) * power, delta)
	var warn_at := inhale_time - 0.5
	if before < warn_at and _time >= warn_at:
		enemy.alert_indicator.play_attack_warning(0.4)
	if _time >= inhale_time:
		_phase = Phase.BLOW
		_time = 0.0
		enemy.play_action(&"blow")
		enemy.play_sound("blow")


func _blow(delta: float) -> void:
	_turn(delta, turn_speed if _time < JET_START else blow_turn_speed)
	var power := smoothstep(JET_START, JET_START + 0.12, _time) * (1.0 - smoothstep(JET_END - 0.15, JET_END, _time))
	enemy.set_wind(power, _aim, 1.0, wind_length, wind_angle)
	var back: Vector3 = -enemy.flat(_aim).normalized()
	enemy.velocity = enemy.velocity.lerp(enemy.recoil(back, recoil * power), minf(6.0 * delta, 1.0))
	_push = Vector3.ZERO
	var hero: Player = enemy.player
	var angle := cape_angle if hero.glide_ability.is_gliding else wind_angle
	if power > 0.0 and enemy.wind_reaches(_aim, wind_length, angle):
		var near: float = 1.0 - (hero.global_position - enemy.global_position).length() / wind_length
		var strength := lerpf(push_far, push_near, clampf(near, 0.0, 1.0)) * power
		if hero.glide_ability.is_gliding:
			strength *= cape_factor
		elif hero.is_rolling:
			strength *= roll_factor
		_push = -back * strength
		enemy.push_hero(_push, delta)
		_carry_in_air(hero, delta)
	if _time >= JET_END:
		transitioned.emit(self, "deflated")


# В воздухе ветер ещё и разгоняет: струя кончилась, а героя несёт дальше
func _carry_in_air(hero: Player, delta: float) -> void:
	if hero.is_on_floor() or hero.is_respawning:
		return
	var along := hero.velocity.dot(_push.normalized())
	if along < _push.length() * 0.6:
		hero.velocity += _push.normalized() * _push.length() * 1.5 * delta


func _turn(delta: float, speed: float) -> void:
	var hero: Vector3 = enemy.player.global_position + enemy.flat(enemy.player.velocity).limit_length(LEAD_SPEED) * lead_time
	enemy.handle_rotation(delta, hero, speed)
	var forward: Vector3 = enemy.flat(enemy.global_basis.z).normalized()
	var gap: Vector3 = hero + Vector3.UP * 0.7 - enemy.beak_position()
	var pitch := clampf(gap.y / maxf(enemy.flat(gap).length(), 0.5), -PITCH_LIMIT, PITCH_LIMIT)
	_aim = (forward + Vector3.UP * pitch).normalized()


func exit() -> void:
	enemy.set_wind(0.0)
	AIDirector.return_attack_token(enemy)
