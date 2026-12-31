@tool
extends Node3D

## Плита под ком: легла тяжесть — ворота уходят в пол.

signal pressed

@export var ball: Node3D
@export var gate: Node3D
@export var gate_drop := 9.0
@export var radius := 1.9

var is_pressed := false

var _plate := MeshInstance3D.new()
var _paint := StandardMaterial3D.new()


func _ready() -> void:
	var disk := CylinderMesh.new()
	disk.top_radius = radius
	disk.bottom_radius = radius
	disk.height = 0.12
	_paint.albedo_color = Color(0.95, 0.7, 0.25)
	disk.material = _paint
	_plate.mesh = disk
	_plate.position.y = 0.06
	add_child(_plate)


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or is_pressed or (ball.global_position - global_position).slide(Vector3.UP).length() > radius * 0.7:
		return
	is_pressed = true
	ball.is_locked = true
	_paint.albedo_color = Color(0.4, 0.95, 0.6)
	create_tween().tween_property(gate, "position:y", gate.position.y - gate_drop, 1.6)
	pressed.emit()
