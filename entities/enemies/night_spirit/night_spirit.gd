class_name NightSpirit
extends CharacterBody3D

## Мраколаец: ночной дух. Ходит по точкам маршрута, удары его не берут, касание отнимает сердце и Вабо.
## Кто оторвался от земли вторым прыжком или рывком, для него горит искрой: дух взмывает и бьёт в воздухе.
## Спасают присед, стены, рассвет и свет фонаря: ослеплённого духа можно рассеять ударом.

enum State { ASLEEP, PATROL, WAIT, HUNT, SEARCH, RISE, FLY, LAND, COWER, BLIND }

const ENEMY_LAYER := 4 ## Кулаки Тико ищут врагов здесь; дух стоит на нём, только пока ослеплён
const GHOST := preload("res://vfx/last_seen_ghost/last_seen_ghost.gd")
const GROUND_MASK := 8 | 64
const GHOST_DELAY := 0.25 ## Мелькнул за тонким столбом — ещё не потерял
const GHOST_SHARE_DISTANCE := 2.0 ## Ближе силуэты сливаются: духам хватит одного на двоих
const POINT_TIMEOUT := 4.0
const WATCH_START := 0.12 ## С какой настороженности дух замирает и приглядывается
const WATCH_MIN_TIME := 1.2 ## Приглядывается не меньше этого: иначе дёргается на краю обзора
const SENSE_DISTANCE := 1.8
const REACH := 0.35 ## Точка достигнута
const STEP_TIME := 0.8 ## За это время идущий должен сдвинуться на STEP_LENGTH, иначе упёрся
const STEP_LENGTH := 0.4
const DETOUR_TIME := 0.6
const MAX_DETOURS := 3
const MAX_FLYING := 2 ## Сколько духов сразу бросается в воздух
const GROUP := &"night_spirits"
const STUCK_TIME := 1.5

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
@export var touch_damage := 1.0
@export var touch_knockback := 7.0
@export var bite_rest := 1.8 ## После удачного касания столько не трогает никто из духов
@export_range(0.0, 1.0) var steal_share := 0.2 ## Доля Вабо, которую крадёт
@export var steal_max := 15
@export var lose_time := 6.0 ## Сколько идёт к последнему месту, прежде чем искать там, где стоит
@export var arrive_distance := 1.0 ## Ближе к силуэту подходить незачем

@export_group("Flight")
@export var air_sense_range := 13.0 ## Отсюда чует второй прыжок и рывок, даже за спиной и за стеной
@export var jump_hear_range := 6.0 ## Обычный прыжок — просто шум
@export var rise_time := 0.55 ## Кричит, глаза вспыхивают, взмывает
@export var fly_speed := 10.5 ## Быстрее бега
@export var fly_turn := 26.0 ## Ускорение в полёте: меньше — проще увильнуть
@export var fly_time := 2.8
@export var strike_distance := 2.7
@export var strike_windup := 0.2 ## Замах на лету: в его конце направление броска замирает
@export var strike_speed := 15.0
@export var strike_time := 0.32
@export var fly_rest := 0.7 ## Столько после приземления не взлетает

@export_group("Lantern")
@export var blind_need := 1.0 ## Сколько держать свет в лицо
@export var blind_time := 2.6
@export var cower_speed := 0.7
@export var lantern_sight_factor := 1.8 ## Фонарь видно издалека

@export_group("Search")
@export var search_time := 8.0
@export var search_radius := 5.0
@export var search_speed := 2.4
@export var look_time := 1.1 ## Сколько осматривается на каждой точке
@export var look_angle := 70.0
@export_range(0.0, 1.0) var spot_awareness := 0.35 ## Настороженный замечает быстрее спокойного

@export_group("Sound")
@export var whisper_sounds: Array[AudioStream] = []
@export var notice_sound: AudioStream
@export var kill_sound: AudioStream

@onready var vision: VisionComponent = $VisionComponent
@onready var agent: NavigationAgent3D = $NavigationAgent3D
@onready var model: Node3D = $Model
@onready var eye_light: OmniLight3D = $EyeLight
@onready var smoke: GPUParticles3D = $Smoke
@onready var loot: Node3D = $Loot
@onready var _sight: float = vision.sight_range
@onready var _crouch_factor: float = vision.crouch_sight_factor

