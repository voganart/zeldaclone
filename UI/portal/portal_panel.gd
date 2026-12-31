extends CanvasLayer

## Врата пройденного уровня: страница дневника с четырьмя ступенями — «Как было» и Эхо I–III.

signal chosen(rank: int)

const COLOR_INK := Color(0.11, 0.125, 0.25)
const COLOR_RED := Color(0.886, 0.282, 0.184)
const FADED := 0.45
const ROW_HEIGHT := 96.0
const ROMAN: Array[String] = ["", "I", "II", "III"]
const DOT := preload("res://assets/ui/shop/dot.png")
const DOT_EMPTY := preload("res://assets/ui/shop/dot_empty.png")
const VABO := preload("res://assets/ui/diary/vabo.png")
const DARE_RANK := 3 ## Сюда пускают и без ступеней: будет очень трудно
const SOUND_OPEN := preload("res://assets/audio/bookOpen.ogg")
const SOUND_CLOSE := preload("res://assets/audio/bookClose.ogg")
const SOUND_SELECT := preload("res://assets/audio/bookFlip2.ogg")
const SOUND_DENY := preload("res://assets/audio/metalLatch.ogg")

var _level: Dictionary
var _selected := 0
var _rows: Array[Button] = []
var _mouse_mode: Input.MouseMode
var _closing := false

@onready var _root: Control = $Root
@onready var _center: Control = $Root/Center
@onready var _title: Label = $Root/Center/Title
@onready var _list: VBoxContainer = $Root/Center/List
@onready var _about: Label = $Root/Center/About
@onready var _btn_enter: Button = $Root/Center/Keys/BtnEnter
@onready var _btn_close: Button = $Root/Center/Keys/BtnClose


func _ready() -> void:
	visible = false
	for rank in PlayerData.MAX_ECHO + 1:
		_add_row(rank)
	# По кругу: с последней ступени вниз — на первую; вбок фокус не уходит
	_rows[0].focus_neighbor_top = _rows[0].get_path_to(_rows[-1])
	_rows[-1].focus_neighbor_bottom = _rows[-1].get_path_to(_rows[0])
	for button: Button in [_btn_enter, _btn_close]:
		button.add_to_group(AudioManager.GROUP_OWN_SOUND)
	_btn_enter.pressed.connect(_choose)
	_btn_close.pressed.connect(close)
	InputHelper.device_changed.connect(func(_device, _id): _refresh_keys())
	_root.resized.connect(_fit_to_view)
	_fit_to_view()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	# Панель отладки поверх страницы запутала бы курсор и фокус
	if event.is_action_pressed(GameConstants.INPUT_DEBUG_PANEL_TOGGLE):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled() # Иначе этим же нажатием откроется пауза
		close()
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		_choose()


func open(level_index: int) -> void:
	if visible or get_tree().paused or SceneManager.is_transitioning() or DebugTools.is_gameplay_input_blocked():
		return
	get_tree().paused = true
	_mouse_mode = Input.get_mouse_mode()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_level = PlayerData.LEVELS.LEVELS[level_index]
	visible = true
	_refresh()
	_refresh_keys()
	_selected = PlayerData.get_open_rank(_level["path"]) # Сразу самая сильная из открытых
	while _selected > 0 and not _get_missing(_selected).is_empty():
		_selected -= 1
	_rows[_selected].grab_focus()
	_refresh_about()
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


func _choose() -> void:
	if _closing:
		return
	if _is_locked(_selected):
		AudioManager.play_ui_sound(SOUND_DENY)
		return
	var rank := _selected
	await close()
	chosen.emit(rank)


func _is_locked(rank: int) -> bool:
	return rank > PlayerData.get_open_rank(_level["path"]) or rank < DARE_RANK and not _get_missing(rank).is_empty()


func _get_missing(rank: int) -> Dictionary:
	return PlayerData.get_missing_upgrades(_level["path"], rank)


# Уже пройденная ступень ничего не просит
func _show_needs(box: HBoxContainer, rank: int, done: bool) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	if done:
		return
	var missing := _get_missing(rank)
	var needs: Dictionary = _level["needs"][rank]
	for id: StringName in needs:
		var icon: Texture2D = MemoryShop.STAGES[id][needs[id]] if MemoryShop.STAGES.has(id) else MemoryShop.GOODS[id]["icon"]
		box.add_child(_make_picture(icon, Vector2(58, 58)))
		var number := _make_label(36)
		number.text = ROMAN[needs[id] + 1]
		number.add_theme_color_override("font_color", COLOR_RED if missing.has(id) else COLOR_INK)
		box.add_child(number)


