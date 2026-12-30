extends Control

## Записи: разворот дневника. Слева карточки, справа выбранное. Две вкладки: чудовища (common/data/bestiary.gd)
## и находки (common/data/finds.gd).

signal closed

const BESTIARY := preload("res://common/data/bestiary.gd")
const FINDS := preload("res://common/data/finds.gd")
const SILHOUETTE := preload("res://ui/bestiary/ink_silhouette.gdshader")
const SOUND_SELECT := preload("res://assets/audio/bookFlip2.ogg")
const CARD_SIZE := Vector2(330, 326)
const UNKNOWN := "???"
const PAGE_SIZE := 4 ## Карточек на левой странице

var _finds_open := false ## Какая вкладка
var _selected: StringName
var _cards: Dictionary[StringName, Button] = {}
var _fresh: Array[StringName] = [] ## Открыты, но ещё не прочитаны
var _ink := ShaderMaterial.new()

@onready var _center: Control = $Center
@onready var _grid: GridContainer = $Center/Cards
@onready var _portrait: TextureRect = $Center/Portrait
@onready var _name: Label = $Center/MonsterName
@onready var _about: Label = $Center/About
@onready var _traits: Label = $Center/Traits
@onready var _page: Label = $Center/PageNumber
@onready var _btn_prev: Button = $Center/BtnPrev
@onready var _btn_next: Button = $Center/BtnNext
@onready var _btn_back: Button = $Center/BtnBack
@onready var _btn_monsters: Button = $Center/Tabs/BtnMonsters
@onready var _btn_finds: Button = $Center/Tabs/BtnFinds


func _ready() -> void:
	visible = false
	_ink.shader = SILHOUETTE
	for id in BESTIARY.PORTRAITS:
		_add_card(id, BESTIARY.PORTRAITS[id])
	for id in FINDS.PORTRAITS:
		_add_card(id, FINDS.PORTRAITS[id])
	_selected = _cards.keys()[0]
	_btn_back.pressed.connect(close)
	_btn_prev.pressed.connect(_turn.bind(-1))
	_btn_next.pressed.connect(_turn.bind(1))
	_btn_monsters.pressed.connect(_open_tab.bind(false))
	_btn_finds.pressed.connect(_open_tab.bind(true))
	PlayerData.monster_seen.connect(func(id: StringName): _fresh.append(id))
	PlayerData.persistent_id_completed.connect(func(id: StringName):
		if FINDS.PORTRAITS.has(id):
			_fresh.append(id))
	resized.connect(_fit_to_view)
	_fit_to_view()


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		close()
	elif visible and _turn_step(event) != 0:
		get_viewport().set_input_as_handled()
		_turn(_turn_step(event))


func open() -> void:
	for id in _cards:
		_refresh_card(id)
	visible = true
	# Сразу показываем последнюю новую запись
	var id: StringName = _selected if _fresh.is_empty() else _fresh[-1]
	_finds_open = FINDS.PORTRAITS.has(id)
	_show_page_of(id)
	_cards[id].grab_focus()
	_select(id)


func _open_tab(finds: bool) -> void:
	if finds == _finds_open:
		return
	_finds_open = finds
	var id := _ids()[0]
	_show_page_of(id)
	_select(id)
	AudioManager.play_ui_sound(SOUND_SELECT, -8.0)


func _ids() -> Array[StringName]:
	return FINDS.PORTRAITS.keys() if _finds_open else BESTIARY.PORTRAITS.keys()


func _is_known(id: StringName) -> bool:
	return PlayerData.is_persistent_id_complete(id) if FINDS.PORTRAITS.has(id) else PlayerData.is_monster_seen(id)


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


# Колесо мыши, PageUp/PageDown и L1/R1 листают страницы
func _turn_step(event: InputEvent) -> int:
	if not event.is_pressed():
		return 0
	if event is InputEventMouseButton:
		return int(event.button_index == MOUSE_BUTTON_WHEEL_DOWN) - int(event.button_index == MOUSE_BUTTON_WHEEL_UP)
	if event is InputEventKey:
		return int(event.keycode == KEY_PAGEDOWN) - int(event.keycode == KEY_PAGEUP)
	if event is InputEventJoypadButton:
		return int(event.button_index == JOY_BUTTON_RIGHT_SHOULDER) - int(event.button_index == JOY_BUTTON_LEFT_SHOULDER)
	return 0


