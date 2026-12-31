extends "res://levels/level_01.gd"

## Полигон Титана: одна арена. Фаза — поле start_phase у узла TitanArena/Titan или место в панели F10.
## Умения одолжены на заход, в сохранение не попадают.


func _ready() -> void:
	for ability: StringName in DebugTools.ABILITY_NAMES + [&"sword", &"hammer"]:
		PlayerData.lend_ability(ability)
	super()
	PlayerData.set_weapon.call_deferred(&"hammer")


func _exit_tree() -> void:
	PlayerData.return_lent_abilities()
	PlayerData.weapon = PlayerData.held_weapon()
