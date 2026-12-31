extends Node3D

signal cleared

const SKILL_PICKUP_INDEX = 2 # Место SkillPickup в ItemPool
const BOSS_ID := "%s_boss" # До босса дошли: погиб — начинаешь сразу с него
const ECHO_WAVE := 2 # Столько врагов добавляет к волне каждая ступень Эха
const SPAWN_CLEARANCE := 1.1 # Свободный радиус вокруг портала обычного врага
const SPAWN_OBSTACLES := 8 | 64 | 128 | 256 # Окружение, стены, камни и деревья, препятствия
const SPAWN_LIFT := 0.35 # Зазор над землёй, чтобы кочки не считались препятствием
const SPAWN_SEARCH_RADIUS := 6.0 # Случайные места, кроме расставленных отметок

@export var enemy_scene_to_spawn: PackedScene
@export var portal_scene: PackedScene
@export var total_enemies_to_kill: int = 3 # Используется, если waves пуст
@export var max_active_enemies: int = 2 # Сколько одновременно на арене

@export_group("Waves")
@export var waves: Array[int] = [] # Количество врагов в каждой волне
@export var wave_delay: float = 1.5
@export var wave_enemy_scenes: Array[PackedScene] = [] # Враг для каждой волны (иначе enemy_scene_to_spawn)
@export var wave_portal_scales: Array[float] = [] # Размер портала для каждой волны (иначе 1)

@export_group("Reward")
@export var reward_node: Node3D # Скрыт до победы (например, сундук)
@export var persistent_id: StringName # Если задан — арена проходится один раз
@export var reward_ability: StringName # Способность, которая появится в центре после победы

var active_enemies: int = 0
var enemies_spawned_total: int = 0
var enemies_killed: int = 0
var is_active: bool = false
var is_cleared: bool = false
var current_wave: int = 0
var _last_spawn_position: Vector3 = Vector3.INF

@onready var barriers = $Barriers
@onready var dressing: Node3D = get_node_or_null("Dressing")
@onready var spawn_positions = $SpawnPositions.get_children()

func _ready():
	# Скрываем барьеры в начале
	if barriers: barriers.visible = false
	# Отключаем коллизию барьеров (если они StaticBody)
	_set_barriers_collision(false)

	if not persistent_id.is_empty() and SaveManager.is_persistent_id_complete(PlayerData.visit_id(persistent_id)):
		is_cleared = true
	_set_reward_visible(is_cleared)
	if is_cleared:
		if dressing: dressing.hide_ring()
		_spawn_reward_ability.call_deferred()

	$TriggerArea.body_entered.connect(_on_player_entered)

func _on_player_entered(body):
	if is_active or is_cleared: return
	if body.is_in_group("player"):
		start_battle()

func start_battle():
	print("Arena Started!")
	is_active = true

	# Включаем барьеры
	if barriers: barriers.visible = true
	_set_barriers_collision(true)
	if dressing: dressing.set_active(true)

	_start_wave(waves.size() - 1 if _is_boss_reached() else 0)

func _start_wave(index: int):
	current_wave = index
	enemies_spawned_total = 0
	enemies_killed = 0
	if _is_boss_wave(index) and not _is_boss_reached():
		if SaveManager.complete_persistent_id(_boss_id()):
			GameEvents.save_feedback_requested.emit(&"save_autosaved")
	_try_spawn_next()

# Последняя волна из одного врага — это босс
func _is_boss_wave(index: int) -> bool:
	return not persistent_id.is_empty() and waves.size() > 1 and index == waves.size() - 1 and waves[index] == 1

func _boss_id() -> StringName:
	return PlayerData.visit_id(StringName(BOSS_ID % persistent_id))

func _is_boss_reached() -> bool:
	return _is_boss_wave(waves.size() - 1) and SaveManager.is_persistent_id_complete(_boss_id())

func _get_wave_size() -> int:
	if waves.is_empty():
		return total_enemies_to_kill
	# В Эхе волны больше, но одиночка (босс) так и остаётся одиночкой
	return waves[current_wave] + (PlayerData.echo_rank * ECHO_WAVE if waves[current_wave] > 1 else 0)

func _try_spawn_next():
	# Пока не достигли лимита спавна и лимита активных
	while active_enemies < max_active_enemies + PlayerData.echo_rank and enemies_spawned_total < _get_wave_size():
		_spawn_one_enemy()
		await get_tree().create_timer(0.5).timeout # Небольшая пауза между спавнами
		if not is_inside_tree(): return