var state := State.ASLEEP
var territory: Area3D ## За её пределами игрок в безопасности: дух бросает погоню
var _home := Vector3.ZERO
var _watching := false
var _watch_time := 0.0
var _heard := 0.0
var _jumps := 0 # Сколько прыжков игрока дух уже слышал
var _asked := Vector3.INF # Куда просили идти и куда на самом деле можно дойти
var _goal := Vector3.INF
var _heading := Vector3.ZERO
var _step_time := 0.0
var _step_from := Vector3.ZERO
var _detours := 0
var _detour := 0.0
var _detour_heading := Vector3.ZERO
var _unreached := 0.0 # Видит игрока, а дойти до него не может
var _air_time := 0.0
var _air_rest := 0.0
var _strike := 0.0
var _strike_heading := Vector3.ZERO
var _look_timer := 0.0
var _in_sight := false
var _landing := Vector3.ZERO
var _melting := false # Тает, чтобы собраться на земле: сел туда, откуда не слететь
var _lit := 0.0
var _light_time := 0.0
var _light_from := Vector3.ZERO
var _dispelled := false
var _points: Array[Vector3] = []
var _point_index := 0
var _timer := 0.0
var _lost_timer := 0.0
var _windup := 0.0
var _touch_timer := 0.0
var _whisper_timer := randf_range(1.0, 6.0)
var _wait_yaw := 0.0
var _last_seen := Vector3.ZERO
var _last_direction := Vector3.ZERO # Куда игрок двигался
var _ghost: MeshInstance3D
var _ghost_placed := false
var _stuck_timer := 0.0
var _search_point := Vector3.ZERO
var _search_heading := 0.0
var _look_left := 0.0
var _look_yaw := 0.0
var _point_time := 0.0
var _rage := 0.0
var _fade := 0.0
var _time := randf() * TAU
var _body_material: ShaderMaterial
var _eyes: MeshInstance3D
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	add_to_group(GROUP)
	_home = global_position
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
	vision.watch_area = territory # Игрок за её пределами духа не занимает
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
	if state in [State.RISE, State.FLY, State.LAND]:
		_dispelled = true # Застали в воздухе: ночью соберётся дома
	_open_to_punches(false)
	loot.spill()
	state = State.ASLEEP
	velocity = Vector3.ZERO
	_hide_ghost()
	smoke.emitting = false
	vision.process_mode = Node.PROCESS_MODE_DISABLED
	vision.awareness = 0.0


func _wake() -> void:
	vision.process_mode = Node.PROCESS_MODE_INHERIT
	smoke.emitting = true
	if _dispelled:
		_dispelled = false
		motion_mode = MOTION_MODE_GROUNDED
		global_position = _home
		reset_physics_interpolation()
	_start_patrol()


## Для индикатора обзора и испытаний скрытности
func is_unaware() -> bool:
	return state == State.PATROL or state == State.WAIT


func is_alarmed() -> bool:
	return not is_unaware() and state != State.ASLEEP


func is_flying() -> bool:
	return state == State.RISE or state == State.FLY


func is_cowering() -> bool:
	return state == State.COWER


func is_blind() -> bool:
	return state == State.BLIND


## Рассеян до следующей ночи
func is_dead() -> bool:
	return _dispelled


func is_in_combat() -> bool:
	return is_alarmed()


func _has_escaped(target: Node3D) -> bool:
	return territory != null and not territory.overlaps_body(target)


