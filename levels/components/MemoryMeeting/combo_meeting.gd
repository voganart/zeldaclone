extends MemoryMeeting

## Встреча 4, развалины кухни: она месит тесто и говорит с кем-то маленьким у стола. Тико в кадре нет,
## пока она говорит. Игрок повторяет серию из трёх ударов. Стол, табурет и очаг стоят в доме: VabitaHouse, узел Kitchen.

const PRESSES: Array[float] = [0.35, 1.05, 2.0] ## Когда ладони в тесте: раз, два и третий, от сердца (клип knead)
const SOUND_PRESS := preload("res://assets/audio/sfx/vabita/dough_press.wav")
const SOUND_HEART := preload("res://assets/audio/sfx/vabita/dough_heart.wav")
const FINISHER := 2 ## Номер третьего удара в состоянии атаки

@export var door: Node3D ## Ком теста в проходе (DoughDoor): приём засчитан, когда он лопнул

var _kneading := false
var _clock := 0.0
var _seen := 0.0 # Насколько проступили тесто и маленький

@onready var _ghosts: Array[Node] = $Memory.find_children("*", "MeshInstance3D")
@onready var _dough: Node3D = $Memory/Ghosts/Dough


func _ready() -> void:
	super()
	_show_ghosts(0.0, 0.0)
	set_process(false)


func _script() -> void:
	var face: Vector3 = $Vabita/Face.global_position
	var table: Vector3 = $Table.global_position
	var little: Vector3 = $Memory/LittleFace.global_position

	# 1. Над пустым столом проступает она, и кто-то ростом со стол
	_tween.tween_callback(func() -> void:
		_put_tiko()
		_player.visible = false)
	_shot($ShotDoor.global_position, $ShotDoorEnd.global_position, table + Vector3.UP * 0.85, table + Vector3.UP * 0.8, 2.0)
	_during(0.0, func() -> void:
		AudioManager.play_ui_sound(SOUND_APPEAR, -4.0)
		_player.amulet.flash(1.4)
		_vabita.appear(1.0)
		_show_ghosts(1.0, 1.1)
		_knead())
	_during(0.2, _line.say.bind(NAME_KEY, "vabita_combo", 1.8))

	# 2. Ближе: третий от сердца. Маленький не сводит с неё глаз
	_shot($ShotFace.global_position, $ShotFaceEnd.global_position, face.lerp(little, 0.42) + Vector3.DOWN * 0.08, face.lerp(little, 0.38) + Vector3.DOWN * 0.1, 2.4)

	# 3. Тесто поднялось и заперло выход: вот на чём учиться
	if door:
		var center := door.global_position + Vector3.UP * 1.3
		var from := center + (table - door.global_position).slide(Vector3.UP).normalized() * 4.6 + Vector3.UP * 0.7
		_shot(from, from.lerp(center, 0.12), center, center, 1.5)
		_during(0.2, func() -> void: AudioManager.play_sfx_3d(SOUND_PRESS, center, false, 2.0))


func _settle() -> void:
	_player.visible = true
	if door and hint:
		hint.global_position = door.global_position + (global_position - door.global_position).slide(Vector3.UP).normalized() * 1.3 + Vector3.UP * 0.6
	_look_at_node(null)
	_show_ghosts(1.0, 0.0)
	if not _kneading:
		_knead()


func _is_repeated() -> bool:
	if door:
		return not is_instance_valid(door) or door.is_burst()
	return _player.is_attacking and _player.state_machine.current_state.get(&"step") == FINISHER


## Она так и не заметила Тико: хлопает маленькому, тесто удалось
func _praise() -> void:
	await get_tree().create_timer(0.3).timeout
	_kneading = false
	set_process(false)
	AudioManager.play_sfx_3d(SOUND_HEART, _dough.global_position, false, 0.0)
	var tween := create_tween()
	tween.tween_property(_dough, "scale", Vector3(0.92, 1.45, 0.92), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_dough, "scale", Vector3(1.0, 1.25, 1.0), 0.4).set_trans(Tween.TRANS_SINE)
	_turn_vabita($Memory/LittleFace.global_position, 0.4)
	_react_soon(&"joy")
	await get_tree().create_timer(_vabita.play(&"clap") + 0.3).timeout
	_show_ghosts(0.0, 1.6)


func _farewell(repeated: bool) -> void:
	if not repeated:
		_show_ghosts(0.0, 1.6)
	super(repeated)


func _knead() -> void:
	_kneading = true
	_clock = 0.0
	_vabita.play(&"knead", 0.0)
	set_process(true)


## Тесто проминается под ладонями
func _process(delta: float) -> void:
	var length := 3.0
	for i in PRESSES.size():
		if _clock < PRESSES[i] and _clock + delta >= PRESSES[i]:
			AudioManager.play_sfx_3d(SOUND_HEART if i == 2 else SOUND_PRESS, _dough.global_position, i != 2, 0.0)
	_clock = fmod(_clock + delta, length)
	var squash := 0.0
	for i in PRESSES.size():
		var since := _clock - PRESSES[i]
		if since > -0.08:
			squash = maxf(squash, (0.42 if i == 2 else 0.24) * smoothstep(-0.08, 0.0, since) * exp(-maxf(since, 0.0) * 3.2))
	_dough.scale = Vector3(1.0 + squash * 0.55, 1.0 - squash, 1.0 + squash * 0.55)


func _show_ghosts(value: float, time: float) -> void:
	var tween := create_tween()
	tween.tween_method(func(now: float) -> void:
		_seen = now
		for ghost: MeshInstance3D in _ghosts:
			ghost.set_instance_shader_parameter(&"visibility", now), _seen, value, maxf(time, 0.01))
