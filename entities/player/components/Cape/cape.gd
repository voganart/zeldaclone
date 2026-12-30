extends Node3D

## Плащ героя: простая верле-ткань без физических тел.
## Повесить узлом под Skeleton3D (transform — единичный). Верхний ряд держится за кость bone_name.

enum Hem { STRAIGHT, ROUNDED, TAILS, RAGGED }

const COLS := 7
const ROWS := 8
const COUNT := COLS * ROWS
const ITERATIONS := 2
const THICKNESS := 0.018
const PIN_HALF_WIDTH := 0.17 # Крепление спрятано под накидкой
const PIN_HEIGHT := 1.03
const FLAP_HEIGHT := 0.9 # Выше этого второй ряд не поднимается: ткань выходит из-под края накидки
const MAX_AIR_SPEED := 9.0 # Быстрее рывок и падение ткань не вытягивают
const FOLLOW := 0.5 # Доля рывка героя, которую ткань повторяет без запаздывания
const UNFOLD_TIME := 0.7
const FLAP_SHAPE := &"cape_flap" # Блендшейп героя: накидка приподнята, под неё заходит плащ
const SAIL_LENGTH := 0.95 # Раскрытый плащ, от плеч до хвоста
const SAIL_HAND := 0.42 # На какой доле длины край лежит в кисти
const RAGGED := [0.92, 0.8, 1.0, 0.84, 0.97, 0.8, 0.9]

@export_group("Look")
## Цвет снаружи
@export var color: Color = Color("c23a2c"):
	set(value):
		color = value
		_update_texture()
## Цвет каймы
@export var trim_color: Color = Color("f2ad28"):
	set(value):
		trim_color = value
		_update_texture()
## Цвет подкладки
@export var lining_color: Color = Color("6d1d1c"):
	set(value):
		lining_color = value
		_update_texture()
## Форма нижнего края
@export var hem: Hem = Hem.TAILS:
	set(value):
		hem = value
		_rebuild()
## Длина от плеч, м
@export_range(0.3, 1.0, 0.01) var length: float = 0.8:
	set(value):
		length = value
		_rebuild()
## Ширина внизу, м
@export_range(0.4, 1.2, 0.01) var width: float = 0.76:
	set(value):
		width = value
		_rebuild()
@export var material: ShaderMaterial

@export_group("Cloth")
## Насколько ткань держит форму: 0 — шёлк, 1 — войлок
@export_range(0.0, 1.0, 0.01) var stiffness: float = 0.3
## Сила притяжения ткани
@export_range(0.0, 30.0, 0.1) var gravity: float = 12.0
## Сопротивление воздуха: больше — сильнее отлетает на бегу
@export_range(0.0, 6.0, 0.05) var air_drag: float = 3.6
## Постоянный ветер в мире, м/с
@export var wind: Vector3 = Vector3(0.25, 0.0, 0.15)
## Сила трепетания
@export_range(0.0, 3.0, 0.05) var flutter: float = 1.0

@export_group("Attachment")
## Кость, за которую держится верхний ряд
@export var bone_name: StringName = &"spine_02.x"
## Сдвиг за один тик, после которого плащ переносится целиком, без рывка
@export_range(0.5, 5.0, 0.1) var teleport_distance: float = 1.2

var _skeleton: Skeleton3D
var _body: CharacterBody3D
var _mesh: ArrayMesh
var _mesh_instance: MeshInstance3D
var _material: ShaderMaterial
var _bones := PackedInt32Array()
var _modifiers: Array[SkeletonModifier3D] = []
var _poses: Array[Transform3D] = [] # Итоговые позы костей, уже с приседом и прочими модификаторами
var _spine_rest: Transform3D
var _pelvis_rest: Transform3D

var _rest := PackedVector3Array() # Форма покоя в пространстве скелета
var _points := PackedVector3Array() # Мировые координаты
var _previous := PackedVector3Array()
var _down_length := PackedFloat32Array()
var _side_length := PackedFloat32Array()
var _vertices := PackedVector3Array()
var _normals := PackedInt32Array()
var _normal_offset: int = 0
var _normal_step: int = 1
var _last_root: Transform3D
var _last_delta: float = 0.0
var _last_velocity: Vector3 = Vector3.ZERO
var _time: float = 0.0
var _needs_reset: bool = true
var spread: float = 0.0 ## 1 — плащ раскрыт парусом: Тико держит его за края и планирует
var _unfold: float = 1.0 # Доля длины, пока плащ раскрывается
var _mesh_dirty: bool = false
var _flap_mesh: MeshInstance3D
var _flap_index: int = -1

