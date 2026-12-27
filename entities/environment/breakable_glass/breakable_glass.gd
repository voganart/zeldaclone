class_name BreakableGlass
extends StaticBody3D

## Стекло оранжереи: каждая пластина бьётся отдельно, рамы остаются.
## Кулак бьёт одну пластину, тяжёлый удар — соседние, удар о землю — всё в своём радиусе.
## Коллайдеры собирает tools/gen_greenhouse_colliders.gd: у пластины N форма PaneN,
## а у купола — первые PANE_FACES * N вершин общей сетки.

const PANE_FACES := 48 # Вершин коллайдера на пластину в сетке купола
const LAYER := 256
const REACH := 1.3 ## Дальше от кулака стекло не бьётся
const SLAM_SHARE := 0.75 # Дальние стёкла волна только качнёт
const LIFETIME := 4.0
const FLOOR_MASK := 8 | 16 | 64
const SHARDS := preload("res://entities/environment/breakable_glass/glass_shards.gdshader")
const SOUNDS: Array[AudioStream] = [
	preload("res://assets/audio/sfx/glass/glass_break_01.wav"),
	preload("res://assets/audio/sfx/glass/glass_break_02.wav"),
	preload("res://assets/audio/sfx/glass/glass_break_03.wav"),
]

@export var heavy_radius := 1.4 ## Сколько стекла вокруг кулака выбивает финальный удар

static var _shard_material: ShaderMaterial

var _panes: Array[PackedInt32Array] = [] # Вершины каждой пластины по кругу
var _pane_of_vertex := PackedInt32Array()
var _arrays: Array = []
var _broken := {}
var _teeth := PackedVector3Array() # Обломки, оставшиеся в углах рам
var _teeth_node: MeshInstance3D

@onready var _glass: MeshInstance3D = $"../Glass"


## Удар о землю бьёт по площади: выбивает всё стекло вокруг героя
func take_damage(_amount: float, knockback_force: Vector3, _is_heavy: bool = false) -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if player:
		break_at(player.global_position, player.ground_slam_ability.slam_radius * SLAM_SHARE, knockback_force.normalized() + Vector3.DOWN * 2.0)


## radius 0 — только ближайшая пластина. push — куда летят осколки, м/с
func break_at(point: Vector3, radius: float, push: Vector3) -> void:
	if _panes.is_empty():
		_prepare()
	var local := to_local(point)
	var hit: Array[int] = []
	var nearest := REACH
	for i in _panes.size():
		if _broken.has(i):
			continue
		var distance := local.distance_to(_closest_point(i, local))
		if radius > 0.0 and distance <= radius:
			hit.append(i)
		elif radius <= 0.0 and distance < nearest:
			nearest = distance
			hit = [i]
	if hit.is_empty():
		return

	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	tool.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for i in hit:
		_broken[i] = true
		_shatter(tool, i, point, push)
	_launch(tool.commit())
	_remove_colliders(hit)
	_rebuild_glass()
	AudioManager.play_sfx_3d(SOUNDS.pick_random(), point, true, minf(hit.size() - 1.0, 5.0))


func _prepare() -> void:
	_arrays = _glass.mesh.surface_get_arrays(0)
	_panes = GlassPanes.split_panes(_arrays)
	_pane_of_vertex.resize(_arrays[Mesh.ARRAY_VERTEX].size())
	for i in _panes.size():
		for v in _panes[i]:
			_pane_of_vertex[v] = i


func _get_points(pane: int) -> PackedVector3Array:
	var points := PackedVector3Array()
	for v in _panes[pane]:
		points.append(_arrays[Mesh.ARRAY_VERTEX][v])
	return points


func _closest_point(pane: int, to: Vector3) -> Vector3:
	var points := _get_points(pane)
	var normal := GlassPanes.get_normal(points)
	var flat := to - normal * normal.dot(to - points[0])
	for i in range(1, points.size() - 1):
		if Geometry3D.ray_intersects_triangle(flat + normal, -normal, points[0], points[i], points[i + 1]) != null:
			return flat
	var best := points[0]
	for i in points.size():
		var on_edge := Geometry3D.get_closest_point_to_segment(to, points[i], points[(i + 1) % points.size()])
		if on_edge.distance_squared_to(to) < best.distance_squared_to(to):
			best = on_edge
	return best


