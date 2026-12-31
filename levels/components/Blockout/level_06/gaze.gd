extends Node3D

## Взгляд Старого Гриба: пятно света ползёт по земле, круг кончился — гриб дремлет.
## Закрашенный пол и есть то, что гриб видит: краска лежит только там, где Тико заметят. Постоял на ней — гриб просыпается.
## На рывок и полёт гриб поворачивает свет, но сразу не ловит.

signal caught

const COVER := 8 | 64 | 128 | 256 ## Что закрывает от света
const CALM := Color(1.0, 0.9, 0.45)
const ANGRY := Color(1.0, 0.25, 0.15)
const SNEEZE_LOOK := 4.0 ## Столько смотрит на чих
const BEAM := 16.0 ## Луч виден только у земли, иначе застилает соседние острова
const WAKE := 1.2 ## Новый участок гриб осматривает не сразу
const NOTICE_TIME := 0.7 ## Столько можно простоять на свету: краска краснеет
const DASH_LOOK := 1.5 ## Столько смотрит туда, где рванули
const SND_NOTICE: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/old_mushroom/hurt_01.wav"), preload("res://assets/audio/sfx/monsters/old_mushroom/hurt_02.wav"), preload("res://assets/audio/sfx/monsters/old_mushroom/hurt_03.wav")]
const SND_CAUGHT: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/old_mushroom/taunt_01.wav"), preload("res://assets/audio/sfx/monsters/old_mushroom/taunt_02.wav")]
const CELL := 0.5 ## Клетка краски, м
const CELL_EVERY := 2 ## Краска обновляется через столько шагов физики

@export var radius := 3.6
@export var speed := 4.0
@export var orbit := 0.0 ## Ходит вокруг ножки на таком расстоянии: глаза всегда с той стороны, куда смотрят
@export var zone_group := &"gaze_zones" ## Какие участки осматривает
@export var only_inside := false ## Второй глаз: открыт, только пока Тико на его участке
@export var eye_places: Array[float] = [-1.0, 1.0] ## Где глаза: слева, справа
@export var eye_size := 1.0

var is_over := false ## Гриб побеждён
var is_dozing := false
var zone: Node3D
var spot := Vector3.ZERO

var _stop := 0
var _wait := 0.0
var _seen := 0.0
var _lure := Vector3.INF
var _lure_left := 0.0
var _caught := false
var _paint := StandardMaterial3D.new()
var _eye_paint := StandardMaterial3D.new()
var _cells := MultiMeshInstance3D.new()
var _tick := 0
var _beam := MeshInstance3D.new()
var _lamp := SpotLight3D.new()
var _eyes: Array[MeshInstance3D] = []
var _shrooms: Array[Node] = [] ## Чихуны уровня: гриб оборачивается на чих
var _heard := {}
var _home := Vector3.ZERO


func _ready() -> void:
	add_to_group(&"mushroom_gaze")
	_home = global_position
	_shrooms = get_parent().find_children("*Shroom*", "Node3D", true, false).filter(func(node: Node) -> bool: return "_sneezed" in node)
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var beam_paint := _paint.duplicate() as StandardMaterial3D
	_paint.albedo_color = Color(CALM, 0.5)
	beam_paint.albedo_color = Color(CALM, 0.06)
	var tile := BoxMesh.new()
	tile.size = Vector3(CELL, 0.04, CELL)
	tile.material = _paint
	var row := ceili(radius / CELL) * 2 + 1
	_cells.multimesh = MultiMesh.new()
	_cells.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_cells.multimesh.mesh = tile
	_cells.multimesh.instance_count = row * row
	_cells.multimesh.visible_instance_count = 0
	var cone := CylinderMesh.new()
	cone.top_radius = radius
	cone.bottom_radius = 0.3
	cone.height = 1.0
	cone.cap_top = false
	cone.material = beam_paint
	_beam.mesh = cone
	_lamp.light_color = CALM
	_lamp.light_energy = 3.0
	_lamp.spot_attenuation = 0.3
	for part: Node3D in [_cells, _beam, _lamp]:
		part.top_level = true
		add_child(part)
	_cells.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # Иначе клетки тянутся по полу
	_cells.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_eye_paint.emission_enabled = true
	for side in eye_places:
		var ball := SphereMesh.new()
		ball.radius = 0.9 * eye_size
		ball.height = 1.8 * eye_size
		ball.material = _eye_paint
		var eye := MeshInstance3D.new()
		eye.mesh = ball
		eye.position.x = side * 1.7 * eye_size
		add_child(eye)
		_eyes.append(eye)


