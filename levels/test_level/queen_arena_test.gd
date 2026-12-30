extends "res://levels/level_01.gd"

## Проверка боя с Королевой: одна арена. Начать сразу с нужной фазы — start_phase у узла QueenBoss.


func _ready() -> void:
	for ability: StringName in DebugTools.ABILITY_NAMES + [&"glide"]:
		PlayerData.lend_ability(ability)
	super()
	$EnvironmentSystem.update_environment()
	var player := get_tree().get_first_node_in_group("player") as Player
	if player:
		player.safe_fall_distance = 10.0
		player.void_check_distance = 1.5


func _exit_tree() -> void:
	PlayerData.return_lent_abilities()