# Трещины лучами от места удара и одно рваное кольцо поперёк
func _shatter(tool: SurfaceTool, pane: int, point: Vector3, push: Vector3) -> void:
	var points := _get_points(pane)
	var center := global_transform * GlassPanes.get_center(points)
	var impact := (global_transform * _closest_point(pane, to_local(point))).lerp(center, 0.25)
	var rim := PackedVector3Array()
	for i in points.size():
		var a := global_transform * points[i]
		var b := global_transform * points[(i + 1) % points.size()]
		rim.append(a)
		rim.append(a.lerp(b, randf_range(0.35, 0.65)))
		if randf() < 0.65:
			var previous := points[(i - 1 + points.size()) % points.size()]
			_teeth.append_array([
				points[i],
				points[i].lerp(points[(i + 1) % points.size()], randf_range(0.1, 0.28)),
				points[i].lerp(previous, randf_range(0.1, 0.28)),
			])
	var ring := PackedVector3Array()
	for v in rim:
		ring.append(impact.lerp(v, randf_range(0.35, 0.65)))

	var floor_y := _find_floor(impact + push.normalized() * 0.4)
	var normal := (global_basis * GlassPanes.get_normal(points)).normalized()
	for i in rim.size():
		var next := (i + 1) % rim.size()
		for shard: PackedVector3Array in [
			PackedVector3Array([impact, ring[i], ring[next]]),
			PackedVector3Array([ring[i], rim[i], rim[next]]),
			PackedVector3Array([ring[i], rim[next], ring[next]]),
		]:
			_add_shard(tool, shard, normal, impact, push, floor_y)


func _add_shard(tool: SurfaceTool, shard: PackedVector3Array, normal: Vector3, impact: Vector3, push: Vector3, floor_y: float) -> void:
	var center := GlassPanes.get_center(shard)
	var out := center - impact
	# Ближе к удару осколки летят быстрее
	var force := 1.0 / (1.0 + out.length())
	var velocity := push * force * randf_range(0.5, 1.1) + out * randf_range(0.6, 1.8)
	velocity += Vector3(randf_range(-0.6, 0.6), randf_range(0.0, 1.8), randf_range(-0.6, 0.6))
	var custom_0 := Color(center.x, center.y, center.z, floor_y + randf_range(0.015, 0.04))
	var custom_1 := Color(velocity.x, velocity.y, velocity.z, randi_range(-2, 2))
	for i in 3:
		tool.set_normal(normal)
		tool.set_uv([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN][i])
		tool.set_custom(0, custom_0)
		tool.set_custom(1, custom_1)
		tool.add_vertex(shard[i])


func _find_floor(from: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 40.0, FLOOR_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if hit else from.y - 40.0


func _launch(mesh: ArrayMesh) -> void:
	if not _shard_material:
		_shard_material = ShaderMaterial.new()
		_shard_material.shader = SHARDS
		_shard_material.set_shader_parameter("lifetime", LIFETIME)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _shard_material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = mesh.get_aabb().grow(8.0).expand(mesh.get_aabb().position + Vector3.DOWN * 20.0)
	node.top_level = true
	add_child(node)
	node.global_transform = Transform3D.IDENTITY
	var tween := node.create_tween()
	tween.tween_method(func(age: float) -> void: node.set_instance_shader_parameter(&"age", age), 0.0, LIFETIME, LIFETIME)
	tween.tween_callback(node.queue_free)


func _remove_colliders(hit: Array[int]) -> void:
	var dome := get_node_or_null("Dome") as CollisionShape3D
	if not dome:
		for i in hit:
			get_node("Pane%d" % i).set_deferred("disabled", true)
		return
	var shape: ConcavePolygonShape3D = dome.shape
	var faces := shape.get_faces()
	for i in hit:
		for k in PANE_FACES: # Вырожденные треугольники: порядок остальных не сдвигается
			faces[i * PANE_FACES + k] = faces[i * PANE_FACES]
	var changed := ConcavePolygonShape3D.new()
	changed.backface_collision = true
	changed.set_faces(faces)
	dome.set_deferred("shape", changed)


func _rebuild_glass() -> void:
	var left := PackedInt32Array()
	var indices: PackedInt32Array = _arrays[Mesh.ARRAY_INDEX]
	for t in range(0, indices.size(), 3):
		if not _broken.has(_pane_of_vertex[indices[t]]):
			left.append_array([indices[t], indices[t + 1], indices[t + 2]])
	var material := _glass.get_active_material(0)
	if left.is_empty():
		_glass.visible = false
	else:
		var arrays := _arrays.duplicate()
		arrays[Mesh.ARRAY_INDEX] = left
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, material)
		_glass.mesh = mesh

	if _teeth.is_empty():
		return
	if not _teeth_node:
		_teeth_node = MeshInstance3D.new()
		_teeth_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_teeth_node)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in _teeth:
		tool.add_vertex(v)
	tool.generate_normals()
	tool.set_material(material)
	_teeth_node.mesh = tool.commit()