func _ready() -> void:
	_skeleton = get_parent() as Skeleton3D
	if not _skeleton:
		push_warning("Cape: родитель должен быть Skeleton3D")
		set_physics_process(false)
		set_process(false)
		return
	for bone in [bone_name, &"root.x", &"thigh_stretch.l", &"leg_stretch.l", &"foot.l", &"thigh_stretch.r", &"leg_stretch.r", &"foot.r", &"forearm_stretch.l", &"middle1.l", &"forearm_stretch.r", &"middle1.r", &"arm_stretch.l", &"arm_stretch.r"]:
		var index := _skeleton.find_bone(bone)
		if index < 0:
			push_warning("Cape: нет кости %s" % bone)
			set_physics_process(false)
			set_process(false)
			return
		_bones.append(index)
	_spine_rest = _skeleton.get_bone_global_rest(_bones[0]).affine_inverse()
	_pelvis_rest = _skeleton.get_bone_global_rest(_bones[1]).affine_inverse()

	var node := _skeleton.get_parent()
	while node and not node is CharacterBody3D:
		node = node.get_parent()
	_body = node as CharacterBody3D

	for child in _skeleton.get_children():
		if child is MeshInstance3D and child.find_blend_shape_by_name(FLAP_SHAPE) >= 0:
			_flap_mesh = child
			_flap_index = child.find_blend_shape_by_name(FLAP_SHAPE)
	visibility_changed.connect(func() -> void: _set_flap(float(visible)))
	_set_flap(float(visible))

	_poses.resize(_bones.size())
	_read_poses()
	for child in _skeleton.get_children():
		if child is SkeletonModifier3D:
			_modifiers.append(child)
	_skeleton.skeleton_updated.connect(_read_poses)

	_material = material.duplicate()
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.layers = 2 # Characters, как у героя
	_mesh_instance.custom_aabb = AABB(Vector3(-1.5, -1.0, -1.5), Vector3(3.0, 3.5, 3.0))
	add_child(_mesh_instance)

	process_priority = 100
	process_physics_priority = 20 # После движения и анимации героя
	_update_texture()
	_rebuild()

func _read_poses() -> void:
	for i in _bones.size():
		_poses[i] = _skeleton.get_bone_global_pose(_bones[i])

## Вернуть плащ в форму покоя
func reset() -> void:
	_needs_reset = true

## Герой получил плащ: ткань выпадает из-за плеч
func unfold() -> void:
	visible = true
	_set_flap(0.0)
	create_tween().tween_method(_set_flap, 0.0, 1.0, UNFOLD_TIME * 0.4)
	_unfold = 0.05
	create_tween().tween_property(self, "_unfold", 1.0, UNFOLD_TIME)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_needs_reset = true

# Без плаща накидка прилегает к спине
func _set_flap(amount: float) -> void:
	if _flap_mesh:
		_flap_mesh.set_blend_shape_value(_flap_index, amount)

func _hem_scale(col: int) -> float:
	var side := absf(col / 3.0 - 1.0)
	match hem:
		Hem.ROUNDED: return 1.0 - 0.22 * side * side
		Hem.TAILS: return [0.74, 0.93, 1.0, 0.92][absi(col - 3)]
		Hem.RAGGED: return RAGGED[col]
	return 1.0

func _rebuild() -> void:
	if not _mesh_instance:
		return
	_rest.resize(COUNT)
	_points.resize(COUNT)
	_previous.resize(COUNT)
	_down_length.resize(COUNT)
	_side_length.resize(COUNT)
	for row in ROWS:
		var v := row / float(ROWS - 1)
		for col in COLS:
			var u := col / 3.0 - 1.0
			_rest[row * COLS + col] = Vector3(
				u * lerpf(PIN_HALF_WIDTH, width * 0.5, pow(v, 0.55)),
				lerpf(PIN_HEIGHT, 1.09 - length * _hem_scale(col), v) - 0.04 * u * u,
				-lerpf(0.25 - 0.07 * u * u, 0.34 - 0.08 * u * u, pow(v, 0.6))
			)
	for i in COUNT:
		if i >= COLS:
			_down_length[i] = _rest[i].distance_to(_rest[i - COLS])
		if i % COLS > 0:
			_side_length[i] = _rest[i].distance_to(_rest[i - 1])
	_build_mesh()
	_needs_reset = true

