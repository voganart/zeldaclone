extends Node3D

## Погоня: коридор вдоль -Z, сзади огромный монстр, Тико бежит ногами (docs/design/GUINEA_PIGS.md).
## Камера сбоку: видно и монстра, и завалы впереди. Догнал — возврат к началу отрезка, без потери сердец.
## У конца монстр почти хватает, и дальше ведёт ride.gd.

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")
const SND_STEP := preload("res://assets/audio/sfx/combat/slam_impact_01.wav")
const SND_BITE := preload("res://assets/audio/sfx/water/chomp_01.wav")
const SND_BREAK := preload("res://assets/audio/sfx/crate/crate_break_01.wav")
const SKIN := Color("#7f6bf0")
const BITE := 1.7 ## Ближе этого — поймал
const STEP_TIME := 0.42

@export var ride: Node3D
@export var rubble: Node3D ## Завалы: монстр сносит их, пробегая
@export var length := 104.0 ## Здесь выскакивает свинка
@export var restarts := PackedFloat32Array([0.0, 31.0, 68.0]) ## Начала отрезков, м от старта
@export var start_gap := 12.0
@export var slow_speed := 3.5 ## Монстр рядом: даёт шанс
@export var fast_speed := 5.4 ## Отстал: нагоняет
@export var camera_place := Vector3(10.0, 9.5, -1.2) ## От героя: вбок, вверх, вперёд

var _state := 0 # 0 ждёт, 1 гонится, 2 поймал, 3 передал свинке
var _at := 0.0 # Морда монстра, м от старта
var _wait := 4.0
var _time := 0.0
var _step := 0.0
var _player: Player
var _camera: Camera3D
var _monster: Node3D
var _jaw: Node3D
var _homes: Dictionary[Node3D, Transform3D] = {}


func _ready() -> void:
	_at = -start_gap
	_build_monster()
	_place_monster()
	for block: Node3D in rubble.get_children():
		_homes[block] = block.transform


func _physics_process(delta: float) -> void:
	if not _player:
		_player = get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
		if not _player or not get_tree().current_scene.is_node_ready():
			_player = null
			return
		_take_camera()
	_time += delta
	var run := _run_of(_player)
	match _state:
		0:
			_wait -= delta
			if run > 2.0 or _wait <= 0.0:
				_state = 1
				ride.say("chase_run", 3.0)
				GameEvents.camera_shake_requested.emit(0.5, 0.3)
		1:
			_chase(run, delta)
	_place_monster()
	if _state != 3:
		_move_camera(delta)


func _chase(run: float, delta: float) -> void:
	if _player.is_respawning: # Упал в яму: монстр отстаёт, а не ждёт у края
		_at = minf(_at, _run_of(_player) - 8.0)
		return
	var gap := run - _at
	var speed := lerpf(slow_speed, fast_speed, clampf(inverse_lerp(3.5, 8.0, gap), 0.0, 1.0))
	if run > length - 18.0: # Последние метры: почти догнал
		speed = maxf(speed, 5.0) if gap > 3.2 else slow_speed
	_at += speed * delta
	_step -= delta
	if _step <= 0.0:
		_step = STEP_TIME
		ride.shake(clampf(0.3 - gap * 0.02, 0.05, 0.25))
		AudioManager.play_sfx_3d(SND_STEP, _monster.global_position, true, -8.0)
	for block in _homes:
		if block.transform == _homes[block] and -to_local(block.global_position).z < _at + 0.5:
			_smash(block)
	if run >= length and _player.is_on_floor():
		_state = 3
		_at = minf(_at, run - 2.6)
		_bite()
		ride.begin(_player, _camera)
	elif gap < BITE:
		_catch(run)


func _catch(run: float) -> void:
	_state = 2
	_bite()
	ride.shake(0.6)
	ride.say("chase_caught", 2.0)
	var back := 0.0
	for start in restarts:
		if start <= run:
			back = start
	_player.velocity = Vector3.ZERO
	_player.return_to(to_global(Vector3(0, 0.15, -back)))
	while is_inside_tree() and _player.is_respawning and absf(_run_of(_player) - back) > 0.6:
		await get_tree().physics_frame
	if not is_inside_tree():
		return
	_at = back - start_gap
	for block in _homes:
		if -to_local(block.global_position).z > _at - 2.0 or -_homes[block].origin.z > _at:
			block.transform = _homes[block]
			block.reset_physics_interpolation()
	_place_monster()
	_monster.reset_physics_interpolation()
	while is_inside_tree() and _player.is_respawning:
		await get_tree().physics_frame
	_state = 1


func _run_of(body: Node3D) -> float:
	return -to_local(body.global_position).z


