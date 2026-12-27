class_name TutorialOverlay
extends Control

## Подсказка на мазке кисти внизу экрана: значок кнопки и пара слов.
## Подсказка места, у которого стоит игрок, важнее обучающей.

@onready var row = $Panel/TutorialRow

var tween: Tween
var _tutorial: Dictionary = {} # action, text_key
var _areas: Array[Dictionary] = [] # area, action, text_key
var _shown: Dictionary = {}

func _ready() -> void:
	modulate.a = 0.0
	InputHelper.device_changed.connect(func(_device, _id): _fill())

func show_prompt(action: String, text_key: String) -> void:
	_tutorial = {"action": action, "text_key": text_key}
	_refresh()

func hide_prompt() -> void:
	_tutorial = {}
	_refresh()

func show_area_prompt(area: Object, action: String, text_key: String) -> void:
	for entry in _areas:
		if entry["area"] == area:
			entry["action"] = action
			entry["text_key"] = text_key
			_refresh()
			return
	_areas.append({"area": area, "action": action, "text_key": text_key})
	_refresh()

func hide_area_prompt(area: Object) -> void:
	_areas = _areas.filter(func(entry): return entry["area"] != area)
	_refresh()

func _refresh() -> void:
	var next: Dictionary = _areas.back() if not _areas.is_empty() else _tutorial
	# Текст не стираем, чтобы он не пропал раньше, чем погаснет мазок
	if not next.is_empty():
		_shown = next
		_fill()
	if tween: tween.kill()
	tween = create_tween()
	tween.tween_property(self, "modulate:a", 0.0 if next.is_empty() else 1.0, 0.25)

func _fill() -> void:
	if _shown.is_empty():
		return
	var action: String = _shown["action"]
	var icon: Texture2D = null
	if not action.is_empty():
		icon = InputHelper.get_icon(action)
	row.update_display(icon, tr(_shown["text_key"]))

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_fill()
