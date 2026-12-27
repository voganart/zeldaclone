class_name NightSpirit
extends CharacterBody3D

## Мраколаец: ночной дух. Ходит по точкам маршрута, удары его не берут, касание убивает.
## Спасают присед, стены и рассвет.

enum State { ASLEEP, PATROL, WAIT, HUNT, SEARCH }

const LETHAL_DAMAGE := 1000.0

@export var route: Node3D ## Точки маршрута — дочерние Marker3D; без них дух сторожит место
@export var night_only := true ## Днём развеивается
@export var bestiary_id: StringName = &"night_spirit" ## Страница в дневнике

@export_group("Movement")
@export var patrol_speed := 1.5
@export var hunt_speed := 4.0 ## Чуть медленнее бега Тико
@export var turn_speed := 3.5
@export var wait_time := 1.6 ## Сколько осматривается на точке
@export var look_around_degrees := 50.0

@export_group("Hunt")
@export var windup_time := 0.7 ## Застывает и кричит, прежде чем броситься: миг, чтобы побежать
@export var touch_radius := 0.85
@export var touch_cooldown := 0.9 ## Пауза после промаха, например по кувырку
@export var lose_time := 2.5 ## Сколько гонится, потеряв из виду
@export var search_time := 3.0

@export_group("Sound")
@export var whisper_sounds: Array[AudioStream] = []
@export var notice_sound: AudioStream
@export var kill_sound: AudioStream

@onready var vision: VisionComponent = $VisionComponent
@onready var agent: NavigationAgent3D = $NavigationAgent3D
@onready var model: Node3D = $Model
@onready var eye_light: OmniLight3D = $EyeLight
@onready var smoke: GPUParticles3D = $Smoke

var state := State.ASLEEP
var territory: Area3D ## За её пределами игрок в безопасности: дух бросает погоню
var _points: Array[Vector3] = []
var _point_index := 0
var _timer := 0.0
var _lost_timer := 0.0
var _windup := 0.0
var _touch_timer := 0.0
var _whisper_timer := randf_range(1.0, 6.0)
var _wait_yaw := 0.0
var _last_seen := Vector3.ZERO
var _rage := 0.0
var _fade := 0.0
var _time := randf() * TAU
var _body_material: ShaderMaterial
var _eyes: MeshInstance3D
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	add_to_group("night_spirits")
	add_to_group("bestiary")
	var body: MeshInstance3D = model.find_child("Body", true, false)
	_body_material = body.material_override
	_eyes = model.find_child("Eyes", true, false)
	if route:
		for point: Node in route.get_children():
			if point is Node3D:
				_points.append(point.global_position)
	if _points.is_empty():
		_points.append(global_position)
	_wait_yaw = rotation.y
	vision.noticed.connect(_on_noticed)
	_set_asleep()
	_bind_night.call_deferred()


func _bind_night() -> void:
	var day_night := get_tree().get_first_node_in_group("day_night")
	if not night_only or not day_night:
		_wake()
		return
	day_night.night_changed.connect(_on_night_changed)
	if day_night.is_night():
		_wake()


func _on_night_changed(is_night: bool) -> void:
	if is_night:
		_wake()
	elif state != State.ASLEEP:
		_set_asleep()


func _set_asleep() -> void:
	state = State.ASLEEP
	velocity = Vector3.ZERO
	smoke.emitting = false
	vision.process_mode = Node.PROCESS_MODE_DISABLED
	vision.awareness = 0.0


func _wake() -> void:
	vision.process_mode = Node.PROCESS_MODE_INHERIT
	smoke.emitting = true
	_start_patrol()


## Для индикатора обзора и испытаний скрытности
func is_unaware() -> bool:
	return state == State.PATROL or state == State.WAIT


func is_alarmed() -> bool:
	return state == State.HUNT or state == State.SEARCH


func is_in_combat() -> bool:
	return is_alarmed()


func _has_escaped(target: Node3D) -> bool:
	return territory != null and not territory.overlaps_body(target)


func _process(delta: float) -> void:
	_time += delta
	var asleep := state == State.ASLEEP
	_fade = move_toward(_fade, 0.0 if asleep else 1.0, delta / 1.2)
	visible = _fade > 0.0
	if not visible:
		return
	var wanted_rage := 1.0 if is_alarmed() else vision.awareness * 0.6
	_rage = lerpf(_rage, wanted_rage, 1.0 - exp(-7.0 * delta))
	model.position.y = 0.12 + sin(_time * 1.7) * 0.07
	model.rotation.x = lerpf(model.rotation.x, 0.28 if state == State.HUNT else 0.0, 1.0 - exp(-6.0 * delta))
	model.scale = Vector3.ONE * lerpf(0.7, 1.0, _fade)
	_eyes.visible = _fade > 0.4
	_eyes.scale = Vector3(1.0, 1.0 + _rage * 0.25, 1.0)
	eye_light.light_energy = (0.7 + _rage * 1.8) * _fade
	_body_material.set_shader_parameter("rage", _rage)
	_body_material.set_shader_parameter("fade", _fade)
	if asleep:
		return
	_whisper_timer -= delta
	if _whisper_timer <= 0.0 and not whisper_sounds.is_empty():
		_whisper_timer = randf_range(5.0, 9.0)
		AudioManager.play_sfx_3d(whisper_sounds.pick_random(), global_position, true, -10.0)


