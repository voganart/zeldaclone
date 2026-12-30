extends MemoryMeeting

## Встреча 6, после боя на арене: её нет. Амулет теплеет, три ноты колыбельной — и тишина. Тико зовёт, никого.
## Тогда он бьёт кулаком в землю, удары нажимает игрок: пыль, трещина. Амулет вспыхивает, он смотрит вверх,
## и третий удар игрок делает сам, с высоты. Приземлился — урок окончен.

signal finished_lesson ## Удар с высоты сделан

const SOUND_LULLABY := preload("res://assets/audio/sfx/vabita/lullaby_three.wav")
const SOUND_DUST := preload("res://assets/audio/sfx/combat/punch_hit_prop_01.wav")
const SOUND_CRACK := preload("res://assets/audio/sfx/combat/slam_impact_01.wav")
const FIST_REACH := 0.45 ## Куда перед Тико приходится кулак
const HIT_TIME := 0.35 ## Пока жеста нет

@export var start_on_enter := true ## Нет — ждёт begin(), например от арены после победы

var _begun := false
var _strikes := 0
var _asks := false # Ждём кнопку удара

@onready var _prompt: Control = $Screen/Strike


func _ready() -> void:
	super()
	if is_queued_for_deletion():
		return
	_stays = false
	_prompt.modulate.a = 0.0
	if not start_on_enter:
		$Zone.body_entered.disconnect(_on_zone_entered)
		remove_from_group(AmuletGlow.GROUP_MEETINGS)


## Начать, где бы игрок ни стоял
func begin(player: Player) -> void:
	_on_zone_entered(player)


func _on_zone_entered(body: Node3D) -> void:
	if not _begun and body is Player:
		_begun = true
		super(body)


func _script() -> void:
	MusicBrain.stop_story_music(0.1) # Колыбельная только из Амулета
	var chest := _tiko_mark.global_position + Vector3.UP

	# 1. Амулет теплеет, три ноты
	_tween.tween_callback(_put_tiko)
	_close_up(func() -> Vector3: return _player.amulet.gem() + Vector3.UP * 0.12, _tiko_mark.global_basis * Vector3(0.55, 0.15, 2.0), _tiko_mark.global_basis * Vector3(0.4, 0.1, 1.6), 2.0)
	_during(0.1, func() -> void:
		_player.amulet.held = 0.7
		_player.face.show_emotion(&"wonder", 1.8)
		AudioManager.play_ui_sound(SOUND_LULLABY, 0.0))
	_during(0.2, _look_at_node.bind(_player.amulet.get_node("Halo")))
	_during(1.7, func() -> void:
		_player.amulet.held = 0.15
		_look_at_node($LookAround, 0.5))

	# 2. Зовёт её тем же жестом. Вокруг пусто
	_shot($ShotEmpty.global_position, $ShotEmptyEnd.global_position, chest, chest, 1.7)
	_during(0.1, func() -> void: _react(&"call"))
	_during(1.3, _look_at_node.bind(null, 0.4))

	# 3. Два удара в землю — кнопкой игрока
	_shot($ShotFist.global_position, $ShotFistEnd.global_position, chest + Vector3.DOWN * 0.2, chest + Vector3.DOWN * 0.3, 0.5)
	_during(0.0, func() -> void: _player.face.show_emotion(&"annoyed"))
	_tween.tween_callback(_ask_strike)
	_tween.tween_interval(_hit_time() + 0.6)
	_tween.tween_callback(_ask_strike)
	_tween.tween_interval(_hit_time() + 0.75)

	# 4. Сила приходит сверху
	_shot($ShotUp.global_position, $ShotUpEnd.global_position, chest + Vector3.UP * 0.2, chest + Vector3.UP * 0.75, 1.3)
	_during(0.0, func() -> void:
		_player.amulet.held = 1.0
		_player.amulet.flash(2.0)
		_player.face.show_emotion(&"wonder", 2.4)
		AudioManager.play_ui_sound(SOUND_APPEAR, -4.0)
		_look_at_node($LookUp, 0.4))


func _settle() -> void:
	_asks = false
	_prompt.modulate.a = 0.0
	_player.face.calm()
	_look_at_node(null)


func _is_repeated() -> bool:
	return _player.ground_slam_ability.is_recovering


## Здесь никто не ждёт: урок остаётся, пока игрок не ударит
func _place_to_leave() -> Vector3:
	return _player.global_position


func _praise() -> void:
	finished_lesson.emit()
	await get_tree().create_timer(0.7).timeout
	_react_soon(&"nod")


func _input(event: InputEvent) -> void:
	if _asks and event.is_action_pressed(GameConstants.INPUT_ATTACK_PRIMARY):
		get_viewport().set_input_as_handled()
		_strike()
		return
	super(event)


func _ask_strike() -> void:
	_tween.pause()
	_asks = true
	create_tween().tween_property(_prompt, "modulate:a", 1.0, 0.25)


func _strike() -> void:
	_asks = false
	_strikes += 1
	create_tween().tween_property(_prompt, "modulate:a", 0.0, 0.15)
	_react(&"punch_ground")
	_tween.play()
	await get_tree().create_timer(_hit_time()).timeout
	if _skipping:
		return
	var place := _fist_place()
	_player.amulet.flash(0.5 * _strikes)
	if _strikes == 1:
		AudioManager.play_sfx_3d(SOUND_DUST, place, false, 0.0)
		VfxPool.spawn_effect(5, place)
		_shake(0.03, 0.25)
	else:
		AudioManager.play_sfx_3d(SOUND_CRACK, place, false, -5.0)
		VfxPool.spawn_effect(5, place)
		var crack = VfxPool.spawn_effect(2, place)
		if crack:
			crack.radius = 1.1
			crack.tier = 1
		_shake(0.07, 0.4)


func _fist_place() -> Vector3:
	return _tiko_mark.global_transform * Vector3(0.0, 0.0, FIST_REACH)


func _hit_time() -> float:
	return _player.react_hit_time(&"punch_ground") if _player.has_method(&"react_hit_time") else HIT_TIME


# Начинается сразу после арены, драться уже не с кем
func _is_chased(_player: Player) -> bool:
	return false
