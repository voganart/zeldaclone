@tool
extends CharacterBody3D

## Снежный ком: толкай телом, перекат и удар толкают сильнее. Ветер сдувает, упал — ждёт на старте.

const PUSH_SPEED := 3.2
const KICK_SPEED := 7.0
const DRAG := 3.0

@export var radius := 1.1

var is_locked := false ## Лёг на плиту

var _home := Vector3.ZERO
var _mesh := MeshInstance3D.new()


func _ready() -> void:
	collision_layer = 8 | 16
	collision_mask = 8 | 64
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = 12
	ball.rings = 6
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.93, 0.97, 1.0)
	ball.material = paint
	_mesh.mesh = ball
	_mesh.position.y = radius
	add_child(_mesh)
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = radius
	shape.position.y = radius
	add_child(shape)
	_home = global_position


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or is_locked:
		return
	var speed := velocity.slide(Vector3.UP).move_toward(Vector3.ZERO, DRAG * delta)
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if player:
		var way := (global_position - player.global_position).slide(Vector3.UP)
		var near := way.length() < radius + 0.95 and absf(global_position.y - player.global_position.y) < 1.2
		if near and way.normalized().dot(player.global_basis.z) > 0.4 and player.get_movement_vector().length() > 0.2:
			var power := KICK_SPEED if player.is_rolling else PUSH_SPEED
			if speed.length() < power:
				speed = way.normalized() * power
	for plug in get_tree().get_nodes_in_group(&"ice_plugs"):
		speed += plug.wind_at(global_position) * delta * 3.0
	velocity = speed + Vector3.UP * (velocity.y - 20.0 * delta)
	move_and_slide()
	if speed.length() > 0.05:
		_mesh.global_rotate(Vector3.UP.cross(speed).normalized(), speed.length() * delta / radius)
	if global_position.y < _home.y - 10.0:
		global_position = _home
		velocity = Vector3.ZERO


func take_damage(_amount: float, knockback: Vector3 = Vector3.ZERO, _is_heavy: bool = false) -> void:
	if not is_locked:
		velocity = knockback.slide(Vector3.UP).normalized() * KICK_SPEED
