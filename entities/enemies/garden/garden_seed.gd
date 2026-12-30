extends "garden_shot.gd"

## Семечко Вьюколайца: летит по прямой, стена его останавливает. Удар вовремя отправляет назад

const LIFE := 2.6
const BODY := Vector2(0.15, 1.35) ## От ступней до макушки героя
const BODY_RADIUS := 0.32

var _way := Vector3.FORWARD
var _speed := 13.0
var _radius := 0.17
var _damage := 1.0
var _burst := {}
var _time := 0.0
var _passed := false


func setup(from_whom: Node3D, way: Vector3, speed: float, radius: float, damage: float, burst: Dictionary) -> void:
	shooter = from_whom
	_way = way
	_speed = speed
	_radius = radius
	_damage = damage
	_burst = burst


func _ready() -> void:
	var view := LOOK.ball(_radius, LOOK.SEED)
	view.basis = Basis.looking_at(_way).scaled_local(Vector3(0.75, 0.75, 1.35))
	add_child(view)


func _physics_process(delta: float) -> void:
	if deflected:
		fly_back(delta)
		return
	_time += delta
	if try_deflect():
		return
	var from := global_position
	var to := from + _way * _speed * delta
	global_position = to
	_touch_player(from, to)
	if is_queued_for_deletion():
		return
	var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WALLS))
	if wall or _time > LIFE:
		if wall:
			VfxPool.spawn_effect(8, wall.position)
		vanish()


func _touch_player(from: Vector3, to: Vector3) -> void:
	var player := get_player()
	if not player or _passed or _burst.hit:
		return
	var feet := player.global_position
	var top := BODY.y * (0.6 if player.is_crouching or player.is_rolling else 1.0)
	var near := Geometry3D.get_closest_points_between_segments(from, to, feet + Vector3.UP * BODY.x, feet + Vector3.UP * top)
	if near[0].distance_to(near[1]) > _radius + BODY_RADIUS:
		return
	_passed = true
	if player.is_invincible: # Перекат: пролетело насквозь, засчитан точный уворот
		player.take_damage(_damage, Vector3.ZERO)
		return
	_burst.hit = true
	hurt_player(player, _damage, from, 4.0)
	vanish()
