class_name LevelExit
extends Area3D

## Конец уровня: сообщение, сохранение и переход дальше (или возврат в меню).

@export var persistent_id: StringName = &"level_01_complete"
@export var message_key: StringName ## Пусто — общая строка, у последнего уровня своя
@export var delay_before_menu: float = 3.0
@export_file("*.tscn") var next_level_path: String = "" ## Пусто — возврат в главное меню
@export var gate: Node3D ## Врата, в которые входит игрок (необязательно)

var _triggered := false


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if _triggered or not body.is_in_group("player"):
		return
	_triggered = true
	if gate:
		# Игрок уходит в сияние врат, дальше управлять некем
		gate.play_enter(body)
		body.velocity = Vector3.ZERO
		body.visible = false
		body.process_mode = Node.PROCESS_MODE_DISABLED
	if not persistent_id.is_empty():
		PlayerData.complete_persistent_id(persistent_id)
	if message_key.is_empty():
		var last: Dictionary = PlayerData.LEVELS.LEVELS[-1]
		message_key = &"level_last_complete" if PlayerData.current_level_path == last["path"] else &"level_complete"
	var prize := PlayerData.finish_level()
	SaveManager.save_permanent_event()
	GameEvents.save_feedback_requested.emit(StringName(tr("level_prize") % prize) if prize > 0 and PlayerData.echo_rank > 0 else message_key)
	await get_tree().create_timer(delay_before_menu).timeout
	if not next_level_path.is_empty():
		SceneManager.enter_level(next_level_path)
		return
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	SceneManager.open_main_menu()
