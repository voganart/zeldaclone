extends MemoryMeeting

## Первая встреча, завал из ящиков: Вабита учит Тико бить.
## Амулет вспыхивает → она стоит у ящиков → кулак → удар сквозь ящик. Ящик цел: ломать его будет игрок.

@export var crates: Array[Node3D] ## Разбит любой из них — урок усвоен

const CHEER_WAIT := 1.5 ## Столько ждём, пока Тико закончит удар и сможет обрадоваться
const SOUND_HIT := preload("res://assets/audio/sfx/combat/punch_whoosh_02.wav")

var _broken := false
var _place: Vector3 # Где Вабита стоит после показа


func _ready() -> void:
	super()
	if is_queued_for_deletion():
		return
	for crate in crates:
		crate.tree_exiting.connect(func() -> void: _broken = true)


func _script() -> void:
	var crate: Vector3 = $Crate.global_position
	var meet: Vector3 = _vabita.global_position
	_place = meet
	var face: Vector3 = $Vabita/Face.global_position
	var front := _player.global_basis.z

	# 1. Крупно Тико: на груди сам собой загорелся Амулет
	var side := _player.global_basis.x
	_close_up(_player.amulet.gem, front * 1.7 + side * 0.45 + Vector3.UP * 0.1, front * 1.05 + side * 0.25 + Vector3.UP * 0.05, 2.0)
	_during(0.35, _look_at_node.bind(_player.amulet.get_node("Halo")))
	_during(0.2, func() -> void:
		_player.face.show_emotion(&"wonder", 1.6)
		_player.amulet.held = 1.0
		_player.amulet.flash(1.5)
		AudioManager.play_ui_sound(SOUND_APPEAR, -4.0))

	# 2. Из-за плеча: у ящиков собирается свет, и это она
	_tween.tween_callback(_put_tiko)
	_tween.tween_callback(_look_at_node.bind($Vabita/Face, 0.6))
	var between := face.lerp(_tiko_mark.global_position + Vector3.UP, 0.3)
	_shot($ShotMeet.global_position, $ShotMeetEnd.global_position, between, between.lerp(face, 0.5), 3.0)
	_during(0.3, _vabita.appear.bind(1.3))
	_during(0.55, _player.react.bind(&"startle"))
	_during(0.3, func() -> void: _player.amulet.held = 0.5)
	_during(1.2, _line.say.bind(NAME_KEY, "vabita_punch_1", 0.9))
	_during(1.4, _vabita.play.bind(&"beckon"))

	# 3. Ближе: кулак и задор
	_shot($ShotFist.global_position, $ShotFistEnd.global_position, face + Vector3.DOWN * 0.15, face + Vector3.DOWN * 0.12, 2.4)
	_during(0.0, _vabita.play.bind(&"show_fist"))
	_during(0.1, _line.say.bind(NAME_KEY, "vabita_punch_2", 1.2))

	# 4. Тико решился: кивает ей в ответ
	var tiko := _tiko_mark.global_transform
	_shot(tiko * Vector3(0.6, 1.2, 2.1), tiko * Vector3(0.55, 1.2, 1.9), tiko * Vector3(0.0, 1.05, 0.0), tiko * Vector3(0.0, 1.05, 0.0), 1.3)
	_during(0.25, _player.react.bind(&"nod"))

	# 5. Сбоку: кулак проходит сквозь ящик — она только память
	_shot($ShotPunch.global_position, $ShotPunchEnd.global_position, meet.lerp(crate, 0.35) + Vector3.UP * 0.75, meet.lerp(crate, 0.45) + Vector3.UP * 0.7, 2.2)
	_during(0.0, _turn_vabita.bind(crate, 0.3))
	_tween.parallel().tween_property(_vabita, "global_position", meet.lerp(Vector3(crate.x, meet.y, crate.z), 0.17), 0.45).set_trans(Tween.TRANS_SINE)
	_during(0.4, _vabita.play.bind(&"punch"))
	_during(0.4 + Vabita.HIT_TIME, func() -> void:
		AudioManager.play_sfx_3d(SOUND_HIT, crate, false, -4.0)
		_player.amulet.flash(1.0))
	_tween.parallel().tween_property(_vabita, "global_position", meet, 0.5).set_delay(1.6).set_trans(Tween.TRANS_SINE)
	_during(1.6, _turn_vabita.bind(_tiko_mark.global_position, 0.5))


func _settle() -> void:
	_vabita.global_position = _place
	_turn_vabita(_tiko_mark.global_position, 0.01)


func _is_repeated() -> bool:
	return _broken


func _farewell(repeated: bool) -> void:
	if repeated:
		_cheer()
	super(repeated)


## Ящик разлетелся — радость, как только удар закончен
func _cheer() -> void:
	var until := Time.get_ticks_msec() + CHEER_WAIT * 1000.0
	while Time.get_ticks_msec() < until and is_instance_valid(_player):
		if _player.react(&"joy") > 0.0:
			return
		await get_tree().physics_frame
