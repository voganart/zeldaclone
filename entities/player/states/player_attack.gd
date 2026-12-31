extends State

# Времена — в секундах исходной анимации, при проигрывании делятся на скорость.
# recover — момент, когда удар уже нанесён и его можно прервать ударом, бегом или прыжком.
const STEPS: Array[Dictionary] = [
	{ "anim": GameConstants.ANIM_PLAYER_ATTACK_1, "recover": 0.267, "speed": 1.0, "lunge": 0.8 },
	{ "anim": GameConstants.ANIM_PLAYER_ATTACK_2, "recover": 0.233, "speed": 0.85, "lunge": 1.26 },
	{ "anim": GameConstants.ANIM_PLAYER_ATTACK_3, "recover": 0.367, "speed": 0.85, "lunge": 2.12 },
]
const FINISHER_STEP: int = 2
const FINISHER_MAX_TARGETS: int = 3
# Без навыка комбо удары одиночные: чуть реже, чем внутри серии
const SINGLE_HIT_DELAY: float = 0.12
const THRUST_VFX: int = 9
const HAND_RESET_MSEC: int = 1000
const LUNGE_STOP_DISTANCE: float = 1.15
const LUNGE_FACTOR_IDLE: float = 0.5
const LUNGE_FACTOR_MAX: float = 2.5
# Меньше — резче доводка до цели
const LUNGE_TRACKING: float = 0.35

var player: Player
var attack_friction: float = 25.0
var current_anim_length: float = 0.0
var recover_time: float = 0.0
var anim_speed: float = 1.0 # Секунды удара в секунды анимации
var elapsed_time: float = 0.0
var step: int = 0
var lunge_target: Node3D = null

# Флаг для предотвращения преждевременного выхода при self-transition
var is_chaining: bool = false
var attack_queued: bool = false

var _sword: bool = false # Чем бьём, решается в начале удара
var _hammer: bool = false
var _struck: bool = false # Молот уже ударил о землю
var _steps: Array[Dictionary] = STEPS
var _thrust: bool = false # Укол из переката
var _left_hand_next: bool = false
var _last_attack_msec: int = 0

func enter() -> void:
	player = entity as Player
	player.is_attacking = true
	player.can_attack = false
	player.hitbox_active_timer = 0.0
	player.combo_reset_timer.stop()
	
	elapsed_time = 0.0
	is_chaining = false
	attack_queued = false
	
	_sword = player.sword.is_equipped()
	_hammer = player.hammer.is_equipped()
	_struck = false
	_steps = player.sword.STEPS if _sword else STEPS
	_thrust = _sword and player.thrust_ready
	player.thrust_ready = false
	step = player.sword.THRUST_STEP if _thrust else _pick_step()
	_setup_step_parameters()
	
	lunge_target = player.apply_attack_impulse()
	_update_lunge()
	
	var data: Dictionary = _step_data()
	var speed: float = maxf(player.primary_attack_speed * float(data["speed"]), 0.01)
	if _sword:
		player.sword.swing(step, speed)
		if _thrust:
			VfxPool.spawn_effect(THRUST_VFX, player.global_position + Vector3.UP * 0.7, Vector3(0, player.rotation.y, 0))
	elif _hammer:
		player.hammer.swing(step, speed)
	else:
		player.play_attack_feedback(step)
	player.set_tree_attack_speed(speed)
	player.trigger_attack(step)
	if _hammer: # Свои клипы, а не удары кулаком
		player.anim_tree.set(AnimationController.P_ATTACK_IDX, "Hammer%d" % (step + 1))
	
	var anim_name: String = data["anim"]
	if player.anim_player.has_animation(anim_name):
		current_anim_length = player.anim_player.get_animation(anim_name).length / speed
	else:
		current_anim_length = 0.5
		push_warning("Animation not found: " + anim_name)
	
	recover_time = float(data["recover"]) / speed
	anim_speed = speed
	
	if _sword or _hammer:
		player.combat_component.hit_enemies_current_attack.clear()
	else:
		player.start_hitbox_monitoring()

