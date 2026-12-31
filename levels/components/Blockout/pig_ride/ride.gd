extends Node3D

## Скачка на большой свинке: бежит сама, игрок ведёт влево-вправо и прыгает (docs/design/GUINEA_PIGS.md).
## Всё считается по кривой трассы: _at — метры от старта, _side — вправо от середины, _high — высота над дорогой.
## Начинает chase.gd через begin(). В конце герой слезает и управление возвращается целиком.

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")
const POSE := preload("res://levels/components/Blockout/pig_ride/ride_pose.gd")
const VABO := preload("res://assets/models/interactive/items_Vabo.res")
const FONT := preload("res://assets/_master/heading_font.tres")
const SND_JUMP := preload("res://assets/audio/sfx/movement/jump_01.wav")
const SND_LAND := preload("res://assets/audio/sfx/movement/land_01.wav")
const SND_HIT := preload("res://assets/audio/sfx/combat/punch_hit_prop_01.wav")
const SND_SPLASH := preload("res://assets/audio/sfx/water/splash_01.wav")
const SND_BOOST := preload("res://assets/audio/sfx/movement/dash_01.wav")
const FX_VABO := 4
const FX_DUST := 5
const FX_SPLASH := 13

enum { IDLE, MOUNT, RIDE, DONE }

@export var track: Path3D
@export var items: Node3D
@export var pig: Node3D ## Внутри — Body: сама свинка, увеличенная
@export var hole: Marker3D ## Отсюда выскакивает свинка

@export_group("Бег")
@export var speed_start := 9.0
@export var speed_end := 14.0
@export var gain := 5.0 ## Разгон, м/с²
@export var boost_speed := 5.0 ## Прибавка от морковки
@export var boost_time := 2.0
@export var steer_speed := 8.0
@export var jump_speed := 9.2
@export var gravity := 22.0

@export_group("Ошибка")
@export var stumble_speed := 4.0
@export var safe_time := 1.3 ## После ошибки не споткнётся второй раз
@export var lost_vabo := 3

@export_group("Посадка и камера")
@export var seat := Vector3(0, 0.52, -0.08) ## Где Тико на спине, м
@export var camera_back := 7.0
@export var camera_up := 4.6
@export var camera_fov := 60.0

var state := IDLE
var taken: Array[Node3D] = [] ## Собранные Вабо, последние теряются
var stumbles := 0
var total := 0

var _at := 0.0
var _side := 0.0
var _high := 0.0
var _speed := 0.0
var _slide := 0.0 # Скорость вбок
var _rise := 0.0 # Скорость вверх
var _boost := 0.0
var _safe := 0.0
var _jump_wait := 0.0
var _time := 0.0
var _nose := 0.0 # Наклон свинки носом вниз
var _shake := 0.0
var _next := 0 # Первый ещё не пройденный предмет
var _player: Player
var _camera: Camera3D
var _camera_from: Transform3D
var _camera_time := 0.0
var _pose: SkeletonModifier3D
var _hop := 0.0 # 0 — на земле, 1 — в седле
var _hop_from: Transform3D
var _list: Array[Node3D] = []
var _big := Label.new()
var _count := Label.new()

@onready var _anims: AnimationPlayer = pig.get_node("Body/AnimationPlayer")