func _build_mesh() -> void:
	# Два слоя (снаружи и подкладка), сшитые по краю: обводка героя работает без отдельного шейдера
	var uvs := PackedVector2Array()
	var uvs2 := PackedVector2Array()
	var indices := PackedInt32Array()
	_vertices.resize(COUNT * 2)
	var start_normals := PackedVector3Array()
	for layer in 2:
		for i in COUNT:
			@warning_ignore("integer_division")
			var v := (i / COLS) / float(ROWS - 1)
			uvs.append(Vector2((i % COLS) / 6.0 * 0.48 + 0.01 + 0.5 * layer, lerpf(0.01, 0.99, v)))
			uvs2.append(Vector2(0.5, lerpf(0.35, 0.75, v)))
			_vertices[layer * COUNT + i] = _rest[i]
			start_normals.append(Vector3.BACK if layer else Vector3.FORWARD)
	for row in ROWS - 1:
		for col in COLS - 1:
			var a := row * COLS + col
			var b := a + COLS
			indices.append_array([a, b, a + 1, a + 1, b, b + 1])
			indices.append_array([COUNT + a, COUNT + a + 1, COUNT + b, COUNT + a + 1, COUNT + b + 1, COUNT + b])
	var border := PackedInt32Array()
	for col in COLS: border.append(col)
	for row in range(1, ROWS): border.append(row * COLS + COLS - 1)
	for col in range(COLS - 2, -1, -1): border.append((ROWS - 1) * COLS + col)
	for row in range(ROWS - 2, 0, -1): border.append(row * COLS)
	for k in border.size():
		var a := border[k]
		var b := border[(k + 1) % border.size()]
		indices.append_array([a, b, COUNT + a, b, COUNT + b, COUNT + a])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = start_normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uvs2
	arrays[Mesh.ARRAY_INDEX] = indices
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	_normal_offset = RenderingServer.mesh_surface_get_format_offset(_mesh.surface_get_format(0), COUNT * 2, Mesh.ARRAY_NORMAL)
	# Рядом с каждой нормалью в буфере может лежать касательная — шаг берём у движка
	@warning_ignore("integer_division")
	_normal_step = RenderingServer.mesh_surface_get_format_normal_tangent_stride(_mesh.surface_get_format(0), COUNT * 2) / 4
	_normals.resize(COUNT * 2 * _normal_step)
	_normals.fill(_pack_normal(Vector3.RIGHT))
	_mesh_instance.mesh = _mesh
	_mesh_instance.material_override = _material

func _update_texture() -> void:
	if not _material:
		return
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	image.fill(trim_color)
	image.fill_rect(Rect2i(3, 0, 26, 57), color)
	image.fill_rect(Rect2i(35, 0, 26, 57), lining_color)
	_material.set_shader_parameter("albedo_texture", ImageTexture.create_from_image(image))

func _physics_process(delta: float) -> void:
	if not is_visible_in_tree():
		_needs_reset = true
		return
	_simulate(delta)
	_mesh_dirty = true

func _process(_delta: float) -> void:
	# При низком fps тиков несколько на кадр, а меш грузим один раз
	if _mesh_dirty:
		_mesh_dirty = false
		_update_mesh()