func physics_update(delta: float) -> void:
	player.apply_gravity(delta)
	player.rot_char(delta)
	
	elapsed_time += delta
	if lunge_target:
		_update_lunge()
	if _sword:
		_update_blade()
	elif _hammer and not _struck and elapsed_time * anim_speed >= _step_data()["hit"]:
		_struck = true
		player.hammer.strike(step)
	
	# --- 1. ПРЕРЫВАНИЕ РОЛЛОМ (в любой момент удара) ---
	if player.input_handler.is_roll_buffered and player.can_roll():
		player.input_handler.check_roll()
		transitioned.emit(self, GameConstants.STATE_ROLL)
		return
	
	# --- 2. СЛЕДУЮЩИЙ УДАР ---
	# Нажатие запоминается с начала удара и срабатывает, как только удар нанесён
	if player.input_handler.check_attack():
		attack_queued = true
	
	if attack_queued and _can_chain():
		is_chaining = true
		if _is_combo_unlocked():
			player.combo_count = 1 if _thrust else player.combo_count + 1 # После укола серия идёт со второго взмаха
		# ПЕРЕЗАПУСК СОСТОЯНИЯ (Self-Transition)
		state_machine.change_state(GameConstants.STATE_ATTACK)
		return
	
	if elapsed_time >= recover_time:
		player.stop_punch_trails()
		player.sword.stop_trail()
		player.hammer.stop_trail()
	
	# --- 3. ВЫХОД ИЗ ОТКАТА В ПРЫЖОК ИЛИ БЕГ ---
	if elapsed_time >= recover_time:
		if player.is_on_floor() and player.input_handler.check_jump():
			player.perform_jump()
			transitioned.emit(self, GameConstants.STATE_AIR)
			return
		if not attack_queued and player.input_handler.move_vector.length() > 0.2:
			transitioned.emit(self, GameConstants.STATE_MOVE)
			return
	
	# --- 4. ФИЗИКА ТРЕНИЯ ---
	player.velocity.x = move_toward(player.velocity.x, 0, attack_friction * delta)
	player.velocity.z = move_toward(player.velocity.z, 0, attack_friction * delta)
	
	# --- 5. ЗАВЕРШЕНИЕ АНИМАЦИИ ---
	if elapsed_time >= current_anim_length:
		transitioned.emit(self, GameConstants.STATE_MOVE)

func _step_data() -> Dictionary:
	if _hammer:
		return player.hammer.get_step(step)
	return player.sword.THRUST if _thrust else _steps[step]

func _update_blade() -> void:
	var data := _step_data()
	var time := elapsed_time * anim_speed
	if time >= data["hit"] and time <= data["hit"] + player.sword.HIT_WINDOW:
		player.combat_component.strike_arc(data["reach"], data["angle"])

func _is_combo_unlocked() -> bool:
	return player.combat_component.max_combo_hits > 1

func _pick_step() -> int:
	if _is_combo_unlocked():
		return clampi(player.combo_count, 0, STEPS.size() - 1)
	
	# Без навыка: одиночные удары, руки чередуются
	var now := Time.get_ticks_msec()
	if now - _last_attack_msec > HAND_RESET_MSEC:
		_left_hand_next = false
	_last_attack_msec = now
	var picked := 1 if _left_hand_next else 0
	_left_hand_next = not _left_hand_next
	return picked

func _can_chain() -> bool:
	if _thrust:
		return elapsed_time >= recover_time
	if _is_combo_unlocked():
		return step < player.combat_component.max_combo_hits - 1 and elapsed_time >= recover_time
	return elapsed_time >= recover_time + SINGLE_HIT_DELAY

func _setup_step_parameters() -> void:
	var is_finisher := step == FINISHER_STEP
	player.current_attack_knockback_enabled = true
	player.current_attack_damage = 2.0 if is_finisher or _thrust else 1.0
	player.has_hyper_armor = is_finisher
	if _hammer:
		player.current_attack_damage = player.hammer.damage[step]
		player.current_knockback_strength = player.hammer.push[step]
		player.current_knockback_height = player.hammer.push_up[step]
		return
	player.combat_component.max_targets_per_attack = FINISHER_MAX_TARGETS if is_finisher else 1
	
	if is_finisher:
		player.current_knockback_strength = player.kb_strength_finisher
		player.current_knockback_height = player.kb_height_finisher
	else:
		player.current_knockback_strength = player.kb_strength_normal
		player.current_knockback_height = player.kb_height_normal

# Выпад подстраивается под дистанцию: до врага дотягиваемся, но не влетаем в него.
# С целью пересчитывается каждый кадр — после прошлого удара враг ещё отлетает
func _update_lunge() -> void:
	if is_instance_valid(lunge_target):
		var offset := lunge_target.global_position - player.global_position
		offset.y = 0.0
		var gap := maxf(offset.length() - LUNGE_STOP_DISTANCE, 0.0)
		var reach := float(_step_data()["lunge"]) * LUNGE_TRACKING
		player.root_motion_speed_factor = clampf(gap / reach, 0.0, LUNGE_FACTOR_MAX)
	elif _thrust or player.input_handler.move_vector.length() > 0.2:
		player.root_motion_speed_factor = 1.0
	else:
		player.root_motion_speed_factor = LUNGE_FACTOR_IDLE

func exit() -> void:
	player.set_tree_attack_speed(1.0)
	player.has_hyper_armor = false
	player.root_motion_speed_factor = 1.0
	player.stop_punch_trails()
	player.sword.end_swing()
	player.hammer.end_swing()
	
	if is_chaining:
		return
	
	player.anim_controller.abort_attack()
	player.stop_hitbox_monitoring()
	player.is_attacking = false
	
	if not _is_combo_unlocked():
		player.start_attack_cooldown()
		return
	
	if not _thrust and step >= player.combat_component.max_combo_hits - 1:
		player.start_combo_cooldown() # Долгий откат после финишера
	else:
		player.combo_count = 1 if _thrust else step + 1
		player.start_attack_cooldown()
		player.combo_reset_timer.start() # Таймер сброса серии
