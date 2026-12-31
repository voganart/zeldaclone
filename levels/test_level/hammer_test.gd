extends "res://levels/level_01.gd"

## Полигон молота: ящики, кучка Жакамч, гоголаец со щитом и гоголаец в горшках. Побеждённые возвращаются на место.
## Умения одолжены на заход, в сохранение не попадают.

const RETURN_TIME := 5.0


func _ready() -> void:
	for ability: StringName in DebugTools.ABILITY_NAMES + [&"sword", &"hammer"]:
		PlayerData.lend_ability(ability)
	for enemy in $Enemies.get_children():
		_watch(enemy, load(enemy.scene_file_path), enemy.transform, enemy.name == &"ShieldGogo")
	super()
	PlayerData.set_weapon.call_deferred(&"hammer")


func _exit_tree() -> void:
	PlayerData.return_lent_abilities()
	PlayerData.weapon = PlayerData.held_weapon()


func _watch(enemy: Node, scene: PackedScene, place: Transform3D, shielded: bool) -> void:
	if shielded:
		enemy.attack_component.guard_chance = 1.0 # Закрывается при каждом случае
	enemy.died.connect(func() -> void:
		await get_tree().create_timer(RETURN_TIME).timeout
		if not is_inside_tree():
			return
		var fresh := scene.instantiate()
		fresh.transform = place
		$Enemies.add_child(fresh)
		_watch(fresh, scene, place, shielded), CONNECT_ONE_SHOT)
