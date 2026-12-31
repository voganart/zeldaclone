extends StaticBody3D

## Кольцо Эха: разорванный обруч из брусков. Крутится вокруг сферы или бьёт в пол; удары героя передаёт хозяину.

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")
const PIECES := 36

var boss: Node3D
var paint: StandardMaterial3D
var axis := Vector3.UP
var speed := 0.6
var spinner := Node3D.new()


func build(radius: float, thick: float, color: Color, glow: float) -> void:
	paint = LOOK.paint(color, glow)
	add_child(spinner)
	var bar := BoxMesh.new()
	bar.size = Vector3(TAU * radius / PIECES * 1.06, thick, thick * 0.7)
	bar.material = paint
	var spots: Array[Transform3D] = []
	for i in PIECES:
		if i % 12 == 0 or i == 17: # Разрывы
			continue
		var turn := TAU * i / PIECES
		spots.append(Transform3D(Basis(Vector3.UP, turn), Vector3(sin(turn), 0, cos(turn)) * radius))
	var many := MultiMeshInstance3D.new()
	many.multimesh = MultiMesh.new()
	many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	many.multimesh.mesh = bar
	many.multimesh.instance_count = spots.size()
	for i in spots.size():
		many.multimesh.set_instance_transform(i, spots[i])
	spinner.add_child(many)


func _process(delta: float) -> void:
	spinner.rotate_y(speed * delta)


func take_damage(amount: float, _push: Vector3, _heavy := false) -> void:
	if boss:
		boss.on_hit(amount)
