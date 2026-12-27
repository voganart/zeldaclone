class_name PiranhaWater
extends Node3D

## Пираньи в воде. Рядом с игроком время от времени выпрыгивает стайка — предупреждение
## без урона. Упавшего в воду окружает и кусает вся стая.

@export var piranha_scene: PackedScene
@export var school_size := 8 ## Рыбок всего, столько же кусает упавшего
@export var interval_min := 2.5
@export var interval_max := 5.0
@export var near_distance := 3.5 ## Выпрыгивают не ближе и не дальше от игрока
@export var far_distance := 10.0
@export var bite_time := 1.3 ## Сколько стая кусает упавшего
@export_flags_3d_physics var land_mask := 8 | 64 | 256 ## Над чем прыгать нельзя

var _fish: Array[Piranha] = []
var _timer := 2.0
var _attacking := false


func _ready() -> void:
	for i in school_size:
		var fish: Piranha = piranha_scene.instantiate()
		add_child(fish)
		_fish.append(fish)


func _physics_process(delta: float) -> void:
	if _attacking:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = randf_range(interval_min, interval_max)
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D
	if player:
		_jump_near(player.global_position)


## Стая окружает игрока и кусает по очереди. Урон и возврат на остров — у игрока.
func devour(player: Node3D) -> void:
	_attacking = true
	var center := player.global_position
	center.y = global_position.y
	var start := randf() * TAU
	for i in _fish.size():
		if _fish[i].busy:
			continue
		var angle := start + TAU * i / _fish.size()
		_circle_and_bite(_fish[i], center, angle, 0.12 * (i % 4))
	# Кусают, пока экран не потемнеет
	await get_tree().create_timer(bite_time + 0.3).timeout
	_attacking = false
	_timer = interval_min


func _circle_and_bite(fish: Piranha, center: Vector3, angle: float, delay: float) -> void:
	while _attacking:
		var from := center + Vector3(cos(angle), 0.0, sin(angle)) * randf_range(1.2, 1.5)
		angle += PI * randf_range(0.75, 1.05)
		var to := center + Vector3(cos(angle), 0.0, sin(angle)) * randf_range(0.7, 1.1)
		await fish.leap(from, to, randf_range(0.55, 1.0), randf_range(0.42, 0.55), 2, delay, -6.0)
		if not is_inside_tree():
			return
		delay = randf_range(0.0, 0.08)


func _jump_near(around: Vector3) -> void:
	var angle := _camera_side_angle()
	for attempt in 24:
		var dir_angle := angle + randf_range(-0.8, 0.8)
		var from := around + Vector3(sin(dir_angle), 0.0, cos(dir_angle)) * randf_range(near_distance, far_distance)
		from.y = global_position.y
		var heading := randf() * TAU
		var step := Vector3(sin(heading), 0.0, cos(heading)) * randf_range(1.6, 2.2)
		if not _is_open_water(from) or not _is_open_water(from + step) or not _is_open_water(from + step * 0.5):
			continue
		if not _is_seen(from + step * 0.5 + Vector3.UP * 0.8):
			continue
		var side := step.normalized().cross(Vector3.UP)
		for i in randi_range(2, 3):
			if _fish[i].busy:
				continue
			var shift := side * (i - 1) * 0.55 - step * 0.12 * i
			_fish[i].leap(from + shift, from + shift + step, randf_range(1.1, 1.6), 0.95, 3, i * 0.16)
		return


# Прыгаем там, куда смотрит камера, иначе игрок рыб не увидит
func _camera_side_angle() -> float:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return randf() * TAU
	var forward := -camera.global_basis.z
	return atan2(forward.x, forward.z)


func _is_seen(point: Vector3) -> bool:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return true
	if not camera.is_position_in_frustum(point):
		return false
	var query := PhysicsRayQueryParameters3D.create(camera.global_position, point, land_mask)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _is_open_water(point: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.8
	shape.height = 3.0
	query.shape = shape
	query.transform.origin = point + Vector3.UP * 0.8
	query.collision_mask = land_mask
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
