@tool
extends Node3D

## Герой зашёл под крышу — всё, что выше него у этих построек, растворяется целиком, даже позади.
## Нужен узел OcclusionCut на уровне. Коробка size стоит полом на узле.

@export var size := Vector3(8.0, 6.0, 8.0)
@export var roofs: Array[Node3D] = []
@export var fade_time := 0.3

var _amount := 0.0
var _meshes: Array[GeometryInstance3D] = []


func _ready() -> void:
	set_process(not Engine.is_editor_hint())
	for roof in roofs:
		for mesh: GeometryInstance3D in roof.find_children("*", "GeometryInstance3D", true, false):
			_meshes.append(mesh)


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D
	if not player:
		return
	var box := AABB(Vector3(-size.x * 0.5, -1.0, -size.z * 0.5), size + Vector3.UP)
	var amount := move_toward(_amount, 1.0 if box.has_point(to_local(player.global_position)) else 0.0, delta / fade_time)
	if amount == _amount:
		return
	_amount = amount
	for mesh in _meshes:
		if is_instance_valid(mesh):
			mesh.set_instance_shader_parameter(&"cut_roof", _amount)
