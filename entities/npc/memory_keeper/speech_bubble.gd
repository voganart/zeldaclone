class_name SpeechBubble
extends CanvasLayer

## Облачко с репликой над головой: висит над узлом-родителем и смотрит хвостиком на него.

const LETTER_TIME := 0.04
const TEXT_WIDTH := 430.0
const MARGIN := 24.0 ## От края экрана
const NEAR := 6.0 ## Ближе — в полный размер, дальше — мельче
const MIN_SCALE := 0.8

var _tween: Tween
var _pop := 1.0 # Выпрыгивает из точки над головой

@export var paper: StyleBoxTexture
@export var paper_line: StyleBoxTexture ## Для одной строки: у большого облачка углы не влезают по высоте

@onready var _root: Control = $Root
@onready var _box: PanelContainer = $Root/Box
@onready var _text: Label = $Root/Box/Text
@onready var _tail: TextureRect = $Root/Tail
@onready var _anchor: Node3D = get_parent()


func _ready() -> void:
	visible = false
	set_process(false)


func is_busy() -> bool:
	return visible


func say(text: String) -> void:
	_text.text = text
	# Короткая реплика — узкое облачко, длинная переносится по словам
	var font := _text.get_theme_font("font")
	var line := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _text.get_theme_font_size("font_size")).x
	_text.custom_minimum_size.x = minf(line + 6.0, TEXT_WIDTH)
	_box.add_theme_stylebox_override("panel", paper if line > TEXT_WIDTH else paper_line)
	_text.visible_ratio = 0.0
	_box.reset_size()
	visible = true
	set_process(true)
	_process(0.0)
	if _tween:
		_tween.kill()
	_root.modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(_root, "modulate:a", 1.0, 0.12)
	_tween.parallel().tween_property(self, "_pop", 1.0, 0.4).from(0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_property(_text, "visible_ratio", 1.0, text.length() * LETTER_TIME)
	_tween.tween_interval(1.6 + text.length() * 0.03)
	_tween.tween_callback(close)


func close() -> void:
	if not visible:
		return
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_root, "modulate:a", 0.0, 0.2)
	_tween.tween_callback(func() -> void:
		visible = false
		set_process(false))


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var point := _anchor.global_position
	_root.visible = not camera.is_position_behind(point)
	var view := get_viewport().get_visible_rect().size
	var distance := camera.global_position.distance_to(point)
	var fit := view.y / 1080.0 * clampf(NEAR / distance, MIN_SCALE, 1.0)
	_root.scale = Vector2.ONE * fit * _pop
	var tip := camera.unproject_position(point)
	_root.position = tip
	_box.size = _box.get_combined_minimum_size()
	# Облачко над хвостиком, но целиком на экране
	var left := -_box.size.x * 0.35
	var limit := Vector2(MARGIN - tip.x, view.x - MARGIN - tip.x) / fit
	left = clampf(left, minf(limit.x, -60.0), maxf(limit.y - _box.size.x, 60.0 - _box.size.x))
	_box.position = Vector2(left, -_box.size.y - 42.0) # Хвостик прячет стык с контуром
	_tail.position = Vector2(-8.0, -62.0)
