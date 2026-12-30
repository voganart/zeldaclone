class_name MemoryMeeting
extends Cutscene

## Встреча с воспоминанием о Вабите: Амулет ведёт к месту, она показывает приём,
## игрок повторяет его сам, она радуется и тает. Играет один раз за прохождение.
## Наследник описывает показ в _script() и решает в _is_repeated(), получилось ли у игрока.
## Tiko, Vabita и Shot* — точки на сцене, +Z — куда смотрит персонаж. Всё из узла Props остаётся на уровне навсегда.

const NAME_KEY := "name_vabita"
const LEAVE_DISTANCE := 16.0 ## Игрок ушёл, не попробовав: она не ждёт вечно
const CHASE_RANGE := 25.0 ## Враг, который дерётся ближе этого, не даёт встрече начаться
const SOUND_APPEAR := preload("res://assets/audio/sfx/vabita/memory_appear.wav")
const SOUND_VANISH := preload("res://assets/audio/sfx/vabita/memory_vanish.wav")
const LIGHT := preload("res://levels/components/MemoryMeeting/MemoryLight.tscn")

@export var seen_id: StringName
@export var ability: StringName
@export var praise_key: String
@export var hint: Area3D ## Подсказка с кнопкой: молчит, пока приём не показан
@export var next_place: Node3D ## Куда из Амулета улетит огонёк: место следующей встречи
@export var zone_size := Vector3.ZERO ## Размер зоны на этом уровне; ноль — как в сцене встречи

var _waiting := false # Показ окончен, ждём повтора
var _stays := true # После показа она ждёт рядом, а не исчезает сразу

var _gaze: LookAtModifier3D # Взгляд Тико

@onready var _vabita: Vabita = get_node_or_null(^"Vabita") # Бывает встреча и без неё
@onready var _line: StoryLine = $StoryLine
@onready var _tiko_mark: Marker3D = $Tiko


func _ready() -> void:
	super()
	set_physics_process(false)
	if PlayerData.is_persistent_id_complete(seen_id) or PlayerData.is_ability_unlocked(ability):
		_remove()
		return
	add_to_group(AmuletGlow.GROUP_MEETINGS)
	if hint:
		hint.monitoring = false
	if zone_size != Vector3.ZERO:
		var box := BoxShape3D.new()
		box.size = zone_size
		$Zone/Shape.shape = box
	$Zone.body_entered.connect(_on_zone_entered, CONNECT_ONE_SHOT)


func _on_zone_entered(body: Node3D) -> void:
	var player := body as Player
	var waited := false
	while is_instance_valid(player) and (not player.is_on_floor() or player.is_respawning or _is_chased(player)):
		waited = waited or _is_chased(player)
		await get_tree().physics_frame
		if not is_inside_tree():
			return
	if not is_instance_valid(player):
		return
	if waited and player.global_position.distance_to(global_position) > LEAVE_DISTANCE: # Отбился уже далеко отсюда
		if not $Zone.body_entered.is_connected(_on_zone_entered):
			$Zone.body_entered.connect(_on_zone_entered, CONNECT_ONE_SHOT)
		return
	_play(player)


func _is_chased(player: Player) -> bool:
	return get_tree().get_nodes_in_group("enemies").any(func(enemy: Node) -> bool:
		return enemy.has_method("is_in_combat") and enemy.is_in_combat() and not enemy.is_dead() \
				and enemy.global_position.distance_to(player.global_position) < CHASE_RANGE)


func _play(player: Player) -> void:
	var level := get_tree().current_scene
	_take_over(player, level.hud, level.phantom_camera.get_node("CameraInput"))
	remove_from_group(AmuletGlow.GROUP_MEETINGS)
	_black.color.a = 0.0
	_bars[0].scale.y = 0.0
	_bars[1].scale.y = 0.0
	MusicBrain.play_story_music(1.2)
	_start_input()

	_tween = create_tween()
	_tween.tween_property(_bars[0], "scale:y", 1.0, 0.5)
	_tween.parallel().tween_property(_bars[1], "scale:y", -1.0, 0.5)
	_script()
	_return_to_game()
	await _done

	_line.hide_line()
	_put_tiko()
	_player.amulet.held = 0.0
	if _gaze:
		_gaze.queue_free()
	if _vabita:
		if _stays:
			_vabita.appear(0.0)
		else:
			_vabita.vanish(0.0)
	_settle()
	_give_back()
	PlayerData.complete_persistent_id(seen_id)
	_grant()
	if hint:
		hint.monitoring = true
	_waiting = true
	set_physics_process(true)


## Показ приёма: шаги добавляются в _tween
func _script() -> void:
	pass


## Поза и место Вабиты после показа, в том числе пропущенного
func _settle() -> void:
	pass


func _grant() -> void:
	_player.unlock_ability(ability)


## Игрок повторил приём
func _is_repeated() -> bool:
	return true


func _physics_process(_delta: float) -> void:
	if not _waiting or not is_instance_valid(_player):
		return
	var repeated := _is_repeated()
	if repeated or _player.global_position.distance_to(_place_to_leave()) > LEAVE_DISTANCE:
		_waiting = false
		set_physics_process(false)
		_farewell(repeated)