func _simulate(delta: float) -> void:
	var root := _skeleton.global_transform
	if _needs_reset:
		_needs_reset = false
		_points = root * _rest
		if _unfold < 1.0:
			for i in range(COLS, COUNT):
				_points[i] = _points[i % COLS].lerp(_points[i], _unfold)
		_previous = _points.duplicate()
		_last_delta = 0.0
		_last_velocity = Vector3.ZERO
	elif root.origin.distance_squared_to(_last_root.origin) > teleport_distance * teleport_distance:
		_points = (root * _last_root.affine_inverse()) * _points
		_previous = _points.duplicate()
		_last_root.origin = root.origin
		_last_velocity = Vector3.ZERO
	var velocity := (root.origin - _last_root.origin) / delta if _last_delta > 0.0 else Vector3.ZERO
	# Часть рывка героя ткань получает сразу, иначе на старте и стопе её комкает
	var push := (velocity - _last_velocity) * delta * FOLLOW
	_last_velocity = velocity
	_last_root = root
	delta = clampf(delta, 0.0001, 0.034)
	var inertia := minf(delta / _last_delta, 2.0) * 0.985 if _last_delta > 0.0 else 0.0
	_last_delta = delta
	_time += delta

	# Без модификаторов поза этого тика уже готова; с ними верна только та, что пришла по сигналу
	var modified := false
	for modifier in _modifiers:
		modified = modified or modifier.active
	if not modified:
		_read_poses()

	var points := _points
	var previous := _previous
	var down := _down_length
	if _unfold != 1.0:
		down = _down_length.duplicate()
		for i in COUNT:
			down[i] *= _unfold
	var side := _side_length

	# --- КРЕПЛЕНИЕ ---
	var spine := root * _poses[0] * _spine_rest
	var pelvis := root * _poses[1] * _pelvis_rest
	for i in COLS:
		var pin := spine * _rest[i]
		points[i] = pin
		previous[i] = pin

	# --- ДВИЖЕНИЕ: инерция, вес, воздух, лёгкое стремление к форме покоя ---
	var speed := minf(velocity.length(), MAX_AIR_SPEED)
	var back := -root.basis.z.normalized()
	var drag := minf(air_drag * delta, 0.5)
	var fall := Vector3(0.0, -gravity * delta * delta, 0.0)
	var hold := (0.0005 + stiffness * 0.01) * minf(delta * 60.0, 1.0)
	var rest := root * _rest
	var wave_strength := flutter * (0.35 + speed * 0.5) * drag * delta
	var wave_time := _time * (3.0 + speed * 1.6)
	var max_step := MAX_AIR_SPEED * delta
	for i in range(COLS, COUNT):
		var point := points[i]
		var step := (point - previous[i]) * inertia
		var air := step.limit_length(max_step)
		@warning_ignore("integer_division")
		var row := i / COLS
		var wave := sin(wave_time - row * 0.9 + (i % COLS) * 0.55) * wave_strength * row * 0.3
		previous[i] = point
		point += step + push + (wind * delta - air) * drag + back * wave + fall
		points[i] = point.lerp(rest[i], hold)

	# --- ПРЕПЯТСТВИЯ: концы капсул в мире ---
	var from := PackedVector3Array()
	var to := PackedVector3Array()
	var bone_points := PackedVector3Array()
	for i in range(2, _bones.size()):
		bone_points.append(root * _poses[i].origin)
	for k in [[0, 1], [1, 2], [3, 4], [4, 5], [6, 7], [8, 9], [10, 6], [11, 8]]:
		from.append(bone_points[k[0]])
		to.append(bone_points[k[1]] - from[from.size() - 1])
	var spine_inverse := spine.affine_inverse()
	var pelvis_inverse := pelvis.affine_inverse()
	var on_floor := _body != null and _body.is_on_floor()
	var floor_normal := _body.get_floor_normal() if on_floor else Vector3.UP
	var floor_level := floor_normal.dot(_body.global_position) + 0.03 if on_floor else 0.0

	for iteration in ITERATIONS:
		# --- ДЛИНА НИТЕЙ ---
		for i in range(COLS, COUNT):
			var offset := points[i] - points[i - COLS]
			var distance := offset.length()
			offset *= (distance - down[i]) / maxf(distance, 0.0001)
			if i < COLS * 2:
				points[i] -= offset
			else:
				points[i] -= offset * 0.7
				points[i - COLS] += offset * 0.3
			if i % COLS > 0:
				offset = points[i] - points[i - 1]
				distance = offset.length()
				offset *= (distance - side[i]) / maxf(distance, 0.0001) * 0.4
				points[i] -= offset
				points[i - 1] += offset

	# --- ТЕЛО, НОГИ, РУКИ, ПОЛ: последними, чтобы ткань точно осталась снаружи ---
	for i in range(COLS, COUNT):
		var point := points[i]
		var above := points[i - COLS]
		var thread := point - above
		if thread.length_squared() > down[i] * down[i] * 1.21:
			point = above + thread.normalized() * down[i] * 1.1
		var upper := i < COLS * 4
		var local := (spine_inverse if upper else pelvis_inverse) * point
		var surface := -0.3 + maxf(absf(local.x) - 0.08, 0.0) * 0.5
		# Потолок над плечами: в падении плащ взлетает, но не накрывает голову
		var ceiling := FLAP_HEIGHT if i < COLS * 2 else 1.12 + maxf(-local.z - 0.3, 0.0) * 0.35
		if local.z > surface or local.y > ceiling:
			# Лишнюю высоту переводим в отлёт назад, чтобы ткань не сминалась в ком
			local.z = minf(local.z, surface) - maxf(local.y - ceiling, 0.0) * 0.7
			local.y = minf(local.y, ceiling)
			point = (spine if upper else pelvis) * local
		# Рука и нога — по тому, с какой стороны точка сейчас: на развороте ткань сносит вбок
		if i >= COLS * 3:
			if local.x > -0.04:
				point = _push_out(point, from[0], to[0], 0.13)
				point = _push_out(point, from[1], to[1], 0.13)
			if local.x < 0.04:
				point = _push_out(point, from[2], to[2], 0.13)
				point = _push_out(point, from[3], to[3], 0.13)
		if absf(local.x) > 0.14:
			var arm := 4 if local.x > 0.0 else 5
			point = _push_out(point, from[arm], to[arm], 0.115)
			if i < COLS * 5:
				point = _push_out(point, from[arm + 2], to[arm + 2], 0.125)
		if on_floor:
			var depth := floor_level - floor_normal.dot(point)
			if depth > 0.0:
				point += floor_normal * depth
		points[i] = point
	if spread > 0.0:
		_open_sail(points, root)
	_points = points
	_previous = previous

