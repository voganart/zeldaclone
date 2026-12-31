@tool
extends StaticBody3D

## Мост из металла: стоит у печи, течёт к точке to и застывает. До этого его нет, видна только тонкая канавка.

const HOT := Color(1.0, 0.45, 0.08)
const COLD := Color(0.36, 0.36, 0.42)
const THICK := 0.6

@export var to := Vector3(0, -6, 26) ## Куда стекает, от своего места
@export var width := 5.0
@export var flow_time := 3.0

var is_solid := false

var _paint := StandardMaterial3D.new()
var _flow := MeshInstance3D.new()
var _shape := CollisionShape3D.new()


func _ready() -> void:
	collision_layer = 8
	collision_mask = 0
	_paint.albedo_color = HOT
	_paint.emission_enabled = true
	_paint.emission = HOT
	var box := BoxMesh.new()
	box.size = Vector3(width, THICK, to.length())
	box.material = _paint
	_flow.mesh = box
	add_child(_flow)
	var solid := BoxShape3D.new()
	solid.size = box.size
	_shape.shape = solid
	_shape.disabled = true
	add_child(_shape)
	_lay(1.0, _shape)
	_lay(1.0 if Engine.is_editor_hint() else 0.02, _flow)


# Доля пути от печи: верх лежит на линии между краями
func _lay(part: float, node: Node3D) -> void:
	var way := Basis.looking_at(-to)
	node.transform = Transform3D(way, to * part * 0.5 - way.y * THICK * 0.5)
	if node == _flow:
		node.scale = Vector3(1.0, 1.0, maxf(part, 0.01))


func pour(at_once := false) -> void:
	if at_once:
		is_solid = true
		_shape.disabled = false
		_lay(1.0, _flow)
		_paint.albedo_color = COLD
		_paint.emission_energy_multiplier = 0.0
		return
	var tween := create_tween()
	tween.tween_method(_lay.bind(_flow), 0.02, 1.0, flow_time)
	tween.tween_callback(func() -> void:
		is_solid = true
		_shape.disabled = false)
	tween.tween_property(_paint, "albedo_color", COLD, 1.2)
	tween.parallel().tween_property(_paint, "emission_energy_multiplier", 0.0, 1.2)
