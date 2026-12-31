extends Node

## Событие случилось — предмет уезжает: дверь, преграда, мост. Арену уже прошли — уезжает сразу.

@export var source: Node
@export var event := &"solved"
@export var target: Node3D
@export var shift := Vector3(0.0, -6.0, 0.0)
@export var time := 1.4

var moved := false


func _ready() -> void:
	source.connect(event, move)
	_check_done.call_deferred()


func _check_done() -> void:
	if source.get("is_cleared"):
		moved = true
		target.position += shift


func move() -> void:
	if moved:
		return
	moved = true
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(target, "position", target.position + shift, time)
