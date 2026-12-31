@tool
extends Area3D

## Клубок у мельницы: подошёл — он в руке насовсем. Уже есть — не появляется.

const LOOK := preload("res://entities/player/yarn/yarn_look.gd")
const RADIUS := 0.4

var _ball: MeshInstance3D
var _time := 0.0


func _ready() -> void:
	if not Engine.is_editor_hint() and PlayerData.is_ability_unlocked(&"yarn"):
		queue_free()
		return
	_ball = LOOK.add_mesh(self, LOOK.make_ball(RADIUS))
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(0.45, 0.9, 1.0)
	lamp.light_energy = 2.0
	lamp.omni_range = 4.0
	add_child(lamp)
	if Engine.is_editor_hint():
		return
	collision_layer = 0
	collision_mask = 1
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = 0.9
	add_child(shape)
	body_entered.connect(_take)


func _process(delta: float) -> void:
	_time += delta
	if _ball:
		_ball.rotation.y = _time * 1.5
		_ball.position.y = sin(_time * 2.0) * 0.12


func _take(body: Node3D) -> void:
	if body is Player:
		body.unlock_ability("yarn")
		queue_free()