func _spawn_one_enemy():
	if not portal_scene: return

	enemies_spawned_total += 1
	active_enemies += 1

	# Создаем ПОРТАЛ
	var portal = portal_scene.instantiate()
	portal.enemy_scene = enemy_scene_to_spawn
	if current_wave < wave_enemy_scenes.size() and wave_enemy_scenes[current_wave]:
		portal.enemy_scene = wave_enemy_scenes[current_wave]
	if current_wave < wave_portal_scales.size():
		portal.portal_scale = wave_portal_scales[current_wave]
	add_child(portal)
	portal.global_position = _pick_spawn_position(SPAWN_CLEARANCE * portal.portal_scale)

	# Подписываемся на спавн врага из портала
	portal.enemy_spawned.connect(_on_enemy_spawned_from_portal)

	# Запускаем
	portal.spawn()

# Случайная точка, где враг не окажется в камне или в стене
func _pick_spawn_position(clearance: float) -> Vector3:
	var points: Array[Vector3] = []
	for node in spawn_positions:
		points.append(node.global_position)
	# Отметок может не хватить: часть закрыта камнями, а боссу нужно больше места
	var height: float = spawn_positions[0].position.y
	for i in 24:
		var offset := Vector2.from_angle(randf() * TAU) * SPAWN_SEARCH_RADIUS * sqrt(randf())
		points.append(to_global(Vector3(offset.x, height, offset.y)))
	points.shuffle()
	for point in points:
		if not point.is_equal_approx(_last_spawn_position) and _is_spawn_free(point, clearance):
			_last_spawn_position = point
			return point
	return to_global(Vector3(0.0, height, 0.0))

func _is_spawn_free(point: Vector3, clearance: float) -> bool:
	var ground := PhysicsRayQueryParameters3D.create(point + Vector3.UP, point + Vector3.DOWN * 3.0, 8)
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(ground)
	if hit.is_empty():
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = clearance
	query.shape = sphere
	query.collision_mask = SPAWN_OBSTACLES
	query.transform.origin = hit.position + Vector3.UP * (clearance + SPAWN_LIFT)
	return space.intersect_shape(query, 1).is_empty()

func _on_enemy_spawned_from_portal(enemy):
	# Босс вступает в бой сразу, на каком бы краю арены ни появился
	if enemy.has_method("start_fight"):
		enemy.start_fight()
	elif enemy.has_method("hear_alert"):
		# На арене враг знает об игроке сразу, а не стоит к нему спиной
		enemy.hear_alert(get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER))
	# Подписываемся на смерть врага
	if enemy.has_signal("died"):
		enemy.died.connect(_on_enemy_died)

func _on_enemy_died():
	active_enemies -= 1
	enemies_killed += 1

	if enemies_killed < _get_wave_size():
		_try_spawn_next()
	elif current_wave + 1 < waves.size():
		await get_tree().create_timer(wave_delay).timeout
		if not is_inside_tree(): return
		_start_wave(current_wave + 1)
	else:
		end_battle()

func end_battle():
	print("Arena Cleared!")
	is_active = false
	is_cleared = true

	# Убираем барьеры
	if barriers: barriers.visible = false
	_set_barriers_collision(false)
	if dressing: dressing.set_active(false)

	_set_reward_visible(true)
	_spawn_reward_ability()
	if not persistent_id.is_empty():
		SaveManager.complete_persistent_id(PlayerData.visit_id(persistent_id))
	cleared.emit()

func _spawn_reward_ability() -> void:
	if reward_ability.is_empty() or PlayerData.is_ability_unlocked(reward_ability):
		return
	var pickup = ItemPool.spawn_item(SKILL_PICKUP_INDEX, global_position + Vector3.UP * 1.5)
	if pickup:
		pickup.set_ability_id(reward_ability)

func _set_reward_visible(value: bool):
	if not reward_node: return
	reward_node.visible = value
	reward_node.process_mode = Node.PROCESS_MODE_INHERIT if value else Node.PROCESS_MODE_DISABLED

func _set_barriers_collision(enabled: bool):
	if not barriers: return

	# Запускаем рекурсивный поиск по всему дереву узлов внутри Barriers
	_apply_collision_recursive(barriers, enabled)

func _apply_collision_recursive(node: Node, enabled: bool):
	# 1. Если это CSG (включая CSGPolygon3D)
	if node is CSGShape3D:
		node.use_collision = enabled

	# 2. Если это StaticBody3D (обычные меши)
	elif node is CollisionObject3D:
		for sub_child in node.get_children():
			if sub_child is CollisionShape3D or sub_child is CollisionPolygon3D:
				sub_child.set_deferred("disabled", not enabled)

	# Рекурсия: заходим во всех детей текущего узла
	for child in node.get_children():
		_apply_collision_recursive(child, enabled)
