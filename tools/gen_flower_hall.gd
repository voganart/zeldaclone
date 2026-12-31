extends SceneTree

## Ажурная оранжерея Цветка: целые рёбра и кованая решётка по всем стенам и куполу, стекло без дыр.
## Из старой рамы Conservatory_Frame берутся столбы, портал и фонарь, битые рёбра купола выбрасываются.
## Открыт только портал со стороны +Z: его закрывают колючки (flower_hall.gd).
## Запуск: godot --headless --path . -s res://tools/gen_flower_hall.gd

const DIR := "res://assets/models/environment/sunken_gardens/meshes/"
const SCALE := Vector3(1.6, 1.15, 1.6) ## Во столько зал больше маленькой оранжереи
const SIDES := 12
const DOME: Array[Vector2] = [ # Радиус и высота из gen_sunken_gardens.py
	Vector2(9.0, 8.0), Vector2(8.685, 10.4), Vector2(7.74, 12.7), Vector2(6.12, 14.8), Vector2(3.87, 16.4), Vector2(1.5, 17.2),
]
const DOME_CELLS: Array[Vector2i] = [Vector2i(4, 2), Vector2i(4, 2), Vector2i(3, 2), Vector2i(3, 2), Vector2i(2, 2)]
const PORTAL := Vector2(7.04, 5.06) ## Полуширина арки и высота, где начинается дуга
const PORTAL_RISE := 3.8
const PORTAL_Z := 13.97
const FENCE := 2.6 ## Снизу частые прутья, выше узор
const IRON := Vector2(0.228, 0.279) # Клетки общей палитры
const IRON_LIGHT := Vector2(0.278, 0.279)
const IRON_DARK := Vector2(0.076, 0.279) ## Узор темнее рамы: на светлом небе его видно

var _iron := SurfaceTool.new()
var _glass := SurfaceTool.new()


func _initialize() -> void:
	_iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	_glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	_keep_frame(0)
	for i in SIDES:
		if i < SIDES - 1 and i > 0 and i < SIDES - 2:
			_wall(i)
		for row in DOME.size() - 1:
			var cells := DOME_CELLS[row]
			_panel(_quad(_rib(i, row), _rib(i + 1, row), _rib(i, row + 1), _rib(i + 1, row + 1)), cells.x, cells.y, 0.045)
			_tube([_rib(i, row + 1), _rib(i + 1, row + 1)], 0.13, 0.13, IRON_LIGHT)
		var rib: Array[Vector3] = []
		for row in DOME.size():
			rib.append(_rib(i, row))
		_tube(rib, 0.24, 0.24, IRON)
	_front()
	var frame := ArrayMesh.new()
	_iron.index()
	_iron.commit(frame)
	frame.surface_set_material(0, load("res://assets/materials/sunken_gardens/Mat_garden_palette.tres"))
	_iron.clear()
	_iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	_keep_frame(1)
	_iron.index()
	_iron.commit(frame)
	frame.surface_set_material(1, load("res://assets/materials/sunken_gardens/Mat_garden_stone.tres"))
	var glass := _glass.commit()
	glass.surface_set_material(0, load("res://assets/materials/sunken_gardens/Mat_garden_glass.tres"))
	print("saved ", ResourceSaver.save(frame, DIR + "FlowerHall_Frame.res"), " ", ResourceSaver.save(glass, DIR + "FlowerHall_Glass.res"),
		" triangles ", frame.surface_get_array_index_len(0) / 3, " glass ", glass.surface_get_array_len(0) / 3)
	quit()


func _rib(i: int, row: int) -> Vector3:
	var turn := PI * 0.5 + (i + 0.5) / SIDES * TAU
	return Vector3(cos(turn) * DOME[row].x, DOME[row].y, sin(turn) * DOME[row].x) * SCALE


func _post(i: int, height: float) -> Vector3:
	var top := _rib(i, 0)
	return Vector3(top.x, height, top.z)


