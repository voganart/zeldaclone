extends MeshInstance3D

## Ветер под рывком (ступень II): мелочь снизу катится за героем и ложится кучей там, где рывок кончился.
## Рисует след на земле. Кого можно катить, решает сам враг: у него есть roll_to()

const SHADER := preload("res://vfx/dash_gust/dash_gust.gdshader")
const REACH := 5.0 ## На сколько метров вниз достаёт: двойной прыжок с земли и невысокий уступ
const ABOVE := 0.6 ## Стоящих чуть выше героя тоже цепляет
const HALF_WIDTH := 2.2
const PILE_STEP := 0.5 ## Плотность кучи: чтобы не лежали друг в друге
const GOLDEN_ANGLE := 2.4
const FADE := 0.55
const FLOOR_MASK := 8 | 16 | 64 ## Окружение, ящики, стены
const LIFT := 0.12 ## След чуть над землёй

var ability: AirDashAbility

var _dash := 0
var _flying := true
var _age := 0.0
var _length := 0.0
var _last := Vector3.ZERO
var _pile := Vector3.INF
var _caught: Array[Node3D] = []
var _track: Array[Dictionary] = []
var _ribbon := ImmediateMesh.new()
var _paint := ShaderMaterial.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_paint.render_priority = 1 # Иначе большая вода рисуется поверх
	_paint.shader = SHADER
	mesh = _ribbon
	material_override = _paint
	_dash = ability.dashes_used
	_last = ability.actor.global_position
	_sweep()


func _physics_process(delta: float) -> void:
	if _flying:
		_flying = is_instance_valid(ability) and ability.dashes_used == _dash and (ability.is_dashing or ability.is_carrying)
		if _flying:
			_sweep()
		return
	_age += delta
	_paint.set_shader_parameter("fade", 1.0 - _age / FADE)
	if _age >= FADE:
		queue_free()


func _sweep() -> void:
	var at := ability.actor.global_position
	var hit := _ray(at + Vector3.UP * 0.5, at + Vector3.DOWN * REACH)
	if hit: # Над пропастью куча остаётся на последней земле
		_pile = hit.position
	_draw_track(hit, at - _last)
	if _pile.is_finite():
		for enemy: Node3D in get_tree().get_nodes_in_group(GameConstants.GROUP_ENEMIES):
			if enemy.has_method("roll_to") and not enemy in _caught and _reaches(enemy, at):
				_caught.append(enemy)
		for i in _caught.size():
			if is_instance_valid(_caught[i]):
				var spot := Vector3.RIGHT.rotated(Vector3.UP, i * GOLDEN_ANGLE) * PILE_STEP * sqrt(i)
				_caught[i].roll_to(_pile + spot)
	_last = at


func _reaches(enemy: Node3D, at: Vector3) -> bool:
	var spot := enemy.global_position
	var drop := at.y - spot.y
	if drop < -ABOVE or drop > REACH:
		return false
	var near := Geometry2D.get_closest_point_to_segment(_flat(spot), _flat(_last), _flat(at))
	if near.distance_to(_flat(spot)) > HALF_WIDTH:
		return false
	return _ray(at + Vector3.UP * 0.5, spot + Vector3.UP * 0.6).is_empty()


func _draw_track(hit: Dictionary, step: Vector3) -> void:
	step.y = 0.0
	if step.length_squared() < 0.0001:
		return
	_length += step.length()
	var side := step.normalized().cross(Vector3.UP) * HALF_WIDTH * 0.7
	_track.append({"at": hit.position + Vector3.UP * LIFT if hit else Vector3.INF, "side": side, "along": _length})
	_ribbon.clear_surfaces()
	var pairs: Array = []
	for i in range(1, _track.size()):
		var a := _track[i - 1]
		var b := _track[i]
		# Между уступами след не тянем
		if a.at.is_finite() and b.at.is_finite() and absf(a.at.y - b.at.y) < 0.6:
			pairs.append([a, b])
	if pairs.is_empty():
		return
	_paint.set_shader_parameter("track_length", _length)
	_ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for pair: Array in pairs:
		for corner: Array in [[0, -1], [0, 1], [1, 1], [0, -1], [1, 1], [1, -1]]:
			var point: Dictionary = pair[corner[0]]
			_ribbon.surface_set_uv(Vector2(corner[1] * 0.5 + 0.5, point.along))
			_ribbon.surface_add_vertex(point.at + point.side * corner[1])
	_ribbon.surface_end()


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, FLOOR_MASK))


func _flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)
