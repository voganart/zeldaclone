extends RefCounted

## Вид призрачной нити: общая краска, клубок и витки вокруг чего угодно

const SHADER := preload("res://entities/player/yarn/yarn.gdshader")
const SIDES := 5
const STEPS := 22 ## Отрезков на виток

static var _paint: ShaderMaterial


static func paint() -> ShaderMaterial:
	if not _paint:
		_paint = ShaderMaterial.new()
		_paint.shader = SHADER
	return _paint


static func add_mesh(parent: Node3D, mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paint()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


## Витки вокруг столбика: от низа до верха, посередине шире
static func make_coil(radius: float, height: float, turns: float, thick: float) -> ArrayMesh:
	var points := PackedVector3Array()
	var count := int(turns * STEPS)
	for i in count + 1:
		var part := float(i) / count
		var turn := TAU * turns * part
		var wide := radius * (0.82 + 0.18 * sin(part * PI)) * (1.0 + 0.05 * sin(turn * 2.7))
		points.append(Vector3(cos(turn) * wide, (part - 0.5) * height + 0.06 * height * sin(turn * 0.63), sin(turn) * wide))
	return _make_tube(points, thick)


## Моток: нить ложится на шар под разными углами
static func make_ball(radius: float) -> ArrayMesh:
	var points := PackedVector3Array()
	var count := 260
	for i in count + 1:
		var turn := TAU * 11.0 * i / count
		var tilt := TAU * 3.0 * i / count
		var point := Vector3(cos(turn), sin(turn), 0.0).rotated(Vector3.RIGHT, tilt).rotated(Vector3.UP, tilt * 0.618)
		points.append(point * radius)
	return _make_tube(points, radius * 0.17)


static func _make_tube(points: PackedVector3Array, thick: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := points.size() - 1
	for i in points.size():
		var along := (points[mini(i + 1, last)] - points[maxi(i - 1, 0)]).normalized()
		var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(along)
		for k in SIDES + 1:
			var turn := TAU * k / SIDES
			var out := side * cos(turn) + up * sin(turn)
			tool.set_normal(out)
			tool.set_uv(Vector2(float(i) / last, float(k) / SIDES))
			tool.add_vertex(points[i] + out * thick)
	for i in last:
		for k in SIDES:
			var a := i * (SIDES + 1) + k
			for index: int in [a, a + 1, a + SIDES + 1, a + 1, a + SIDES + 2, a + SIDES + 1]:
				tool.add_index(index)
	return tool.commit()
