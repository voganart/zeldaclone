extends Marker3D

## Стайка малышей-жужулайцев: мелочь к умному врагу. Герой ступил на площадку — слетаются сверху.
## Сносит всех один удар с неба. Герой ушёл или погиб — улетают и ждут снова.

const MINION := preload("res://entities/enemies/windhive/zhuzhulaec_minion.tscn")
const VABO := 1 # Номер в ItemPool

@export var count := 5
@export var trigger_radius := 6.5 ## Ближе этого герой будит стайку, м
@export var give_up := 17.0 ## Дальше этого за героем не летят, м
@export var circle_radius := 2.5 ## Кружат в пределах удара с неба (3 м)
@export var size := 0.72 ## Мельче обычного жужулайца: видно, что мелочь
@export var reward := 3 ## Вабо за всю стайку
@export var arrive_height := 6.0

var _alive: Array[Node3D] = []
var _to_come := 0
var _wait := 0.0
var _calling_off := false
var _player: Player


func _ready() -> void:
	_to_come = count
	GameEvents.player_died.connect(_call_off)


func _physics_process(delta: float) -> void:
	_wait -= delta
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
		return
	if _to_come == 0 and _alive.is_empty():
		return
	var gap := _player.global_position - global_position
	var distance := Vector2(gap.x, gap.z).length()
	var on_level := absf(gap.y) < 4.0
	if not _alive.is_empty() and distance > give_up:
		_call_off()
	elif _wait <= 0.0 and _to_come > 0 and on_level and distance < (trigger_radius if _alive.is_empty() else give_up):
		_send()


func _send() -> void:
	_wait = 0.35
	_to_come -= 1
	var minion: Node3D = MINION.instantiate()
	minion.circle_radius = circle_radius
	minion.floor_y = global_position.y
	minion.scale = Vector3.ONE * size
	add_child(minion)
	minion.global_position = global_position + Vector3(3.5, arrive_height, 0).rotated(Vector3.UP, TAU * _to_come / count)
	minion.gone.connect(_on_gone.bind(minion))
	_alive.append(minion)


func _on_gone(minion: Node3D) -> void:
	_alive.erase(minion)
	if _calling_off or _to_come > 0 or not _alive.is_empty():
		return
	for i in reward:
		var pickup: Node3D = ItemPool.spawn_item(VABO, minion.global_position)
		if pickup:
			pickup.apply_impulse(Vector3(randf_range(-1.0, 1.0), 4.0, randf_range(-1.0, 1.0)))


func _call_off() -> void:
	if _to_come == 0 and _alive.is_empty():
		return
	_calling_off = true
	for minion in _alive.duplicate():
		minion.leave()
	_calling_off = false
	_alive.clear()
	_to_come = count
	_wait = 4.0
