@tool
extends Path3D

## Дорога скачки: полотно строится по кривой, поэтому трассу правят точками Path3D.
## Канавы вырезаются там, где стоят предметы form = "ditch". После правки в редакторе — кнопка «Построить».

const GRID := preload("res://levels/components/Blockout/block_grid.gdshader")
const STEP := 2.0
const GROUND_DROP := 0.12 ## Обочина чуть ниже дороги
const WATER_DROP := 1.0
const WATER := Color("#4fb8e8")

@export_tool_button("Построить") var rebuild: Callable = _build
@export var items: Node3D
## Участки по порядку: где кончается (м от старта), половина дороги, половина земли, толщина
@export var ends := PackedFloat32Array([100.0])
@export var road_half := PackedFloat32Array([4.5])
@export var ground_half := PackedFloat32Array([7.0])
@export var depth := PackedFloat32Array([8.0])
@export var road_colors := PackedColorArray([Color("#d9a066")])
@export var ground_colors := PackedColorArray([Color("#8fae5a")])

var _mesh: MeshInstance3D


func _ready() -> void:
	_build()


func length() -> float:
	return curve.get_baked_length()


## Место на трассе: перед — +Z, как у свинки; за концом дорога продолжается прямо
func frame(at: float) -> Transform3D:
	var total := length()
	var on := clampf(at, 0.0, total)
	var from := curve.sample_baked(maxf(on - 0.5, 0.0), true)
	var to := curve.sample_baked(minf(on + 0.5, total), true)
	var front := (to - from).normalized()
	var place := curve.sample_baked(on, true) + front * (at - on)
	var left := Vector3.UP.cross(front).normalized()
	return global_transform * Transform3D(Basis(left, front.cross(left), front), place)


## Где предмет: x — вправо от середины, y — высота над дорогой, z — метры от старта
func locate(point: Vector3) -> Vector3:
	var at := curve.get_closest_offset(to_local(point))
	var shift := point - frame(at).origin
	return Vector3(-shift.dot(frame(at).basis.x), shift.y, at)


func section(at: float) -> int:
	for i in ends.size():
		if at < ends[i]:
			return i
	return ends.size() - 1


func _build() -> void:
	if not curve or not is_inside_tree():
		return
	if _mesh:
		_mesh.free()
	_mesh = MeshInstance3D.new()
	_mesh.mesh = ArrayMesh.new()
	add_child(_mesh)
	var gaps: Array[Vector2] = []
	for item in items.get_children() if items else []:
		if item.form == "ditch":
			var at := curve.get_closest_offset(to_local(item.global_position))
			gaps.append(Vector2(at - item.size.z * 0.5, at + item.size.z * 0.5))
	var water := SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	var from := 0.0
	for i in ends.size():
		var to := minf(ends[i], length())
		_section(i, from, to, gaps, water)
		from = to
	_close(water, WATER)


func _section(i: int, from: float, to: float, gaps: Array[Vector2], water: SurfaceTool) -> void:
	var road := SurfaceTool.new()
	var ground := SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	ground.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := road_half[i]
	var g := ground_half[i]
	var low := -depth[i]
	var cuts: Array[float] = [from, to]
	var at := from + STEP
	while at < to:
		cuts.append(at)
		at += STEP
	for gap in gaps:
		for edge: float in [gap.x, gap.y]:
			if edge > from and edge < to:
				cuts.append(edge)
	cuts.sort()
	for k in cuts.size() - 1:
		var a := cuts[k]
		var b := cuts[k + 1]
		if b - a < 0.001:
			continue
		var middle := (a + b) * 0.5
		if gaps.any(func(gap: Vector2) -> bool: return middle > gap.x and middle < gap.y):
			if g > r:
				_quad(water, a, b, Vector2(-g, -WATER_DROP), Vector2(g, -WATER_DROP))
			continue
		_quad(road, a, b, Vector2(-r, 0), Vector2(r, 0))
		var side := road
		var top := 0.0
		if g > r:
			side = ground
			top = -GROUND_DROP
			_quad(ground, a, b, Vector2(-g, top), Vector2(-r, top))
			_quad(ground, a, b, Vector2(r, top), Vector2(g, top))
			_quad(road, a, b, Vector2(-r, top), Vector2(-r, 0))
			_quad(road, a, b, Vector2(r, 0), Vector2(r, top))
		_quad(side, a, b, Vector2(-g, low), Vector2(-g, top))
		_quad(side, a, b, Vector2(g, top), Vector2(g, low))
	var caps := [from, to]
	for gap in gaps:
		if gap.x > from and gap.y < to:
			caps.append_array([gap.y, gap.x]) # Чётный смотрит назад, нечётный — вперёд
	var wall := ground if g > r else road
	for k in caps.size():
		_cap(wall, caps[k], g, low, k % 2 == 0)
	_close(road, road_colors[i])
	if g > r:
		_close(ground, ground_colors[i])


## Точка поперечного среза: x — вправо, y — вверх
func _point(at: float, cut: Vector2) -> Vector3:
	var spot := global_transform.affine_inverse() * frame(at)
	return spot.origin - Vector3(spot.basis.x.x, 0, spot.basis.x.z) * cut.x + Vector3.UP * cut.y


func _quad(tool: SurfaceTool, a: float, b: float, left: Vector2, right: Vector2) -> void:
	_face(tool, _point(a, left), _point(b, left), _point(b, right), _point(a, right))


func _cap(tool: SurfaceTool, at: float, half: float, low: float, back: bool) -> void:
	var turn := 1.0 if back else -1.0
	_face(tool, _point(at, Vector2(-half * turn, low)), _point(at, Vector2(-half * turn, -0.01)),
			_point(at, Vector2(half * turn, -0.01)), _point(at, Vector2(half * turn, low)))


func _face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	tool.set_normal((c - a).cross(b - a).normalized())
	for point: Vector3 in [a, b, c, a, c, d]:
		tool.add_vertex(point)


func _close(tool: SurfaceTool, color: Color) -> void:
	tool.commit(_mesh.mesh)
	var paint := ShaderMaterial.new()
	paint.shader = GRID
	paint.set_shader_parameter("color", color)
	var last: int = _mesh.mesh.get_surface_count() - 1
	if last >= 0 and not _mesh.mesh.surface_get_material(last):
		_mesh.mesh.surface_set_material(last, paint)
