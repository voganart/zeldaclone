extends Node3D

## Выход с уровня 3: Королева успокоилась — у края арены поднимаются врата домой.

const GATE := preload("res://entities/interactive/LevelGate/LevelGate.tscn")
const EXIT := preload("res://entities/interactive/LevelExit/level_exit.gd")
const SIZE := 0.55
const WAIT := 1.2
const RISE := 1.4

@export var queen: Node3D
@export var persistent_id := &"level_03_complete"
@export_file("*.tscn") var next_level_path := "res://levels/Hub.tscn"
@export var spare: Array[Vector3] = [Vector3(8.6, 0, -2.8), Vector3(-8.8, 0, 2.0)] ## Места про запас, от центра арены: вдруг Королева села там, где врата


func _ready() -> void:
	queen.connect(&"defeated", _show)


func _show() -> void:
	for place in spare:
		if _gap() < 5.5:
			position = Vector3(place.x, position.y, place.z)
			look_at_from_position(global_position, Vector3(0, global_position.y, 0), Vector3.UP, true)
	await get_tree().create_timer(WAIT, false).timeout
	var gate := GATE.instantiate()
	gate.scale = Vector3.ONE * SIZE
	gate.position.y = -3.6
	add_child(gate)
	gate.shards.visible = false
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(gate, "position:y", 0.3, RISE).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tween.finished
	gate.open()
	await get_tree().create_timer(1.5, false).timeout
	var exit := EXIT.new()
	exit.monitorable = false
	exit.persistent_id = persistent_id
	exit.next_level_path = next_level_path
	exit.gate = gate
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(2.0, 2.4, 0.5)
	shape.position.y = 1.6
	exit.add_child(shape)
	add_child(exit)


func _gap() -> float:
	return Vector2(global_position.x - queen.global_position.x, global_position.z - queen.global_position.z).length()
