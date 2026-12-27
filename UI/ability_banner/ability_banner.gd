extends Control

## Оповещение о новой способности: крупно по центру, затем сжатая подсказка сверху,
## которая висит, пока игрок не попробует способность.

const PROMPT_ICON_SIZE := 56.0
const CENTER_Y := 0.36 ## Доля высоты экрана
const HINT_Y := 0.26 ## Ниже полоски босса и сообщений о сохранении
const HINT_SCALE := 0.62
const CENTER_TIME := 3.2
const HINT_TIME := 14.0
const FANFARE = preload("res://assets/audio/sfx/sfx_ability_unlocked.wav")

# Кнопки показаны в том порядке, в каком их надо нажать
const ABILITIES: Dictionary[StringName, Dictionary] = {
	&"roll_ability": {
		"icon": preload("res://assets/textures/ui/kit/roll.png"),
		"keys": ["run"],
	},
	&"double_jump": {
		"icon": preload("res://assets/textures/ui/kit/double_jump.png"),
		"keys": ["jump", "jump"],
	},
	&"ground_slam": {
		"icon": preload("res://assets/textures/ui/kit/ground_slam.png"),
		"keys": ["jump", "jump", "first_attack"],
	},
	&"air_dash": {
		"icon": preload("res://assets/textures/ui/kit/air_dash.png"),
		"keys": ["jump", "run"],
	},
	&"3_hit_combo": {
		"icon": preload("res://assets/textures/ui/kit/combo.png"),
		"keys": ["first_attack", "first_attack", "first_attack"],
	},
}

var _queue: Array[StringName] = []
var _current: StringName = &""

@onready var _strip: Control = $Strip
@onready var _box: Control = $Strip/Box
@onready var _kicker: Label = $Strip/Box/Kicker
@onready var _icon: TextureRect = $Strip/Box/Head/Icon
@onready var _name: Label = $Strip/Box/Head/Name
@onready var _keys: HBoxContainer = $Strip/Box/Keys


func _ready() -> void:
	visible = false
	PlayerData.ability_unlocked.connect(_on_ability_unlocked)
	InputHelper.device_changed.connect(func(_device, _id): _refresh())


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh()


func _on_ability_unlocked(ability: StringName) -> void:
	if not ABILITIES.has(ability):
		return
	_queue.append(ability)
	if _current.is_empty():
		_show_next()


func _show_next() -> void:
	while not _queue.is_empty():
		_current = _queue.pop_front()
		_refresh()
		await _play()
		if not is_inside_tree():
			return
	_current = &""


func _play() -> void:
	var fit := clampf(size.y / 720.0, 1.0, 2.0)
	_strip.pivot_offset = _strip.size * 0.5
	_strip.position.y = size.y * CENTER_Y - _strip.size.y * 0.5
	_strip.scale = Vector2.ONE * fit * 0.7
	_strip.modulate.a = 0.0
	_kicker.modulate.a = 1.0
	_icon.pivot_offset = _icon.size * 0.5
	_icon.scale = Vector2.ZERO
	visible = true
	AudioManager.play_ui_sound(FANFARE)

	var tween := create_tween().set_parallel()
	tween.tween_property(_strip, "modulate:a", 1.0, 0.25)
	tween.tween_property(_strip, "scale", Vector2.ONE * fit, 0.45)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_icon, "scale", Vector2.ONE, 0.6).set_delay(0.15)\
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	var used := false
	var time_left := CENTER_TIME
	while time_left > 0.0:
		await get_tree().process_frame
		if not is_inside_tree():
			return
		used = used or _is_used(_current)
		if not get_tree().paused:
			time_left -= get_process_delta_time()

	if not used:
		await _show_hint(fit)
		if not is_inside_tree():
			return
	tween = create_tween()
	tween.tween_property(_strip, "modulate:a", 0.0, 0.35)
	await tween.finished
	visible = false


func _show_hint(fit: float) -> void:
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_strip, "position:y", size.y * HINT_Y - _strip.size.y * 0.5, 0.5)
	tween.tween_property(_strip, "scale", Vector2.ONE * fit * HINT_SCALE, 0.5)
	tween.tween_property(_kicker, "modulate:a", 0.0, 0.3)
	var time_left := HINT_TIME
	while time_left > 0.0 and _queue.is_empty() and not _is_used(_current):
		await get_tree().process_frame
		if not is_inside_tree():
			return
		if not get_tree().paused:
			time_left -= get_process_delta_time()


func _is_used(ability: StringName) -> bool:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not player:
		return false
	match ability:
		&"roll_ability":
			return player.is_rolling
		&"double_jump":
			return player.current_jump_count >= 2
		&"ground_slam":
			return player.ground_slam_ability.is_slamming
		&"air_dash":
			return player.air_dash_ability.is_dashing
		&"3_hit_combo":
			return player.combat_component.combo_count >= 3
	return false


func _refresh() -> void:
	if _current.is_empty():
		return
	_icon.texture = ABILITIES[_current]["icon"]
	_name.text = tr("ability_%s" % _current)
	$Strip/Box/Hint.text = tr("ability_%s_hint" % _current)
	for child in _keys.get_children():
		child.queue_free()
	for action: String in ABILITIES[_current]["keys"]:
		var key := TextureRect.new()
		key.texture = InputHelper.get_icon(action)
		key.custom_minimum_size = Vector2.ONE * PROMPT_ICON_SIZE
		key.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		key.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_keys.add_child(key)
