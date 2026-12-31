extends Node3D

## Шип Цветка: летит по прямой низко над полом. Перекат и прыжок его пропускают.

signal reached(from: Vector3)

const HEIGHT := 0.55
const RADIUS := 0.38 ## Шип вместе с толщиной героя
const BODY := Vector2(0.1, 1.3) # От ступней до макушки героя

static var _mesh: CylinderMesh

var _way := Vector3.FORWARD
var _speed := 8.0
var _left := 12.0
var _passed := false


func launch(way: Vector3, speed: float, distance: float, paint: Material) -> void:
	_way = way
	_speed = speed
	_left = distance
	if not _mesh:
		_mesh = CylinderMesh.new()
		_mesh.top_radius = 0.0
		_mesh.bottom_radius = 0.17
		_mesh.height = 0.95
		_mesh.radial_segments = 7
		_mesh.rings = 1
	var view := MeshInstance3D.new()
	view.mesh = _mesh
	view.material_override = paint
	view.basis = Basis(Vector3.UP.cross(way).normalized(), PI / 2.0)
	add_child(view)


func _physics_process(delta: float) -> void:
	var from := global_position
	var to := from + _way * _speed * delta
	global_position = to
	_left -= _speed * delta
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if player and not _passed:
		var feet := player.global_position
		var near := Geometry3D.get_closest_points_between_segments(from, to, feet + Vector3.UP * BODY.x, feet + Vector3.UP * BODY.y)
		if near[0].distance_to(near[1]) < RADIUS:
			_passed = true
			reached.emit(from)
			if not player.is_invincible:
				queue_free()
	if _left <= 0.0:
		VfxPool.spawn_effect(8, global_position)
		queue_free()