# Кусок поверхности по четырём углам: u — вдоль, v — вверх
static func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> Callable:
	return func(u: float, v: float) -> Vector3: return a.lerp(b, u).lerp(c.lerp(d, u), v)


func _wall(i: int) -> void:
	var top := DOME[0].y * SCALE.y
	var bars := 18
	for k in range(1, bars):
		var part := float(k) / bars
		var foot := _post(i, 0.0).lerp(_post(i + 1, 0.0), part)
		_tube([foot, foot + Vector3.UP * (FENCE + 0.0)], 0.045, 0.045, IRON_DARK)
	for height: float in [0.95, FENCE]:
		_tube([_post(i, height), _post(i + 1, height)], 0.09, 0.09, IRON_LIGHT)
	_glaze(_quad(_post(i, 0.0), _post(i + 1, 0.0), _post(i, FENCE), _post(i + 1, FENCE)), 2, 1)
	_panel(_quad(_post(i, FENCE), _post(i + 1, FENCE), _post(i, top), _post(i + 1, top)), 5, 4, 0.05)


# Между порталом и стенами: от арки к крайним столбам и к венцу над входом
func _front() -> void:
	var top := DOME[0].y * SCALE.y
	var inner := func(turn: float) -> Vector3:
		return Vector3(cos(turn) * PORTAL.x, PORTAL.y + sin(turn) * PORTAL_RISE, PORTAL_Z)
	for side: float in [-1.0, 1.0]:
		var corner := Vector3(10.182 * side, 0.0, 10.182)
		var ring := Vector3(3.727 * side, top, 13.909)
		_panel(_quad(Vector3(PORTAL.x * side, 0.0, PORTAL_Z), corner, Vector3(PORTAL.x * side, PORTAL.y, PORTAL_Z), corner + Vector3.UP * top), 3, 4, 0.05)
		var from := 0.0 if side > 0.0 else PI
		var to := PI / 3.0 if side > 0.0 else PI * 2.0 / 3.0
		_panel(func(u: float, v: float) -> Vector3: return inner.call(lerpf(from, to, u)).lerp((corner + Vector3.UP * top).lerp(ring, u), v), 4, 2, 0.05)
	_panel(func(u: float, v: float) -> Vector3:
		return inner.call(lerpf(PI * 2.0 / 3.0, PI / 3.0, u)).lerp(Vector3(lerpf(-3.727, 3.727, u), top, 13.909), v), 6, 1, 0.04)


# ----------------------------------------------------------------------------
# Решётка и стекло
# ----------------------------------------------------------------------------
# В каждой клетке четыре дуги от углов и кольцо посередине: соседние дуги сходятся в круги
func _panel(place: Callable, columns: int, rows: int, thick: float) -> void:
	_glaze(place, columns, rows)
	for x in columns:
		for y in rows:
			_curve(place, columns, rows, Vector2(x + 0.5, y + 0.5), 0.21, 0.0, TAU, 8, thick)
			for corner in 4:
				var at := Vector2(x + float(corner == 1 or corner == 2), y + float(corner >= 2))
				_curve(place, columns, rows, at, 0.5, corner * PI * 0.5, (corner + 1) * PI * 0.5, 4, thick)
	for line: Array in [[Vector2(0, 0), Vector2(columns, 0)], [Vector2(0, rows), Vector2(columns, rows)], [Vector2(0, 0), Vector2(0, rows)], [Vector2(columns, 0), Vector2(columns, rows)]]:
		var points: Array[Vector3] = []
		var count := columns * 2
		for k in count + 1:
			var at: Vector2 = line[0].lerp(line[1], float(k) / count)
			points.append(place.call(at.x / columns, at.y / rows))
		_tube(points, thick * 1.3, thick * 1.3, IRON_DARK)