func _list_missing(rank: int) -> String:
	var names: Array[String] = []
	var missing := _get_missing(rank)
	for id: StringName in missing:
		names.append("%s %s" % [tr("shop_%s" % id), ROMAN[missing[id] + 1]])
	return ", ".join(names)


func _get_title(rank: int) -> String:
	return tr("echo_normal") if rank == 0 else tr("echo_title") % ROMAN[rank]


func _add_row(rank: int) -> void:
	var row := Button.new()
	row.add_to_group(AudioManager.GROUP_OWN_SOUND)
	row.theme_type_variation = &"PaperButton"
	row.custom_minimum_size.y = ROW_HEIGHT
	row.focus_neighbor_left = ^"."
	row.focus_neighbor_right = ^"."
	row.focus_entered.connect(_select.bind(rank))
	_list.add_child(row)
	_rows.append(row)

	var line := HBoxContainer.new()
	line.name = "Line"
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 38.0
	line.offset_right = -40.0
	line.add_theme_constant_override("separation", 20)
	row.add_child(line)
	line.add_child(_make_picture(DOT_EMPTY, Vector2(38, 38)))
	var title := _make_label(50)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(title)
	var needs := HBoxContainer.new()
	needs.name = "Needs"
	needs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	needs.add_theme_constant_override("separation", 4)
	line.add_child(needs)
	line.add_child(_make_picture(VABO, Vector2(32, 42)))
	line.add_child(_make_label(46))


func _make_picture(texture: Texture2D, size: Vector2) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = texture
	picture.custom_minimum_size = size
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


func _make_label(font_size: int) -> Label:
	var label := Label.new()
	label.theme_type_variation = &"PaperLabel"
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	if font_size >= 38: # Крупное — заголовок
		label.add_theme_font_override("font", preload("res://assets/_master/heading_font.tres"))
	return label


func _select(rank: int) -> void:
	if _selected == rank:
		return
	_selected = rank
	_refresh_about()
	AudioManager.play_ui_sound(SOUND_SELECT, -12.0)


func _refresh() -> void:
	_title.text = _level["name"]
	var cleared: int = PlayerData.level_clears.get(_level["path"], 0)
	for rank in _rows.size():
		var line := _rows[rank].get_node("Line")
		var done := rank < cleared
		line.modulate.a = FADED if _is_locked(rank) else 1.0
		line.get_child(0).texture = DOT if done else DOT_EMPTY
		line.get_child(1).text = _get_title(rank)
		_show_needs(line.get_child(2), rank, done)
		line.get_child(3).visible = not done
		var prize: Label = line.get_child(4)
		prize.text = tr("portal_done") if done else "+%d" % _level["prizes"][rank]
		prize.add_theme_font_size_override("font_size", 34 if done else 46)


func _refresh_about() -> void:
	var locked := _is_locked(_selected)
	var missing := _list_missing(_selected)
	if _selected > PlayerData.get_open_rank(_level["path"]):
		_about.text = tr("portal_locked") % _get_title(_selected - 1)
	elif not missing.is_empty():
		_about.text = tr("portal_needs" if locked else "portal_dare") % missing
	else:
		_about.text = tr("portal_about_%d" % _selected)
	_about.add_theme_color_override("font_color", COLOR_RED if locked or not missing.is_empty() else COLOR_INK)
	_btn_enter.modulate.a = FADED if locked else 1.0


func _refresh_keys() -> void:
	var keyboard := InputHelper.current_device == InputHelper.Device.KEYBOARD
	_btn_enter.icon = InputHelper.get_icon("interact" if keyboard else "ui_accept")
	_btn_close.icon = InputHelper.get_icon("pause" if keyboard else "ui_cancel")


# Страница нарисована под 1920x1080: в проекте нет window/stretch, поэтому масштабируем сами
func _fit_to_view() -> void:
	_center.scale = Vector2.ONE * minf(_root.size.x / 1920.0, _root.size.y / 1080.0)
