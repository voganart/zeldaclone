@tool
extends MeshInstance3D

## Мягкий столб света, видный издалека. Начало координат — у земли.

@export var color := Color(0.25, 0.9, 1.0):
	set(value):
		color = value
		set_instance_shader_parameter("tint", color)
@export_range(1.0, 120.0, 0.5) var height := 16.0:
	set(value):
		height = value
		_update_size()
@export_range(0.1, 10.0, 0.05) var width := 1.6:
	set(value):
		width = value
		_update_size()
@export_range(0.0, 3.0, 0.01) var strength := 1.0: ## Яркость, 0 — выключен
	set(value):
		strength = value
		set_instance_shader_parameter("strength", strength)
		visible = strength > 0.005


func _ready() -> void:
	_update_size()
	color = color
	strength = strength


func _update_size() -> void:
	scale = Vector3(width, height, width)
