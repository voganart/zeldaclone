class_name VisionComponent
extends Node3D

@export_group("Detection")
@export var sight_range: float = 10.0
@export var lost_sight_range: float = 15.0
@export_range(0, 360) var sight_angle: float = 120.0
@export var proximity_detection_range: float = 3.0
@export var quiet_hear_range: float = 1.2 ## Слышит со спины, если игрок стоит или идёт шагом
@export var crouch_hear_range: float = 0.6 ## То же, если игрок крадётся
@export_range(0.1, 1.0) var crouch_sight_factor: float = 0.65 ## Доля дальности зрения против присевшего
@export var notice_time: float = 0.55 ## Сколько секунд надо быть на виду, чтобы враг заметил
@export var lose_notice_time: float = 1.2 ## За сколько успокаивается, потеряв из виду
@export var show_indicator: bool = true ## Показывать обзор на земле, пока игрок крадётся
@export var indicator_always: bool = false ## Показывать обзор всегда
@export var eye_height_offset: float = 1.0
@export var player_height_offset: float = 0.5
@export var player_head_offset: float = 1.25 ## Стоящего выдаёт голова над низкой стеной
@export var scan_interval: float = 0.2
@export var debug_vision: bool = false

# Кэшированные ссылки на дебаг-меши
var _debug_sight_mesh: MeshInstance3D
var _debug_proximity_mesh: MeshInstance3D
var _debug_container: Node3D

const INDICATOR := preload("res://entities/enemies/components/VisionIndicator/VisionIndicator.tscn")

const GROUP := &"vision" # По этой группе глаз в HUD узнаёт, кто смотрит на игрока

const GROUP_SEE_THROUGH := &"see_through"

signal noticed ## Игрок пробыл на виду достаточно долго

var awareness: float = 0.0 ## 0 — спокоен, 1 — заметил игрока
var _can_see_player: bool = false
var _scan_timer: Timer
var player_target: Node3D 
var watch_area: Area3D ## Пока игрок вне этой области, враг его не замечает

@onready var actor: Node3D = _find_actor()

func _find_actor() -> Node3D:
	var p = get_parent()
	# Если компонент лежит прямо в Enemy
	if p is CharacterBody3D: return p
	# Если компонент лежит в Enemy/Components
	if p and p.get_parent() is CharacterBody3D: return p.get_parent()
	return null
	
func _ready() -> void:
	add_to_group(GROUP)
	_scan_timer = Timer.new()
	_scan_timer.wait_time = scan_interval + randf_range(-0.05, 0.05)
	_scan_timer.autostart = true
	_scan_timer.one_shot = false
	_scan_timer.timeout.connect(_perform_scan)
	add_child(_scan_timer)
	
	player_target = get_tree().get_first_node_in_group("player")
	
	if show_indicator and actor.has_method("is_unaware"):
		var indicator: VisionIndicator = INDICATOR.instantiate()
		indicator.vision = self
		indicator.enemy = actor
		indicator.always_visible = indicator_always
		add_child(indicator)
	
	if debug_vision:
		_setup_debug_meshes()

func _process(delta: float) -> void:
	_update_awareness(delta)
	if debug_vision:
		if not _debug_container:
			_setup_debug_meshes()
		_update_debug_meshes()
	elif _debug_container:
		_debug_container.visible = false

# Вплотную враг понимает, что происходит, вдвое быстрее
func _update_awareness(delta: float) -> void:
	if not _can_see_player or not is_instance_valid(player_target):
		awareness = move_toward(awareness, 0.0, delta / lose_notice_time)
		return
	var close := actor.global_position.distance_to(player_target.global_position) <= proximity_detection_range
	var was_unaware := awareness < 1.0
	awareness = move_toward(awareness, 1.0, delta / (notice_time * (0.5 if close else 1.0)))
	if was_unaware and awareness >= 1.0:
		noticed.emit()

## Игрок был на виду достаточно долго, чтобы спокойный враг его заметил
func has_noticed(target: Node3D) -> bool:
	return awareness >= 1.0 and can_see_target(target)

## Бег слышно дальше, чем шаг. В бою враг слышит в полную силу
func get_hear_range() -> float:
	if not _is_calm():
		return proximity_detection_range
	if not is_instance_valid(player_target) or not player_target is Player:
		return quiet_hear_range
	if player_target.is_crouching:
		return crouch_hear_range
	var speed := Vector2(player_target.velocity.x, player_target.velocity.z).length()
	var noise := smoothstep(player_target.base_speed * 1.1, player_target.run_speed * 0.95, speed)
	return lerpf(quiet_hear_range, proximity_detection_range, noise)

func _is_calm() -> bool:
	return actor.has_method("is_unaware") and actor.is_unaware()

## Присевшего спокойный враг замечает с меньшего расстояния
func get_sight_range() -> float:
	if _is_calm() and player_target is Player and player_target.is_crouching:
		return sight_range * crouch_sight_factor
	return sight_range

func can_see_target(target: Node3D) -> bool:
	if not is_instance_valid(target): return false
	if target != player_target: return _check_vision_logic(target)
	return _can_see_player

