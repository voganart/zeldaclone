extends "res://levels/level_01.gd"

## Полигон клубка: двор с мобами, стрелки на башнях, катушка за полкой (только в прыжке) и три катушки на время.
## Клубок и остальные умения одолжены на заход, в сохранение не попадают.


func _ready() -> void:
	$NavigationRegion3D.bake_navigation_mesh(false)
	for ability: StringName in DebugTools.ABILITY_NAMES + [&"yarn"]:
		PlayerData.lend_ability(ability)
	super()
	PlayerData.set_weapon.call_deferred(&"yarn")
	$ThrowKey.texture = InputHelper.get_icon("first_attack")
	InputHelper.device_changed.connect(func(_device, _id): $ThrowKey.texture = InputHelper.get_icon("first_attack"))


func _exit_tree() -> void:
	PlayerData.return_lent_abilities()
	PlayerData.weapon = PlayerData.held_weapon()
