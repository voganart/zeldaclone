extends Control

## Новая способность: мазок вверху по центру. Уходит, когда игрок попробовал способность
## или закрыл подсказку сам — крестик и Esc в правом углу.

signal height_changed(height: float) ## Сколько места сверху занято, 0 — подсказки нет

const PROMPT_ICON_SIZE := 46.0
const SHOW_TIME := 16.0
const CALM_WAIT := 40.0 ## Дольше конца драки не ждём
const MIN_TIME := 7.0 ## Столько висит, даже если способность уже опробована
const INPUT_CLOSE := "pause"
const FANFARE = preload("res://assets/audio/sfx/sfx_ability_unlocked.wav")

# Кнопки показаны в том порядке, в каком их надо нажать
const ABILITIES: Dictionary[StringName, Dictionary] = {
	&"punch": {
		"icon": preload("res://assets/ui/diary/fists.png"),
		"keys": ["first_attack"],
	},
	&"roll_ability": {
		"icon": preload("res://assets/ui/diary/roll.png"),
		"keys": ["run"],
	},
	&"double_jump": {
		"icon": preload("res://assets/ui/diary/double_jump.png"),
		"keys": ["jump", "jump"],
	},
	&"ground_slam": {
		"icon": preload("res://assets/ui/diary/ground_slam.png"),
		"keys": ["jump", "jump", "first_attack"],
	},
	&"air_dash": {
		"icon": preload("res://assets/ui/diary/air_dash.png"),
		"keys": ["jump", "jump", "run"],
	},
	&"glide": {
		"icon": preload("res://assets/ui/diary/glide.png"),
		"keys": ["jump"],
	},
	&"3_hit_combo": {
		"icon": preload("res://assets/ui/diary/fists.png"),
		"keys": ["first_attack", "first_attack", "first_attack"],
	},
	&"lantern": {
		"icon": preload("res://assets/ui/diary/lantern.png"),
		"keys": ["lantern"],
	},
	&"sword": {
		"icon": preload("res://assets/ui/diary/sword.png"),
		"keys": ["swap_weapon", "first_attack"],
	},
	&"hammer": {
		"icon": preload("res://assets/ui/diary/hammer.png"),
		"keys": ["swap_weapon", "first_attack"],
	},
	&"yarn": {
		"icon": preload("res://assets/ui/diary/yarn.png"),
		"keys": ["swap_weapon", "first_attack"],
	},
}

var _queue: Array[StringName] = []
var _current: StringName = &""

var _closed := false

@onready var _strip: Control = $Strip
@onready var _icon: TextureRect = $Strip/Row/Icon
@onready var _name: Label = $Strip/Row/Text/Name
@onready var _hint: Label = $Strip/Row/Text/Hint
@onready var _keys: HBoxContainer = $Strip/Row/Keys
@onready var _close_key: TextureRect = $Strip/Close/Row/Key


func _ready() -> void:
	visible = false
	PlayerData.ability_unlocked.connect(_on_ability_unlocked)
	InputHelper.device_changed.connect(func(_device, _id): _refresh())


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh()


func _input(event: InputEvent) -> void:
	if not visible or _closed or get_tree().paused or DebugTools.is_gameplay_input_blocked():
		return
	if event.is_action_pressed(INPUT_CLOSE):
		get_viewport().set_input_as_handled() # Иначе этим же нажатием откроется пауза
		_closed = true


func _on_ability_unlocked(ability: StringName) -> void:
	if not ABILITIES.has(ability):
		return
	_queue.append(ability)
	if _current.is_empty():
		_show_next()


func _show_next() -> void:
	while not _queue.is_empty():
		_current = _queue.front()
		var waited := 0.0
		while waited < CALM_WAIT and AIDirector.is_fight_on():
			await get_tree().create_timer(0.4, false).timeout
			if not is_inside_tree():
				return
			waited += 0.4
		_queue.pop_front()
		_refresh()
		await _play()
		if not is_inside_tree():
			return
	_current = &""


func _play() -> void:
	var fit := Vector2.ONE * clampf(size.y / 1080.0, 0.6, 2.5)
	_closed = false
	_strip.scale = fit * 0.7
	_strip.modulate.a = 0.0
	_icon.pivot_offset = _icon.custom_minimum_size * 0.5
	_icon.scale = Vector2.ZERO
	visible = true
	AudioManager.play_ui_sound(FANFARE)

	var tween := create_tween().set_parallel()
	tween.tween_property(_strip, "modulate:a", 1.0, 0.25)
	tween.tween_property(_strip, "scale", fit, 0.45)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_icon, "scale", Vector2.ONE, 0.6).set_delay(0.15)\
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	height_changed.emit((_strip.offset_top + _strip.get_combined_minimum_size().y) * fit.y)

	var used := false
	var time := 0.0
	while not _closed and time < SHOW_TIME:
		if time >= MIN_TIME and (used or not _queue.is_empty()):
			break
		await get_tree().process_frame
		if not is_inside_tree():
			return
		used = used or _is_used(_current)
		if not get_tree().paused and not AIDirector.is_fight_on(): # В драке не до чтения
			time += get_process_delta_time()

	height_changed.emit(0.0)
	tween.kill()
	tween = create_tween()
	tween.tween_property(_strip, "modulate:a", 0.0, 0.2)
	await tween.finished
	visible = false


func _is_used(ability: StringName) -> bool:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not player:
		return false
	match ability:
		&"punch":
			return player.is_attacking
		&"roll_ability":
			return player.is_rolling
		&"double_jump":
			return player.current_jump_count >= 2
		&"ground_slam":
			return player.ground_slam_ability.is_slamming
		&"air_dash":
			return player.air_dash_ability.is_dashing
		&"glide":
			return player.glide_ability.is_gliding
		&"3_hit_combo":
			return player.combat_component.combo_count >= 3
		&"lantern":
			return player.lantern.is_lit
		&"sword":
			return player.is_attacking and player.sword.is_equipped()
		&"hammer":
			return player.is_attacking and player.hammer.is_equipped()
		&"yarn":
			return PlayerData.held_weapon() == &"yarn" and Input.is_action_just_pressed("first_attack")
	return false


func _refresh() -> void:
	if _current.is_empty():
		return
	_icon.texture = ABILITIES[_current]["icon"]
	_name.text = tr("ability_%s" % _current)
	_hint.text = tr("ability_%s_hint" % _current)
	_close_key.texture = InputHelper.get_icon(INPUT_CLOSE)
	for child in _keys.get_children():
		child.queue_free()
	for action: String in ABILITIES[_current]["keys"]:
		var key := TextureRect.new()
		key.texture = InputHelper.get_icon(action)
		key.custom_minimum_size = Vector2.ONE * PROMPT_ICON_SIZE
		key.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		key.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_keys.add_child(key)
