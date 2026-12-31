extends State

var player: Player
var prev_velocity_y: float = 0.0
var coyote_time: float = 0.12
var _coyote_timer: float = 0.0

func enter() -> void:
	player = entity as Player
	
	# === ВАЖНО: Переключаем Transition в воздух ===
	player.set_air_state("air")
	player.set_slam_state("off") # Гарантируем, что слэм выключен
	# ==============================================

	if player.velocity.y > 0:
		player.set_jump_state("Start")
	else:
		player.set_jump_state("Mid")
	if player.velocity.y <= 0 and not player.air_dash_ability.is_carrying:
		player.movement_component.begin_air(player.get_movement_vector(), false)
	
	_coyote_timer = coyote_time if player.current_jump_count == 0 else 0.0

func exit() -> void:
	player.glide_ability.stop()
	if player.air_dash_ability.is_carrying:
		player.air_dash_ability.stop_dash()

func physics_update(delta: float) -> void:
	var dash := player.air_dash_ability
	var was_carrying := dash.is_carrying
	if was_carrying:
		dash.carry(delta, player.get_movement_vector())
		if not dash.is_carrying:
			player.movement_component.begin_air(player.get_movement_vector(), false)
	var is_gliding: bool = not was_carrying and player.glide_ability.update(delta, player.input_handler.is_jump_held)
	if not is_gliding and not was_carrying:
		player.apply_gravity(delta)
	if _coyote_timer > 0.0:
		_coyote_timer -= delta
	
	# Обновление фаз анимации прыжка (Start -> Mid)
	if player.velocity.y < 0 and prev_velocity_y >= 0:
		player.set_jump_state("Mid")
	
	prev_velocity_y = player.velocity.y
	
	# Управление в воздухе
	var input_vec = player.get_movement_vector()
	if not is_gliding and not was_carrying: # Под плащом и в рывке скорость ведёт сама способность
		player.apply_movement_velocity(delta, input_vec, player.movement_component.air_speed)
	player.rot_char(delta)
	player.tilt_character(delta) 
	# --- ПЕРЕХОДЫ ---
	
	# Приземление
	if player.is_on_floor():
		player.set_jump_state("End")
		transitioned.emit(self, GameConstants.STATE_MOVE)
		return
		
	# Двойной прыжок
	if player.input_handler.check_jump():
		var can_jump = false
		if player.current_jump_count == 0:
			if _coyote_timer > 0.0:
				can_jump = true
			elif player.movement_component.max_jump_count >= 2:
				# Сорвался с уступа: остаётся только второй прыжок
				player.current_jump_count = 1
				can_jump = true
		elif player.current_jump_count > 0 and player.current_jump_count < 2:
			can_jump = true
		elif player.current_jump_count == 2 and player.air_dash_ability.bonus_jump_granted:
			can_jump = true
			
		if can_jump:
			player.glide_ability.stop()
			if dash.is_carrying:
				dash.stop_dash()
				player.movement_component.begin_air(input_vec, false)
			player.perform_jump()
			player.set_jump_state("Start") # Рестарт анимации прыжка
			
	# Air Dash
	# По нажатию, а не по удержанию: иначе прыжок на бегу сразу тратит рывок
	if player.input_handler.is_roll_buffered:
		if player.air_dash_ability.can_dash():
			player.input_handler.check_roll()
			transitioned.emit(self, GameConstants.STATE_DASH)
			return
			
	# С мечом — удар в цель, без него — удар о землю
	if player.input_handler.is_attack_pressed:
		if player.plunge_ability.can_plunge():
			player.input_handler.check_attack()
			transitioned.emit(self, GameConstants.STATE_PLUNGE)
			return
		if player.ground_slam_ability.can_slam():
			player.input_handler.check_attack()
			transitioned.emit(self, GameConstants.STATE_SLAM)
			return
