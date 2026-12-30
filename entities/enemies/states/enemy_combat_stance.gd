extends State

## Тактическая стойка: враг занимает слот на кольце вокруг игрока (окружение),
## ждёт токен атаки, затем сближается и бьёт. Всё движение — по навмешу,
## поэтому стены и препятствия обходятся, а не таранятся.

@export var strafe_speed: float = 2.2 ## Скорость перемещения по кольцу
@export var change_dir_time_min: float = 2.5 ## Мин. время до смены слота (обход)
@export var change_dir_time_max: float = 5.0
@export var initial_attack_delay: float = 0.2
@export var slot_reach_distance: float = 0.7
@export var disengage_distance: float = 9.0 ## Дальше — снова погоня
@export var engage_timeout: float = 2.5 ## Не дотянулся до игрока — отдаёт токен
@export var bluff_time: float = 0.45 ## Подскок к игроку или ложный замах
@export var hop_in_distance: float = 2.0 ## Ближе ложный подскок не подводит
@export var rush_speed_factor: float = 1.5 ## Рывок после ложного замаха и заход вторым в паре
@export var guard_distance: float = 3.4 ## Блок поднимает, только когда игрок так близко
@export var press_speed: float = 1.8 ## Шаг того, кто давит спереди
@export var press_sway: float = 0.55 ## На сколько радиан он при этом заходит вбок
@export var path_update_interval: float = 0.2
@export var lose_sight_time: float = 0.6 ## Не видит игрока дольше — идёт его искать
@export var wall_check_interval: float = 0.3 ## Как часто проверять, не зашёл ли игрок за стену

var enemy: Enemy
var slot_index: int = -1
var change_dir_timer: float = 0.0
var attack_delay_timer: float = 0.0
var path_timer: float = 0.0
var wall_check_timer: float = 0.0
var unseen_timer: float = 0.0
var engaging: bool = false
var engage_timer: float = 0.0
var bluffing: bool = false
var bluff_timer: float = 0.0
var bluff_count: int = 0
var sway_side: float = 1.0
const DODGE_DISTANCE := 2.6
var was_player_attacking: bool = false
var striking: bool = false ## Уходит в удар: право остаётся при нём
var rushing: bool = false ## Рывок после ложного замаха

func enter() -> void:
	enemy = entity as Enemy
	engaging = false
	bluffing = false
	rushing = false
	striking = false
	sway_side = 1.0 if randf() < 0.5 else -1.0
	unseen_timer = 0.0
	path_timer = 0.0
	wall_check_timer = randf() * wall_check_interval
	change_dir_timer = randf_range(0.3, change_dir_time_min)
	attack_delay_timer = initial_attack_delay
	slot_index = AIDirector.request_position_slot(enemy)

	enemy.set_combat_music(true)
	enemy.set_move_mode("strafe")
	if enemy.attack_component.rush_next and is_instance_valid(enemy.player):
		enemy.attack_component.rush_next = false
		rushing = true
		_start_bluff()

