class_name MemoryShop
extends CanvasLayer

## Лавка памяти: разворот дневника. Слева товары, справа выбранный. Цены и сила улучшений — в PlayerData.UPGRADES.

signal spoke(text: String) ## Реплика Хранителя, уже переведённая
signal closed(bought: bool)

const COLOR_INK := Color(0.11, 0.125, 0.25)
const COLOR_RED := Color(0.886, 0.282, 0.184)
const FADED := 0.45
const ROW_HEIGHT := 112.0
## Порядок на странице; unit — чем мерить «сейчас → станет»
const GOODS: Dictionary[StringName, Dictionary] = {
	&"heart": {"icon": preload("res://assets/ui/shop/heart.png"), "unit": ""},
	&"power": {"icon": preload("res://assets/ui/shop/power.png"), "unit": ""},
	&"roll": {"icon": preload("res://assets/ui/shop/roll.png"), "unit": ""},
	&"slam": {"icon": preload("res://assets/ui/shop/slam_damage.png"), "unit": ""},
	&"dash_distance": {"icon": preload("res://assets/ui/shop/dash_distance.png"), "unit": "shop_unit_meters"},
}
## Удар о землю растёт ступенями: вид каждой и что меняется
const SLAM_STAGES: Array[Texture2D] = [
	preload("res://assets/ui/shop/slam_stage_1.png"),
	preload("res://assets/ui/shop/slam_stage_2.png"),
	preload("res://assets/ui/shop/slam_stage_3.png"),
]
const SLAM_PARTS: Dictionary[StringName, Dictionary] = {
	&"slam_radius": {"icon": preload("res://assets/ui/shop/slam_radius.png"), "unit": "shop_unit_meters"},
	&"slam_damage": {"icon": preload("res://assets/ui/shop/slam_damage.png"), "unit": ""},
	&"slam_cooldown": {"icon": preload("res://assets/ui/shop/slam_cooldown.png"), "unit": "shop_unit_seconds"},
}
const DOT := preload("res://assets/ui/shop/dot.png")
const DOT_EMPTY := preload("res://assets/ui/shop/dot_empty.png")
const VABO := preload("res://assets/ui/diary/vabo.png")
const SOUND_OPEN := preload("res://assets/audio/bookOpen.ogg")
const SOUND_CLOSE := preload("res://assets/audio/bookClose.ogg")
const SOUND_SELECT := preload("res://assets/audio/bookFlip2.ogg")
const SOUND_BUY := preload("res://assets/audio/handleCoins.ogg")
const SOUND_GIFT := preload("res://assets/audio/sfx/SFX_Item_Pickup_Heart.wav")
const SOUND_DENY := preload("res://assets/audio/metalLatch.ogg")

var _player: Player
var _selected: StringName = &"heart"
var _rows: Dictionary[StringName, Button] = {}
var _mouse_mode: Input.MouseMode
var _bought := false
var _closing := false
var _icon_tween: Tween
var _speech_tween: Tween
var _stages: HBoxContainer
var _parts: HBoxContainer

@onready var _root: Control = $Root
@onready var _center: Control = $Root/Center
@onready var _list: VBoxContainer = $Root/Center/List
@onready var _vabo: Label = $Root/Center/Stock/Vabo
@onready var _icon: TextureRect = $Root/Center/Icon
@onready var _name: Label = $Root/Center/ItemName
@onready var _about: Label = $Root/Center/About
@onready var _change: HBoxContainer = $Root/Center/Change
@onready var _status: Label = $Root/Center/Status
@onready var _speech: Label = $Root/Center/Speech
@onready var _btn_buy: Button = $Root/Center/Keys/BtnBuy
@onready var _btn_close: Button = $Root/Center/Keys/BtnClose


func _ready() -> void:
	visible = false
	_build_list()
	_build_slam_page()
	for button: Button in [_btn_buy, _btn_close]:
		button.add_to_group(AudioManager.GROUP_OWN_SOUND)
	_btn_buy.pressed.connect(_buy)
	_btn_close.pressed.connect(close)
	InputHelper.device_changed.connect(func(_device, _id): _refresh_keys())
	_root.resized.connect(_fit_to_view)
	_fit_to_view()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	# Панель отладки поверх лавки запутала бы курсор и фокус
	if event.is_action_pressed(GameConstants.INPUT_DEBUG_PANEL_TOGGLE):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled() # Иначе этим же нажатием откроется пауза
		close()
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		_buy()


