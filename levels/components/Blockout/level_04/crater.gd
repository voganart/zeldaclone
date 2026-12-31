@tool
extends StaticBody3D

## Кратер: дорога врезана в стену воронки и спускается по кругу к озеру лавы.
## Форму считает tools/blockout/level_04.py. На градус пути — точка profile: внутренний край, внешний край, высота.

const GRID := preload("res://levels/components/Blockout/block_grid.gdshader")
const TURN := 360
const NAV_EDGE := 0.7

@export var profile := PackedVector3Array()
@export var rim := 9.0 ## На сколько край кратера выше начала дороги
@export var rim_gap := 6.0 ## Стена первого витка отступает на столько от края дороги
@export var foot := Vector2(-8, -54) ## Подножие: отступ внутрь от дороги и высота
@export var road_color := Color("#a58a90")
@export var rock_color := Color("#6b5566")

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


## Верх стены за дорогой: край витка выше, а на первом витке — кромка кратера
func _wall(i: int) -> Vector3:
	return _inner(i - TURN) if i >= TURN else _at(i, _rim_radius(i), rim)


func _rim_radius(i: int) -> float: # Ровно по спирали, без ниш: на полном круге сходится с началом дороги
	return lerpf(profile[0].y + rim_gap, profile[0].x, float(i) / TURN)


func _foot(i: int) -> Vector3:
	return _at(i, profile[i].x + foot.x, foot.y)


func _carve() -> void:
	var last := profile.size() - 1
	for i in last:
		var inward := -_at(i, 1.0, 0.0)
		_quad(_road, _inner(i), _inner(i + 1), _outer(i + 1), _outer(i), Vector3.UP)
		_cliff(i, _outer(i), _outer(i + 1), _wall(i), _wall(i + 1), inward)
		if i > last - TURN:
			_cliff(i, _foot(i), _foot(i + 1), _inner(i), _inner(i + 1), inward)
		if i < TURN: # Кромка сверху и внешний склон
			var far_a := _at(i, _rim_radius(i) + 16.0, _wall(i).y)
			var far_b := _at(i + 1, _rim_radius(i + 1) + 16.0, _wall(i + 1).y)
			_quad(_rock, _wall(i), _wall(i + 1), far_b, far_a, Vector3.UP)
			_quad(_rock, far_a, far_b, _at(i + 1, 170.0, foot.y), _at(i, 170.0, foot.y), -inward)
	var under := last - TURN
	var ahead := _at(last + 90, 1.0, 0.0)
	_quad(_rock, _inner(under), _outer(last), _inner(last), _foot(last), ahead)
	_tri(_rock, _inner(under), _foot(last), _foot(under), ahead)


## Обрыв от нижнего края к верхнему, посередине неровный
func _cliff(i: int, a: Vector3, b: Vector3, top_a: Vector3, top_b: Vector3, out: Vector3) -> void:
	var mid_a := a.lerp(top_a, 0.5) + _at(i, _bump(i), 0.0)
	var mid_b := b.lerp(top_b, 0.5) + _at(i + 1, _bump(i + 1), 0.0)
	_quad(_rock, a, b, mid_b, mid_a, out)
	_quad(_rock, mid_a, mid_b, top_b, top_a, out)


func _bump(i: int) -> float:
	return absf(sin(i * 0.21) * 0.7 + sin(i * 0.53) * 0.5)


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
	var kept := -1
	for i in range(0, profile.size(), 3):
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
	nav.vertices = points
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nav
	add_child(region)
