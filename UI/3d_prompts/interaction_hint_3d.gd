extends Node3D

@onready var icon: Sprite3D = $Icon
@onready var label: Label3D = $Label

var current_action: String = ""
# Переменная для целевого размера (по умолчанию 1.0)
var target_scale_val: Vector3 = Vector3.ONE

func _ready():
	InputHelper.device_changed.connect(_on_device_changed)
	
	# Старт с нуля
	scale = Vector3.ZERO
	
	# Анимация появления до target_scale_val
	var tween = create_tween()
	tween.tween_property(self, "scale", target_scale_val, 0.2)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func setup(action: String, text: String):
	current_action = action
	label.text = text 
	_update_icon()

func prewarm(action: String, text: String) -> void:
	setup(action, text)
	scale = Vector3.ONE
	await RenderingServer.frame_post_draw

func _on_device_changed(_device, _id):
	_update_icon()

func _update_icon():
	var tex = InputHelper.get_icon(current_action) if not current_action.is_empty() else null
	if tex:
		icon.texture = tex
		icon.visible = true
	else:
		icon.visible = false

func close():
	InputHelper.device_changed.disconnect(_on_device_changed)
	var tween = create_tween()
	# Исчезаем обратно в ноль
	tween.tween_property(self, "scale", Vector3.ZERO, 0.15)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await tween.finished
	queue_free()
