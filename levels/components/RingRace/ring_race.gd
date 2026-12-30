extends Node3D

## Гонка колец: герой входит в круг, отсчёт, потом кольца по порядку до конца времени.
## Сорвался или не успел — мягкий возврат к кругу без потери сердец. Дошёл — поднимается мост.
## Кольца — дети узла Rings, порядок в дереве и есть порядок гонки.

signal finished(time: float)

enum State { IDLE, COUNTDOWN, RUN, RETURN }

const TICK := preload("res://assets/audio/sfx/ui/ui_focus.wav")
const GO := preload("res://assets/audio/sfx/ui/ui_start.wav")
const PASSED := preload("res://assets/audio/sfx/SFX_Item_Pickup_Vabo.wav")
const DONE := preload("res://assets/audio/sfx/SFX_Item_Pickup_Heart.wav")
const COLOR_NEXT := Color(1.0, 0.78, 0.25)
const COLOR_LATER := Color(0.35, 0.8, 1.0, 0.35)

@export var race_id := "ring_race"
@export var time_limit := 60.0
@export var marks: Array[float] = [45.0, 36.0, 28.0] ## За каждую отметку один раз дают Вабо
@export var mark_vabo := 15
@export var fall_depth := 5.0 ## Настолько ниже последней опоры — сорвался
@export var floor_depth := 1.2 ## Ниже старта на столько — тоже: под трассой может быть вода
@export var countdown_step := 0.7
@export var bridge: Node3D ## Появляется после первой победы
@export var bridge_depth := 8.0

var _state := State.IDLE
var _next := 0
var _time := 0.0
var _player: Player
var _rings: Array[Area3D] = []
var _bridge_rest: Array[Vector3] = []

@onready var _start: Area3D = $Start
@onready var _spawn: Marker3D = $Spawn
@onready var _clock: Label = $Screen/Clock
@onready var _big: Label = $Screen/Big


func _ready() -> void:
	_clock.visible = false
	_big.visible = false
	_start.body_entered.connect(_on_start_entered)
	for child in $Rings.get_children():
		var ring := child as Area3D
		var mesh: MeshInstance3D = ring.get_node("Mesh")
		mesh.material_override = mesh.material_override.duplicate()
		ring.body_entered.connect(_on_ring_entered.bind(_rings.size()))
		_rings.append(ring)
	if bridge:
		for step: Node3D in bridge.get_children():
			_bridge_rest.append(step.position)
			if not PlayerData.is_persistent_id_complete(StringName(race_id)):
				_set_step(step, false)
	_show_rings()


func _physics_process(delta: float) -> void:
	if _state != State.RUN:
		return
	if _next == _rings.size():
		if _player.is_on_floor():
			_finish()
			return
	else:
		_time += delta
	_clock.text = "%.1f   %d/%d" % [maxf(time_limit - _time, 0.0), _next, _rings.size()]
	var lowest := maxf(_player.last_safe_global_position.y - fall_depth, global_position.y - floor_depth)
	if _player.is_respawning or _player.global_position.y < lowest:
		_fail("ring_race_fall")
	elif _time >= time_limit:
		_fail("ring_race_time_up")


func _on_start_entered(body: Node3D) -> void:
	if _state == State.IDLE and body is Player:
		_player = body
		_count_down()


func _count_down() -> void:
	_state = State.COUNTDOWN
	_next = 0
	_time = 0.0
	_show_rings()
	_player.input_handler.input_enabled = false
	for number in [3, 2, 1]:
		_say(str(number), countdown_step)
		AudioManager.play_sfx_3d(TICK, _player.global_position, false)
		await get_tree().create_timer(countdown_step, false).timeout
		if not is_inside_tree():
			return
	_player.input_handler.input_enabled = true
	_say(tr("ring_race_go"), 0.7)
	AudioManager.play_sfx_3d(GO, _player.global_position, false)
	_clock.visible = true
	_state = State.RUN


func _on_ring_entered(body: Node3D, index: int) -> void:
	if _state != State.RUN or index != _next or body != _player:
		return
	_next += 1
	_player.air_dash_ability.dash_used_in_air = false # Кольцо возвращает рывок
	_player.air_dash_ability.cooldown_timer = 0.0
	AudioManager.play_sfx_3d(PASSED, _rings[index].global_position, false)
	VfxPool.spawn_effect(7, _rings[index].global_position)
	_show_rings()


func _fail(text_key: String) -> void:
	_state = State.RETURN
	_clock.visible = false
	_say(tr(text_key), 1.4)
	if not _player.is_respawning:
		await _player.return_to(_spawn.global_position)
	while is_inside_tree() and _player.is_respawning:
		await get_tree().physics_frame
	if not is_inside_tree():
		return
	_next = 0
	_show_rings()
	_state = State.IDLE


func _finish() -> void:
	_state = State.IDLE
	_clock.visible = false
	var best: float = PlayerData.trial_times.get(race_id, INF)
	PlayerData.trial_times[race_id] = minf(best, _time)
	var earned := 0
	for i in marks.size():
		if _time <= marks[i]:
			earned += 1
			var mark := StringName("%s_mark_%d" % [race_id, i])
			if not PlayerData.is_persistent_id_complete(mark):
				PlayerData.add_vabo(mark_vabo)
				SaveManager.complete_persistent_id(mark)
	_say(tr("ring_race_result") % [_time, earned, marks.size()], 3.5)
	AudioManager.play_sfx_3d(DONE, _player.global_position, false)
	if SaveManager.complete_persistent_id(StringName(race_id)):
		_raise_bridge()
	finished.emit(_time)


# Следующее кольцо горит золотом, дальние — бледные, пройденные гаснут
func _show_rings() -> void:
	for i in _rings.size():
		var mesh: MeshInstance3D = _rings[i].get_node("Mesh")
		mesh.visible = i >= _next
		var color := COLOR_NEXT if i == _next else COLOR_LATER
		mesh.material_override.albedo_color = color
		mesh.scale = Vector3.ONE * (1.0 if i == _next else 0.85)


func _raise_bridge() -> void:
	if not bridge:
		return
	for i in bridge.get_child_count():
		var step := bridge.get_child(i) as Node3D
		step.position = _bridge_rest[i] + Vector3.DOWN * bridge_depth
		_set_step(step, true)
		var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(step, "position", _bridge_rest[i], 0.6).set_delay(i * 0.12)


func _set_step(step: Node3D, on: bool) -> void:
	step.visible = on
	step.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _say(text: String, seconds: float) -> void:
	_big.text = text
	_big.visible = true
	await get_tree().create_timer(seconds, false).timeout
	if is_inside_tree() and _big.text == text:
		_big.visible = false