# Парус: верх у плеч, края в кистях, середину и хвост надувает воздух
func _open_sail(points: PackedVector3Array, root: Transform3D) -> void:
	var weight := smoothstep(0.0, 1.0, spread)
	var to_local := root.affine_inverse()
	for i in range(COLS, COUNT):
		@warning_ignore("integer_division")
		var v := (i / COLS) / float(ROWS - 1)
		var u := (i % COLS) / 3.0 - 1.0
		var hand := _poses[9 if u > 0.0 else 11].origin
		var middle := to_local * points[3] + Vector3(0.0, 0.34 * sin(PI * minf(v * 0.8, 1.0)), -SAIL_LENGTH * v)
		var edge := to_local * points[6 if u > 0.0 else 0]
		if v < SAIL_HAND:
			edge = edge.lerp(hand, v / SAIL_HAND)
		else:
			var tail := (v - SAIL_HAND) / (1.0 - SAIL_HAND)
			edge = hand + Vector3(-hand.x * 0.35 * tail, 0.05 * sin(PI * tail), -SAIL_LENGTH * 0.62 * tail)
		var sail := middle.lerp(edge, pow(absf(u), 1.35))
		sail.y += 0.12 * (1.0 - u * u) * sin(PI * v) + sin(_time * 13.0 - v * 5.0 + u * 2.0) * 0.03 * v
		points[i] = points[i].lerp(root * sail, weight)

func _push_out(point: Vector3, start: Vector3, axis: Vector3, radius: float) -> Vector3:
	var offset := point - start
	offset -= axis * clampf(offset.dot(axis) / axis.length_squared(), 0.0, 1.0)
	var distance := offset.length_squared()
	if distance >= radius * radius or distance < 0.000001:
		return point
	return point + offset * (radius / sqrt(distance) - 1.0)

func _update_mesh() -> void:
	var points := _last_root.affine_inverse() * _points
	# Поза могла обновиться уже после тика — верхний край не должен отставать от плеч
	var spine := _poses[0] * _spine_rest
	for i in COLS:
		points[i] = spine * _rest[i]
	for i in COUNT:
		@warning_ignore("integer_division")
		var row := i / COLS
		var col := i % COLS
		var right := points[i + 1 if col < COLS - 1 else i] - points[i - 1 if col > 0 else i]
		var under := points[i + COLS if row < ROWS - 1 else i] - points[i - COLS if row > 0 else i]
		var normal := right.cross(under).normalized()
		var point := points[i]
		_vertices[i] = point + normal * THICKNESS * 0.5
		_vertices[COUNT + i] = point - normal * THICKNESS * 0.5
		# На краю нормаль чуть наружу — оттуда растёт обводка
		var edge := Vector3.ZERO
		if col == 0: edge -= right.normalized()
		elif col == COLS - 1: edge += right.normalized()
		if row == ROWS - 1: edge += under.normalized()
		elif row == 0: edge -= under.normalized()
		_normals[i * _normal_step] = _pack_normal(normal + edge * 0.7)
		_normals[(COUNT + i) * _normal_step] = _pack_normal(edge * 0.7 - normal)
	_mesh.surface_update_vertex_region(0, 0, _vertices.to_byte_array())
	_mesh.surface_update_vertex_region(0, _normal_offset, _normals.to_byte_array())

func _pack_normal(normal: Vector3) -> int:
	var packed := normal.normalized().octahedron_encode()
	return int(packed.x * 65535.0) | (int(packed.y * 65535.0) << 16)
