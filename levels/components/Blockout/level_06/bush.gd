@tool
extends Node3D

## Куст: пока Тико внутри и присел, гриб его не видит.

@export var radius := 1.7


func _ready() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.25, 0.62, 0.5)
	for i in 6:
		var ball := SphereMesh.new()
		ball.radius = radius * 0.42
		ball.height = radius * 0.95
		ball.radial_segments = 9
		ball.rings = 5
		ball.material = paint
		var part := MeshInstance3D.new()
		part.mesh = ball
		part.position = Vector3(sin(TAU * i / 6.0), 0.35, cos(TAU * i / 6.0)) * Vector3(radius * 0.75, 1, radius * 0.75)
		add_child(part)
	if not Engine.is_editor_hint():
		add_to_group(&"hide_bushes")


func hides(player: Player) -> bool:
	return player.is_crouching and player.global_position.distance_to(global_position) < radius