func _curve(place: Callable, columns: int, rows: int, center: Vector2, radius: float, from: float, to: float, steps: int, thick: float) -> void:
	var points: Array[Vector3] = []
	for k in steps + 1:
		var at := center + Vector2.from_angle(lerpf(from, to, float(k) / steps)) * radius
		points.append(place.call(at.x / columns, at.y / rows))
	_tube(points, thick, thick, IRON_DARK)


# Трёхгранный прут вдоль точек
func _tube(points: Array[Vector3], wide: float, deep: float, cell: Vector2) -> void:
	var rings: Array[PackedVector3Array] = []
	var last := points.size() - 1
	var closed := points[0].is_equal_approx(points[last])
	for i in points.size():
		var back := points[last - 1] if closed and i == 0 else points[maxi(i - 1, 0)]
		var next := points[1] if closed and i == last else points[mini(i + 1, last)]
		var along := (next - back).normalized()
		var out := Vector3(points[i].x, 0.0, points[i].z).normalized()
		var side := along.cross(out)
		side = side.normalized() if side.length() > 0.05 else Vector3.RIGHT
		out = side.cross(along).normalized()
		var ring := PackedVector3Array()
		for k in 4:
			var turn := TAU * (k + 0.5) / 4.0
			ring.append(points[i] + (side * cos(turn) * wide + out * sin(turn) * deep) * 0.9)
		rings.append(ring)
	for i in last:
		for k in 4:
			var a := rings[i][k]
			var b := rings[i][(k + 1) % 4]
			var c := rings[i + 1][(k + 1) % 4]
			var d := rings[i + 1][k]
			var normal := (b - a).cross(d - a).normalized()
			if normal.dot((a + b) * 0.5 - points[i].lerp(points[i], 0.5)) < 0.0:
				normal = -normal
				for v: Vector3 in [a, c, b, a, d, c]:
					_iron_point(v, -(-normal), cell)
			else:
				for v: Vector3 in [a, b, c, a, c, d]:
					_iron_point(v, normal, cell)


func _iron_point(point: Vector3, normal: Vector3, cell: Vector2) -> void:
	var shade := lerpf(0.62, 1.0, clampf(point.y / 14.0, 0.0, 1.0))
	_iron.set_normal(normal)
	_iron.set_uv(cell)
	_iron.set_color(Color(shade, shade, shade))
	_iron.add_vertex(point)


func _glaze(place: Callable, columns: int, rows: int) -> void:
	for x in columns:
		for y in rows:
			var corners: Array[Vector3] = []
			for at: Vector2 in [Vector2(x, y), Vector2(x + 1, y), Vector2(x + 1, y + 1), Vector2(x, y + 1)]:
				corners.append(place.call(at.x / columns, at.y / rows))
			var normal := (corners[1] - corners[0]).cross(corners[3] - corners[0]).normalized()
			if normal.dot(corners[0] * Vector3(1, 0.3, 1)) < 0.0:
				normal = -normal
			for k: int in [0, 1, 2, 0, 2, 3]:
				_glass.set_normal(normal)
				_glass.set_uv([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN][k])
				_glass.add_vertex(corners[k])


# Старая рама без купола: рёбра и кольца там битые
func _keep_frame(surface: int) -> void:
	var old: Mesh = load(DIR + "Conservatory_Frame.res")
	var arrays := old.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in range(0, index.size(), 3):
		var middle := (points[index[i]] + points[index[i + 1]] + points[index[i + 2]]) / 3.0
		var finial := absf(middle.x) < 0.7 and middle.y < 9.0 and middle.z > 8.0
		if middle.y > 8.3 and middle.y < 17.0 and not finial:
			continue
		for k in 3:
			var at := index[i + k]
			_iron.set_normal((arrays[Mesh.ARRAY_NORMAL][at] / SCALE).normalized())
			_iron.set_uv(arrays[Mesh.ARRAY_TEX_UV][at])
			_iron.set_color(arrays[Mesh.ARRAY_COLOR][at])
			_iron.add_vertex(points[at] * SCALE)
