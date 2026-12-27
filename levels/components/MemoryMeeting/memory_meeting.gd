class_name MemoryMeeting
extends Cutscene

## Встреча с воспоминанием о Вабите: Амулет ведёт к месту, она показывает приём,
## игрок повторяет его сам, она радуется и тает. Играет один раз за прохождение.
## Наследник описывает показ в _script() и решает в _is_repeated(), получилось ли у игрока.
## Tiko, Vabita и Shot* — точки на сцене, +Z — куда смотрит персонаж.

const NAME_KEY := "name_vabita"
const LEAVE_DISTANCE := 16.0 ## Игрок ушёл, не попробовав: она не ждёт вечно
const SOUND_APPEAR := preload("res://assets/audio/sfx/vabita/memory_appear.wav")
const SOUND_VANISH := preload("res://assets/audio/sfx/vabita/memory_vanish.wav")

@export var seen_id: StringName
@export var ability: StringName
@export var praise_key: String
@export var hint: Area3D ## Подсказка с кнопкой: молчит, пока приём не показан

var _waiting := false # Показ окончен, ждём повтора

var _gaze: LookAtModifier3D # Взгляд Тико

@onready var _vabita: Vabita = $Vabita
@onready var _line: StoryLine = $StoryLine
@onready var _tiko_mark: Marker3D = $Tiko


func _ready() -> void:
	super()
	set_physics_process(false)
	if PlayerData.is_persistent_id_complete(seen_id) or PlayerData.is_ability_unlocked(ability):
		queue_free()
		return
	add_to_group(AmuletGlow.GROUP_MEETINGS)
	if hint:
		hint.monitoring = false
	$Zone.body_entered.connect(_on_zone_entered, CONNECT_ONE_SHOT)


func _on_zone_entered(body: Node3D) -> void:
	var player := body as Player
	while player and not player.is_on_floor():
		await get_tree().physics_frame
	if player:
		_play(player)


func _play(player: Player) -> void:
	var level := get_tree().current_scene
	_take_over(player, level.hud, level.phantom_camera.get_node("CameraInput"))
	remove_from_group(AmuletGlow.GROUP_MEETINGS)
	_black.color.a = 0.0
	_skip.modulate.a = 0.0
	_bars[0].scale.y = 0.0
	_bars[1].scale.y = 0.0
	MusicBrain.play_story_music(1.2)
	set_process_input(true)

	_tween = create_tween()
	_tween.tween_property(_bars[0], "scale:y", 1.0, 0.5)
	_tween.parallel().tween_property(_bars[1], "scale:y", -1.0, 0.5)
	_tween.parallel().tween_property(_skip, "modulate:a", 1.0, 0.5)
	_script()
	_return_to_game()
	await _done

	_line.hide_line()
	_put_tiko()
	_player.amulet.held = 0.0
	if _gaze:
		_gaze.queue_free()
	_vabita.appear(0.0)
	_settle()
	_give_back()
	PlayerData.complete_persistent_id(seen_id)
	_player.unlock_ability(ability)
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


## Игрок повторил приём
func _is_repeated() -> bool:
	return true


func _physics_process(_delta: float) -> void:
	if not _waiting or not is_instance_valid(_player):
		return
	var repeated := _is_repeated()
	if repeated or _player.global_position.distance_to(_vabita.global_position) > LEAVE_DISTANCE:
		_waiting = false
		set_physics_process(false)
		_farewell(repeated)


func _farewell(repeated: bool) -> void:
	if repeated:
		if hint:
			hint.set_deferred("monitoring", false)
		_turn_vabita(_player.global_position, 0.4)
		_line.say(NAME_KEY, praise_key, 1.6)
		await get_tree().create_timer(_vabita.play(&"clap") + 1.0).timeout
	AudioManager.play_ui_sound(SOUND_VANISH, -6.0)
	MusicBrain.play_level_music()
	await _vabita.vanish(1.8)
	queue_free()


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


## Действие внутри текущего плана, через delay секунд от его начала
func _during(delay: float, action: Callable) -> void:
	_tween.parallel().tween_callback(action).set_delay(delay)
