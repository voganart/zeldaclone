@tool
class_name StealthChallenge
extends Area3D

## Испытание: дойти до сундука, чтобы стража не заметила. Заметили — сундук запечатан,
## пока игрок не выйдет из области и стража не успокоится.

signal failed
signal completed

const LOCK := &"stealth"

@export var size := Vector3(10, 4, 10):
	set(value):
		size = value
		_apply_size()
@export var chest: Node3D
@export var guards: Array[Node3D] = []
@export var night_only := false ## Молчит днём
@export var start_message: StringName = &"stealth_start"

var _inside := false
var _failed := false
var _done := false


func _ready() -> void:
	_apply_size()
	if Engine.is_editor_hint():
		return
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	for guard in guards:
		if guard is NightSpirit:
			guard.territory = self
	if chest:
		chest.opened.connect(_on_chest_opened)


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or _done:
		return
	var alarmed := guards.any(_is_alarmed)
	if _inside and alarmed and not _failed:
		_failed = true
		chest.set_lock(LOCK, "stealth_locked_prompt")
		GameEvents.save_feedback_requested.emit(&"stealth_failed")
		failed.emit()
	elif _failed and not _inside and not alarmed:
		_failed = false
		chest.set_lock(LOCK, "")
		GameEvents.save_feedback_requested.emit(&"stealth_retry")


func _is_alarmed(guard: Variant) -> bool:
	if not is_instance_valid(guard):
		return false
	if guard.has_method("is_alarmed"):
		return guard.is_alarmed()
	return not guard.is_dead() and not guard.is_unaware()


func _on_body_entered(body: Node3D) -> void:
	if not body is Player:
		return
	_inside = true
	if _done or _failed or (night_only and not _is_night()):
		return
	GameEvents.save_feedback_requested.emit(start_message)


func _on_body_exited(body: Node3D) -> void:
	if body is Player:
		_inside = false


func _on_chest_opened() -> void:
	_done = true
	GameEvents.save_feedback_requested.emit(&"stealth_done")
	completed.emit()


func _is_night() -> bool:
	var day_night := get_tree().get_first_node_in_group("day_night")
	return day_night != null and day_night.is_night()


func _apply_size() -> void:
	var shape_node := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if not shape_node:
		return
	var box := BoxShape3D.new()
	box.size = size
	shape_node.shape = box
	shape_node.position.y = size.y * 0.5
