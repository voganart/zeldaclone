extends SceneTree

# Собирает рваную яму под плитой колодца и делит плиту на камни, которые в неё падают.
# godot --path . -s res://tools/ruins/bake_well_pit.gd

const DIR := "res://levels/components/EchoWell/"
const SLAB := "res://assets/models/environment/ruins/meshes/Cracked_Slab.res"
const SIDES := 13
# Сверху вниз: радиус, высота, разброс, цвет. Первые три кольца — вывороченный край, дальше земля уходит в темноту
const RINGS := [
	[1.86, -0.12, 0.2, Color(0.36, 0.25, 0.15)],
	[1.56, 0.13, 0.12, Color(0.47, 0.33, 0.2)],
	[1.3, 0.0, 0.1, Color(0.4, 0.27, 0.16)],
	[1.2, -0.6, 0.13, Color(0.27, 0.18, 0.115)],
	[1.06, -1.35, 0.13, Color(0.15, 0.1, 0.075)],
	[0.92, -2.3, 0.12, Color(0.06, 0.045, 0.045)],
	[0.78, -3.4, 0.1, Color(0.016, 0.016, 0.024)],
	[0.6, -5.0, 0.05, Color(0.005, 0.007, 0.014)],
]


func _initialize() -> void:
	_bake_pit()
	_bake_stones()
	quit()


func _bake_pit() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var rings: Array[PackedVector3Array] = []
	for r: int in RINGS.size():
		var points := PackedVector3Array()
		for i in SIDES:
			var turn := TAU * (i + 0.5 * (r % 2) + rng.randf_range(-0.22, 0.22)) / SIDES
			var spread: float = RINGS[r][2]
			var radius: float = RINGS[r][0] + rng.randf_range(-spread, spread)
			points.append(Vector3(sin(turn) * radius, RINGS[r][1] + rng.randf_range(-spread, spread) * 0.4, cos(turn) * radius))
		rings.append(points)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1) # Грани плоские
	for r in RINGS.size() - 1:
		for i in SIDES:
			var j := (i + 1) % SIDES
			var shade := rng.randf_range(0.8, 1.2)
			if r % 2 == 0:
				_face(st, [rings[r][i], rings[r][j], rings[r + 1][i]], [r, r, r + 1], shade)
				_face(st, [rings[r][j], rings[r + 1][j], rings[r + 1][i]], [r, r + 1, r + 1], shade * 0.88)
			else:
				_face(st, [rings[r][i], rings[r + 1][j], rings[r + 1][i]], [r, r + 1, r + 1], shade)
				_face(st, [rings[r][i], rings[r][j], rings[r + 1][j]], [r, r, r + 1], shade * 0.88)
	var last := RINGS.size() - 1
	for i in SIDES:
		_face(st, [rings[last][i], rings[last][(i + 1) % SIDES], Vector3(0, RINGS[last][1], 0)], [last, last, last], 1.0)
	st.generate_normals()
	ResourceSaver.save(st.commit(), DIR + "Well_Pit.res", ResourceSaver.FLAG_COMPRESS)


func _face(st: SurfaceTool, points: Array, rows: Array, shade: float) -> void:
	# Лицом к оси ямы и вверх
	var middle: Vector3 = (points[0] + points[1] + points[2]) / 3.0
	var front: Vector3 = (points[2] - points[0]).cross(points[1] - points[0])
	if front.dot(Vector3(-middle.x, 2.0, -middle.z)) < 0.0:
		points = [points[0], points[2], points[1]]
		rows = [rows[0], rows[2], rows[1]]
	for k in 3:
		var color: Color = RINGS[rows[k]][3]
		st.set_color(Color(color.r * shade, color.g * shade, color.b * shade))
		st.add_vertex(points[k])


# Плита собрана из отдельных камней: каждый связный кусок становится своим узлом
func _bake_stones() -> void:
	var arrays := (load(SLAB) as ArrayMesh).surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var parent := {}
	for p in points:
		parent[p.snapped(Vector3.ONE * 0.001)] = p.snapped(Vector3.ONE * 0.001)
	for t in range(0, index.size(), 3):
		var a := _root(parent, points[index[t]])
		for k in [1, 2]:
			parent[_root(parent, points[index[t + k]])] = a
	var pieces := {}
	for t in range(0, index.size(), 3):
		var key := _root(parent, points[index[t]])
		if not pieces.has(key):
			pieces[key] = PackedInt32Array()
		pieces[key].append_array(index.slice(t, t + 3))
	var root := Node3D.new()
	root.name = "WellStones"
	for key: Vector3 in pieces:
		var corners: PackedInt32Array = pieces[key]
		var center := Vector3.ZERO
		for i in corners:
			center += points[i] / corners.size()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in corners:
			if arrays[Mesh.ARRAY_NORMAL]:
				st.set_normal(arrays[Mesh.ARRAY_NORMAL][i])
			if arrays[Mesh.ARRAY_COLOR]:
				st.set_color(arrays[Mesh.ARRAY_COLOR][i])
			if arrays[Mesh.ARRAY_TEX_UV]:
				st.set_uv(arrays[Mesh.ARRAY_TEX_UV][i])
			st.add_vertex(points[i] - center)
		st.index()
		st.generate_tangents()
		var stone := MeshInstance3D.new()
		stone.name = "Stone%d" % root.get_child_count()
		stone.mesh = st.commit()
		stone.mesh.surface_set_material(0, (load(SLAB) as ArrayMesh).surface_get_material(0))
		stone.position = center
		root.add_child(stone)
		stone.owner = root
	var scene := PackedScene.new()
	scene.pack(root)
	ResourceSaver.save(scene, DIR + "WellStones.scn", ResourceSaver.FLAG_COMPRESS)
	print("BAKE stones ", root.get_child_count())
	root.free()


func _root(parent: Dictionary, point: Vector3) -> Vector3:
	var p := point.snapped(Vector3.ONE * 0.001)
	while parent[p] != p:
		p = parent[p]
	return p
