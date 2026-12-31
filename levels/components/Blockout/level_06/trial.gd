extends Node3D

## Пробежка меж двух лучей: дошёл до конца — лучи гаснут, назад можно идти спокойно.

@export var zones: Array[Node3D] = []
@export var reach := 4.0

var is_done := false


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D
	if is_done or not player or player.global_position.distance_to(global_position) > reach:
		return
	is_done = true
	for zone in zones:
		zone.active = false
