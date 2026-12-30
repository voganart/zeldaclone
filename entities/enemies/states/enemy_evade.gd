extends State

## Укусил или вырвался из-под ударов — отскочил и заходит с другого бока.
## Чужих отходов сразу много не бывает: очередь ведёт AIDirector.may_withdraw()

@export var hop_speed: float = 8.0
@export var hop_time: float = 0.26
@export var flank_angle_min: float = 40.0 ## На сколько градусов вокруг игрока сместится
@export var flank_angle_max: float = 100.0
@export var timeout: float = 1.3
@export var arrive_distance: float = 0.6
@export_range(0.0, 1.0) var rush_chance: float = 0.55 ## Эхо II: после отскока — ложный замах и рывок

const RUSH_RANK := 2
const MAX_OFF_MESH := 0.5 ## Дальше от навмеша — обрыв или стена

var enemy: Enemy
var _time := 0.0
var _target := Vector3.ZERO
var _has_target := false

func enter() -> void:
	enemy = entity as Enemy
	_time = 0.0
	enemy.nav_agent.set_velocity(Vector3.ZERO)
	enemy.set_move_mode("chase")
	AIDirector.release_slot(enemy)
	if is_instance_valid(enemy.player):
		_pick_target()
		_hop()

func physics_update(delta: float) -> void:
	if not is_instance_valid(enemy.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	_time += delta
	enemy.handle_rotation(delta, enemy.player.global_position, enemy.combat_rotation_speed)
	enemy.update_movement_animation(delta)
	if _time < hop_time:
		return
	var gap := (_target - enemy.global_position).slide(Vector3.UP).length()
	if not _has_target or gap < arrive_distance or _time > timeout:
		_return_to_fight()
		return
	enemy.nav_agent.max_speed = enemy.run_speed
	enemy.move_toward_path()

func _return_to_fight() -> void:
	enemy.nav_agent.set_velocity(Vector3.ZERO)
	if PlayerData.echo_rank >= RUSH_RANK and randf() < rush_chance:
		enemy.attack_component.rush_next = true
	transitioned.emit(self, GameConstants.STATE_COMBAT_STANCE)

# Место сбоку от игрока; если там обрыв или стена — с другой стороны, потом просто назад
func _pick_target() -> void:
	var center := enemy.player.global_position
	var away := (enemy.global_position - center).slide(Vector3.UP).normalized()
	var turn := deg_to_rad(randf_range(flank_angle_min, flank_angle_max)) * (1.0 if randf() < 0.5 else -1.0)
	_has_target = false
	for angle: float in [turn, -turn, 0.0]:
		var wanted := center + away.rotated(Vector3.UP, angle) * enemy.attack_component.tactical_retreat_distance
		wanted.y = enemy.global_position.y
		var place := _on_mesh(wanted)
		if place != Vector3.INF:
			_target = place
			_has_target = true
			enemy.nav_agent.target_position = place
			return

func _hop() -> void:
	var away := (enemy.global_position - enemy.player.global_position).slide(Vector3.UP).normalized()
	if _has_target:
		var side := (_target - enemy.global_position).slide(Vector3.UP).normalized()
		away = (away + side * 0.7).normalized()
	var length := hop_speed * hop_time
	if _on_mesh(enemy.global_position + away * length * 0.5) == Vector3.INF \
			or _on_mesh(enemy.global_position + away * (length + 0.5)) == Vector3.INF:
		return
	enemy.leap(away * hop_speed, hop_time)
	VfxPool.spawn_effect(5, enemy.global_position)

func _on_mesh(wanted: Vector3) -> Vector3:
	var place := NavigationServer3D.map_get_closest_point(enemy.nav_agent.get_navigation_map(), wanted)
	if Vector2(place.x - wanted.x, place.z - wanted.z).length() > MAX_OFF_MESH or absf(place.y - wanted.y) > 1.2:
		return Vector3.INF
	return place
