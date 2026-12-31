extends MemoryMeeting

## Урок парения перед Гнездом Ветров: обрыв, который не перепрыгнуть. Вабита раскрывает шаль, хохочет и улетает
## на нижний остров, игрок летит за ней. Умение только на этот уровень: старые карты под него не рассчитаны.
## Edge — край обрыва, Landing — где она ждёт.

const FLIGHT_TIME := 5.4
const LIFT := 2.0 ## Насколько выше прямой линии проходит её дуга, м
const BECKON_EVERY := 4.5
const FAR_SIDE := 20.0 ## Дальше от края — уже нижний остров или дерево
const SKIP_DISTANCE := 45.0 ## Игрок уже далеко на дереве (алтарь, отладка): урок не нужен
const SOUND_CLOAK := preload("res://assets/audio/sfx/movement/dash_02.wav")
const SOUND_LAUGH := preload("res://assets/audio/sfx/vabita/vabita_laugh_01.wav")
const SOUND_LAUGH_FAR := preload("res://assets/audio/sfx/vabita/vabita_laugh_02.wav")

var _beckon := 0.0
var _started := false

@onready var _edge: Marker3D = $Edge
@onready var _landing: Marker3D = $Landing
@onready var _shawl: Node3D = $Vabita/Model/root/Skeleton3D/Shawl


func _ready() -> void:
	super()
	if is_queued_for_deletion():
		return
	_shawl.hide()
	set_physics_process(true)


func _play(player: Player) -> void:
	_started = true
	super(player)


func _script() -> void:
	var tiko := _tiko_mark.global_position
	var chest := tiko + Vector3.UP * 1.0
	var front := _tiko_mark.global_basis.z
	var side := _tiko_mark.global_basis.x
	var edge := _edge.global_position
	var stand: Vector3 = _vabita.global_position
	var face := func() -> Vector3: return _vabita.global_position + Vector3.UP * 1.0

	# 1. Из-за спины Тико: дорога кончилась, дерево далеко внизу и впереди
	_tween.tween_callback(_put_tiko)
	_shot(tiko - front * 3.4 + side * 1.3 + Vector3.UP * 2.3, tiko - front * 2.5 + side * 1.0 + Vector3.UP * 2.5, edge + front * 10.0 - Vector3.UP * 3.0, edge + front * 8.0 - Vector3.UP * 5.5, 2.2)
	_during(0.7, func() -> void: _react(&"startle"))

	# 2. Она уже стоит у самого края
	_shot(chest + side * 2.7 - front * 0.5 + Vector3.UP * 0.35, chest + side * 2.4 - front * 0.1 + Vector3.UP * 0.3, chest.lerp(stand + Vector3.UP, 0.55), chest.lerp(stand + Vector3.UP, 0.62), 3.2)
	_during(0.0, func() -> void:
		_player.amulet.flash(1.6)
		AudioManager.play_ui_sound(SOUND_APPEAR, -4.0)
		_turn_vabita(tiko, 0.01)
		_look_at_node($Vabita/Face, 0.4)
		_vabita.appear(0.7))
	_during(0.9, _line.say.bind(NAME_KEY, "vabita_glide_1", 1.4))
	_during(1.1, _vabita.play.bind(&"nod"))

	# 3. Шаль — парусом, шаг в пустоту
	_shot(edge + side * 4.2 + front * 3.0 + Vector3.UP * 0.9, edge + side * 4.6 + front * 4.2 + Vector3.UP * 1.4, stand + Vector3.UP, stand + Vector3.UP * 1.1, 1.0)
	_during(0.0, _turn_vabita.bind(_landing.global_position, 0.35))
	_during(0.4, func() -> void:
		_vabita.play(&"glide", 0.3)
		_shawl.unfold()
		_shawl.spread = 1.0
		AudioManager.play_ui_sound(SOUND_CLOAK, -5.0))
	_tween.tween_callback(_fly_away)
	_close_up(face, side * 3.4 + front * 2.4 + Vector3.UP * 0.5, side * 4.0 + front * 0.6 + Vector3.UP * 1.3, 2.5)
	_during(0.25, func() -> void: AudioManager.play_ui_sound(SOUND_LAUGH, 0.0))

	# 4. Из-за плеча Тико: она уже маленькая, садится внизу и машет
	_tween.tween_method(func(weight: float) -> void:
		var from := (tiko - front * 2.2 - side * 0.9 + Vector3.UP * 2.0).lerp(tiko - front * 1.7 - side * 0.8 + Vector3.UP * 2.05, weight)
		_camera.look_at_from_position(from, _vabita.global_position.lerp(chest + front * 6.0, 0.25)),
		0.0, 1.0, FLIGHT_TIME - 2.5 + 1.2).set_trans(Tween.TRANS_SINE)
	_during(1.2, _line.say.bind(NAME_KEY, "vabita_glide_2", 1.6))
	_during(FLIGHT_TIME - 2.5 + 0.1, func() -> void: _react(&"cape_grip"))