func open() -> void:
	_player = get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if (
		visible or get_tree().paused or not _player
		or SceneManager.is_transitioning() or DebugTools.is_gameplay_input_blocked()
	):
		return
	get_tree().paused = true
	_mouse_mode = Input.get_mouse_mode()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_bought = false
	visible = true
	_refresh()
	_refresh_keys()
	_rows[_selected].grab_focus()
	_say(_greeting())
	AudioManager.play_ui_sound(SOUND_OPEN)


func close() -> void:
	if not visible or _closing:
		return
	_closing = true
	visible = false
	Input.set_mouse_mode(_mouse_mode)
	AudioManager.play_ui_sound(SOUND_CLOSE)
	# Пауза снимается чуть позже кнопки, иначе это же нажатие станет ударом или прыжком
	await get_tree().physics_frame
	await get_tree().physics_frame
	get_tree().paused = false
	_closing = false
	closed.emit(_bought)


func _buy() -> void:
	if _closing:
		return
	var id := _selected
	if not PlayerData.buy_upgrade(id):
		if PlayerData.is_upgrade_locked(id):
			_say("shop_line_locked")
		elif PlayerData.get_upgrade_needs(id) > 0:
			_say("shop_line_later")
		elif PlayerData.is_upgrade_maxed(id):
			_say("shop_line_maxed")
		else:
			_say("shop_line_poor")
		AudioManager.play_ui_sound(SOUND_DENY)
		return
	_bought = true
	_player.apply_upgrades()
	if id == &"heart":
		_player.health_component.heal(1.0)
		var hud := get_tree().get_first_node_in_group("hud") as PlayerHUD
		if hud:
			hud.setup_player(_player) # Рисует сердца заново, уже с новым
	SaveManager.save_permanent_event()
	AudioManager.play_ui_sound(SOUND_BUY)
	AudioManager.play_ui_sound(SOUND_GIFT, -6.0)
	_refresh()
	_pop_icon()
	_say("shop_line_all" if _is_sold_out() else "shop_line_bought_%s" % id)


func _is_sold_out() -> bool:
	return GOODS.keys().all(PlayerData.is_upgrade_maxed)


func _greeting() -> String:
	if _is_sold_out():
		return "shop_line_all"
	var can_buy := GOODS.keys().any(func(id: StringName) -> bool:
		return (
			not PlayerData.is_upgrade_locked(id) and not PlayerData.is_upgrade_maxed(id)
			and PlayerData.get_upgrade_needs(id) == 0
			and PlayerData.current_vabo >= PlayerData.get_upgrade_price(id)
		)
	)
	if not can_buy:
		return "shop_line_empty"
	return "shop_line_hello" if PlayerData.upgrades.is_empty() else "shop_line_back"


func _say(key: String) -> void:
	_speech.text = key
	spoke.emit(tr(key))
	if _speech_tween:
		_speech_tween.kill()
	_speech.visible_ratio = 0.0
	_speech_tween = create_tween()
	_speech_tween.tween_property(_speech, "visible_ratio", 1.0, 0.7)