func _process(delta: float) -> void:
	_time += delta
	var asleep := state == State.ASLEEP
	var fade_time := 0.35 if _melting or _dispelled else 1.2
	_fade = move_toward(_fade, 0.0 if asleep or _melting else 1.0, delta / fade_time)
	visible = _fade > 0.0
	if not visible:
		return
	var blind := state == State.BLIND
	var cowering := state == State.COWER
	var wanted_rage := 1.0 if is_alarmed() else vision.awareness * 0.6
	if blind or cowering:
		wanted_rage = 0.0
	_rage = lerpf(_rage, wanted_rage, 1.0 - exp(-7.0 * delta))
	var weight := 1.0 - exp(-9.0 * delta)
	model.position.y = 0.12 + sin(_time * 1.7) * 0.07
	model.rotation.x = lerpf(model.rotation.x, _lean(), weight)
	model.rotation.z = lerpf(model.rotation.z, sin(_time * 7.0) * 0.16 if blind else 0.0, weight)
	# Перед взлётом сжимается в комок, в броске вытягивается, от света съёживается
	var tall := 1.0
	if state == State.RISE:
		tall = 0.72 if _windup > rise_time * 0.65 else 1.18
	elif state == State.FLY:
		tall = 0.85 if _is_winding_up() else 1.12
	elif cowering or blind:
		tall = 0.82
	var shape := Vector3(1.0 / sqrt(tall), tall, 1.0 / sqrt(tall)) * lerpf(0.7, 1.0, _fade)
	model.scale = model.scale.lerp(shape, weight)
	var flash := is_flying() and (state == State.RISE or _is_winding_up())
	_eyes.visible = _fade > 0.4
	var squint := 0.12 if blind else 0.45 if cowering else 1.0 + _rage * 0.25 + (0.5 if flash else 0.0)
	_eyes.scale = Vector3(1.0, squint, 1.0)
	eye_light.light_energy = (0.7 + _rage * 1.8 + (5.0 if flash else 0.0)) * _fade * (0.0 if blind else 1.0)
	_body_material.set_shader_parameter("rage", _rage)
	_body_material.set_shader_parameter("fade", _fade)
	_body_material.set_shader_parameter("burn", clampf(_light_time / blind_need, 0.0, 1.0) if cowering else 1.0 if blind else 0.0)
	if asleep or blind:
		return
	_whisper_timer -= delta
	if _whisper_timer <= 0.0 and not whisper_sounds.is_empty():
		_whisper_timer = randf_range(5.0, 9.0)
		AudioManager.play_sfx_3d(whisper_sounds.pick_random(), global_position, true, -10.0)


func _lean() -> float:
	match state:
		State.HUNT:
			return 0.28
		State.FLY:
			return -0.35 if _is_winding_up() else 0.6
		State.COWER, State.BLIND:
			return -0.38
	return 0.0


func _physics_process(delta: float) -> void:
	if state == State.ASLEEP:
		return
	_touch_timer -= delta
	_air_rest -= delta
	_lit -= delta
	_heard -= delta
	_watch_lantern()
	_listen()
	if state in [State.RISE, State.FLY, State.LAND]:
		_move_in_air(delta)
		return

	var direction := Vector3.ZERO
	var speed := patrol_speed
	match state:
		State.PATROL:
			# Что-то заметил — замирает и приглядывается: у игрока есть миг спрятаться
			if _is_watching(delta):
				_watch(delta)
			else:
				direction = _direction_to(_points[_point_index])
				if direction.is_zero_approx():
					_timer = wait_time
					_wait_yaw = rotation.y
					state = State.WAIT
		State.WAIT:
			if _is_watching(delta):
				_watch(delta)
			else:
				_look_around(delta)
				_timer -= delta
				if _timer <= 0.0 and _points.size() > 1:
					_next_point()
		State.HUNT:
			_windup -= delta
			speed = hunt_speed
			direction = _hunt(delta)
			if _windup > 0.0:
				_turn_to(_last_seen, delta, 2.0)
				direction = Vector3.ZERO
		State.SEARCH:
			speed = search_speed
			direction = _search(delta)
		State.COWER:
			speed = cower_speed
			direction = _cower(delta)
		State.BLIND:
			_timer -= delta
			if _timer <= 0.0:
				_recover()

	if state != State.COWER:
		direction = _around_obstacle(direction, delta)
		if not direction.is_zero_approx():
			_turn_to(global_position + direction, delta, 1.0 if state != State.HUNT else 2.0)
	var wanted := direction * speed
	var weight := 1.0 - exp(-6.0 * delta)
	velocity.x = lerpf(velocity.x, wanted.x, weight)
	velocity.z = lerpf(velocity.z, wanted.z, weight)
	velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
	move_and_slide()


func _next_point() -> void:
	_point_index = (_point_index + 1) % _points.size()
	state = State.PATROL


# Начинает приглядываться увереннее, чем бросает: на границе обзора решение не скачет каждый миг
func _is_watching(delta: float) -> bool:
	_watch_time -= delta
	if vision.awareness > WATCH_START or _heard > 0.0:
		if not _watching:
			_watch_time = WATCH_MIN_TIME
		_watching = true
	elif vision.awareness <= 0.0 and _watch_time <= 0.0:
		_watching = false
	# Игрок вошёл на территорию, когда дух уже всё понял
	if vision.awareness >= 1.0 and vision.can_see_target(vision.player_target):
		_on_noticed()
	return _watching


