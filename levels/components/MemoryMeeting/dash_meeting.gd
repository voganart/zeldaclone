extends MemoryMeeting

## Встреча 5, обрыв: день катастрофы. Вокруг Тико встаёт голубой контур их дома и рушится, она накидывает ему
## плащ и впервые открывает глаза. Дом рассыпается, её нет, плащ остался.

const DRAPE_TIME := 0.95 ## Ткань ложится на плечи (клип drape)
const MOOD := Color(0.48, 0.54, 0.80) ## Во что темнеет мир: контуры дома от этого светятся
const HOUSE_HEIGHT := 4.6
const SOUND_HOUSE := preload("res://assets/audio/sfx/vabita/house_fall.wav")
const SOUND_CLOAK := preload("res://assets/audio/sfx/movement/dash_01.wav")

var _dashed := false
var _cape_given := false
var _pieces: Dictionary[StringName, MeshInstance3D] = {}
var _fallen: Array[MeshInstance3D] = []

@onready var _mood: ColorRect = $Mood/Tint
@onready var _cloak: Node3D = $Cloak


func _ready() -> void:
	super()
	_stays = false
	_mood.color = Color.WHITE
	$Mood.hide()
	for piece: MeshInstance3D in $House.find_children("*", "MeshInstance3D"):
		piece.material_override = preload("res://levels/components/MemoryMeeting/memory_outline.tres")
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.set_instance_shader_parameter(&"wall_top", global_position.y - 1.0)
		_pieces[piece.name] = piece
	$House.hide()


func _script() -> void:
	var tiko := _tiko_mark.global_position
	var chest := tiko + Vector3.UP * 1.0
	var face: Marker3D = $Vabita/Face
	var eye_l: Node3D = $Vabita/Model/root/Skeleton3D/Eyes/L
	var eye_r: Node3D = $Vabita/Model/root/Skeleton3D/Eyes/R
	var stand: Vector3 = _vabita.global_position
	var front := _player.global_basis.z
	var side := _player.global_basis.x

	# 1. Амулет обжигает: такого ещё не было
	_close_up(func() -> Vector3: return _player.amulet.gem() + Vector3.UP * 0.2, front * 1.8 + side * 0.5 + Vector3.UP * 0.15, front * 1.35 + side * 0.3 + Vector3.UP * 0.12, 1.5)
	_during(0.1, func() -> void:
		_player.amulet.held = 1.0
		_player.amulet.flash(2.0)
		AudioManager.play_ui_sound(SOUND_APPEAR, -3.0)
		_set_mood(MOOD, 1.2))
	_during(0.25, func() -> void: _react(&"startle"))

	# 2. Издали: из земли встаёт дом, целый только миг
	_tween.tween_callback(_put_tiko)
	_tween.tween_callback(func() -> void: _camera.fov = 56.0)
	_shot($ShotHouse.global_position, $ShotHouseEnd.global_position, chest + front * 1.2 + Vector3.UP * 0.9, chest + front * 1.2 + Vector3.UP * 0.6, 2.5)
	_during(0.0, func() -> void:
		$House.show()
		AudioManager.play_ui_sound(SOUND_HOUSE, -3.0)
		_raise_house(1.3))
	_during(1.0, func() -> void:
		_vabita.global_position = $VabitaFrom.global_position
		_turn_vabita(tiko, 0.01)
		_vabita.appear(0.7))
	_during(1.5, _drop.bind([&"RoofR2", &"BeamRidge2"], 0.16))

	# 3. Из-за спины Тико: она бежит к нему, а за ней падает стена
	_tween.tween_callback(func() -> void: _camera.fov = fov)
	_shot($ShotRun.global_position, $ShotRunEnd.global_position, $LookRun.global_position, $LookRunEnd.global_position, 1.35)
	_during(0.0, func() -> void:
		_look_at_node(face, 0.3)
		_vabita.play(&"run")
		_cloak.take())
	_tween.parallel().tween_property(_vabita, "global_position", stand, 1.25).from($VabitaFrom.global_position).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_during(0.1, _drop.bind([&"WallBack6", &"Beam4", &"RoofL2", &"WallBack5"], 0.22))

	# 4. Сбоку: взмах, и плащ на его плечах. Единственный красный во всей памяти
	_shot($ShotCloak.global_position, $ShotCloakEnd.global_position, stand.lerp(tiko, 0.55) + Vector3.UP * 1.0, stand.lerp(tiko, 0.6) + Vector3.UP * 1.02, 2.1)
	_during(0.0, _vabita.play.bind(&"drape", 0.15))
	_during(0.1, _drop.bind([&"WallBack4", &"Shelf", &"WallL3", &"WallR3"], 0.3))
	_during(DRAPE_TIME - 0.22, func() -> void: _cloak.give(_player, 0.3))
	_during(DRAPE_TIME, _give_cape)
	_during(1.25, _line.say.bind(NAME_KEY, "vabita_dash_1", 0.7))

	# 5. Глазами Тико: она впервые открыла свои
	_close_up(func() -> Vector3: return (eye_l.global_position + eye_r.global_position) * 0.5 + Vector3.DOWN * 0.1, front * -1.15 + side * 0.14 + Vector3.UP * 0.14, front * -0.92 + side * 0.09 + Vector3.UP * 0.1, 3.3)
	_during(0.0, func() -> void:
		_player.hide()
		_vabita.play(&"gaze", 0.5))
	_during(0.25, _vabita.open_eyes)
	_during(0.4, _drop.bind([&"Beam3", &"WallBack1", &"WallBack3", &"WallWindow", &"WallBack2", &"WallL2", &"WallR2"], 0.3))
	_during(1.25, _line.say.bind(NAME_KEY, "vabita_dash_2", 1.2))

	# 6. Её больше нет. Он сжимает край плаща
	_shot($ShotAlone.global_position, $ShotAloneEnd.global_position, chest.lerp(stand + Vector3.UP, 0.35) + Vector3.UP * 0.15, chest + Vector3.UP * 0.15, 2.1)
	_during(0.0, func() -> void:
		_player.show()
		_vabita.close_eyes()
		_vabita.vanish(1.1)
		_look_at_node(null, 0.8)
		_melt_house(1.4)
		_set_mood(Color.WHITE, 1.9)
		_player.face.show_emotion(&"sad", 2.6)
		AudioManager.play_ui_sound(SOUND_VANISH, -5.0))
	_during(0.7, func() -> void: _react(&"cape_grip"))


