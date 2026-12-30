class_name Cutscene
extends Node3D

## Общее для роликов: своя камера, чёрные полосы, пропуск и возврат к игре.
## Наследник зовёт _take_over(), наполняет _tween, заканчивает его _return_to_game() и ждёт _done.

const SKIP_ACTIONS: Array[StringName] = [&"jump", &"pause", &"ui_cancel"]
const SKIP_DELAY := 3.0 ## Столько ролик идёт сам: нажатия до этого не считаются, даже частые
const SKIP_FADE := 0.5

@export var fov := 42.0
@export var look_height := 0.55 ## Куда смотрит камера, возвращаясь к игре, м над землёй
@export var return_time := 1.6 ## Перелёт к игровой камере

var _player: Player
var _hud: Control
var _camera_input: Node
var _camera: Camera3D
var _game_camera: Camera3D
var _tween: Tween
var _from: Transform3D # Откуда камера улетает к игровой
var _skipping := false
var _can_skip := false
var _skip_tween: Tween
var _xray: StandardMaterial3D = preload("res://assets/_master/x-ray_mat.tres") # Силуэты за стенами нужны игроку, а не кадру
var _xray_alpha: float

var _frozen: Array[Node] = []

signal _done

@onready var _screen: CanvasLayer = $Screen
@onready var _black: ColorRect = $Screen/Black
@onready var _bars: Array[ColorRect] = [$Screen/BarTop, $Screen/BarBottom]
@onready var _skip: Control = $Screen/Skip


func _ready() -> void:
	_screen.visible = false
	set_process_input(false)


## Отбирает управление и ставит свою камеру туда, где сейчас игровая
func _take_over(player: Player, hud: Control, camera_input: Node) -> void:
	_player = player
	_hud = hud
	_camera_input = camera_input
	_skipping = false
	_can_skip = false
	_skip.modulate.a = 0.0
	_screen.visible = true
	_hud.visible = false
	_player.input_handler.input_enabled = false
	_player.in_cutscene = true
	_freeze_enemies()
	_player.set_process_unhandled_input(false)
	_xray_alpha = _xray.albedo_color.a
	_xray.albedo_color.a = 0.0
	_camera_input.process_mode = Node.PROCESS_MODE_DISABLED

	_game_camera = get_viewport().get_camera_3d()
	_camera = Camera3D.new()
	_camera.fov = fov
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.cull_mask = _game_camera.cull_mask
	_camera.attributes = _game_camera.attributes
	_camera.environment = _game_camera.environment
	add_child(_camera)
	_camera.global_transform = _game_camera.global_transform
	_camera.make_current()


# Пока идёт ролик, враги стоят. Тела остаются на месте, чтобы зоны не решили, что враг ушёл
func _freeze_enemies() -> void:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy is CollisionObject3D and not enemy.is_dead():
			enemy.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
			enemy.process_mode = Node.PROCESS_MODE_DISABLED
			_frozen.append(enemy)


## Ролик пошёл: через SKIP_DELAY появится «Пропустить», и только тогда кнопка сработает
func _start_input() -> void:
	set_process_input(true)
	_skip_tween = create_tween()
	_skip_tween.tween_interval(SKIP_DELAY)
	_skip_tween.tween_property(_skip, "modulate:a", 1.0, SKIP_FADE)
	_skip_tween.tween_callback(func() -> void: _can_skip = true)


## Последний шаг ролика: перелёт к игровой камере, полосы уходят
func _return_to_game() -> void:
	_tween.tween_callback(func() -> void:
		_from = _camera.global_transform
		_can_skip = false # Ролик и так заканчивается
		_skip_tween.kill())
	_tween.tween_method(_fly_back, 0.0, 1.0, return_time)
	_tween.parallel().tween_property(_skip, "modulate:a", 0.0, 0.3)
	for bar in _bars:
		_tween.parallel().tween_property(bar, "scale:y", 0.0, return_time) # Нижняя полоса перевёрнута и тоже уходит за край
	_tween.tween_callback(_done.emit)


func _give_back() -> void:
	set_process_input(false)
	_xray.albedo_color.a = _xray_alpha
	_game_camera.make_current()
	_camera.queue_free()
	_screen.visible = false
	_hud.visible = true
	_camera_input.process_mode = Node.PROCESS_MODE_INHERIT
	_player.input_handler.input_enabled = true
	_player.in_cutscene = false
	for enemy in _frozen:
		if is_instance_valid(enemy):
			enemy.process_mode = Node.PROCESS_MODE_INHERIT
	_frozen.clear()
	_player.set_process_unhandled_input(true)


func _input(event: InputEvent) -> void:
	for action in SKIP_ACTIONS:
		if event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			if _can_skip:
				_finish_early()
			return


func _finish_early() -> void:
	if _skipping:
		return
	_skipping = true
	_tween.kill()
	_skip_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_black, "color:a", 1.0, 0.25)
	_tween.tween_callback(_done.emit)
	await _done
	# Остальное наследник уже вернул на место, чёрный экран досветлит переход уровня
	SceneManager.color_rect.color.a = 1.0
	SceneManager.fade_screen_from_black(0.4)


func _fly_back(progress: float) -> void:
	var weight := smoothstep(0.0, 1.0, progress)
	var place := _from.origin.lerp(_game_camera.global_position, weight)
	# Пока летим, держим героя в кадре и только потом принимаем взгляд игровой камеры
	_camera.look_at_from_position(place, _player.global_position + Vector3.UP * lerpf(1.0, look_height, weight))
	var aim := _from.basis.slerp(_camera.global_basis.orthonormalized(), smoothstep(0.0, 0.35, progress))
	_camera.global_basis = aim.slerp(_game_camera.global_basis.orthonormalized(), smoothstep(0.35, 1.0, progress))
	_camera.fov = lerpf(fov, _game_camera.fov, weight)
