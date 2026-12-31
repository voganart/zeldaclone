class_name LevelExit
extends Area3D

## Конец уровня: сообщение, сохранение и переход дальше (или возврат в меню).

@export var persistent_id: StringName = &"level_01_complete"
@export var message_key: StringName ## Пусто — общая строка, у последнего уровня своя
@export var delay_before_menu: float = 3.0
@export_file("*.tscn") var next_level_path: String = "" ## Пусто — возврат в главное меню
@export var gate: Node3D ## Врата, в которые входит игрок. Пусто — поставит сам, спящими

@export_group("Own Gate") # Врата, которые выход ставит сам
@export var source: Node ## Кто открывает: босс, загадка. Пусто — проснутся, когда игрок подойдёт
@export var event := &"solved" ## Сигнал source
@export var gate_scale := 0.55
@export var wake_distance := 12.0
@export var forgotten: StringName ## Умение с этого уровня: без него врата один раз напомнят и не пустят
@export var forgotten_key: StringName

const GATE := preload("res://entities/interactive/LevelGate/LevelGate.tscn")
const SHINE_TIME := 1.4 ## Врата открываются, входить рано
const DONE: Array[StringName] = [&"is_cleared", &"is_beaten"]

var _reminded := false

var _triggered := false


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	set_physics_process(false)
	if not gate:
		_place_gate()


func _place_gate() -> void:
	gate = GATE.instantiate()
	gate.scale = Vector3.ONE * gate_scale
	add_child(gate)
	gate.shards.visible = false
	var door := BoxShape3D.new()
	door.size = Vector3(2.0, 2.4, 0.5)
	$CollisionShape3D.shape = door
	$CollisionShape3D.position = Vector3(0, 1.6, 0)
	set_deferred(&"monitoring", false)
	if source:
		source.connect(event, _wake, CONNECT_ONE_SHOT)
		await get_tree().process_frame
		if DONE.any(func(key: StringName) -> bool: return source.get(key) == true):
			_wake()
	else:
		set_physics_process(true)


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D
	if player and player.global_position.distance_to(global_position) < wake_distance:
		_wake()


func _wake() -> void:
	if gate.is_open:
		return
	set_physics_process(false)
	gate.open()
	GameEvents.save_feedback_requested.emit(&"level_gate_awake")
	await get_tree().create_timer(SHINE_TIME, false).timeout
	monitoring = true


func _on_body_entered(body: Node3D) -> void:
	if _triggered or not body.is_in_group("player"):
		return
	if not _reminded and not forgotten.is_empty() and not PlayerData.is_ability_unlocked(forgotten):
		_reminded = true
		GameEvents.save_feedback_requested.emit(forgotten_key)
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