# Упёрся в то, чего нет в навмеше (колонна, ящик): обходит сбоку, а если не вышло — перелетает
func _around_obstacle(direction: Vector3, delta: float) -> Vector3:
	if direction.is_zero_approx():
		_step_time = 0.0
		_step_from = global_position
		return direction
	if _detour > 0.0:
		_detour -= delta
		return _detour_heading
	_step_time += delta
	if global_position.distance_to(_step_from) > STEP_LENGTH:
		_step_time = 0.0
		_step_from = global_position
		_detours = 0
	elif _step_time > STEP_TIME:
		_step_time = 0.0
		# Игрок рядом, но на уступе: не мечется под ним, а взлетает
		var player := vision.player_target as Player
		if state == State.HUNT and vision.can_see_target(player) and global_position.distance_to(player.global_position) < 3.0:
			if _air_rest <= 0.0 and _touch_timer <= 0.0:
				_take_off(player)
			return Vector3.ZERO
		_detours += 1
		if _detours > MAX_DETOURS:
			_detours = 0
			_land(_goal)
			return Vector3.ZERO
		_detour = DETOUR_TIME
		_detour_heading = direction.rotated(Vector3.UP, deg_to_rad(80.0 if _detours % 2 else -80.0))
		return _detour_heading
	return direction


func _hunt(delta: float) -> Vector3:
	var player := vision.player_target as Player
	if not is_instance_valid(player) or not player.is_in_group(GameConstants.GROUP_PLAYER):
		_start_patrol()
		return Vector3.ZERO
	if _has_escaped(player):
		_give_up()
		return Vector3.ZERO
	_try_touch(player)
	if state != State.HUNT:
		return Vector3.ZERO
	# Вплотную чует и без взгляда: за тонким столбом иначе то терял бы, то находил
	if vision.can_see_target(player) or global_position.distance_to(player.global_position) < SENSE_DISTANCE:
		_last_seen = player.global_position
		_last_direction = Vector3(player.velocity.x, 0.0, player.velocity.z)
		_lost_timer = 0.0
		_stuck_timer = 0.0
		_hide_ghost()
		return _chase(player, delta)

	# За стеной игрока не чует: идёт туда, где видел в последний раз
	_lost_timer += delta
	if _lost_timer >= GHOST_DELAY and not _ghost_placed:
		_place_ghost(player)
	if _windup <= 0.0:
		_stuck_timer = _stuck_timer + delta if velocity.length() < 0.3 else 0.0
	var gap := _last_seen - global_position
	var arrived := Vector2(gap.x, gap.z).length() < arrive_distance
	if _ghost_placed and (arrived or _lost_timer > lose_time or _stuck_timer > STUCK_TIME):
		_start_search()
		return Vector3.ZERO
	return _direction_to(_last_seen)


# Вплотную идёт прямо на игрока: у стены, где сетки уже нет, иначе не дотянуться.
# Забрался туда, куда не дойти, — дух взлетает
func _chase(player: Player, delta: float) -> Vector3:
	var gap := player.global_position - global_position
	var flat := Vector3(gap.x, 0.0, gap.z)
	var direction := _direction_to(_last_seen)
	var close := flat.length() < 1.6 and absf(gap.y) < 1.2 and vision.can_see_target(player)
	if close:
		direction = Vector3.ZERO if flat.length() < touch_radius * 0.6 else flat.normalized()
	_unreached = _unreached + delta if direction.is_zero_approx() and flat.length() > touch_radius or absf(gap.y) > 1.6 else 0.0
	if _unreached > 1.2 and _touch_timer <= 0.0:
		_take_off(player)
		return Vector3.ZERO
	return direction


# Как у обычных врагов: осмотреться у силуэта, потом обойти всё вокруг, начиная с той стороны, куда игрок бежал
func _start_search() -> void:
	state = State.SEARCH
	vision.awareness = 0.0
	_hide_ghost()
	_timer = search_time + randf_range(-1.0, 1.0)
	_search_heading = atan2(_last_direction.z, _last_direction.x) if _last_direction.length() > 0.1 else randf() * TAU
	_search_heading += randf_range(-0.7, 0.7)
	_start_look()


