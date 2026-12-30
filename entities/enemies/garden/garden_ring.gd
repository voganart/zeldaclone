extends Node3D

## Кольцо по земле от удара кулаками: перепрыгивается, за стеной не достаёт. Рисует один дешёвый шейдер

const SHADER := preload("res://entities/enemies/garden/garden_ring.gdshader")
const HALF_WIDTH := 0.35 ## Полуширина опасной полосы, столько же нарисовано
const JUMP_HEIGHT := 0.45 ## Ступни выше — кольцо проходит под ногами
const PUSH := 6.0

var _radius := 0.0
var _limit := 6.0
var _speed := 6.0
var _damage := 1.0
var _spent := false
var _material: ShaderMaterial


## spent — героя уже задел сам удар, второй раз кольцо не ранит
static func launch(parent: Node, center: Vector3, from: float, limit: float, speed: float, damage: float, spent: bool) -> void:
	var ring := new()
	ring._radius = from
	ring._limit = limit
	ring._speed = speed
	ring._damage = damage
	ring._spent = spent
	parent.add_child(ring)
	ring.global_position = center


func _ready() -> void:
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("half_width", HALF_WIDTH)
	var box := BoxMesh.new()
	box.size = Vector3(_limit * 2.0 + 1.0, 1.4, _limit * 2.0 + 1.0)
	var view := MeshInstance3D.new()
	view.mesh = box
	view.material_override = _material
	view.sorting_offset = -20.0
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


func _physics_process(delta: float) -> void:
	_radius += _speed * delta
	_material.set_shader_parameter("radius", _radius)
	_material.set_shader_parameter("opacity", clampf((_limit - _radius) / 1.0, 0.0, 1.0) * 0.6 + 0.4)
	if _radius >= _limit:
		queue_free()
		return
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if _spent or not player:
		return
	var gap := player.global_position - global_position
	var flat := gap.slide(Vector3.UP)
	if absf(flat.length() - _radius) > HALF_WIDTH or gap.y > JUMP_HEIGHT or gap.y < -1.0:
		return
	_spent = true
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5, player.global_position + Vector3.UP * 0.5, 8 | 64 | 256)
	if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		player.take_damage(_damage, flat.normalized() * PUSH + Vector3.UP * 3.0)
