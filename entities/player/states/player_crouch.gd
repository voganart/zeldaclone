extends State

## Присед: медленнее и тише. Повторное нажатие, бег, прыжок или удар поднимают на ноги,
## короткое нажатие бега — кувырок, после которого Тико остаётся в приседе.

var player: Player
var _run_time := 0.0
var _keep_low := false
var _skip_run := false # Присел на бегу: зажатый бег не должен сразу поднять


func enter() -> void:
	player = entity as Player
	player.is_crouching = true
	player.crouch_after_roll = false
	player.is_running = false
	player.is_auto_running = false
	player.is_trying_to_run = false
	_run_time = 0.0
	_keep_low = false
	_skip_run = Input.is_action_pressed(GameConstants.INPUT_RUN)
	player.set_life_state("alive")
	player.set_air_state("ground")
	player.set_slam_state("off")
	player.set_jump_state("End")
	player.shrink_collider()
	if player.shape_cast:
		player.shape_cast.enabled = true


func physics_update(delta: float) -> void:
	player.apply_gravity(delta)
	if not player.is_on_floor():
		transitioned.emit(self, GameConstants.STATE_AIR)
		return

	var input := player.input_handler
	var can_stand := player.can_restore_collider()

	if _skip_run:
		_skip_run = input.is_run_pressed
	elif input.is_run_just_released:
		var tapped := _run_time > 0.0 and _run_time <= player.roll_threshold
		_run_time = 0.0
		if tapped and player.can_roll():
			_keep_low = true
			player.crouch_after_roll = true
			transitioned.emit(self, GameConstants.STATE_ROLL)
			return
	# Обнуляет только отпускание: оно приходит на кадр позже, чем кнопка перестаёт быть нажатой
	if input.is_run_pressed and not _skip_run:
		_run_time += delta

	if can_stand:
		if input.is_attack_pressed and player.can_attack:
			input.check_attack()
			transitioned.emit(self, GameConstants.STATE_ATTACK)
			return
		if input.check_jump():
			player.perform_jump()
			transitioned.emit(self, GameConstants.STATE_AIR)
			return
		if input.is_crouch_just_pressed or _run_time > player.roll_threshold:
			transitioned.emit(self, GameConstants.STATE_MOVE)
			return

	var move := player.get_movement_vector()
	player.apply_movement_velocity(delta, move, player.crouch_speed)
	player.rot_char(delta)
	player.handle_move_animation(delta, move)


func exit() -> void:
	player.is_crouching = false
	if player.shape_cast:
		player.shape_cast.enabled = false
	if not _keep_low:
		player.restore_collider()
