@tool
extends MultiMeshInstance3D

## Цепь между двумя островами: провисает, звенья через одно повёрнуты

const LINK := preload("res://levels/components/RingRoad/road_link.obj")
const STONE := preload("res://levels/components/RingRoad/Mat_road_stone.tres")
const STEP := 0.92

@export var from: Node3D
@export var to: Node3D
@export var sag := 2.2


func _ready() -> void:
	if not from or not to:
		return
	var a := from.global_position
	var b := to.global_position
	var way := (b - a).normalized()
	a += way * (from.radius - 0.5) + Vector3.DOWN * 0.9
	b += -way * (to.radius - 0.5) + Vector3.DOWN * 0.9
	var count := int(a.distance_to(b) * 1.06 / STEP)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = LINK
	multimesh.instance_count = count
	material_override = STONE
	for i in count:
		var here := _point(a, b, (i + 0.5) / count)
		var turn := Basis.looking_at(_point(a, b, (i + 0.6) / count) - here) * Basis(Vector3.BACK, PI * 0.5 * (i % 2))
		multimesh.set_instance_transform(i, global_transform.affine_inverse() * Transform3D(turn, here))


func _point(a: Vector3, b: Vector3, part: float) -> Vector3:
	return a.lerp(b, part) + Vector3.DOWN * sag * 4.0 * part * (1.0 - part)
