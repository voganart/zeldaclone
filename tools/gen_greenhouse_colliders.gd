extends SceneTree

## Коллайдеры стекла и рёбер оранжерей: выпуклая плитка на каждое стекло, балка на каждое ребро.
## У купола их сотни, поэтому там всё слито в одну сетку. Дыры в стекле остаются дырами. Слой 9: герой стоит и упирается, а камера и навмеш не замечают.
## Запуск: godot --headless --path . -s res://tools/gen_greenhouse_colliders.gd

const KIT := "res://assets/models/environment/sunken_gardens/%s.tscn"
const BODY := "GlassBody"
const LAYER := 256
const Panes := preload("res://entities/environment/breakable_glass/glass_panes.gd")
const GLASS_SCRIPT := "res://entities/environment/breakable_glass/breakable_glass.gd"
const HALF := 0.09 # Полтолщины плитки: верх чуть ниже ребра, чтобы об него не спотыкаться

# Размеры из tools/blender/gen_sunken_gardens.py
const WIDTH := 7.0
const SPRING := 2.6
const RISE := 3.2
const LENGTH := 4.0
const DOME_SIDES := 12
const DOME_WALL := 8.0
const DOME: Array[Vector2] = [
	Vector2(9.0, 8.0), Vector2(8.685, 10.4), Vector2(7.74, 12.7), Vector2(6.12, 14.8), Vector2(3.87, 16.4), Vector2(1.5, 17.2),
]

var _body: StaticBody3D
var _merged := PackedVector3Array() # Треугольники купола
var _merging := false


func _initialize() -> void:
	_build("Greenhouse_Bay", _bay)
	_build("Greenhouse_Bay_Broken", _broken_bay)
	_build("Greenhouse_End", _rib)
	_build("Greenhouse_Front", _front)
	_build("Conservatory", _dome)
	quit()


func _build(scene_name: String, fill: Callable) -> void:
	var path := KIT % scene_name
	var scene: Node3D = load(path).instantiate(PackedScene.GEN_EDIT_STATE_MAIN)
	var old := scene.get_node_or_null(BODY)
	if old:
		scene.remove_child(old)
		old.free()
	_body = StaticBody3D.new()
	_body.name = BODY
	_body.collision_layer = LAYER
	_body.collision_mask = 0
	_body.add_to_group(&"see_through", true)
	scene.add_child(_body)
	_body.owner = scene
	fill.call(scene)
	var packed := PackedScene.new()
	packed.pack(scene)
	print(scene_name, ": ", _body.get_child_count(), " shapes, save ", ResourceSaver.save(packed, path))
	scene.free()


func _profile() -> Array[Vector3]:
	var points: Array[Vector3] = [Vector3(-WIDTH * 0.5, 0.7, 0.0)]
	for i in 9:
		var angle := i / 8.0 * PI
		points.append(Vector3(-cos(angle) * WIDTH * 0.5, SPRING + sin(angle) * RISE, 0.0))
	points.append(Vector3(WIDTH * 0.5, 0.7, 0.0))
	return points


func _bay(scene: Node3D) -> void:
	_panes(scene)


func _broken_bay(scene: Node3D) -> void:
	_panes(scene)
	_rib(scene)
	var points := _profile()
	for beam: Array in [[1, 1.0], [3, 1.0], [5, 0.55], [7, 0.3], [9, 1.0]]:
		var from: Vector3 = points[beam[0]]
		var length: float = LENGTH * beam[1]
		var drop := 0.0 if beam[1] == 1.0 else 0.35
		_beam(from, from + Vector3(0.0, 0.0, length * 0.8), 0.14)
		_beam(from + Vector3(0.0, 0.0, length * 0.8), from + Vector3(0.0, -drop, length), 0.14)


func _rib(_scene: Node3D) -> void:
	var points := _profile()
	for i in points.size() - 1:
		_beam(points[i], points[i + 1], 0.22)


func _front(scene: Node3D) -> void:
	_rib(scene)
	_beam(Vector3(-WIDTH * 0.5, 3.4, 0.0), Vector3(WIDTH * 0.5, 3.4, 0.0), 0.16)


func _dome(scene: Node3D) -> void:
	_merging = true
	_panes(scene) # Первыми: разбитая пластина ищет свои треугольники по номеру
	for i in DOME_SIDES:
		var a := PI * 0.5 + (i + 0.5) / DOME_SIDES * TAU
		var b := a + TAU / DOME_SIDES
		_beam(_ring(a, DOME[0]), _ring(b, DOME[0]), 0.48)
		# У рёбер 3 и 4 верх обломан
		for row in (1 if i in [3, 4] else DOME.size() - 1):
			_beam(_ring(a, DOME[row]), _ring(a, DOME[row + 1]), 0.36)
		for row in [1, 2, 3, 4]:
			if i in ([3] if row in [1, 4] else [2, 3, 4]):
				continue
			_beam(_ring(a, DOME[row]), _ring(b, DOME[row]), 0.2)
	_merging = false
	var shell := ConcavePolygonShape3D.new()
	shell.set_faces(_merged)
	shell.backface_collision = true
	_add(shell, Transform3D.IDENTITY, "Dome")
	print("Dome triangles ", _merged.size() / 3)
	var top := CylinderShape3D.new()
	top.radius = 1.7
	top.height = 0.4
	_add(top, Transform3D(Basis.IDENTITY, Vector3(0.0, DOME[-1].y + 0.05, 0.0)))


func _ring(angle: float, point: Vector2) -> Vector3:
	return Vector3(cos(angle) * point.x, point.y, sin(angle) * point.x)


func _panes(scene: Node3D) -> void:
	_body.set_script(load(GLASS_SCRIPT))
	var arrays: Array = scene.get_node("Glass").mesh.surface_get_arrays(0)
	for pane: PackedInt32Array in Panes.split_panes(arrays):
		var points := PackedVector3Array()
		for v in pane:
			points.append(arrays[Mesh.ARRAY_VERTEX][v])
		_tile(points)


func _tile(points: PackedVector3Array) -> void:
	var center: Vector3 = Panes.get_center(points)
	var up: Vector3 = Panes.get_normal(points) * HALF
	var ring := PackedVector3Array()
	for v in points:
		ring.append(v + (v - center).normalized() * 0.07) # Закрываем щель между соседними стёклами
	if _merging:
		for i in ring.size():
			var a := ring[i]
			var b := ring[(i + 1) % ring.size()]
			_merged.append_array([center + up, a + up, b + up, center - up, b - up, a - up])
			_merged.append_array([a + up, a - up, b + up, b + up, a - up, b - up])
		return
	var solid := PackedVector3Array()
	for v in ring:
		solid.append(v + up)
		solid.append(v - up)
	var shape := ConvexPolygonShape3D.new()
	shape.points = solid
	_add(shape, Transform3D.IDENTITY, "Pane%d" % _body.get_child_count())


func _beam(from: Vector3, to: Vector3, thickness: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(thickness, thickness, from.distance_to(to))
	var direction := (to - from).normalized()
	var up := Vector3.RIGHT if absf(direction.y) > 0.99 else Vector3.UP
	var at := Transform3D(Basis.looking_at(direction, up), (from + to) * 0.5)
	if _merging:
		var box := BoxMesh.new()
		box.size = shape.size
		for v in box.get_faces():
			_merged.append(at * v)
		return
	_add(shape, at)


func _add(shape: Shape3D, at: Transform3D, shape_name := "") -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = at
	node.name = shape_name if shape_name else "Shape%d" % _body.get_child_count()
	_body.add_child(node)
	node.owner = _body.owner