func _fly_away() -> void:
	var from := _vabita.global_position
	var to := _landing.global_position
	var tween := create_tween()
	tween.tween_method(func(weight: float) -> void:
		if _waiting: # Ролик пропустили: она уже внизу
			return
		_vabita.global_position = from.lerp(to, weight) + Vector3.UP * LIFT * sin(PI * pow(weight, 0.6)),
		0.0, 1.0, FLIGHT_TIME)
	tween.tween_callback(func() -> void:
		if not _waiting:
			_touch_down())


func _touch_down() -> void:
	_fold_shawl()
	_vabita.play(&"beckon", 0.3)
	_turn_vabita(_player.global_position, 0.5)


func _fold_shawl() -> void:
	create_tween().tween_property(_shawl, "spread", 0.0, 0.3)
	_fade_shawl(0.5)


func _fade_shawl(time: float) -> void:
	var cloth := _shawl.get_child(0) as MeshInstance3D
	var tween := create_tween()
	tween.tween_method(func(value: float) -> void: cloth.set_instance_shader_parameter(&"visibility", value), 1.0, 0.0, time)
	tween.tween_callback(_shawl.hide)


func _settle() -> void:
	_look_at_node(null)
	if _shawl.visible and _shawl.spread > 0.0:
		_shawl.spread = 0.0
		_shawl.hide()
	_vabita.global_position = _landing.global_position
	_turn_vabita(_player.global_position, 0.01)
	_vabita.play(&"beckon")


## Умение одолжено уровнем: на старые карты не уходит
func _grant() -> void:
	_lend()
	PlayerData.ability_unlocked.emit(ability)
	SaveManager.save_permanent_event()


func _physics_process(delta: float) -> void:
	if not _started:
		_skip_if_far()
		return
	super(delta)
	if not _waiting:
		return
	_beckon += delta
	if _beckon > BECKON_EVERY:
		_beckon = 0.0
		_turn_vabita(_player.global_position, 0.3)
		_vabita.play(&"beckon")


## Возродился у алтаря или пришёл через панель отладки: без парения оттуда не выбраться
func _skip_if_far() -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if player and player.is_on_floor() and player.global_position.distance_to(_edge.global_position) > SKIP_DISTANCE:
		set_physics_process(false)
		_player = player
		_lend()
		_remove()


func _lend() -> void:
	PlayerData.lend_ability(ability)
	_player.glide_ability.is_unlocked = true
	_player.cape.visible = true


## Долетел: стоит на том берегу
func _is_repeated() -> bool:
	return _player.is_on_floor() and not _player.is_respawning and _player.global_position.distance_to(_edge.global_position) > FAR_SIDE


## Сорвался — вернётся на островок, она ждёт сколько нужно
func _place_to_leave() -> Vector3:
	return _player.global_position


func _praise() -> void:
	_turn_vabita(_player.global_position, 0.3)
	AudioManager.play_sfx_3d(SOUND_LAUGH_FAR, _vabita.global_position, false, 2.0)
	_react_soon(&"joy")
	_line.say(NAME_KEY, praise_key, 1.6)
	await get_tree().create_timer(_vabita.play(&"clap") + 0.8).timeout