func _take_camera() -> void:
	var game := get_viewport().get_camera_3d()
	_camera = Camera3D.new()
	_camera.cull_mask = game.cull_mask
	_camera.fov = 50.0
	add_child(_camera)
	_move_camera(100.0)
	_camera.make_current()
	_camera.reset_physics_interpolation()
	get_tree().current_scene.phantom_camera.get_node("CameraInput").process_mode = Node.PROCESS_MODE_DISABLED


# Смотрит точно поперёк коридора: «вправо» на стике — вперёд по коридору
func _move_camera(delta: float) -> void:
	_player.cached_camera = _camera
	_player.steer_yaw = 0.0
	var run := clampf(_run_of(_player), 0.0, length)
	var goal := camera_place + Vector3(0, 0, -run)
	var part := 1.0 - exp(-7.0 * delta)
	_camera.position = _camera.position.lerp(goal, part)
	var look := Vector3(-0.6, 0.8, _camera.position.z)
	_camera.look_at(to_global(look))
	_camera.position += ride.shake_offset()


func _place_monster() -> void:
	var hop := absf(sin(_time * PI / STEP_TIME)) if _state in [1, 3] else 0.1 + 0.1 * sin(_time * 3.0)
	_monster.position = Vector3(sin(_time * 3.7) * 0.25, hop * 0.5, -_at + 2.8)
	_monster.rotation.z = sin(_time * PI / STEP_TIME) * 0.05
	if _state < 2:
		_jaw.rotation.x = 0.25 + 0.2 * sin(_time * 9.0)


func _bite() -> void:
	AudioManager.play_sfx_3d(SND_BITE, _monster.global_position)
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(_jaw, "rotation:x", 0.7, 0.12)
	tween.tween_property(_jaw, "rotation:x", -0.1, 0.08)
	tween.tween_property(_jaw, "rotation:x", 0.3, 0.5)


func _smash(block: Node3D) -> void:
	AudioManager.play_sfx_3d(SND_BREAK, block.global_position, true, -4.0)
	var away := randf_range(-1.0, 1.0)
	block.position.y += 0.01 # Уже не дома: второй раз не сносит
	var tween := block.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel()
	tween.tween_property(block, "position", block.position + Vector3(away * 2.0, 3.5, -1.5), 0.3).set_ease(Tween.EASE_OUT)
	tween.tween_property(block, "rotation", Vector3(1.5, 0.5, away * 2.0), 0.6)
	tween.tween_property(block, "scale", Vector3.ONE * 0.01, 0.35).set_delay(0.25)


# Шар во весь коридор: разные глаза, пасть, рожки, короткие лапы. Перед — -Z
func _build_monster() -> void:
	_monster = Node3D.new()
	add_child(_monster)
	var skin := LOOK.paint(SKIN)
	var white := LOOK.paint(Color.WHITE, 0.15)
	var dark := LOOK.paint(Color("#3a1f4a"))
	var black := LOOK.paint(Color("#18182a"))
	_ball(3.1, Vector3(0, 3.4, 0), skin).scale = Vector3(1.1, 1.0, 0.95)
	_ball(2.2, Vector3(0, 2.3, -1.15), dark).scale = Vector3(1.1, 0.75, 0.9)
	_jaw = Node3D.new()
	_monster.add_child(_jaw)
	_jaw.position = Vector3(0, 1.7, 0.2)
	LOOK.box(_jaw, Vector3(4.6, 0.7, 3.2), Vector3(0, -0.6, -1.7), skin)
	for i in 5:
		_tooth(_jaw, Vector3(-1.8 + i * 0.9, 0.1, -3.05), 0.7, white, 0.0)
		_tooth(_monster, Vector3(-1.8 + i * 0.9, 3.45, -2.75 + absf(i - 2.0) * 0.18), 0.8, white, PI)
	for x: float in [-1.0, 1.0]:
		var wide := 0.95 if x > 0.0 else 0.7
		var spot := Vector3(x * 1.15, 5.2, -2.0)
		_ball(wide, spot, white)
		_ball(wide * 0.42, spot + Vector3(-x * 0.15, 0.05, -wide * 0.75), black)
		_tooth(_monster, Vector3(x * 1.6, 6.7, 0.0), 1.6, white, -x * 0.4)
		LOOK.box(_monster, Vector3(1.3, 1.0, 1.9), Vector3(x * 1.7, 0.5, -0.4), skin)
		var arm := LOOK.capsule(_monster, 2.6, Vector3(x * 3.0, 3.0, -1.9), skin)
		arm.rotation = Vector3(1.1, 0, x * 0.4)


func _ball(radius: float, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 20
	mesh.rings = 10
	return LOOK.add(_monster, mesh, at, material)


func _tooth(parent: Node3D, at: Vector3, tall: float, material: Material, turn: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = tall * 0.4
	mesh.height = tall
	mesh.radial_segments = 6
	LOOK.add(parent, mesh, at, material).rotation.z = turn