func _pop_icon() -> void:
	if _icon_tween:
		_icon_tween.kill()
	var picture: TextureRect = _icon
	if _selected == &"slam":
		picture = _stages.get_child(PlayerData.get_upgrade_level(&"slam")).get_child(0)
		picture.pivot_offset = picture.size * 0.5
	picture.scale = Vector2.ONE * 1.25
	_icon_tween = create_tween()
	_icon_tween.tween_property(picture, "scale", Vector2.ONE, 0.5)\
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _build_list() -> void:
	for id in GOODS:
		var row := Button.new()
		row.add_to_group(AudioManager.GROUP_OWN_SOUND)
		row.theme_type_variation = &"PaperButton"
		row.custom_minimum_size.y = ROW_HEIGHT
		row.focus_entered.connect(_select.bind(id))
		_list.add_child(row)
		_rows[id] = row

		var line := HBoxContainer.new()
		line.name = "Line"
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.offset_left = 34.0
		line.offset_right = -40.0
		line.add_theme_constant_override("separation", 18)
		row.add_child(line)
		line.add_child(_make_picture(GOODS[id]["icon"], Vector2(76, 76)))

		var texts := VBoxContainer.new()
		texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texts.alignment = BoxContainer.ALIGNMENT_CENTER
		texts.add_theme_constant_override("separation", -8)
		line.add_child(texts)
		texts.add_child(_make_label("shop_%s" % id, 42))
		var hint := _make_label("shop_%s_short" % id, 29)
		hint.modulate.a = 0.75
		texts.add_child(hint)

		var dots := HBoxContainer.new()
		dots.name = "Dots"
		dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dots.alignment = BoxContainer.ALIGNMENT_CENTER
		dots.add_theme_constant_override("separation", 2)
		line.add_child(dots)
		for i in PlayerData.UPGRADES[id]["prices"].size():
			dots.add_child(_make_picture(DOT_EMPTY, Vector2(28, 28)))

		var price := HBoxContainer.new()
		price.name = "Price"
		price.mouse_filter = Control.MOUSE_FILTER_IGNORE
		price.custom_minimum_size.x = 128.0
		price.alignment = BoxContainer.ALIGNMENT_END
		line.add_child(price)
		price.add_child(_make_picture(VABO, Vector2(30, 38)))
		price.add_child(_make_label("", 42))

	# По кругу: с последнего товара вниз — на первый; вбок фокус не уходит
	var first: Button = _list.get_child(0)
	var last: Button = _list.get_child(-1)
	first.focus_neighbor_top = first.get_path_to(last)
	last.focus_neighbor_bottom = last.get_path_to(first)
	for row: Button in _rows.values():
		row.focus_neighbor_left = ^"."
		row.focus_neighbor_right = ^"."


# Вместо большой картинки — три ступени, вместо одного «сейчас → станет» — три значения
func _build_slam_page() -> void:
	_stages = HBoxContainer.new()
	_stages.alignment = BoxContainer.ALIGNMENT_CENTER
	_stages.add_theme_constant_override("separation", 30)
	_stages.position = Vector2(1020, 160)
	_stages.size = Vector2(740, 216)
	_center.add_child(_stages)
	for i in SLAM_STAGES.size():
		var stage := VBoxContainer.new()
		stage.add_theme_constant_override("separation", -14)
		stage.add_child(_make_picture(SLAM_STAGES[i], Vector2(170, 170)))
		var number := _make_label("I".repeat(i + 1), 42)
		number.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stage.add_child(number)
		_stages.add_child(stage)

	_parts = HBoxContainer.new()
	_parts.alignment = BoxContainer.ALIGNMENT_CENTER
	_parts.add_theme_constant_override("separation", 26)
	_parts.position = _change.position
	_parts.size = _change.size
	_center.add_child(_parts)
	for part in SLAM_PARTS:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 8)
		cell.add_child(_make_picture(SLAM_PARTS[part]["icon"], Vector2(60, 60)))
		var texts := VBoxContainer.new()
		texts.alignment = BoxContainer.ALIGNMENT_CENTER
		texts.add_theme_constant_override("separation", -10)
		cell.add_child(texts)
		for font_size: int in [30, 40]:
			var label := _make_label("", font_size)
			label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			texts.add_child(label)
		texts.get_child(0).modulate.a = 0.75
		_parts.add_child(cell)


# Имеющиеся ступени подписаны чернилами, следующая красным, дальняя бледная
func _refresh_slam_page(level: int, maxed: bool) -> void:
	for i in _stages.get_child_count():
		var stage := _stages.get_child(i)
		stage.modulate.a = 1.0 if i <= level + 1 else FADED
		stage.get_child(1).add_theme_color_override("font_color", COLOR_RED if i == level + 1 else COLOR_INK)
	for i in SLAM_PARTS.size():
		var part: StringName = SLAM_PARTS.keys()[i]
		var texts := _parts.get_child(i).get_child(1)
		var unit: String = SLAM_PARTS[part]["unit"]
		texts.get_child(0).visible = not maxed
		texts.get_child(0).text = _format(_player.get_upgrade_value(&"slam", level, part), unit) + " →"
		var next: Label = texts.get_child(1)
		next.text = _format(_player.get_upgrade_value(&"slam", level if maxed else level + 1, part), unit)
		next.add_theme_color_override("font_color", COLOR_INK if maxed else COLOR_RED)


