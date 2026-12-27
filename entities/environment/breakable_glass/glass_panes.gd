class_name GlassPanes

## Разбор сетки стекла на пластины. Отдельно от BreakableGlass: этим же пользуется генератор
## коллайдеров, а он работает без автозагрузок.

## Стекло собрано без общих вершин: связанные треугольники — одна пластина или осколок
static func split_panes(arrays: Array) -> Array[PackedInt32Array]:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var panes: Array[PackedInt32Array] = []
	var owner_of := {}
	for t in range(0, indices.size(), 3):
		var pane := -1
		for k in 3:
			pane = maxi(pane, owner_of.get(indices[t + k], -1))
		if pane < 0:
			pane = panes.size()
			panes.append(PackedInt32Array())
		for k in 3:
			if not owner_of.has(indices[t + k]):
				owner_of[indices[t + k]] = pane
				panes[pane].append(indices[t + k])
	for i in panes.size():
		panes[i] = _sort_around(panes[i], vertices)
	return panes


static func get_normal(points: PackedVector3Array) -> Vector3:
	var center := get_center(points)
	# По самой большой тройке вершин: у осколков соседние точки бывают на одной линии
	var normal := Vector3.ZERO
	for i in points.size():
		for k in range(i + 1, points.size()):
			var cross := (points[i] - center).cross(points[k] - center)
			if cross.length() > normal.length():
				normal = cross
	return normal.normalized()


static func get_center(points: PackedVector3Array) -> Vector3:
	var center := Vector3.ZERO
	for v in points:
		center += v / points.size()
	return center


static func _sort_around(pane: PackedInt32Array, vertices: PackedVector3Array) -> PackedInt32Array:
	var points := PackedVector3Array()
	for v in pane:
		points.append(vertices[v])
	var center := get_center(points)
	var normal := get_normal(points)
	var side := points[0] - center
	var order: Array[int] = []
	order.assign(pane)
	order.sort_custom(func(a: int, b: int) -> bool:
		return side.signed_angle_to(vertices[a] - center, normal) < side.signed_angle_to(vertices[b] - center, normal))
	return PackedInt32Array(order)
