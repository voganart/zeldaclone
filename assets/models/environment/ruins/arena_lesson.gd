extends Node3D

## После победы на арене начинается встреча с уроком удара о землю.
## Скала в западном проломе стоит, пока приём не выучен: дальше без него делать нечего.

const DUST_VFX := 12
const ABILITY := &"ground_slam"
const SINK_DEPTH := 7.0
const SINK_TIME := 1.6
const START_DISTANCE := 9.5

@export var arena: Node3D
@export var meeting: Node3D

var _open := false


func _ready() -> void:
	if PlayerData.is_ability_unlocked(ABILITY) or not is_instance_valid(meeting):
		queue_free()
		return
	meeting.finished_lesson.connect(open)
	if arena.is_cleared:
		_begin_near_center()
	else:
		arena.cleared.connect(_begin_near_center)


## После загрузки игрок стоит не на арене: ждём, пока подойдёт
func _begin_near_center() -> void:
	while is_inside_tree() and is_instance_valid(meeting):
		var player: Node3D = get_tree().get_first_node_in_group("player")
		if player and player.global_position.distance_to(meeting.global_position) < START_DISTANCE:
			meeting.begin(player)
			return
		await get_tree().physics_frame


func open() -> void:
	if _open or not is_inside_tree():
		return
	_open = true
	VfxPool.spawn_effect(DUST_VFX, global_position)
	get_tree().call_group("camera_shaker", "add_trauma", 0.4)
	var tween := create_tween()
	tween.tween_property(self, "position:y", position.y - SINK_DEPTH, SINK_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)
