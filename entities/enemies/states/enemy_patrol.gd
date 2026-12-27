extends State

@export var stuck_threshold: float = 2.0
@export var idle_chance: float = 0.8
@export var heal_rate: float = 1.0 ## ХП в секунду

var time_stuck: float = 0.0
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
	var force_aggro = false
	if is_instance_valid(enemy.player):
		var dist = enemy.global_position.distance_to(enemy.player.global_position)
		if dist < 3.0:
			enemy.nav_agent.target_position = enemy.player.global_position
			if enemy.nav_agent.is_target_reachable():
				force_aggro = true

	if enemy.frustrated_cooldown <= 0 or force_aggro:
		if enemy.vision_component.has_noticed(enemy.player):
			transitioned.emit(self, GameConstants.STATE_CHASE)
			return
	
	# !!! ИЗМЕНЕНИЕ: Лечимся медленно, используя heal_rate !!!
	if enemy.health_component and enemy.health_component.current_health < enemy.health_component.max_health:
		enemy.health_component.heal(heal_rate * delta)

	if enemy.velocity.length() < 0.1:
		time_stuck += delta
	else:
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
		if valid_point.distance_squared_to(enemy.global_position) > 0.25:
			enemy.nav_agent.target_position = valid_point
			return
