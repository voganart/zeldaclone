extends State

@export var stuck_threshold: float = 2.0
@export var idle_chance: float = 0.8
@export var heal_rate: float = 1.0 ## ХП в секунду

var time_stuck: float = 0.0
var _progress_from := Vector3.INF
var enemy: Enemy

func enter() -> void:
	enemy = entity as Enemy
	enemy.nav_agent.max_speed = enemy.walk_speed
	enemy.set_combat_music(false)
	AIDirector.release_slot(enemy)
	time_stuck = 0.0
	_set_random_patrol_target()
	
	# Убеждаемся в базовом состоянии
	enemy.set_tree_state("alive")
	enemy.set_move_mode("normal")

func physics_update(delta: float) -> void:
	# Бросил погоню, но игрок сам подошёл вплотную и до него можно дойти
	var force_aggro := false
	if enemy.frustrated_cooldown > 0 and is_instance_valid(enemy.player):
		var player_pos := enemy.player.global_position
		if enemy.global_position.distance_to(player_pos) < 3.0:
			var path := _path_to(player_pos)
			force_aggro = not path.is_empty() and path[-1].distance_to(player_pos) < 1.0

	if enemy.frustrated_cooldown <= 0 or force_aggro:
		if enemy.vision_component.has_noticed(enemy.player):
			transitioned.emit(self, GameConstants.STATE_CHASE)
			return
	
	# !!! ИЗМЕНЕНИЕ: Лечимся медленно, используя heal_rate !!!
	if enemy.health_component and enemy.health_component.current_health < enemy.health_component.max_health:
		enemy.health_component.heal(heal_rate * delta)

	# Судим по пройденному, а не по скорости: прыгун у препятствия скачет, но не двигается
	time_stuck += delta
	if enemy.global_position.distance_to(_progress_from) > 0.5:
		_progress_from = enemy.global_position
		time_stuck = 0.0
	if time_stuck > stuck_threshold:
		time_stuck = 0.0
		_set_random_patrol_target()
		return

	if enemy.nav_agent.is_navigation_finished():
		if randf() < idle_chance:
			transitioned.emit(self, "idle")
		else:
			_set_random_patrol_target()
		return

	enemy.move_toward_path()
	enemy.handle_rotation(delta)
	enemy.update_movement_animation(delta)

func _set_random_patrol_target() -> void:
	var box_center = enemy.patrol_origin
	var extents = Vector3(enemy.fallback_patrol_radius, 0, enemy.fallback_patrol_radius)
	var use_box_area = false

	if enemy.patrol_zone:
		var shape_node = enemy.patrol_zone.get_node_or_null("CollisionShape3D")
		if shape_node and shape_node.shape is BoxShape3D:
			var box_shape = shape_node.shape as BoxShape3D
			box_center = shape_node.global_transform.origin
			extents = box_shape.size * 0.5
			use_box_area = true

	for i in range(10):
		var random_offset: Vector3
		if use_box_area:
			random_offset = Vector3(
				randf_range(-extents.x, extents.x),
				0,
				randf_range(-extents.z, extents.z)
			)
		else:
			var angle = randf() * TAU
			var distance = sqrt(randf()) * enemy.fallback_patrol_radius
			random_offset = Vector3(cos(angle), 0, sin(angle)) * distance

		var candidate = box_center + random_offset
		var nav_map = enemy.nav_agent.get_navigation_map()
		var valid_point = NavigationServer3D.map_get_closest_point(nav_map, candidate)
		# Ближайшая точка навигации может оказаться за стеной — вне своей области не гуляем
		if use_box_area and (absf(valid_point.x - box_center.x) > extents.x or absf(valid_point.z - box_center.z) > extents.z):
			continue
		if use_box_area and not _is_path_inside(valid_point, box_center, extents):
			continue
		if valid_point.distance_squared_to(enemy.global_position) > 0.25:
			enemy.nav_agent.target_position = valid_point
			return

func _path_to(target: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(enemy.nav_agent.get_navigation_map(), enemy.global_position, target, true)

# Точка внутри области, а дорога к ней может вести наружу, в обход стены
func _is_path_inside(target: Vector3, center: Vector3, extents: Vector3) -> bool:
	for point in _path_to(target):
		if absf(point.x - center.x) > extents.x + 0.5 or absf(point.z - center.z) > extents.z + 0.5:
			return false
	return true
