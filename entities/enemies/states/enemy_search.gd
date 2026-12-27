extends State

## Враг дошёл до места, где видел игрока, никого не нашёл и обходит всё вокруг.

@export var search_time: float = 11.0
@export var search_radius: float = 6.0
@export var look_time: float = 1.1 ## Сколько осматривается на каждой точке
@export var look_angle: float = 70.0
@export var speed_factor: float = 1.5 ## Быстрее обычного шага, но не бегом
@export_range(0.0, 1.0) var spot_awareness: float = 0.35 ## Настороженный замечает быстрее спокойного

const POINT_TIMEOUT := 4.0

var enemy: Enemy
var _time_left := 0.0
var _look_left := 0.0
var _point_time := 0.0
var _look_yaw := 0.0
var _center := Vector3.ZERO
var _heading := 0.0
var _points := 0


func enter() -> void:
	enemy = entity as Enemy
	enemy.nav_agent.max_speed = enemy.walk_speed * speed_factor
	enemy.set_move_mode("chase")
	AIDirector.release_slot(enemy)
	AIDirector.return_attack_token(enemy)
	_time_left = search_time + randf_range(-1.5, 1.5)
	_center = AIDirector.last_seen_position
	# Сначала туда, куда игрок убегал. У каждого врага свой угол, чтобы не ходили гуськом
	var away := AIDirector.last_seen_direction
	_heading = atan2(away.z, away.x) if away.length() > 0.1 else randf() * TAU
	_heading += randf_range(-0.7, 0.7)
	_points = 0
	_look_around()
	if enemy.has_node("AlertIndicator"):
		enemy.alert_indicator.play_search()


func physics_update(delta: float) -> void:
	if not is_instance_valid(enemy.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	if enemy.sees_player() and enemy.vision_component.awareness >= spot_awareness:
		transitioned.emit(self, GameConstants.STATE_CHASE)
		return

	_time_left -= delta
	if _time_left <= 0.0:
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return

	if _look_left > 0.0:
		_look_left -= delta
		enemy.nav_agent.set_velocity(Vector3.ZERO)
		var turn := sin((1.0 - _look_left / look_time) * TAU) * deg_to_rad(look_angle)
		enemy.rotation.y = lerp_angle(enemy.rotation.y, _look_yaw + turn, 6.0 * delta)
		enemy.update_movement_animation(delta, true)
		if _look_left <= 0.0:
			_go_to_next_point()
		return

	_point_time += delta
	if enemy.nav_agent.is_navigation_finished() or _point_time > POINT_TIMEOUT:
		_look_around()
		return
	enemy.move_toward_path()
	enemy.handle_rotation(delta)
	enemy.update_movement_animation(delta)


func _look_around() -> void:
	_look_left = look_time
	_look_yaw = enemy.rotation.y


func _go_to_next_point() -> void:
	_point_time = 0.0
	var map := enemy.nav_agent.get_navigation_map()
	for attempt in 8:
		var angle := _heading + randf_range(-0.4, 0.4)
		var wanted := _center + Vector3(cos(angle), 0.0, sin(angle)) * randf_range(0.5, 1.0) * search_radius
		_heading += TAU * 0.38
		var point := NavigationServer3D.map_get_closest_point(map, wanted)
		if point.distance_to(wanted) < 1.5 and point.distance_to(enemy.global_position) > 1.2:
			enemy.nav_agent.target_position = point
			return
	_look_around()