func _physics_process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if is_over or _caught or not player:
		return
	_pick_zone(player.global_position)
	if not zone or (only_inside and zone.gap_to(player.global_position) > 0.0):
		_close()
		return
	visible = true
	_listen()
	_move_spot(delta)
	_turn(delta)
	_show(player)
	if is_dozing or player.is_respawning or DebugTools.god_mode:
		_seen = 0.0
		return
	if zone.gap_to(player.global_position) <= 0.0 and _is_flying(player):
		distract(player.global_position, DASH_LOOK)
	var was_calm := _seen <= 0.0
	_seen = _seen + delta if is_lit(player) else maxf(_seen - delta, 0.0)
	if was_calm and _seen > 0.0:
		_say(SND_NOTICE)
	if _seen > NOTICE_TIME:
		if zone.back != Vector3.ZERO:
			_send_back(player)
		else:
			_catch(player, &"gaze_caught")


## Гриб далеко, поэтому голос слышно у пятна света
func _say(list: Array[AudioStream]) -> void:
	AudioManager.play_sfx_3d(list.pick_random(), spot + Vector3.UP * 2.0)


func is_lit(player: Player) -> bool:
	var way := player.global_position - spot
	if Vector2(way.x, way.z).length() > radius or absf(way.y) > 3.5:
		return false
	if get_tree().get_nodes_in_group(&"hide_bushes").any(func(bush: Node) -> bool: return bush.hides(player)):
		return false
	return _sees(player.global_position, player)


## Видит ли гриб героя, если тот встанет сюда. Краска и поимка считаются одинаково
func _sees(point: Vector3, player: Player) -> bool:
	var chest := point + Vector3.UP * (0.6 if player.is_crouching else 1.1)
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, chest, COVER, [player.get_rid()])).is_empty()


## Шум: гриб смотрит туда, а не на дорогу
func distract(point: Vector3, time: float) -> void:
	_lure = point
	_lure_left = time


func _listen() -> void:
	for shroom in _shrooms:
		if shroom._sneezed and not _heard.get(shroom, false):
			distract(shroom.global_position, SNEEZE_LOOK)
		_heard[shroom] = shroom._sneezed


func sleep_forever() -> void:
	is_over = true
	for part: Node3D in [_cells, _beam, _lamp, self]:
		part.visible = false


## Второму глазу смотреть некуда: закрыт, следующий раз начнёт сначала
func _close() -> void:
	zone = null
	_seen = 0.0
	for part: Node3D in [_cells, _beam, _lamp, self]:
		part.visible = false


func _turn(delta: float) -> void:
	var way := spot - _home
	if orbit <= 0.0 or Vector2(way.x, way.z).length() < 0.5:
		return
	global_rotation.y = lerp_angle(global_rotation.y, atan2(way.x, way.z), minf(delta * 6.0, 1.0))
	global_position = _home + global_basis.z * orbit


func _is_flying(player: Player) -> bool:
	return player.air_dash_ability.is_dashing or player.glide_ability.is_gliding


func _pick_zone(point: Vector3) -> void:
	var best: Node3D = zone if zone and zone.active else null
	for each: Node3D in get_tree().get_nodes_in_group(zone_group):
		if not each.active:
			continue
		if not best or each.gap_to(point) < best.gap_to(point) - 0.5:
			best = each
	if best != zone:
		zone = best
		if not zone:
			return
		_stop = 0
		_wait = WAKE
		is_dozing = true
		spot = zone.get_child(0).global_position