func _ready() -> void:
	pig.visible = false
	for item: Node3D in items.get_children():
		var spot: Vector3 = track.locate(item.global_position)
		item.side = spot.x
		item.height = spot.y
		item.at = spot.z
		_list.append(item)
		total += int(item.form == "vabo")
	_list.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.at < b.at)
	var layer := CanvasLayer.new()
	add_child(layer)
	for label: Label in [_big, _count]:
		label.add_theme_font_override("font", FONT)
		label.add_theme_constant_override("outline_size", 16)
		label.add_theme_color_override("font_outline_color", Color("#1c2340"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		layer.add_child(label)
	_count.add_theme_font_size_override("font_size", 52)
	_count.offset_top = 26
	_big.add_theme_font_size_override("font_size", 72)
	_big.offset_top = 130


func say(key: String, time: float) -> void:
	_big.text = tr(key)
	get_tree().create_timer(time, false).timeout.connect(func() -> void:
		if _big.text == tr(key):
			_big.text = "")


func shake(power: float) -> void:
	_shake = maxf(_shake, power)


func shake_offset() -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake * 0.4


## Монстр почти догнал: свинка выскакивает из норы, Тико прыгает ей на спину
func begin(player: Player, camera: Camera3D) -> void:
	state = MOUNT
	_player = player
	_camera = camera
	_take_over()
	pig.visible = true
	pig.global_transform = Transform3D(hole.global_basis, hole.global_position)
	pig.reset_physics_interpolation()
	_play(&"run", 1.8)
	_at = 5.0
	var from := pig.global_position
	var goal: Transform3D = track.frame(_at)
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_method(func(k: float) -> void:
		var spot := from.bezier_interpolate(from + hole.global_basis.z * 5.0, goal.origin - goal.basis.z * 3.0, goal.origin, k)
		pig.global_transform = Transform3D(hole.global_basis.slerp(goal.basis, smoothstep(0.35, 1.0, k)), spot + Vector3.UP * sin(k * PI) * 1.3)
		_player.global_position += _player.global_basis.z * 2.6 * get_physics_process_delta_time(), 0.0, 1.0, 0.6)
	tween.tween_callback(func() -> void:
		_hop_from = _player.global_transform
		AudioManager.play_sfx_3d(SND_JUMP, _hop_from.origin)
		_camera_from = _camera.global_transform
		_camera_time = 0.0
		_speed = 3.0
		_player.set_locomotion_blend(0.0)
		state = RIDE
		say("ride_hint", 5.0))


func _physics_process(delta: float) -> void:
	_shake = move_toward(_shake, 0.0, delta * 1.2)
	if state != RIDE:
		return
	_time += delta
	_camera_time += delta
	_safe -= delta
	_boost -= delta
	_steer(delta)
	_meet(delta)
	_place(delta)
	_move_camera()
	_count.text = tr("ride_score") % taken.size()
	if _at > track.length() + 7.5:
		_finish()


func _steer(delta: float) -> void:
	var left_way: float = track.length() + 8.0 - _at
	var wanted := lerpf(speed_start, speed_end, clampf(_at / track.length(), 0.0, 1.0))
	if _boost > 0.0:
		wanted += boost_speed
	_speed = move_toward(_speed, wanted, gain * (3.0 if _boost > 0.0 else 1.0) * delta)
	_speed = minf(_speed, sqrt(12.0 * maxf(left_way, 0.0)) + 0.4)
	_at += _speed * delta

	var home := left_way < 26.0 # У финиша свинка сама выходит на середину
	var blocked := DebugTools.is_gameplay_input_blocked()
	var stick := 0.0 if blocked else Input.get_axis(GameConstants.INPUT_MOVE_LEFT, GameConstants.INPUT_MOVE_RIGHT)
	if home:
		stick = clampf(-_side * 0.5, -1.0, 1.0)
	_slide = lerpf(_slide, stick * steer_speed, 1.0 - exp(-7.0 * delta))
	var edge := minf(track.road_half[track.section(_at)], track.road_half[track.section(_at + 5.0)]) - 0.8
	_side += _slide * delta
	if absf(_side) > edge:
		_side = move_toward(_side, clampf(_side, -edge, edge), 12.0 * delta)
		_slide *= 0.5

	_jump_wait -= delta
	if not blocked and not home and Input.is_action_just_pressed(GameConstants.INPUT_JUMP):
		_jump_wait = 0.18
	var landed := _high <= 0.0
	if landed and _jump_wait > 0.0:
		_jump_wait = 0.0
		_rise = jump_speed
		AudioManager.play_sfx_3d(SND_JUMP, pig.global_position)
		VfxPool.spawn_effect(FX_DUST, pig.global_position)
	if _rise > 0.0 or not landed:
		_rise -= gravity * delta
		_high += _rise * delta
		if _high <= 0.0:
			_high = 0.0
			_rise = 0.0
			AudioManager.play_sfx_3d(SND_LAND, pig.global_position)
			VfxPool.spawn_effect(FX_DUST, pig.global_position)


## Всё, что рядом по дороге: собрать, разогнаться, споткнуться
func _meet(delta: float) -> void:
	while _next < _list.size() and _list[_next].at < _at - 12.0 and _list[_next].form != "pig":
		_next += 1
	for i in range(_next, _list.size()):
		var item := _list[i]
		if item.at > _at + 70.0:
			if item.form == "pig":
				continue
			break
		item.tick(delta, track, _at, _side)
		if item.spent or item.form == "pig":
			continue
		var along := absf(item.at - _at)
		var across := absf(item.side_now() - _side)
		match item.form:
			"vabo":
				if along < 0.9 and across < 1.15 and absf(item.height - _high - 0.5) < 1.4:
					item.take()
					taken.append(item)
					AudioManager.play_vabo()
					VfxPool.spawn_effect(FX_VABO, item.global_position)
			"carrot":
				if along < 1.2 and across < 1.5:
					item.take()
					_boost = boost_time
					AudioManager.play_sfx_3d(SND_BOOST, pig.global_position)
			_:
				var reach: float = item.size.z * 0.5 + (0.6 if item.form != "ditch" else -0.5)
				var top: float = 0.05 if item.form == "ditch" else item.size.y * 0.8
				if _safe <= 0.0 and along < reach and across < item.size.x * 0.5 + 0.45 and _high < top:
					_stumble(item)


func _stumble(item: Node3D) -> void:
	stumbles += 1
	_safe = safe_time
	_boost = 0.0
	_speed = minf(_speed, stumble_speed)
	_high = maxf(_high, 0.02)
	_rise = 7.0 if item.form == "ditch" else 4.0
	_nose = 0.5
	item.knock(signf(item.side_now() - _side + 0.01))
	shake(0.5)
	_player.sfx_hurt.play_random()
	VfxPool.spawn_effect(FX_DUST, pig.global_position)
	if item.form == "ditch" and track.ground_half[track.section(_at)] > track.road_half[track.section(_at)]:
		AudioManager.play_sfx_3d(SND_SPLASH, pig.global_position)
		VfxPool.spawn_effect(FX_SPLASH, pig.global_position)
	else:
		AudioManager.play_sfx_3d(SND_HIT, pig.global_position)
	for i in mini(lost_vabo, taken.size()):
		taken.pop_back()
		_drop_vabo(i)


# Потерянный Вабо отлетает и гаснет: подобрать нельзя
func _drop_vabo(i: int) -> void:
	var gem := MeshInstance3D.new()
	gem.mesh = VABO
	gem.top_level = true
	add_child(gem)
	var from := pig.global_position + Vector3.UP
	gem.global_position = from
	var way := pig.global_basis * Vector3((i - 1) * 2.2, 0, 5.0)
	var tween := gem.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_method(func(k: float) -> void:
		gem.global_position = from + way * k + Vector3.UP * sin(k * PI) * 2.0
		gem.scale = Vector3.ONE * 1.5 * (1.0 - k * k), 0.0, 1.0, 0.8)
	tween.tween_callback(gem.queue_free)


func _place(delta: float) -> void:
	_nose = lerpf(_nose, clampf(-_rise * 0.035, -0.35, 0.35) if _high > 0.0 else 0.0, 1.0 - exp(-7.0 * delta))
	var spot: Transform3D = track.frame(_at)
	var turn := Basis(Vector3.UP, -_slide * 0.055) * Basis(Vector3.RIGHT, _nose) * Basis(Vector3.BACK, _slide * 0.025)
	pig.global_transform = Transform3D(spot.basis * turn, spot.origin - spot.basis.x * _side + Vector3.UP * _high)
	if _high > 0.0:
		_play(&"run", 0.35)
	elif _speed > 2.0:
		_play(&"run", clampf(_speed / 6.0, 0.8, 2.6))
	else:
		_play(&"walk", 1.0)
	_hop = minf(_hop + delta / 0.45, 1.0)
	_seat_player()


# Герой едет вместе со свинкой; пока запрыгивает — летит дугой к седлу
func _seat_player() -> void:
	var bob := absf(sin(_time * 14.0)) * 0.04 if _high <= 0.0 else 0.0
	var basis_now := pig.global_basis.orthonormalized()
	var saddle := Transform3D(basis_now, pig.global_position + basis_now * (seat + Vector3.UP * bob))
	if _hop < 1.0:
		saddle = _hop_from.interpolate_with(saddle, _hop)
		saddle.origin.y += sin(_hop * PI) * 0.9
	_player.global_transform = saddle
	_player.velocity = Vector3.ZERO
	_pose.weight = smoothstep(0.4, 1.0, _hop)
	_pose.lean = 0.22 + _nose * 0.6 + clampf(_boost, 0.0, 0.3)
	_pose.tilt = -_slide * 0.02


func _move_camera() -> void:
	var here: Transform3D = track.frame(_at)
	var back: Transform3D = track.frame(_at - camera_back)
	var ahead: Transform3D = track.frame(_at + 7.0)
	var place := back.origin if _at > camera_back else here.origin - here.basis.z * camera_back
	place += -here.basis.x * _side * 0.8 + Vector3.UP * (camera_up + _high * 0.35)
	var aim := ahead.origin - here.basis.x * _side * 0.6 + Vector3.UP * (0.2 + _high * 0.2)
	var goal := Transform3D(Basis.looking_at(aim - place), place)
	var part := smoothstep(0.0, 1.5, _camera_time)
	_camera.global_transform = _camera_from.interpolate_with(goal, part)
	_camera.global_position += shake_offset()
	var fov := camera_fov + clampf((_speed - speed_start) * 1.1, -4.0, 14.0)
	_camera.fov = lerpf(_camera.fov, fov, 0.06)


func _finish() -> void:
	state = DONE
	_play(&"idle", 1.0)
	_pay()
	_count.text = ""
	var from := _player.global_transform
	var ground := pig.global_position - pig.global_basis.orthonormalized().x * 1.7
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_interval(0.35)
	tween.tween_method(func(k: float) -> void:
		var flat := Basis(Vector3.UP, atan2(from.basis.z.x, from.basis.z.z))
		_player.global_transform = Transform3D(flat, from.origin.lerp(ground, k) + Vector3.UP * sin(k * PI) * 0.8)
		_pose.weight = 1.0 - smoothstep(0.0, 0.6, k), 0.0, 1.0, 0.45)
	tween.tween_callback(func() -> void:
		_give_back(ground)
		_big.text = tr("ride_result") % [taken.size(), total]
		_wash())
	tween.tween_interval(6.0)
	tween.tween_callback(func() -> void: _big.text = "")


# За каждый Вабо платят один раз, иначе скачку можно гонять ради денег
func _pay() -> void:
	var fresh := 0
	for gem in taken:
		var id := str(gem.get_path())
		if not PlayerData.is_pickup_collected(id):
			PlayerData.mark_pickup_collected(id)
			fresh += 1
	PlayerData.add_vabo(fresh)


func _wash() -> void:
	while is_inside_tree():
		for clip: StringName in [&"wash", &"idle", &"wash_paw", &"groom"]:
			_play(clip, 1.0)
			await get_tree().create_timer(4.2, false).timeout
			if not is_inside_tree():
				return


func _take_over() -> void:
	_player.input_handler.input_enabled = false
	_player.in_cutscene = true
	_player.velocity = Vector3.ZERO
	_player.state_machine.change_state(GameConstants.STATE_MOVE)
	_player.set_locomotion_blend(1.0)
	_set_body(false)
	_pose = POSE.new()
	_player.get_node("character/root/Skeleton3D").add_child(_pose)


func _set_body(on: bool) -> void:
	_player.set_physics_process(on)
	_player.state_machine.set_physics_process(on)
	_player.state_machine.set_process(on)


func _give_back(ground: Vector3) -> void:
	_pose.queue_free()
	_set_body(true)
	_player.last_safe_platform = null
	_player.last_safe_global_position = ground
	_player.state_machine.change_state(GameConstants.STATE_MOVE)
	_player.input_handler.input_enabled = true
	_player.in_cutscene = false
	var level := get_tree().current_scene
	var phantom: PhantomCamera3D = level.phantom_camera
	phantom.set_third_person_rotation(Vector3(deg_to_rad(-22.0), _player.global_rotation.y + PI, 0))
	phantom.get_node("CameraInput").process_mode = Node.PROCESS_MODE_INHERIT
	_fly_to_game(level.get_node("Camera3D"))


func _fly_to_game(game: Camera3D) -> void:
	var from := _camera.global_transform
	var fov := _camera.fov
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_method(func(k: float) -> void:
		_camera.global_transform = from.interpolate_with(game.global_transform, k)
		_camera.fov = lerpf(fov, game.fov, k), 0.0, 1.0, 0.9).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func() -> void:
		game.make_current()
		_player.cached_camera = game
		_camera.queue_free())


func _play(clip: StringName, speed: float) -> void:
	_anims.speed_scale = speed
	if _anims.current_animation != clip:
		_anims.play(clip, 0.15)