func _perform_scan() -> void:
	if not is_instance_valid(player_target):
		player_target = get_tree().get_first_node_in_group("player")
		_can_see_player = false
		return
	_can_see_player = _check_vision_logic(player_target)

func _check_vision_logic(target: Node3D) -> bool:
	if not is_instance_valid(target): return false
	
	if watch_area and not actor.is_in_combat() and not watch_area.overlaps_body(target):
		return false

	var owner_pos = actor.global_position
	var dist = owner_pos.distance_to(target.global_position)
	
	# 1. Если цель дальше максимального зрения - сразу нет
	if dist > get_sight_range(): return false
	
	# 2. Проверка "Ближней зоны" (Proximity)
	# Если враг очень близко (даже со спины), считаем, что он "слышит" или "чувствует"
	var in_proximity = dist <= get_hear_range()
	
	# 3. Если НЕ в ближней зоне, проверяем угол обзора (Конус зрения)
	if not in_proximity:
		var direction_to_target = (target.global_position - owner_pos).normalized()
		
		# ВАЖНО: Твои модели смотрят в +Z, поэтому используем basis.z без минуса
		var forward_vector = actor.global_transform.basis.z 
		
		var angle_to_target = rad_to_deg(forward_vector.angle_to(direction_to_target))
		
		# Если угол больше половины FOV - цель не видно
		if angle_to_target > sight_angle / 2.0:
			return false

	# 4. Raycast (Проверка стен)
	# Делаем это в последнюю очередь, так как это самая дорогая операция.
	# Если мы здесь, значит цель либо в конусе зрения, либо очень близко.
	if _is_in_line_of_sight(target, player_height_offset):
		return true
	return target is Player and not target.is_crouching and _is_in_line_of_sight(target, player_head_offset)

func _is_in_line_of_sight(target: Node3D, target_height: float) -> bool:
	var space_state = get_world_3d().direct_space_state
	var origin_pos = actor.global_position + Vector3(0, eye_height_offset, 0)
	var target_pos = target.global_position + Vector3(0, target_height, 0)
	
	var query = PhysicsRayQueryParameters3D.create(origin_pos, target_pos)
	var excluded: Array[RID] = [actor.get_rid()]
	
	# Стекло, ящики, лут и другие враги не закрывают обзор — пропускаем их
	for i in 4:
		query.exclude = excluded
		var result = space_state.intersect_ray(query)
		if not result: return false
		var collider = result.collider
		if collider == target: return true
		if collider is RigidBody3D or (collider is Node and (collider.is_in_group(GameConstants.GROUP_ENEMIES) or collider.is_in_group(GROUP_SEE_THROUGH))):
			excluded.append(result.rid)
			continue
		return false
	return false

# --- ДЕБАГ ВИЗУАЛИЗАЦИЯ ---

func _setup_debug_meshes() -> void:
	# Если контейнер уже есть, не создаем новый
	if _debug_container: return

	_debug_container = Node3D.new()
	_debug_container.name = "VisionDebugVisuals"
	add_child(_debug_container)
	
	# !!! ФИКС: Делаем контейнер независимым от вращения и скейла врага
	_debug_container.top_level = true 

	# Сфера основного зрения (Красная - дальний радиус)
	_debug_sight_mesh = MeshInstance3D.new()
	var s_mesh = SphereMesh.new()
	s_mesh.radius = 1.0 
	s_mesh.height = 2.0
	_debug_sight_mesh.mesh = s_mesh
	
	var mat_sight = StandardMaterial3D.new()
	mat_sight.transparency = StandardMaterial3D.TRANSPARENCY_ALPHA
	mat_sight.albedo_color = Color(1, 0, 0, 0.05) 
	mat_sight.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	_debug_sight_mesh.material_override = mat_sight
	_debug_container.add_child(_debug_sight_mesh)

	# Сфера близости (Зеленая - ближний радиус)
	_debug_proximity_mesh = MeshInstance3D.new()
	var p_mesh = SphereMesh.new()
	p_mesh.radius = 1.0
	p_mesh.height = 2.0
	_debug_proximity_mesh.mesh = p_mesh
	
	var mat_prox = StandardMaterial3D.new()
	mat_prox.transparency = StandardMaterial3D.TRANSPARENCY_ALPHA
	mat_prox.albedo_color = Color(0, 1, 0, 0.1) 
	mat_prox.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	_debug_proximity_mesh.material_override = mat_prox
	_debug_container.add_child(_debug_proximity_mesh)

func _update_debug_meshes() -> void:
	if not _debug_container: return
	
	# !!! ФИКС: Ручная синхронизация позиции с актером
	if is_instance_valid(actor):
		_debug_container.global_position = actor.global_position
	else:
		_debug_container.visible = false
		return
	
	_debug_container.visible = true
	var offset = Vector3(0, eye_height_offset, 0)
	
	# Позиция сфер локально внутри контейнера (с учетом высоты глаз)
	_debug_sight_mesh.position = offset
	_debug_proximity_mesh.position = offset
	
	# Масштабируем сферы под радиусы
	_debug_sight_mesh.scale = Vector3.ONE * sight_range
	_debug_proximity_mesh.scale = Vector3.ONE * proximity_detection_range
	
func _exit_tree() -> void:
	if _debug_container:
		_debug_container.queue_free()
