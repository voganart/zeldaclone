@tool
class_name StealthChallenge
extends Area3D

## Испытание: дойти до сундука, чтобы стража не заметила. Заметили — сундук запечатан,
## пока его не потеряют из виду: через секунду после конца тревоги (глаз на экране погас) он снова открыт.

signal failed
signal completed

const LOCK := &"stealth"
const CALM_TIME := 1.0 ## Столько стража должна быть спокойна

@export var size := Vector3(10, 4, 10):
	set(value):
		size = value
		_apply_size()
@export var chest: Node3D
@export var guards: Array[Node3D] = []
@export var night_only := false ## Молчит днём
@export var start_message: StringName = &"stealth_start"

@export_group("Guards") # Стража зорче обычных врагов
@export var guard_sight := 8.0 ## Дальность зрения, м
@export var guard_crouch_factor := 0.65 ## Доля дальности против присевшего
@export var guard_notice_time := 0.5 ## За сколько замечает
@export var guard_track_time := 3.0 ## Сколько бежит туда, где видел в последний раз
@export var guard_search_time := 4.0 ## Сколько потом ищет: дольше ждать у сундука скучно

var _inside := false
var _failed := false
var _calm := 0.0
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
		elif guard is Enemy:
			guard.vision_component.sight_range = guard_sight
			guard.vision_component.crouch_sight_factor = guard_crouch_factor
			guard.vision_component.notice_time = guard_notice_time
			guard.state_machine.states[GameConstants.STATE_CHASE].lose_track_time = guard_track_time
			guard.state_machine.states[GameConstants.STATE_SEARCH].search_time = guard_search_time
	if chest:
		chest.opened.connect(_on_chest_opened)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or _done:
		return
	var alarmed := guards.any(_is_alarmed)
	_calm = 0.0 if alarmed else _calm + delta
	if _inside and alarmed and not _failed:
		_failed = true
		chest.set_lock(LOCK, "stealth_locked_prompt")
		GameEvents.save_feedback_requested.emit(&"stealth_failed")
		failed.emit()
	elif _failed and _calm >= CALM_TIME:
		_failed = false
		chest.set_lock(LOCK, "")
		if not guards.all(_is_beaten):
			GameEvents.save_feedback_requested.emit(&"stealth_retry")


func _is_beaten(guard: Variant) -> bool:
	return not is_instance_valid(guard) or (guard.has_method("is_dead") and guard.is_dead())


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
