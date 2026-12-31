@tool
extends StaticBody3D

## Гора с дорогой, врезанной в склон: дорога обходит её по кругу и сужается к вершине.
## Форму считает tools/blockout/level_05.py. На градус пути — одна точка profile: внутренний край, внешний край, высота.
## Сорвался с дороги — вернёшься туда, откуда упал, а не на виток ниже.

const GRID := preload("res://levels/components/Blockout/block_grid.gdshader")
const TURN := 360
const NAV_EDGE := 0.7

@export var profile := PackedVector3Array()
@export var summit := 60.0 ## Высота вершины
@export var foot := Vector2(76, -42) ## Радиус и высота подножия
@export var road_color := Color("#dfe9f5")
@export var rock_color := Color("#8791b5")
@export var drop := 7.0 ## Упал ниже этого — возврат на дорогу

var _road := SurfaceTool.new()
var _rock := SurfaceTool.new()
var _faces := PackedVector3Array()


func _ready() -> void:
	collision_layer = 8
	collision_mask = 0
	if profile.size() <= TURN:
		return
	_road.begin(Mesh.PRIMITIVE_TRIANGLES)
	_rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	_carve()
	var mesh := _road.commit()
	_rock.commit(mesh)
	mesh.surface_set_material(0, _paint(road_color))
	mesh.surface_set_material(1, _paint(rock_color))
	var view := MeshInstance3D.new()
	view.mesh = mesh
	add_child(view)
	var hull := ConcavePolygonShape3D.new()
	hull.backface_collision = true
	hull.set_faces(_faces)
	var shape := CollisionShape3D.new()
	shape.shape = hull
	add_child(shape)
	if not Engine.is_editor_hint():
		_add_navigation()


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not player or player.is_on_floor() or player.is_respawning or player.in_cutscene or player.velocity.y >= 0.0:
		return
	var way := player.global_position - global_position
	if Vector2(way.x, way.z).length() < foot.x and player.last_safe_global_position.y - player.global_position.y > drop:
		player._handle_fall_respawn()


func _paint(color: Color) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = GRID
	paint.set_shader_parameter("color", color)
	return paint


func _at(degree: int, radius: float, height: float) -> Vector3:
	var turn := deg_to_rad(degree)
	return Vector3(sin(turn) * radius, height, cos(turn) * radius)


func _inner(i: int) -> Vector3:
	return _at(i, profile[i].x, profile[i].z)


func _outer(i: int) -> Vector3:
	return _at(i, profile[i].y, profile[i].z)


func _rim(i: int) -> Vector3:
	return _at(i, profile[i].x - 2.0, summit)


func _carve() -> void:
	var last := profile.size() - 1
	var center := Vector3(0, summit, 0)
	for i in last:
		var out := _at(i, 1.0, 0.0)
		_quad(_road, _inner(i), _inner(i + 1), _outer(i + 1), _outer(i), Vector3.UP)
		if i < TURN:
			_quad(_rock, _at(i, foot.x, foot.y), _at(i + 1, foot.x, foot.y), _outer(i + 1), _outer(i), out)
		if i < last - TURN:
			_cliff(i, _outer(i + TURN), _outer(i + TURN + 1), out)
		else:
			_cliff(i, _rim(i), _rim(i + 1), out)
			_tri(_road, center, _rim(i), _rim(i + 1), Vector3.UP)
	# Торцы: начало дороги и её конец у вершины
	var back := Vector3(-1, 0, 0)
	_quad(_rock, _at(0, foot.x, foot.y), _outer(0), _inner(0), _outer(TURN), back)
	var under := _inner(last - TURN)
	_tri(_rock, under, _outer(last), _rim(last - TURN), back)
	_quad(_rock, _outer(last), _inner(last), _rim(last), _rim(last - TURN), back)


## Обрыв от внутреннего края витка до того, что выше; посередине неровный
func _cliff(i: int, top_a: Vector3, top_b: Vector3, out: Vector3) -> void:
	var a := _inner(i)
	var b := _inner(i + 1)
	var mid_a := a.lerp(top_a, 0.5) + _at(i, _bump(i), 0.0)
	var mid_b := b.lerp(top_b, 0.5) + _at(i + 1, _bump(i + 1), 0.0)
	_quad(_rock, a, b, mid_b, mid_a, out)
	_quad(_rock, mid_a, mid_b, top_b, top_a, out)


func _bump(i: int) -> float:
	return -absf(sin(i * 0.21) * 0.5 + sin(i * 0.53) * 0.4)


func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
	_tri(tool, a, b, c, out)
	_tri(tool, a, c, d, out)


func _tri(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void:
	var normal := (c - a).cross(b - a)
	if normal.length_squared() < 0.000001:
		return
	normal = normal.normalized()
	var points: Array[Vector3] = [a, b, c]
	if normal.dot(out) < 0.0:
		normal = -normal
		points = [a, c, b]
	for point in points:
		tool.set_normal(normal)
		tool.add_vertex(point)
		_faces.append(point)


func _add_navigation() -> void:
	var nav := NavigationMesh.new()
	var map := get_world_3d().navigation_map
	nav.cell_size = NavigationServer3D.map_get_cell_size(map)
	nav.cell_height = NavigationServer3D.map_get_cell_height(map)
	var points := PackedVector3Array()
	var step := 3
	var kept := -1
	for i in range(0, profile.size(), step):
		var edge := profile[i]
		if edge.y - edge.x < 3.0:
			kept = -1
			continue
		points.append(_at(i, edge.x + NAV_EDGE, edge.z))
		points.append(_at(i, edge.y - NAV_EDGE, edge.z))
		var now := points.size() - 2
		if kept >= 0:
			nav.add_polygon(PackedInt32Array([kept, kept + 1, now + 1, now]))
		kept = now
	var first := points.size()
	var wide := profile[profile.size() - 1].x - 3.0
	for k in 20:
		points.append(_at(k * 18, wide, summit))
	nav.add_polygon(PackedInt32Array(range(first, first + 20)))
	nav.vertices = points
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nav
	add_child(region)
