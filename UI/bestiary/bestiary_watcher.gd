extends Timer

## Открывает страницу бестиария при первой встрече: чудовище заметило игрока или попалось ему на глаза.
## Встреченные выходят из группы, поэтому толпа знакомых врагов ничего не стоит.

const BESTIARY := preload("res://common/data/bestiary.gd")
const SOUND := preload("res://assets/audio/bookFlip3.ogg")
const SEE_DISTANCE := 12.0
const CHECK_TIME := 0.25
const MESSAGE_TIME := 2.0 ## Записи не перебивают друг друга
const BODY_HEIGHT := 0.8
const WALL_MASK := 8 | 64 | 256


func _ready() -> void:
	timeout.connect(_check)
	start(CHECK_TIME)


func _check() -> void:
	start(CHECK_TIME)
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D
	var camera := get_viewport().get_camera_3d()
	if not player or not camera or SceneManager.is_transitioning():
		return
	for monster: Node3D in get_tree().get_nodes_in_group(BESTIARY.GROUP):
		var id: StringName = monster.get("bestiary_id")
		if not BESTIARY.PORTRAITS.has(id) or PlayerData.is_monster_seen(id):
			monster.remove_from_group(BESTIARY.GROUP)
		elif _is_met(monster, player, camera):
			PlayerData.mark_monster_seen(id)
			GameEvents.save_feedback_requested.emit(StringName(tr("bestiary_new_entry") % tr(BESTIARY.name_key(id))))
			AudioManager.play_ui_sound(SOUND, -6.0)
			start(MESSAGE_TIME)
			return


func _is_met(monster: Node3D, player: Node3D, camera: Camera3D) -> bool:
	if not monster.is_visible_in_tree():
		return false
	if monster.has_method("is_in_combat") and monster.is_in_combat():
		return true
	if monster.global_position.distance_squared_to(player.global_position) > SEE_DISTANCE * SEE_DISTANCE:
		return false
	var point := monster.global_position + Vector3.UP * BODY_HEIGHT
	if not camera.is_position_in_frustum(point):
		return false
	var query := PhysicsRayQueryParameters3D.create(camera.global_position, point, WALL_MASK)
	return monster.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
