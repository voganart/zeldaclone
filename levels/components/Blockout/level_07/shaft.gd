extends Node

## Шахта глубокая, но падать сквозь неё нельзя: сорвался ниже max_drop — вернулся туда, откуда упал.

@export var max_drop := 7.0 ## Глубже самого высокого спуска между залами


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if not player or player.is_respawning or player.is_on_floor() or player.velocity.y > 0.0 or player.debug_flight_active:
		return
	if player.last_safe_global_position != Vector3.ZERO and player.last_safe_global_position.y - player.global_position.y > max_drop:
		player._handle_fall_respawn()