func _turn(step: int) -> void:
	var ids := _ids()
	var page := posmod(ids.find(_selected) / PAGE_SIZE + step, _page_count())
	var id: StringName = ids[page * PAGE_SIZE]
	_show_page_of(id)
	_cards[id].grab_focus()


func _page_count() -> int:
	return ceili(float(_ids().size()) / PAGE_SIZE)


func _show_page_of(id: StringName) -> void:
	var ids := _ids()
	var page := ids.find(id) / PAGE_SIZE
	for card_id in _cards:
		_cards[card_id].visible = ids.has(card_id) and ids.find(card_id) / PAGE_SIZE == page
	_btn_monsters.modulate.a = 0.45 if _finds_open else 1.0
	_btn_finds.modulate.a = 1.0 if _finds_open else 0.45
	_page.text = "%d / %d" % [page + 1, _page_count()]
	for node: Control in [_page, _btn_prev, _btn_next]:
		node.visible = _page_count() > 1


func _add_card(id: StringName, texture: Texture2D) -> void:
	var card := Button.new()
	card.add_to_group(AudioManager.GROUP_OWN_SOUND)
	card.theme_type_variation = &"PaperButton"
	card.custom_minimum_size = CARD_SIZE
	card.focus_entered.connect(_on_card_focused.bind(id))
	# В этой группе наведение мышью само не выбирает
	card.mouse_entered.connect(card.grab_focus)
	_grid.add_child(card)
	_cards[id] = card

	var picture := TextureRect.new()
	picture.name = "Picture"
	picture.texture = texture
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS # Уменьшены в 5 раз
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.position = Vector2(12, 8)
	picture.size = Vector2(CARD_SIZE.x - 24.0, 258)
	card.add_child(picture)

	var title := _make_label(38)
	title.name = "Title"
	title.position = Vector2(0, 262)
	title.size = Vector2(CARD_SIZE.x, 54)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(title)

	var mark := _make_label(34)
	mark.name = "Mark"
	mark.text = "bestiary_new"
	mark.add_theme_color_override("font_color", card.get_theme_color("font_hover_color", &"PaperButton"))
	mark.position = Vector2(8, 0)
	mark.rotation = -0.12
	card.add_child(mark)


func _make_label(font_size: int) -> Label:
	var label := Label.new()
	label.theme_type_variation = &"PaperLabel"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	return label


func _refresh_card(id: StringName) -> void:
	var known := _is_known(id)
	_cards[id].get_node("Picture").material = null if known else _ink
	_cards[id].get_node("Title").text = _name_key(id) if known else UNKNOWN
	_cards[id].get_node("Mark").visible = known and id in _fresh


func _on_card_focused(id: StringName) -> void:
	if id == _selected:
		return
	_select(id)
	AudioManager.play_ui_sound(SOUND_SELECT, -12.0)


func _select(id: StringName) -> void:
	_selected = id
	_fresh.erase(id)
	_refresh_card(id)
	var known := _is_known(id)
	_portrait.texture = FINDS.PORTRAITS[id] if _finds_open else BESTIARY.PORTRAITS[id]
	_portrait.material = null if known else _ink
	_name.text = _name_key(id) if known else UNKNOWN
	_traits.text = _traits_of(id) if known else ""
	if _finds_open:
		_about.text = FINDS.about_key(id) if known else "find_unknown_about"
	else:
		_about.text = BESTIARY.about_key(id) if known else "bestiary_unknown_about"


func _name_key(id: StringName) -> String:
	return FINDS.name_key(id) if FINDS.PORTRAITS.has(id) else BESTIARY.name_key(id)


func _traits_of(id: StringName) -> String:
	var lines: PackedStringArray = []
	for row: Array in [["bestiary_strong", BESTIARY.STRONG], ["bestiary_weak", BESTIARY.WEAK]]:
		if row[1].has(id):
			var names: Array = row[1][id].map(func(key: String) -> String: return tr("bestiary_by_" + key))
			lines.append("%s: %s" % [tr(row[0]), ", ".join(names)])
	return "\n".join(lines)


# Разворот нарисован под 1920x1080: в проекте нет window/stretch, поэтому масштабируем сами
func _fit_to_view() -> void:
	_center.scale = Vector2.ONE * minf(size.x / 1920.0, size.y / 1080.0)
