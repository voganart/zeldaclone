extends MemoryMeeting

## Встреча 2, лабиринт стен: под упавшую колонну укатывается светящийся клубок, за стеной смеётся она.
## Игрок прокатился следом — пусто, только клубок рассыпался искрами.
## Преграду (obstacle_roll.tscn) ставит уровень: её середина — на метке Obstacle. Passed — уже за ней, +Z дальше по пути.

const BALL_RADIUS := 0.17
const SOUND_YARN := preload("res://assets/audio/sfx/vabita/yarn_roll.wav")
const SOUND_LAUGH := preload("res://assets/audio/sfx/vabita/vabita_laugh_01.wav")
const SOUND_LAUGH_FAR := preload("res://assets/audio/sfx/vabita/vabita_laugh_02.wav")

@onready var _ball: Node3D = $Ball
@onready var _yarn: MeshInstance3D = $Ball/Model/Yarn


func _ready() -> void:
	super()
	_ball.hide()


func _script() -> void:
	var under: Vector3 = $Obstacle.global_position
	var rest: Vector3 = $BallRest.global_position
	var from: Vector3 = $BallFrom.global_position

	# 1. От самой земли: клубок обгоняет Тико и ныряет под колонну
	_tween.tween_callback(_put_tiko)
	_shot($ShotBall.global_position, $ShotBallEnd.global_position, from.lerp(under, 0.55) + Vector3.UP * 0.8, under + Vector3.UP * 0.75, 1.75)
	_during(0.0, func() -> void:
		_ball.global_position = from
		_ball.show()
		_player.amulet.flash(1.0)
		AudioManager.play_ui_sound(SOUND_YARN, -5.0)
		_roll_ball([from, under, rest], 1.7))
	_during(0.35, _look_at_node.bind(_ball, 0.3))
	_during(0.55, _line.say.bind(NAME_KEY, "vabita_roll", 1.4))

	# 2. Лицо Тико над тёмной щелью: а оттуда смеются
	_shot($ShotTiko.global_position, $ShotTikoEnd.global_position, _tiko_mark.global_position + Vector3.UP * 1.15, _tiko_mark.global_position + Vector3.UP * 1.2, 1.15)
	_during(0.1, func() -> void:
		_player.face.show_emotion(&"wonder", 1.6)
		AudioManager.play_sfx_3d(SOUND_LAUGH, rest, false, 2.0))


func _settle() -> void:
	_look_at_node(null)
	_ball.show()
	_ball.global_position = $BallRest.global_position


func _is_repeated() -> bool:
	return _player.is_on_floor() and ($Passed.global_transform.affine_inverse() * _player.global_position).z > 0.0


## Докатился, а там никого: клубок рассыпается, смех уже далеко, Тико злится
func _praise() -> void:
	var goal: Vector3 = $BallGone.global_position
	_roll_ball([_ball.global_position, goal], 0.7)
	AudioManager.play_sfx_3d(SOUND_LAUGH_FAR, goal, false, -2.0)
	await get_tree().create_timer(0.55).timeout
	$Ball/Burst.restart()
	$Ball/Sparks.emitting = false
	var tween := create_tween().set_parallel()
	tween.tween_method(func(value: float) -> void: _yarn.set_instance_shader_parameter(&"visibility", value), 1.0, 0.0, 0.7)
	tween.tween_property($Ball/Light, ^"light_energy", 0.0, 0.7)
	await get_tree().create_timer(0.45).timeout
	await get_tree().create_timer(_react(&"annoyed") + 0.3).timeout


func _roll_ball(points: Array[Vector3], time: float) -> void:
	var length := 0.0
	for i in points.size() - 1:
		length += points[i].distance_to(points[i + 1])
	var tween := create_tween()
	for i in points.size() - 1:
		var step := points[i + 1] - points[i]
		var axis := Vector3.UP.cross(step).normalized()
		var start := _yarn.global_basis.orthonormalized() if i == 0 else Basis.IDENTITY
		var size := _yarn.global_basis.get_scale()
		tween.tween_method(func(weight: float) -> void:
			_ball.global_position = points[i] + step * weight + Vector3.UP * absf(sin(weight * PI * 2.0)) * 0.06
			_yarn.global_basis = (Basis(axis, step.length() * weight / BALL_RADIUS) * start).scaled(size),
			0.0, 1.0, time * step.length() / length)
