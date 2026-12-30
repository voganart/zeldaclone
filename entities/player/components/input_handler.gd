class_name PlayerInput
extends Node

const INPUT_SPRINT := &"sprint"
const STICK_GRACE := 0.15 ## Стик проскочил центр при развороте: бег не сбрасываем
const TAP_GAP := 2 ## Отпускание кнопки может прийти на кадр позже

@export var buffer_window: float = 0.2

var move_vector: Vector2 = Vector2.ZERO
var is_run_pressed: bool = false
var is_run_just_released: bool = false
var is_crouch_just_pressed: bool = false
var is_jump_held: bool = false

# Таймеры буфера
var _jump_buffer_timer: float = 0.0
var _attack_buffer_timer: float = 0.0
var _roll_buffer_timer: float = 0.0

var input_enabled: bool = true
# Кнопку бега зажали ещё в меню паузы: её отпускание не должно стать перекатом
var _skip_run_release: bool = false

var _sprint: bool = false # Бег включён переключателем и держится, пока герой идёт
var _still_time: float = 0.0
var _hold_time: float = 0.0
var _hold_used: bool = false # Это удержание уже переключило бег: перекатом не станет
var _hold_can_stop: bool = false
var _ticks_after_run: int = 0

@onready var _player := get_parent() as Player

func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		_clear_input()
		_skip_run_release = Input.is_action_pressed(GameConstants.INPUT_RUN)

func _physics_process(delta: float) -> void:
	if (
		not input_enabled
		or DebugTools.is_gameplay_input_blocked()
	):
		_clear_input()
		return
		
	move_vector = Input.get_vector(
		GameConstants.INPUT_MOVE_LEFT, 
		GameConstants.INPUT_MOVE_RIGHT, 
		GameConstants.INPUT_MOVE_UP, 
		GameConstants.INPUT_MOVE_DOWN
	)
	
	is_run_pressed = Input.is_action_pressed(GameConstants.INPUT_RUN)
	is_run_just_released = Input.is_action_just_released(GameConstants.INPUT_RUN)
	is_crouch_just_pressed = Input.is_action_just_pressed(GameConstants.INPUT_CROUCH)
	is_jump_held = Input.is_action_pressed(GameConstants.INPUT_JUMP)
	if _skip_run_release and not is_run_pressed:
		_skip_run_release = false
		is_run_just_released = false
	_update_sprint(delta)
	
	_update_timers(delta)
	
	if Input.is_action_just_pressed(GameConstants.INPUT_JUMP):
		_jump_buffer_timer = buffer_window
		
	if Input.is_action_just_pressed(GameConstants.INPUT_ATTACK_PRIMARY):
		_attack_buffer_timer = buffer_window
		
	if Input.is_action_just_pressed(GameConstants.INPUT_RUN):
		_roll_buffer_timer = buffer_window

## Бег без удержания: отдельная кнопка (L3) или кнопка бега в режиме «переключать»
func _update_sprint(delta: float) -> void:
	var held := is_run_pressed
	if Input.is_action_just_pressed(GameConstants.INPUT_RUN):
		_hold_time = 0.0
		_hold_used = false
		# В воздухе это рывок, в ударе — перекат: долгое нажатие не должно остановить бег
		_hold_can_stop = _player.is_on_floor() and not _player.is_attacking and not _player.is_rolling
		_player.shift_pressed_time = 0.0 # Иначе после переключателя короткое нажатие не станет перекатом
	elif held and GameSettings.run_toggle and not _hold_used:
		_hold_time += delta
		if _hold_time > _player.roll_threshold:
			if not (_sprint or _player.is_auto_running):
				_start_sprint()
			elif _hold_can_stop:
				_stop_sprint()
			_hold_used = true

	if Input.is_action_just_pressed(INPUT_SPRINT):
		if _sprint:
			_stop_sprint()
		else:
			_start_sprint()

	_still_time = 0.0 if held or move_vector.length() > 0.01 else _still_time + delta
	if _still_time > STICK_GRACE or is_crouch_just_pressed:
		_sprint = false

	if _hold_used:
		is_run_just_released = false
	is_run_pressed = _sprint or (held and not _hold_used)

	_ticks_after_run = 0 if held or is_run_just_released else _ticks_after_run + 1
	if _sprint and _ticks_after_run > TAP_GAP:
		# Бег включён сразу, без ожидания, не окажется ли нажатие перекатом
		_player.shift_pressed_time = maxf(_player.shift_pressed_time, _player.roll_threshold + 0.05)

func _start_sprint() -> void:
	_sprint = true
	_still_time = 0.0

func _stop_sprint() -> void:
	_sprint = false
	_player.is_auto_running = false
	_player.shift_pressed_time = 0.0

func _update_timers(delta: float) -> void:
	if _jump_buffer_timer > 0: _jump_buffer_timer -= delta
	if _attack_buffer_timer > 0: _attack_buffer_timer -= delta
	if _roll_buffer_timer > 0: _roll_buffer_timer -= delta

func _clear_input() -> void:
	move_vector = Vector2.ZERO
	is_run_pressed = false
	is_run_just_released = false
	is_crouch_just_pressed = false
	is_jump_held = false
	_sprint = false
	_hold_used = false
	_hold_time = 0.0
	_jump_buffer_timer = 0.0
	_attack_buffer_timer = 0.0
	_roll_buffer_timer = 0.0

# --- ПУБЛИЧНЫЕ МЕТОДЫ ---

func check_jump() -> bool:
	if _jump_buffer_timer > 0:
		_jump_buffer_timer = 0.0
		return true
	return false

func check_attack() -> bool:
	if _attack_buffer_timer > 0:
		_attack_buffer_timer = 0.0
		return true
	return false

func check_roll() -> bool:
	if _roll_buffer_timer > 0:
		_roll_buffer_timer = 0.0
		return true
	return false

# Геттеры для "подсматривания" в буфер без очистки
var is_attack_pressed: bool:
	get: return _attack_buffer_timer > 0

# !!! ДОБАВИЛИ ЭТО !!!
var is_roll_buffered: bool:
	get: return _roll_buffer_timer > 0