func physics_update(delta: float) -> void:
	if not is_instance_valid(enemy.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return

	var player_pos: Vector3 = enemy.player.global_position
	var dist = enemy.global_position.distance_to(player_pos)

	if dist > disengage_distance:
		transitioned.emit(self, GameConstants.STATE_CHASE)
		return

	if enemy.sees_player():
		unseen_timer = 0.0
		AIDirector.report_player(enemy.player)
	else:
		unseen_timer += delta
		if unseen_timer > lose_sight_time:
			transitioned.emit(self, GameConstants.STATE_CHASE)
			return

	# Игрок ушёл за стену: не топчемся у неё, а бежим в обход
	wall_check_timer -= delta
	if wall_check_timer <= 0:
		wall_check_timer = wall_check_interval
		if enemy.is_player_walled_off(2.0):
			transitioned.emit(self, GameConstants.STATE_CHASE)
			return

	if attack_delay_timer > 0:
		attack_delay_timer -= delta

	if bluffing:
		_update_bluff(delta, player_pos, dist)
		return

	var swing: bool = enemy.player.is_attacking
	var swing_started := swing and not was_player_attacking
	was_player_attacking = swing
	if swing_started and dist < DODGE_DISTANCE and enemy.attack_component.wants_dodge():
		transitioned.emit(self, "evade")
		return

	if not engaging and dist < guard_distance and enemy.can_guard() and enemy.attack_component.wants_guard():
		transitioned.emit(self, "guard")
		return

	# 1. Получить право на атаку
	if not engaging and AIDirector.is_partner(enemy):
		engaging = true
		engage_timer = engage_timeout
	if not engaging and attack_delay_timer <= 0 and enemy.attack_component.is_attack_ready(AIDirector.get_tempo(enemy)):
		if AIDirector.request_attack_token(enemy):
			engaging = true
			engage_timer = engage_timeout

	# 2. Атака: сближение по навмешу и удар
	if engaging:
		if dist <= enemy.attack_component.attack_range:
			striking = true
			engaging = false # токен уходит в атаку вместе с врагом
			transitioned.emit(self, GameConstants.STATE_ATTACK)
			return
		engage_timer -= delta
		if engage_timer <= 0:
			engaging = false
			rushing = false
			AIDirector.return_attack_token(enemy)
		else:
			enemy.set_move_mode("chase")
			var hurried: bool = rushing or AIDirector.is_partner(enemy)
			_move_to(player_pos, enemy.run_speed * (rush_speed_factor if hurried else 1.0), delta)
			enemy.handle_rotation(delta, player_pos, enemy.combat_rotation_speed)
			enemy.update_movement_animation(delta)
			return

	# 3. Ожидание: держим свой слот на кольце, иногда меняем его (обход с фланга)
	change_dir_timer -= delta
	if change_dir_timer <= 0:
		change_dir_timer = randf_range(change_dir_time_min, change_dir_time_max)
		slot_index = AIDirector.shift_position_slot(enemy)
		sway_side = -sway_side
		if randf() < enemy.attack_component.bluff_chance:
			if AIDirector.request_bluff(enemy, bluff_time + 0.15):
				_start_bluff()
				return
			change_dir_timer = 0.5 # Пугает другой: попробуем чуть позже
	else:
		slot_index = AIDirector.request_position_slot(enemy)

	var target := enemy.global_position
	var pressing := AIDirector.is_presser(enemy)
	if pressing:
		# Держится вплотную перед игроком и покачивается из стороны в сторону
		var side: Vector3 = (enemy.global_position - player_pos).slide(Vector3.UP).normalized().rotated(Vector3.UP, press_sway * sway_side)
		target = player_pos + side * maxf(AIDirector.PRESS_DISTANCE, enemy.attack_component.attack_range * 0.9)
	elif slot_index >= 0:
		target = AIDirector.get_slot_world_pos(slot_index, enemy.player)
	else:
		# Слотов нет — держим дистанцию кольца по прямой от игрока
		var away = enemy.global_position - player_pos
		away.y = 0
		target = player_pos + away.normalized() * AIDirector.SLOT_DISTANCE

	var to_target = target - enemy.global_position
	to_target.y = 0
	var gap = to_target.length()
	if gap > slot_reach_distance:
		var close = gap < 3.0
		if close:
			_update_step_mode()
		else:
			enemy.set_move_mode("chase")
		var step_speed := press_speed if pressing else strafe_speed
		_move_to(target, step_speed if close else enemy.run_speed, delta)
	else:
		enemy.nav_agent.set_velocity(Vector3.ZERO)

	enemy.handle_rotation(delta, player_pos, enemy.combat_rotation_speed)
	enemy.update_movement_animation(delta)

# Пугает без урона: красного «!» и дорожки нет — по ним игрок отличает настоящий удар
func _start_bluff() -> void:
	bluffing = true
	bluff_count += 1
	bluff_timer = bluff_time
	path_timer = 0.0
	enemy.say(enemy.sfx_taunt)
	if enemy.attack_component.bluff_kind == 1:
		enemy.nav_agent.set_velocity(Vector3.ZERO)
		enemy.set_move_mode("chase")
		enemy.trigger_attack_oneshot("Attack%d" % randi_range(1, 2))

func _update_bluff(delta: float, player_pos: Vector3, dist: float) -> void:
	bluff_timer -= delta
	if enemy.attack_component.bluff_kind == 0 and dist > hop_in_distance:
		_move_to(player_pos, enemy.run_speed, delta)
	else:
		enemy.nav_agent.set_velocity(Vector3.ZERO)
	enemy.handle_rotation(delta, player_pos, enemy.combat_rotation_speed)
	enemy.update_movement_animation(delta)
	if bluff_timer <= 0.0:
		_end_bluff()

func _end_bluff() -> void:
	if not bluffing:
		return
	bluffing = false
	if enemy.attack_component.bluff_kind == 1:
		enemy.anim_controller.abort_attack()
	if rushing:
		attack_delay_timer = 0.0
		enemy.attack_component.hurry()

# В strafe есть только боковые шаги: вперёд/назад играем ходьбой, иначе враг скользит в стойке
func _update_step_mode() -> void:
	var local_vel: Vector3 = enemy.global_transform.basis.inverse() * enemy.velocity
	var side := absf(local_vel.x)
	var front := absf(local_vel.z)
	if front > 0.3 and front > side * 1.5:
		enemy.set_move_mode("chase")
	elif side > 0.3 and side > front * 1.5:
		enemy.set_move_mode("strafe")

func _move_to(target: Vector3, speed: float, delta: float) -> void:
	path_timer -= delta
	if path_timer <= 0:
		path_timer = path_update_interval + randf_range(-0.05, 0.05)
		enemy.nav_agent.target_position = target
	enemy.nav_agent.max_speed = speed
	enemy.move_toward_path()

func on_damage_taken(_is_heavy: bool = false) -> void:
	# Получив удар, враг перестаёт ждать и сам ищет момент для ответа
	attack_delay_timer = 0.0
	_end_bluff()

func exit() -> void:
	_end_bluff()
	if not striking and (engaging or AIDirector.is_partner(enemy)):
		engaging = false
		AIDirector.return_attack_token(enemy)
	enemy.set_move_mode("normal")
