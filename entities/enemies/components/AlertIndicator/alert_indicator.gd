extends Node3D

@onready var sprite: Sprite3D = $AlertSprite

@export var aggro_color: Color = Color.YELLOW
@export var attack_color: Color = Color.RED
@export var icon_scale: Vector3 = Vector3(1.0, 1.0, 1.0)

@export var search_color: Color = Color(0.72, 0.9, 1.0)
@export var search_texture: Texture2D ## Вопросительный знак

var tween: Tween
var _alert_texture: Texture2D

func _ready() -> void:
	# Скрываем при старте (масштаб в 0)
	sprite.scale = Vector3.ZERO
	sprite.modulate = aggro_color
	_alert_texture = sprite.texture

## Вызывается, когда враг заметил игрока
func play_aggro() -> void:
	_play_pop_animation(aggro_color, 1.0)

## Потерял игрока и ищет
func play_search() -> void:
	_play_pop_animation(search_color, 1.6, search_texture)

## Вызывается перед атакой
func play_attack_warning(duration: float = 0.5) -> void:
	_play_pop_animation(attack_color, duration)

func _play_pop_animation(color: Color, duration: float, texture: Texture2D = _alert_texture) -> void:
	sprite.texture = texture
	# Убиваем старый твин, если он был
	if tween and tween.is_valid():
		tween.kill()
	
	tween = create_tween()
	sprite.modulate = color
	
	# 1. Pop Up (Быстрое появление с перехлестом scale)
	tween.tween_property(sprite, "scale", icon_scale * 1.2, 0.1)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	
	# 2. Возврат к нормальному размеру
	tween.tween_property(sprite, "scale", icon_scale, 0.1)
	
	# 3. Удержание (Wait)
	tween.tween_interval(duration)
	
	# 4. Исчезновение (Scale to 0)
	tween.tween_property(sprite, "scale", Vector3.ZERO, 0.2)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
