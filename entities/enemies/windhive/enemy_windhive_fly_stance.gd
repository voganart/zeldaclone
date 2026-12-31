extends State

## Летун кружит вокруг героя и ждёт очереди напасть (AIDirector). Дальность удара — attack_range,
## отдых между ударами — attack_cooldown в EnemyAttackComponent.

@export var orbit_radius: float = 5.0 ## На каком расстоянии от героя кружит, м
@export var orbit_speed: float = 2.0 ## Скорость по кругу, м/с
@export var first_delay: float = 0.8 ## Подлетел — столько не нападает
@export var lose_distance: float = 10.0 ## Герой дальше — снова погоня
@export var lose_sight_time: float = 1.2
@export var over_floor: bool = false ## Кружит только над площадкой, за край не вылетает

const LEAD := 0.5 # На сколько радиан вперёд по кругу смотрит цель

var enemy: Enemy
var _wait := 0.0
var _unseen := 0.0
var _side := 1.0
var _turned := 0.0


func enter() -> void:
	enemy = entity as Enemy
	_wait = first_delay
	_unseen = 0.0
	_side = 1.0 if randf() < 0.5 else -1.0
	enemy.set_combat_music(true)
	enemy.play_loop(&"fly_idle")


func physics_update(delta: float) -> void:
	if not is_instance_valid(enemy.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	var hero: Vector3 = enemy.player.global_position
	var from_hero: Vector3 = enemy.flat(enemy.global_position - hero)
	_unseen = 0.0 if enemy.sees_player() else _unseen + delta
	if _unseen > lose_sight_time or from_hero.length() > lose_distance or enemy.is_too_far():
		transitioned.emit(self, GameConstants.STATE_CHASE)
		return
	if _unseen == 0.0:
		AIDirector.report_player(enemy.player)

	_turned -= delta
	if enemy.is_on_wall() and _turned <= 0.0:
		_side = -_side
		_turned = 1.0
	var goal := hero + from_hero.normalized().rotated(Vector3.UP, LEAD * _side) * orbit_radius
	if over_floor and enemy.ground_below(goal, 4.0) == Vector3.INF:
		if _turned <= 0.0:
			_side = -_side
			_turned = 1.0
		goal = hero + from_hero.limit_length(orbit_radius)
		if enemy.ground_below(goal, 4.0) == Vector3.INF:
			goal = hero + from_hero * 0.7
	goal.y = enemy.flight_y()
	enemy.fly_to(goal, orbit_speed, delta)
	enemy.handle_rotation(delta, hero, 5.0)

	_wait -= delta
	if _wait > 0.0 or _unseen > 0.0 or from_hero.length() > enemy.attack_component.attack_range:
		return
	var may_strike: bool = AIDirector.is_partner(enemy) or enemy.attack_component.is_attack_ready(AIDirector.get_tempo(enemy))
	if may_strike and AIDirector.request_attack_token(enemy):
		transitioned.emit(self, GameConstants.STATE_ATTACK)


# Право бить не пропадает, если сбили до замаха
func on_damage_taken(_is_heavy: bool = false) -> void:
	if AIDirector.is_partner(enemy):
		AIDirector.return_attack_token(enemy)
