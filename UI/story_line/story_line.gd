class_name StoryLine
extends CanvasLayer

## Реплика в сюжетной сцене: портрет, имя и рукописная строка внизу экрана. Голоса нет.

const LETTER_TIME := 0.035

var _tween: Tween

@onready var _panel: Control = $Panel
@onready var _name: Label = $Panel/Texts/Name
@onready var _text: Label = $Panel/Texts/Line


func _ready() -> void:
	_panel.modulate.a = 0.0


## seconds — сколько строка висит после того, как дописалась
func say(name_key: String, text_key: String, seconds := 1.4) -> void:
	_panel.scale = Vector2.ONE * get_viewport().get_visible_rect().size.y / 1080.0
	_name.text = name_key
	_text.text = text_key
	_text.visible_ratio = 0.0
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_panel, "modulate:a", 1.0, 0.25)
	_tween.tween_property(_text, "visible_ratio", 1.0, tr(text_key).length() * LETTER_TIME)
	_tween.tween_interval(seconds)
	_tween.tween_property(_panel, "modulate:a", 0.0, 0.35)


func hide_line() -> void:
	if _tween:
		_tween.kill()
	_panel.modulate.a = 0.0