## От этой точки считается, что игрок ушёл
func _place_to_leave() -> Vector3:
	return _vabita.global_position if _vabita else global_position


func _farewell(repeated: bool) -> void:
	if repeated:
		if hint:
			hint.set_deferred("monitoring", false)
		await _praise()
	_send_light()
	MusicBrain.play_level_music()
	if _vabita and _vabita.visible:
		AudioManager.play_ui_sound(SOUND_VANISH, -6.0)
		await _vabita.vanish(1.8)
	_remove()


## Игрок повторил приём: что она делает, прежде чем растаять
func _praise() -> void:
	_turn_vabita(_player.global_position, 0.4)
	_line.say(NAME_KEY, praise_key, 1.6)
	await get_tree().create_timer(_vabita.play(&"clap") + 1.0).timeout


## Из Амулета вылетает огонёк и летит туда, где она появится снова
func _send_light() -> void:
	if not next_place or not is_instance_valid(_player):
		return
	var light := LIGHT.instantiate()
	get_tree().current_scene.add_child(light)
	_player.amulet.flash(1.2)
	light.fly(_player.amulet, next_place.global_position)


## Встреча кончилась. Реквизит переходит уровню, остальное исчезает
func _remove() -> void:
	var props := get_node_or_null(^"Props")
	if props:
		props.reparent.call_deferred(get_parent())
	queue_free()


## Жест Тико, возвращает длину в секундах
func _react(gesture: StringName) -> float:
	return _player.react(gesture) if _player.has_method(&"react") else 0.0


## Жест, как только герой освободится: сразу после прыжка или удара он ещё занят
func _react_soon(gesture: StringName) -> void:
	var until := Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < until and is_instance_valid(_player):
		if _react(gesture) > 0.0:
			return
		await get_tree().physics_frame


## Если прямой путь к игровой камере лежит сквозь Тико, перелёт начинается уже из-за его спины
func _return_to_game() -> void:
	_tween.tween_callback(func() -> void:
		var head := _player.global_position + Vector3.UP * 1.2
		var from := _camera.global_position
		var to := _game_camera.global_position
		if (from - head).dot(to - head) < 0.0 and Geometry3D.get_closest_point_to_segment(head, from, to).distance_to(head) < 2.0:
			_camera.look_at_from_position(head.lerp(to, 0.4), head))
	super()


func _put_tiko() -> void:
	_player.global_transform = _tiko_mark.global_transform
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()


## Тико смотрит на узел; null — снова прямо
func _look_at_node(target: Node3D, time := 0.45) -> void:
	if not _gaze:
		_gaze = LookAtModifier3D.new()
		_gaze.bone_name = "head.x"
		_gaze.forward_axis = SkeletonModifier3D.BONE_AXIS_PLUS_Z
		_gaze.primary_rotation_axis = Vector3.AXIS_Y
		_gaze.use_angle_limitation = true
		_gaze.primary_limit_angle = deg_to_rad(120.0)
		_gaze.secondary_limit_angle = deg_to_rad(80.0)
		_gaze.influence = 0.0
		_gaze.duration = 0.4
		_player.amulet.get_parent().add_child(_gaze)
	if target:
		_gaze.target_node = _gaze.get_path_to(target)
	create_tween().tween_property(_gaze, "influence", 0.85 if target else 0.0, time).set_trans(Tween.TRANS_SINE)


func _turn_vabita(target: Vector3, time: float) -> void:
	var to := target - _vabita.global_position
	var yaw := lerp_angle(_vabita.global_rotation.y, atan2(to.x, to.z), 1.0)
	create_tween().tween_property(_vabita, "global_rotation:y", yaw, time).set_trans(Tween.TRANS_SINE)


## План камеры: плавный проезд между точками, взгляд — между двумя целями
func _shot(from: Vector3, to: Vector3, look_from: Vector3, look_to: Vector3, time: float) -> void:
	_tween.tween_method(func(weight: float) -> void:
		_camera.look_at_from_position(from.lerp(to, weight), look_from.lerp(look_to, weight)),
		0.0, 1.0, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## План, который держит цель точно в центре кадра, даже если она движется. Точки — смещения от неё
func _close_up(target: Callable, from: Vector3, to: Vector3, time: float) -> void:
	_tween.tween_method(func(weight: float) -> void:
		var center: Vector3 = target.call()
		_camera.look_at_from_position(center + from.lerp(to, weight), center),
		0.0, 1.0, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Толчок своей камеры: игровая тряска на неё не действует
func _shake(strength: float, time := 0.4) -> void:
	create_tween().tween_method(func(weight: float) -> void:
		if is_instance_valid(_camera):
			_camera.h_offset = randf_range(-strength, strength) * (1.0 - weight)
			_camera.v_offset = randf_range(-strength, strength) * (1.0 - weight),
		0.0, 1.0, time)


## Действие внутри текущего плана, через delay секунд от его начала
func _during(delay: float, action: Callable) -> void:
	_tween.parallel().tween_callback(action).set_delay(delay)