func _search(delta: float) -> Vector3:
	var player := vision.player_target as Player
	if not is_instance_valid(player) or not player.is_in_group(GameConstants.GROUP_PLAYER):
		_start_patrol()
		return Vector3.ZERO
	if _has_escaped(player):
		_give_up()
		return Vector3.ZERO
	if vision.can_see_target(player) and vision.awareness >= spot_awareness:
		_start_hunt(0.0)
		AudioManager.play_sfx_3d(notice_sound, global_position, true, -6.0)
		return Vector3.ZERO
	_timer -= delta
	if _timer <= 0.0:
		_start_patrol()
		return Vector3.ZERO

	if _look_left > 0.0:
		_look_left -= delta
		var turn := sin((1.0 - _look_left / look_time) * TAU) * deg_to_rad(look_angle)
		rotation.y = lerp_angle(rotation.y, _look_yaw + turn, 1.0 - exp(-6.0 * delta))
		if _look_left <= 0.0:
			_pick_search_point()
		return Vector3.ZERO
	_point_time += delta
	var direction := _direction_to(_search_point)
	if direction.is_zero_approx() or _point_time > POINT_TIMEOUT:
		_start_look()
		return Vector3.ZERO
	return direction


func _start_look() -> void:
	_look_left = look_time
	_look_yaw = rotation.y


func _pick_search_point() -> void:
	_point_time = 0.0
	var map := agent.get_navigation_map()
	for attempt in 8:
		var angle := _search_heading + randf_range(-0.4, 0.4)
		var wanted := _last_seen + Vector3(cos(angle), 0.0, sin(angle)) * randf_range(0.5, 1.0) * search_radius
		_search_heading += TAU * 0.38
		var point := NavigationServer3D.map_get_closest_point(map, wanted)
		if point.distance_to(wanted) < 1.5 and point.distance_to(global_position) > 1.2 and _is_in_territory(point):
			_search_point = point
			return
	_start_look()


func _is_in_territory(place: Vector3) -> bool:
	var challenge := territory as StealthChallenge
	if not challenge:
		return true
	var offset := challenge.to_local(place).abs()
	return offset.x < challenge.size.x * 0.5 and offset.z < challenge.size.z * 0.5


func _place_ghost(player: Player) -> void:
	_ghost_placed = true
	for node in get_tree().get_nodes_in_group("night_spirits"):
		var other := node as NightSpirit
		if other != self and other.is_ghost_near(_last_seen):
			_last_seen = other._last_seen
			return
	if not _ghost:
		_ghost = MeshInstance3D.new()
		_ghost.set_script(GHOST)
		add_child(_ghost)
	var query := PhysicsRayQueryParameters3D.create(_last_seen + Vector3.UP * 0.5, _last_seen + Vector3.DOWN * 4.0, GROUND_MASK)
	var ground := get_world_3d().direct_space_state.intersect_ray(query)
	_ghost.capture(player, ground.position if ground else _last_seen)
	_ghost.appear()


func is_ghost_near(place: Vector3) -> bool:
	return _ghost != null and _ghost.is_shown and _last_seen.distance_to(place) < GHOST_SHARE_DISTANCE


func _hide_ghost() -> void:
	_ghost_placed = false
	if _ghost:
		_ghost.vanish()


func _try_touch(player: Player) -> bool:
	var offset := player.global_position - global_position
	if _touch_timer > 0.0 or absf(offset.y) > 1.6 or Vector2(offset.x, offset.z).length() > touch_radius:
		return false
	_touch_timer = touch_cooldown
	var health: float = player.health_component.current_health
	var push := Vector3(offset.x, 0.0, offset.z).normalized() if Vector2(offset.x, offset.z).length() > 0.05 else global_basis.z
	player.take_damage(touch_damage, push * touch_knockback + Vector3.UP * 3.0, true)
	if player.health_component.current_health >= health:
		return false
	AudioManager.play_sfx_3d(kill_sound, global_position)
	var wanted := mini(ceili(PlayerData.current_vabo * steal_share), steal_max)
	PlayerData.set_vabo(PlayerData.current_vabo - loot.take(wanted, player.global_position + Vector3.UP * 0.7))
	get_tree().call_group(GROUP, "rest_after_bite", bite_rest)
	return true


## Тико только что укусили: духи дают ему опомниться
func rest_after_bite(time: float) -> void:
	_touch_timer = maxf(_touch_timer, time)
	_air_rest = maxf(_air_rest, time)
	if state == State.HUNT:
		_windup = maxf(_windup, time * 0.7)


# --- СЛУХ И ПОЛЁТ ---

func _burns(player: Player) -> bool:
	return not player.is_on_floor() and (player.current_jump_count >= 2 or player.air_dash_ability.is_dashing)


