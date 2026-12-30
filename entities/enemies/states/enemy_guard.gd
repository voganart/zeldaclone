extends State

## Блок: обычные удары спереди вязнут. Пробивают его третий удар серии и удар о землю,
## а со спины блока нет. Держать вечно нельзя: сам опускает или отвечает ударом.

const SHIELD := preload("res://vfx/guard_shield/guard_shield.gd")

@export var guard_time_min: float = 1.3
@export var guard_time_max: float = 2.2
@export var guard_angle: float = 75.0 ## Закрыт спереди на столько градусов в каждую сторону
@export var max_blocks: int = 3 ## Столько ударов принял — отвечает своим
@export var turn_speed: float = 3.5 ## Медленнее, чем в бою: можно зайти за спину
@export var creep_speed: float = 1.0
@export var break_stun: float = 1.5 ## Пробили — столько стоит оглушённый

const RECOIL_TIME := 0.24

@export var recoil_speed: float = 4.5 ## Удар в щит отодвигает назад

var enemy: Enemy
var _recoil := 0.0
var _timer := 0.0
var _blocks := 0
var _shield: SHIELD

func enter() -> void:
	enemy = entity as Enemy
	_timer = randf_range(guard_time_min, guard_time_max)
	_blocks = 0
	_recoil = 0.0
	enemy.nav_agent.set_velocity(Vector3.ZERO)
	enemy.set_move_mode("chase")
	enemy.say(enemy.sfx_taunt)
	if not _shield:
		_shield = SHIELD.new()
		enemy.add_child(_shield)
		enemy.died.connect(_shield.clear)
	_shield.raise(enemy.skeleton)

func physics_update(delta: float) -> void:
	if not is_instance_valid(enemy.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	_timer -= delta
	var player_pos := enemy.player.global_position
	var dist := enemy.global_position.distance_to(player_pos)
	enemy.handle_rotation(delta, player_pos, turn_speed)
	if _recoil > 0.0: # Едет назад, упираясь
		_recoil -= delta
		var away := (enemy.global_position - player_pos).slide(Vector3.UP).normalized()
		enemy.leap(away * recoil_speed * maxf(_recoil / RECOIL_TIME, 0.0), RECOIL_TIME)
		return
	if dist > enemy.attack_component.attack_range * 0.8:
		enemy.nav_agent.target_position = player_pos
		enemy.nav_agent.max_speed = creep_speed
		enemy.move_toward_path()
	else:
		enemy.nav_agent.set_velocity(Vector3.ZERO)
	enemy.update_movement_animation(delta)
	if _timer > 0.0 and _blocks < max_blocks:
		return
	if dist <= enemy.attack_component.attack_range and AIDirector.request_attack_token(enemy):
		transitioned.emit(self, GameConstants.STATE_ATTACK)
	elif _timer <= 0.0:
		transitioned.emit(self, GameConstants.STATE_COMBAT_STANCE)

func covers(point: Vector3) -> bool:
	var to_point := (point - enemy.global_position).slide(Vector3.UP)
	return enemy.global_basis.z.angle_to(to_point) < deg_to_rad(guard_angle)

func absorb() -> void:
	_blocks += 1
	_recoil = RECOIL_TIME
	enemy.say(enemy.sfx_taunt)
	_shield.absorb()
	VfxPool.spawn_effect(5, enemy.global_position)
	GameEvents.camera_shake_requested.emit(0.15, 0.1)

func shatter() -> void:
	_shield.shatter(break_stun)

func on_damage_taken(_is_heavy: bool = false) -> void:
	if not enemy.is_dead():
		transitioned.emit(self, GameConstants.STATE_COMBAT_STANCE)

func exit() -> void:
	_shield.lower()
	enemy.attack_component.on_guard_ended()