func _move_spot(delta: float) -> void:
	_lure_left -= delta
	if _lure_left > 0.0:
		is_dozing = false
		spot = spot.move_toward(_lure, speed * 5.0 * delta)
		return
	_wait -= delta
	if _wait > 0.0:
		return
	is_dozing = false
	var goal: Vector3 = zone.get_child(_stop).global_position
	spot = spot.move_toward(goal, (zone.speed if zone.speed > 0.0 else speed) * delta)
	if spot.distance_to(goal) > 0.05:
		return
	_wait = zone.look_time
	_stop += 1
	if _stop >= zone.get_child_count():
		_stop = 0
		if zone.doze_time > 0.0:
			_wait = zone.doze_time
			is_dozing = true


func _paint_cells(player: Player) -> void:
	_tick += 1
	if _tick % CELL_EVERY != 0:
		return
	var space := get_world_3d().direct_space_state
	var count := 0
	var reach := ceili(radius / CELL)
	var middle := (spot / CELL).round() * CELL # Клетки стоят на месте, свет ползёт по ним
	for x in range(-reach, reach + 1):
		for z in range(-reach, reach + 1):
			var at := Vector3(middle.x + x * CELL, spot.y, middle.z + z * CELL)
			if Vector2(at.x - spot.x, at.z - spot.z).length() > radius:
				continue
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 3.5, COVER, [player.get_rid()]))
			if hit and _sees(hit.position, player):
				_cells.multimesh.set_instance_transform(count, Transform3D(Basis.IDENTITY, hit.position + Vector3.UP * 0.05))
				count += 1
	_cells.multimesh.visible_instance_count = count


func _show(player: Player) -> void:
	for part: Node3D in [_cells, _beam, _lamp]:
		part.visible = not is_dozing
	for eye in _eyes:
		eye.scale.y = 0.12 if is_dozing else 1.0
	var tone := CALM.lerp(ANGRY, clampf(_seen / NOTICE_TIME, 0.0, 1.0))
	_paint.albedo_color = Color(tone, 0.55)
	_eye_paint.albedo_color = tone
	_eye_paint.emission = tone
	if not is_dozing:
		_paint_cells(player)
	var ground := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 2.0, spot + Vector3.DOWN * 8.0, 8))
	var floor_spot: Vector3 = (ground.position if ground else spot) + Vector3.UP * 0.08
	var way := (floor_spot - global_position).limit_length(BEAM)
	_beam.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, way.normalized())).scaled_local(Vector3(1, way.length(), 1)), floor_spot - way * 0.5)
	_lamp.global_position = floor_spot + Vector3.UP * 7.0
	_lamp.global_rotation = Vector3(-PI * 0.5, 0, 0)
	_lamp.spot_range = 11.0
	_lamp.spot_angle = rad_to_deg(atan(radius / 7.0))


## Заметил на экзамене: не весь уровень заново, а только этот кусок
func _send_back(player: Player) -> void:
	_caught = true
	_say(SND_CAUGHT)
	caught.emit()
	GameEvents.save_feedback_requested.emit(&"gaze_caught")
	for eye in _eyes:
		eye.scale = Vector3.ONE * 1.4
	player.input_handler.input_enabled = false
	await get_tree().create_timer(0.5).timeout
	await player.return_to(zone.back)
	player.input_handler.input_enabled = true
	_caught = false
	_seen = 0.0
	_stop = 0
	_lure_left = 0.0
	_wait = maxf(zone.doze_time, WAKE)
	is_dozing = true
	spot = zone.get_child(0).global_position


func _catch(player: Player, message: StringName) -> void:
	_caught = true
	_say(SND_CAUGHT)
	caught.emit()
	player.in_cutscene = true
	player.input_handler.input_enabled = false
	GameEvents.save_feedback_requested.emit(message)
	_eye_paint.albedo_color = ANGRY
	_eye_paint.emission = ANGRY
	for eye in _eyes:
		eye.scale = Vector3.ONE * 1.4
	var camera := Camera3D.new()
	add_child(camera)
	camera.global_position = global_position + global_basis * Vector3(0, 1, 26)
	camera.look_at(global_position)
	camera.make_current()
	await get_tree().create_timer(1.8).timeout
	SceneManager.restart_last_level()