func _listen() -> void:
	var player := vision.player_target as Player
	if not is_instance_valid(player) or not player.is_in_group(GameConstants.GROUP_PLAYER) or player.is_in_water or player.is_respawning:
		return
	var jumped: bool = player.current_jump_count == 1 and _jumps == 0 and player.velocity.y > 0.0
	_jumps = player.current_jump_count
	var distance := global_position.distance_to(player.global_position)
	if jumped and is_unaware() and distance < jump_hear_range and not _has_escaped(player):
		_heard = 1.2
		_last_seen = player.global_position
	if (
		_burns(player) and distance < air_sense_range and _air_rest <= 0.0 and not _has_escaped(player)
		and (is_unaware() or state == State.HUNT or state == State.SEARCH)
		and get_tree().get_nodes_in_group(GROUP).filter(func(s: Node) -> bool: return s.is_flying()).size() < MAX_FLYING
	):
		_take_off(player)


func _take_off(player: Player) -> void:
	state = State.RISE
	_windup = rise_time
	_unreached = 0.0
	_last_seen = player.global_position
	_last_direction = Vector3(player.velocity.x, 0.0, player.velocity.z)
	_watching = false
	_in_sight = true
	_look_timer = 0.0
	_lost_timer = 0.0
	_strike = 0.0
	_hide_ghost()
	motion_mode = MOTION_MODE_FLOATING
	AudioManager.play_sfx_3d(notice_sound, global_position, false, 2.0)


func _move_in_air(delta: float) -> void:
	_air_time += delta
	match state:
		State.RISE:
			_rise(delta)
		State.FLY:
			_fly(delta)
		State.LAND:
			_descend(delta)
	move_and_slide()


# Сжимается, потом взмывает чуть выше игрока: с земли его закрывала бы любая стена
func _rise(delta: float) -> void:
	var player := vision.player_target as Player
	if not _can_attack(player):
		_land()
		return
	_windup -= delta
	_turn_to(player.global_position, delta, 3.0)
	var height := maxf(player.global_position.y + 0.5, _last_seen.y + 1.2)
	var climb := 0.0 if _windup > rise_time * 0.65 else clampf((height - global_position.y) * 8.0, -3.0, 7.0)
	velocity = velocity.lerp(Vector3(0.0, climb, 0.0), 1.0 - exp(-10.0 * delta))
	if _windup <= 0.0:
		state = State.FLY
		_air_time = 0.0
		_look_timer = 0.0


func _fly(delta: float) -> void:
	var player := vision.player_target as Player
	if not _can_attack(player) or _air_time > fly_time or _light_time > 0.25:
		_land()
		return
	_look_timer -= delta
	if _look_timer <= 0.0:
		_look_timer = 0.08
		_in_sight = _sees_directly(player)
	if _in_sight:
		_last_seen = player.global_position
		_last_direction = Vector3(player.velocity.x, 0.0, player.velocity.z)
		_lost_timer = 0.0
	else:
		_lost_timer += delta # За стеной искра гаснет: долетает туда, где видел, и садится
	if _strike > 0.0:
		_strike -= delta
		if _is_winding_up():
			# Замахивается на лету, не отставая; направление броска замирает в конце замаха
			velocity = velocity.lerp(Vector3(player.velocity.x, 0.0, player.velocity.z) * 0.85, 1.0 - exp(-14.0 * delta))
			_strike_heading = _aim(player)
			_turn_to(global_position + _strike_heading, delta, 5.0)
			return
		velocity = _strike_heading * strike_speed
		if _try_touch(player) or get_slide_collision_count() > 0 or (_strike <= 0.0 and not _burns(player)):
			_land() # Промахнулся по летящему — гонится дальше, по севшему — опускается
		return
	var to_target := _last_seen + Vector3.UP * 0.1 - global_position
	if _in_sight and to_target.length() < strike_distance and _touch_timer <= 0.0:
		_strike = strike_windup + strike_time
		_strike_heading = _aim(player)
		AudioManager.play_sfx_3d(notice_sound, global_position, true, -6.0)
		return
	if not _in_sight and (to_target.length() < 1.0 or _lost_timer > 0.7):
		_land()
		return
	velocity = velocity.move_toward(to_target.normalized() * fly_speed, fly_turn * delta)
	_turn_to(_last_seen, delta, 3.0)


