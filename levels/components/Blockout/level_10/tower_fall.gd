extends Node

## Сорвался с витка — вернёшься туда, откуда упал, а не на виток ниже.

@export var drop := 9.0


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not player or player.is_on_floor() or player.is_respawning or player.in_cutscene or player.velocity.y >= 0.0:
		return
	if player.last_safe_global_position.y - player.global_position.y > drop:
		player._handle_fall_respawn()
