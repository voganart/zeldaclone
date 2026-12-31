extends "res://levels/level_01.gd"

## Полигон удара мечом с воздуха: три ряда врагов, по ряду на ступень. Клавиши 1, 2, 3 меняют ступень.
## Побеждённые возвращаются на место. Умения одолжены на заход, в сохранение не попадают.

const RETURN_TIME := 4.0
const RANKS: Array[String] = ["I", "II", "III"]


func _ready() -> void:
	$NavigationRegion3D.bake_navigation_mesh(false)
	for ability: StringName in DebugTools.ABILITY_NAMES + [&"sword"]:
		PlayerData.lend_ability(ability)
	for enemy in $Enemies.get_children():
		_watch(enemy, load(enemy.scene_file_path), enemy.transform)
	super()
	PlayerData.set_weapon.call_deferred(&"sword")
	_set_rank.call_deferred(1)


func _exit_tree() -> void:
	PlayerData.return_lent_abilities()
	PlayerData.weapon = PlayerData.held_weapon()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key.pressed and not key.echo and key.physical_keycode in [KEY_1, KEY_2, KEY_3]:
		_set_rank(key.physical_keycode - KEY_0)


func _set_rank(rank: int) -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if player:
		player.set_plunge_tier(rank)
		GameEvents.save_feedback_requested.emit(StringName(tr("plunge_rank") % RANKS[rank - 1]))


func _watch(enemy: Node, scene: PackedScene, place: Transform3D) -> void:
	enemy.died.connect(func() -> void:
		await get_tree().create_timer(RETURN_TIME).timeout
		if not is_inside_tree():
			return
		var fresh := scene.instantiate()
		fresh.transform = place
		$Enemies.add_child(fresh)
		_watch(fresh, scene, place), CONNECT_ONE_SHOT)