# Туда, где игрок окажется, если не свернёт
func _aim(player: Player) -> Vector3:
	var offset := player.global_position + Vector3.UP * 0.1 - global_position
	var lead := player.velocity * (offset.length() / strike_speed)
	return (offset + Vector3(lead.x, clampf(lead.y, -0.8, 0.8), lead.z)).normalized()


func _is_winding_up() -> bool:
	return state == State.FLY and _strike > strike_time


func _can_attack(player: Player) -> bool:
	return is_instance_valid(player) and player.is_in_group(GameConstants.GROUP_PLAYER) and not _has_escaped(player)


# Стены смотрим сами: зрение на земле привязано к конусу взгляда
func _sees_directly(player: Player) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP, player.global_position + Vector3.UP * 0.7, collision_mask)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


# Опускается туда, откуда дойдёт до дома: не в стену, не в пропасть и не на чужой остров
func _land(near := Vector3.INF) -> void:
	state = State.LAND
	_air_time = 0.0
	_strike = 0.0
	_melting = false
	_hide_ghost()
	motion_mode = MOTION_MODE_FLOATING
	_landing = _find_landing(near)


func _find_landing(near: Vector3) -> Vector3:
	var map := agent.get_navigation_map()
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return _home
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5, global_position + Vector3.DOWN * 12.0, GROUND_MASK)
	var ground := get_world_3d().direct_space_state.intersect_ray(query)
	var home := NavigationServer3D.map_get_closest_point(map, _home)
	var places: Array[Vector3] = [near, ground.position if ground else Vector3.INF, _last_seen, _points[_point_index]]
	for place in places:
		if not place.is_finite():
			continue
		var point := NavigationServer3D.map_get_closest_point(map, place)
		if point.distance_to(place) > 5.0 or not _is_in_territory(point):
			continue
		var path := NavigationServer3D.map_get_path(map, point, home, true)
		if not path.is_empty() and path[-1].distance_to(home) < 1.0:
			return point
	return _home


func _descend(delta: float) -> void:
	if _melting:
		velocity = Vector3.ZERO
		if _fade <= 0.0:
			_melting = false
			global_position = _landing + Vector3.UP * 0.1
			reset_physics_interpolation()
			_touch_ground()
		return
	var offset := _landing - global_position
	var flat := Vector3(offset.x, 0.0, offset.z)
	if flat.length() < REACH and absf(offset.y) < 0.35:
		_touch_ground()
		return
	if _air_time > 2.0:
		_melting = true
		return
	# Сначала над местом, потом вниз
	var fall := clampf(offset.y * 4.0, -5.0, 5.0) if flat.length() < 0.8 else 0.0
	velocity = velocity.lerp(flat.limit_length(1.0) * 5.0 + Vector3.UP * fall, 1.0 - exp(-7.0 * delta))
	if flat.length() > 0.3:
		_turn_to(_landing, delta, 1.5)


func _touch_ground() -> void:
	motion_mode = MOTION_MODE_GROUNDED
	velocity = Vector3.ZERO
	_air_rest = maxf(_air_rest, fly_rest)
	_step_time = 0.0
	_step_from = global_position
	_start_search()


# --- ФОНАРЬ ---

# Тико с фонарём видно издалека, приседай не приседай
func _watch_lantern() -> void:
	var player := vision.player_target as Player
	var lit: bool = is_instance_valid(player) and player.lantern.is_lit
	vision.sight_range = _sight * (lantern_sight_factor if lit else 1.0)
	vision.crouch_sight_factor = 1.0 if lit else _crouch_factor


## Свет фонаря в лицо. Фонарь зовёт каждый физический кадр, пока светит
func shine(from: Vector3, delta: float) -> void:
	if state in [State.ASLEEP, State.LAND, State.BLIND]:
		return
	_lit = 0.12
	_light_from = from
	_light_time += delta
	if is_flying() or state == State.COWER:
		return
	if state != State.HUNT:
		AudioManager.play_sfx_3d(notice_sound, global_position, true, -8.0)
	state = State.COWER
	_hide_ghost()


# Закрывается и пятится, пока светят; отпустили раньше времени — бросается снова
func _cower(delta: float) -> Vector3:
	_last_seen = _light_from
	_turn_to(_light_from, delta, 2.0)
	if _light_time >= blind_need:
		_blind()
		return Vector3.ZERO
	if _lit <= 0.0:
		_light_time -= delta * 2.0
		if _light_time <= 0.0 or _lit < -0.4:
			_light_time = 0.0
			_start_hunt(0.25)
		return Vector3.ZERO
	var away := global_position - _light_from
	away.y = 0.0
	return away.normalized()


