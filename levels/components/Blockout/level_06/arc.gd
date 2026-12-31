@tool
extends StaticBody3D

## Кусок кольцевой дороги. Начало координат — центр кольца, высота узла — пол в начале куска, поворот узла — откуда кусок начинается.

const GRID := preload("res://levels/components/Blockout/block_grid.gdshader")
const STEP := 3.0 ## Градусов на грань
const NAV_EDGE := 0.7

@export var inner := 30.0
@export var outer := 40.0
@export var sweep := 45.0 ## Градусов
@export var rise := 0.0 ## Насколько конец выше начала
@export var thick := 2.0
@export var color := Color(0.6, 0.6, 0.7)
@export var walk := true ## Враги ходят по верху

var _tool := SurfaceTool.new()
var _faces := PackedVector3Array()


func _ready() -> void:
	collision_layer = 8
	collision_mask = 0
	var parts := maxi(ceili(sweep / STEP), 1)
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in parts:
		var a := float(i) / parts
		var b := float(i + 1) / parts
		var middle := _at((a + b) * 0.5, 1.0, 0.0)
		middle.y = 0.0
		_quad(_at(a, inner), _at(b, inner), _at(b, outer), _at(a, outer), Vector3.UP)
		_quad(_at(a, inner, -thick), _at(b, inner, -thick), _at(b, outer, -thick), _at(a, outer, -thick), Vector3.DOWN)
		_quad(_at(a, outer), _at(b, outer), _at(b, outer, -thick), _at(a, outer, -thick), middle)
		if inner > 0.0:
			_quad(_at(a, inner), _at(b, inner), _at(b, inner, -thick), _at(a, inner, -thick), -middle)
	if sweep < 360.0:
		_quad(_at(0, inner), _at(0, outer), _at(0, outer, -thick), _at(0, inner, -thick), _at(0, 1.0, 0.0) - _at(0.01, 1.0, 0.0))
		_quad(_at(1, inner), _at(1, outer), _at(1, outer, -thick), _at(1, inner, -thick), _at(1, 1.0, 0.0) - _at(0.99, 1.0, 0.0))
	var paint := ShaderMaterial.new()
	paint.shader = GRID
	paint.set_shader_parameter("color", color)
	_tool.set_material(paint)
	var view := MeshInstance3D.new()
	view.mesh = _tool.commit()
	add_child(view)
	var hull := ConcavePolygonShape3D.new()
	hull.backface_collision = true
	hull.set_faces(_faces)
	var shape := CollisionShape3D.new()
	shape.shape = hull
	add_child(shape)
	if walk and not Engine.is_editor_hint():
		_add_navigation(parts)


## part — доля пути от начала куска до конца
func _at(part: float, radius: float, up := 0.0) -> Vector3:
	var turn := deg_to_rad(sweep * part)
	return Vector3(sin(turn) * radius, rise * part + up, cos(turn) * radius)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
	for tri: Array in [[a, b, c], [a, c, d]]:
		var normal: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
		if normal.dot(out) < 0.0:
			normal = -normal
			tri = [tri[0], tri[2], tri[1]]
		for point: Vector3 in tri:
			_tool.set_normal(normal)
			_tool.add_vertex(point)
			_faces.append(point)


func _add_navigation(parts: int) -> void:
	var nav := NavigationMesh.new()
	var map := get_world_3d().navigation_map
	nav.cell_size = NavigationServer3D.map_get_cell_size(map)
	nav.cell_height = NavigationServer3D.map_get_cell_height(map)
	var points := PackedVector3Array()
	for i in parts + 1:
		points.append(_at(float(i) / parts, inner + NAV_EDGE))
		points.append(_at(float(i) / parts, outer - NAV_EDGE))
	nav.vertices = points
	for i in parts:
		nav.add_polygon(PackedInt32Array([i * 2, i * 2 + 1, i * 2 + 3, i * 2 + 2]))
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nav
	add_child(region)