func _settle() -> void:
	_look_at_node(null)
	_player.show()
	_vabita.close_eyes()
	_cloak.hide()
	$House.hide()
	$Mood.hide()


## Плащ раскрылся ещё в ролике: второй раз не разворачиваем, только сохраняем и показываем подсказку
func _grant() -> void:
	if not _cape_given:
		super()
		return
	PlayerData.ability_unlocked.emit(ability)
	SaveManager.save_permanent_event()


func _give_cape() -> void:
	_cape_given = true
	PlayerData.set_ability_unlocked(ability, true)
	_player.air_dash_ability.is_unlocked = true
	_player.cape.unfold()
	AudioManager.play_ui_sound(SOUND_CLOAK, -4.0)
	$CloakBurst.global_position = _player.global_position + Vector3.UP * 1.0
	$CloakBurst.restart()


func _is_repeated() -> bool:
	_dashed = _dashed or _player.air_dash_ability.is_dashing
	return _dashed and _player.is_on_floor() and not _player.is_respawning


## Её уже нет: огонёк улетает без похвалы
func _praise() -> void:
	await get_tree().create_timer(0.4).timeout


func _set_mood(color: Color, time: float) -> void:
	$Mood.show()
	create_tween().tween_property(_mood, "color", color, time).set_trans(Tween.TRANS_SINE)


func _raise_house(time: float) -> void:
	var bottom := global_position.y - 0.3
	create_tween().tween_method(func(height: float) -> void:
		for piece: MeshInstance3D in _pieces.values():
			piece.set_instance_shader_parameter(&"wall_top", bottom + height), 0.0, HOUSE_HEIGHT + 0.8, time)


func _drop(names: Array, pause: float) -> void:
	for i in names.size():
		_drop_piece(_pieces[names[i]], i * pause)


## Стены валятся наружу от подножия, остальное падает на пол и тает
func _drop_piece(piece: MeshInstance3D, delay: float) -> void:
	_fallen.append(piece)
	var random := RandomNumberGenerator.new()
	random.seed = hash(piece.name)
	var start := piece.transform
	var out := Vector3(start.origin.x, 0.0, maxf(start.origin.z, 0.6)).normalized()
	var spin := Basis(Vector3(random.randf_range(-1, 1), 0.3, random.randf_range(-1, 1)).normalized(), random.randf_range(0.5, 1.1))
	var goal := Vector3(start.origin.x, 0.12, start.origin.z) + out * random.randf_range(0.5, 1.1)
	if piece.name.begins_with("Wall"):
		spin = Basis(Vector3.UP.cross(out).normalized(), deg_to_rad(random.randf_range(70, 84)))
		goal = Vector3(start.origin.x, 0.05, start.origin.z) + out * 0.25
	var end := Transform3D(spin * start.basis, goal)
	var time := random.randf_range(0.55, 0.8)
	var tween := create_tween()
	tween.tween_interval(delay)
	# Сначала дрогнул, потом сорвался
	tween.tween_property(piece, "position", start.origin + Vector3(0.04, -0.05, 0.03), 0.12).set_trans(Tween.TRANS_BOUNCE)
	tween.tween_method(func(weight: float) -> void: piece.transform = start.interpolate_with(end, weight), 0.0, 1.0, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		_shake(0.035)
		var dust: GPUParticles3D = $Dust.duplicate()
		add_child(dust)
		dust.global_position = piece.global_position
		dust.restart()
		dust.finished.connect(dust.queue_free))
	tween.tween_method(func(value: float) -> void: piece.set_instance_shader_parameter(&"visibility", value), 1.0, 0.0, 1.1).set_delay(0.25)


func _melt_house(time: float) -> void:
	for piece: MeshInstance3D in _pieces.values():
		if piece not in _fallen:
			create_tween().tween_method(func(value: float) -> void: piece.set_instance_shader_parameter(&"visibility", value), 1.0, 0.0, time)