func _blind() -> void:
	state = State.BLIND
	_timer = blind_time
	_light_time = 0.0
	_open_to_punches(true)
	loot.spill()
	if not whisper_sounds.is_empty():
		AudioManager.play_sfx_3d(whisper_sounds.pick_random(), global_position, true, 2.0)


func _recover() -> void:
	_open_to_punches(false)
	_start_search()


func _open_to_punches(open: bool) -> void:
	collision_layer = ENEMY_LAYER if open else 0
	if open:
		add_to_group(GameConstants.GROUP_ENEMIES)
	elif is_in_group(GameConstants.GROUP_ENEMIES):
		remove_from_group(GameConstants.GROUP_ENEMIES)


## Удар берёт только ослеплённого: рассеивается до следующей ночи
func take_damage(_amount: float, _knockback: Vector3, _is_heavy: bool = false) -> void:
	if state != State.BLIND:
		return
	_dispelled = true
	AudioManager.play_sfx_3d(kill_sound, global_position, true)
	_set_asleep()


func _on_noticed() -> void:
	if not is_unaware() or _has_escaped(vision.player_target):
		return
	_start_hunt(windup_time)
	AudioManager.play_sfx_3d(notice_sound, global_position, true, -2.0)


func _start_hunt(windup: float) -> void:
	state = State.HUNT
	_watching = false
	_lost_timer = 0.0
	_stuck_timer = 0.0
	_unreached = 0.0
	_last_seen = _player_position()
	_windup = windup
	_touch_timer = maxf(_touch_timer, windup)


# Замирает у границы, шипит вслед и возвращается на маршрут
func _give_up() -> void:
	state = State.WAIT
	_timer = wait_time
	_wait_yaw = rotation.y
	vision.awareness = 0.0
	_hide_ghost()
	if not whisper_sounds.is_empty():
		AudioManager.play_sfx_3d(whisper_sounds.pick_random(), global_position, true, -4.0)


func _start_patrol() -> void:
	state = State.PATROL
	_watching = false
	vision.awareness = 0.0
	_hide_ghost()


func _player_position() -> Vector3:
	return vision.player_target.global_position if is_instance_valid(vision.player_target) else global_position


# Точку сначала переносим на навмеш: если она в стене или за краем, дух дёргался бы у границы сетки
# между «дальше нельзя» и «ещё не пришёл». Без сетки идёт по прямой
func _direction_to(target: Vector3) -> Vector3:
	if not _asked.is_finite() or _asked.distance_squared_to(target) > 0.04:
		_asked = target
		_goal = target
		var map := agent.get_navigation_map()
		if NavigationServer3D.map_get_iteration_id(map) > 0:
			var point := NavigationServer3D.map_get_closest_point(map, target)
			if point.distance_to(target) < 4.0:
				_goal = point
		agent.target_position = _goal
	var flat := _goal - global_position
	flat.y = 0.0
	if flat.length() < REACH:
		return Vector3.ZERO
	var next := agent.get_next_path_position() - global_position
	next.y = 0.0
	if agent.is_navigation_finished() and not agent.get_current_navigation_path().is_empty():
		return Vector3.ZERO # Дальше дороги нет
	if next.length() > 0.1:
		_heading = next.normalized()
	return _heading if not _heading.is_zero_approx() else flat.normalized()


func _look_around(delta: float) -> void:
	var wanted := _wait_yaw + sin(_time * 1.5) * deg_to_rad(look_around_degrees)
	rotation.y = lerp_angle(rotation.y, wanted, 1.0 - exp(-turn_speed * delta))


# Приглядывается туда, где заметил движение, а не к самому игроку: за стену взгляд не следует
func _watch(delta: float) -> void:
	if vision.can_see_target(vision.player_target):
		_last_seen = _player_position()
	_turn_to(_last_seen, delta, 1.0 if _heard > 0.0 else 0.35)


func _turn_to(target: Vector3, delta: float, factor: float) -> void:
	var offset := target - global_position
	if Vector2(offset.x, offset.z).length() < 0.05:
		return
	rotation.y = lerp_angle(rotation.y, atan2(offset.x, offset.z), 1.0 - exp(-turn_speed * factor * delta))
