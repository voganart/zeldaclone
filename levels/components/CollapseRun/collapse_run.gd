class_name CollapseRun
extends Node3D

## Путь после арены: победа пробуждает печать, удар о землю по ней поднимает
## из пустоты дорожку хрупких камней (узел Stones) и открывает врата вдали.

@export var arena: Node
@export var seal: Node3D
@export var gate: Node3D
@export var seal_hint: Area3D ## Подсказка у печати, видна только пока печать ждёт удара
@export var rise_depth: float = 12.0
@export var rise_time: float = 0.6
@export var rise_interval: float = 0.15
@export var rumble_strength: float = 0.6
@export var rumble_duration: float = 1.5

@onready var stones_root: Node3D = $Stones

var _stones: Array[Node3D] = []
var _rest_positions: Array[Vector3] = []


func _ready() -> void:
	for child in stones_root.get_children():
		if child is Node3D:
			_stones.append(child)
			_rest_positions.append(child.position)

	if SaveManager.is_persistent_id_complete(PlayerData.visit_id(seal.persistent_id)):
		seal.set_done()
		gate.is_open = true
		_set_hint_active(false)
		return
	for i in _stones.size():
		_set_stone_active(_stones[i], false)
		_stones[i].position = _rest_positions[i] + Vector3.DOWN * rise_depth
	_set_seal_available(arena.is_cleared)
	arena.cleared.connect(_set_seal_available.bind(true))
	seal.activated.connect(start)


func start() -> void:
	_set_hint_active(false)
	SaveManager.complete_persistent_id(PlayerData.visit_id(seal.persistent_id))
	GameEvents.save_feedback_requested.emit(&"level_path_opened")
	gate.open()
	_rumble()
	for i in _stones.size():
		var stone := _stones[i]
		_set_stone_active(stone, true)
		var tween := create_tween()
		tween.tween_property(stone, "position", _rest_positions[i], rise_time)\
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		await get_tree().create_timer(rise_interval).timeout
		if not is_inside_tree(): return


func _set_seal_available(value: bool) -> void:
	seal.set_available(value)
	_set_hint_active(value)


func _set_hint_active(value: bool) -> void:
	if seal_hint:
		seal_hint.set_deferred("monitoring", value)


func _rumble() -> void:
	var elapsed := 0.0
	while elapsed < rumble_duration:
		get_tree().call_group("camera_shaker", "add_trauma", rumble_strength * 0.3)
		await get_tree().create_timer(0.2).timeout
		if not is_inside_tree(): return
		elapsed += 0.2


func _set_stone_active(stone: Node3D, value: bool) -> void:
	stone.visible = value
	stone.process_mode = Node.PROCESS_MODE_INHERIT if value else Node.PROCESS_MODE_DISABLED