func _physics_process(delta: float) -> void:
	if state == State.ASLEEP:
		return
	_touch_timer -= delta
	var direction := Vector3.ZERO
	var speed := patrol_speed
	match state:
		State.PATROL:
			# Что-то заметил — замирает и приглядывается: у игрока есть миг спрятаться
			if vision.awareness > 0.05:
				_turn_to(_player_position(), delta, 0.35)
			else:
				direction = _direction_to(_points[_point_index])
				if direction.is_zero_approx():
					_timer = wait_time
					_wait_yaw = rotation.y
					state = State.WAIT
		State.WAIT:
			if vision.awareness > 0.05:
				_turn_to(_player_position(), delta, 0.35)
			else:
				_look_around(delta)
				_timer -= delta
				if _timer <= 0.0 and _points.size() > 1:
					_point_index = (_point_index + 1) % _points.size()
					state = State.PATROL
		State.HUNT:
			_windup -= delta
			speed = hunt_speed
			direction = _hunt(delta)
			if _windup > 0.0:
				_turn_to(_player_position(), delta, 2.0)
				direction = Vector3.ZERO
		State.SEARCH:
			_look_around(delta)
			_timer -= delta
			if vision.can_see_target(vision.player_target) and not _has_escaped(vision.player_target):
				state = State.HUNT
				_lost_timer = 0.0
			elif _timer <= 0.0:
				_start_patrol()

	if not direction.is_zero_approx():
		_turn_to(global_position + direction, delta, 1.0 if state != State.HUNT else 2.0)
	var wanted := direction * speed
	var weight := 1.0 - exp(-6.0 * delta)
	velocity.x = lerpf(velocity.x, wanted.x, weight)
	velocity.z = lerpf(velocity.z, wanted.z, weight)
	velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
	move_and_slide()


func _hunt(delta: float) -> Vector3:
	var player := vision.player_target as Player
	if not is_instance_valid(player) or not player.is_in_group(GameConstants.GROUP_PLAYER):
		_start_patrol()
		return Vector3.ZERO
	if _has_escaped(player):
		_give_up()
		return Vector3.ZERO
	if vision.can_see_target(player):
		_last_seen = player.global_position
		_lost_timer = 0.0
	else:
		_lost_timer += delta
		# Полсекунды помнит, куда игрок свернул
		if _lost_timer < 0.5:
			_last_seen = player.global_position
	_try_touch(player)
	var direction := _direction_to(_last_seen)
	if _lost_timer > lose_time or (_lost_timer > 0.5 and direction.is_zero_approx()):
		state = State.SEARCH
		_timer = search_time
		_wait_yaw = rotation.y
		vision.awareness = 0.0
	return direction


func _try_touch(player: Player) -> void:
	var offset := player.global_position - global_position
	if _touch_timer > 0.0 or absf(offset.y) > 1.6 or Vector2(offset.x, offset.z).length() > touch_radius:
		return
	_touch_timer = touch_cooldown
	var health: float = player.health_component.current_health
	player.take_damage(LETHAL_DAMAGE, offset.normalized() * 4.0, true)
	if player.health_component.current_health < health:
		AudioManager.play_sfx_3d(kill_sound, global_position)


func _on_noticed() -> void:
	if not is_unaware() or _has_escaped(vision.player_target):
		return
	state = State.HUNT
	_lost_timer = 0.0
	_last_seen = _player_position()
	_windup = windup_time
	_touch_timer = windup_time
	AudioManager.play_sfx_3d(notice_sound, global_position, true, -2.0)


# Замирает у границы, шипит вслед и возвращается на маршрут
func _give_up() -> void:
	state = State.WAIT
	_timer = wait_time
	_wait_yaw = rotation.y
	vision.awareness = 0.0
	if not whisper_sounds.is_empty():
		AudioManager.play_sfx_3d(whisper_sounds.pick_random(), global_position, true, -4.0)


func _start_patrol() -> void:
	state = State.PATROL
	vision.awareness = 0.0


func _player_position() -> Vector3:
	return vision.player_target.global_position if is_instance_valid(vision.player_target) else global_position


# Без навигационной сетки идёт по прямой
func _direction_to(target: Vector3) -> Vector3:
	var flat := target - global_position
	flat.y = 0.0
	if flat.length() < 0.35:
		return Vector3.ZERO
	if agent.target_position.distance_squared_to(target) > 0.04:
		agent.target_position = target
	var next := agent.get_next_path_position() - global_position
	next.y = 0.0
	return next.normalized() if next.length() > 0.05 else flat.normalized()


func _look_around(delta: float) -> void:
	var wanted := _wait_yaw + sin(_time * 1.5) * deg_to_rad(look_around_degrees)
	rotation.y = lerp_angle(rotation.y, wanted, 1.0 - exp(-turn_speed * delta))


func _turn_to(target: Vector3, delta: float, factor: float) -> void:
	var offset := target - global_position
	if Vector2(offset.x, offset.z).length() < 0.05:
		return
	rotation.y = lerp_angle(rotation.y, atan2(offset.x, offset.z), 1.0 - exp(-turn_speed * factor * delta))