func _make_picture(texture: Texture2D, size: Vector2) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = texture
	picture.custom_minimum_size = size
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


func _make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.theme_type_variation = &"PaperLabel"
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	return label


func _select(id: StringName) -> void:
	if _selected == id:
		return
	_selected = id
	_refresh_item()
	AudioManager.play_ui_sound(SOUND_SELECT, -12.0)


func _refresh() -> void:
	_vabo.text = str(PlayerData.current_vabo)
	for id in _rows:
		var line: HBoxContainer = _rows[id].get_node("Line")
		var maxed := PlayerData.is_upgrade_maxed(id)
		var affordable := PlayerData.current_vabo >= PlayerData.get_upgrade_price(id)
		var closed := PlayerData.is_upgrade_locked(id) or PlayerData.get_upgrade_needs(id) > 0
		line.modulate.a = 1.0 if not closed and (maxed or affordable) else FADED
		for i in line.get_node("Dots").get_child_count():
			line.get_node("Dots").get_child(i).texture = DOT if i < PlayerData.get_upgrade_level(id) else DOT_EMPTY
		var price: HBoxContainer = line.get_node("Price")
		price.get_child(0).visible = not maxed
		var amount: Label = price.get_child(1)
		amount.text = "shop_owned" if maxed else str(PlayerData.get_upgrade_price(id))
		amount.add_theme_font_size_override("font_size", 32 if maxed else 42)
	_refresh_item()


func _refresh_item() -> void:
	var id := _selected
	var level := PlayerData.get_upgrade_level(id)
	var maxed := PlayerData.is_upgrade_maxed(id)
	var locked := PlayerData.is_upgrade_locked(id)
	var affordable := PlayerData.current_vabo >= PlayerData.get_upgrade_price(id)
	_icon.texture = GOODS[id]["icon"]
	_icon.modulate.a = FADED if locked else 1.0
	_name.text = "shop_%s" % id
	_about.text = "shop_%s_about" % id
	var is_slam := id == &"slam"
	_icon.visible = not is_slam
	_change.visible = not is_slam
	_stages.visible = is_slam
	_parts.visible = is_slam
	if is_slam:
		_refresh_slam_page(level, maxed)
	else:
		var unit: String = GOODS[id]["unit"]
		_change.get_node("Now/Value").text = _format(_player.get_upgrade_value(id, level), unit)
		_change.get_node("Arrow").visible = not maxed
		_change.get_node("Next").visible = not maxed
		if not maxed:
			_change.get_node("Next/Value").text = _format(_player.get_upgrade_value(id, level + 1), unit)

	var needs := PlayerData.get_upgrade_needs(id)
	_status.visible = maxed or locked or needs > 0 or not affordable
	_status.add_theme_color_override("font_color", COLOR_INK if maxed else COLOR_RED)
	if maxed:
		_status.text = "shop_owned"
	elif locked:
		_status.text = "shop_locked"
	elif needs > 0:
		_status.text = tr("shop_later") % tr(PlayerData.LEVELS.LEVELS[needs - 1]["name"])
	else:
		_status.text = tr("shop_missing") % (PlayerData.get_upgrade_price(id) - PlayerData.current_vabo)
	_btn_buy.modulate.a = FADED if _status.visible else 1.0


func _format(value: float, unit: String) -> String:
	var number := String.num(value, 2)
	number = number.trim_suffix(".0")
	if TranslationServer.get_locale().begins_with("ru"):
		number = number.replace(".", ",")
	return number if unit.is_empty() else "%s %s" % [number, tr(unit)]


func _refresh_keys() -> void:
	var keyboard := InputHelper.current_device == InputHelper.Device.KEYBOARD
	_btn_buy.icon = InputHelper.get_icon("interact" if keyboard else "ui_accept")
	_btn_close.icon = InputHelper.get_icon("pause" if keyboard else "ui_cancel")


# Разворот нарисован под 1920x1080: в проекте нет window/stretch, поэтому масштабируем сами
func _fit_to_view() -> void:
	_center.scale = Vector2.ONE * minf(_root.size.x / 1920.0, _root.size.y / 1080.0)
