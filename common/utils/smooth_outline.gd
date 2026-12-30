extends RefCounted

## Белая окантовка для гранёных моделей. Она раздувает модель по нормалям, а у острых граней нормали
## расходятся и контур рвётся. Поэтому контур рисует невидимая копия с усреднёнными нормалями.

const OUTLINE := preload("res://assets/_master/x-ray_mat.tres")
const WELD := 0.0005 ## Вершины ближе этого — одна и та же


static func apply(source: MeshInstance3D) -> void:
	for surface in source.mesh.get_surface_count():
		_drop_own_outline(source, surface)
	var copy := MeshInstance3D.new()
	copy.name = "Outline"
	copy.mesh = build(source.mesh, source.transform)
	copy.material_override = OUTLINE
	copy.layers = source.layers
	copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	source.get_parent().add_child(copy)


## Та же модель с усреднёнными нормалями
static func build(source: Mesh, place := Transform3D.IDENTITY) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals: Dictionary[Vector3, Vector3] = {}
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, indices.size(), 3):
			var corners: Array[Vector3] = []
			for j in 3:
				corners.append(place * vertices[indices[i + j]])
			var normal := (corners[0] - corners[2]).cross(corners[0] - corners[1]).normalized()
			for j in 3:
				var key := corners[j].snappedf(WELD)
				var angle := (corners[(j + 1) % 3] - corners[j]).angle_to(corners[(j + 2) % 3] - corners[j])
				normals[key] = normals.get(key, Vector3.ZERO) + normal * angle
				points.append(corners[j])

	var smooth := PackedVector3Array()
	for point in points:
		smooth.append(normals[point.snappedf(WELD)].normalized())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = smooth
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _drop_own_outline(source: MeshInstance3D, surface: int) -> void:
	var material := source.get_active_material(surface)
	if material and material.next_pass:
		var plain := material.duplicate() as Material
		plain.next_pass = null
		source.set_surface_override_material(surface, plain)
