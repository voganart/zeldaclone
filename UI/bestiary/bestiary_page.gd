extends Control

## Бестиарий: разворот дневника. Слева карточки чудовищ, справа выбранное. Список — в common/data/bestiary.gd.

signal closed

const BESTIARY := preload("res://common/data/bestiary.gd")
const SILHOUETTE := preload("res://ui/bestiary/ink_silhouette.gdshader")
const SOUND_SELECT := preload("res://assets/audio/bookFlip2.ogg")
const CARD_SIZE := Vector2(224, 226)
const UNKNOWN := "???"

var _selected: StringName
var _cards: Dictionary[StringName, Button] = {}
var _fresh: Array[StringName] = [] ## Открыты, но ещё не прочитаны
var _ink := ShaderMaterial.new()

@onready var _center: Control = $Center
@onready var _grid: GridContainer = $Center/Cards
@onready var _portrait: TextureRect = $Center/Portrait
@onready var _name: Label = $Center/MonsterName
@onready var _about: Label = $Center/About
@onready var _btn_back: Button = $Center/BtnBack


func _ready() -> void:
	visible = false
	_ink.shader = SILHOUETTE
	for id in BESTIARY.PORTRAITS:
		_add_card(id)
	_selected = _cards.keys()[0]
	_btn_back.pressed.connect(close)
	PlayerData.monster_seen.connect(func(id: StringName): _fresh.append(id))
	resized.connect(_fit_to_view)
	_fit_to_view()


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		close()


func open() -> void:
	for id in _cards:
		_refresh_card(id)
	visible = true
	# Сразу показываем последнюю новую запись
	var id: StringName = _selected if _fresh.is_empty() else _fresh[-1]
	_cards[id].grab_focus()
	_select(id)


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _add_card(id: StringName) -> void:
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
	picture.texture = BESTIARY.PORTRAITS[id]
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS # Уменьшены в 5 раз
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.position = Vector2(12, 8)
	picture.size = Vector2(CARD_SIZE.x - 24.0, 164)
	card.add_child(picture)

	var title := _make_label(32)
	title.name = "Title"
	title.position = Vector2(0, 168)
	title.size = Vector2(CARD_SIZE.x, 46)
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
	var known := PlayerData.is_monster_seen(id)
	_cards[id].get_node("Picture").material = null if known else _ink
	_cards[id].get_node("Title").text = BESTIARY.name_key(id) if known else UNKNOWN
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
	var known := PlayerData.is_monster_seen(id)
	_portrait.texture = BESTIARY.PORTRAITS[id]
	_portrait.material = null if known else _ink
	_name.text = BESTIARY.name_key(id) if known else UNKNOWN
	_about.text = BESTIARY.about_key(id) if known else "bestiary_unknown_about"


# Разворот нарисован под 1920x1080: в проекте нет window/stretch, поэтому масштабируем сами
func _fit_to_view() -> void:
	_center.scale = Vector2.ONE * minf(size.x / 1920.0, size.y / 1080.0)
