class_name VisionIndicator
extends MeshInstance3D

## Показывает на земле, где спокойный враг увидит игрока. У дневных врагов виден,
## только пока игрок крадётся (always_visible — всегда). Создаёт его VisionComponent.
##
## Стены вокруг врага хранятся в текстуре по мировым углам: поворот врага лучи не сдвигает,
## а край стены внутри ячейки ищется делением пополам, поэтому срез не скачет.

const SLOTS := 90 ## Ячеек на полный круг; столько же в шейдере
const STEP := TAU / SLOTS
const MARGIN := 1 # Ячеек с запасом по краям сектора: враг поворачивается между тактами
const SPLIT_STEPS := 4 # Точность края стены — 1/16 ячейки
const CORNER_GAP := 0.2 # Перепад дальности между соседними лучами, за которым ищем край
const MOVE_GAP := 0.02
const EDGE := 0.25 # Мягкий край, как в шейдере
const SCAN_TICKS := 4 # Идущий враг ощупывает стены раз в столько тактов; между замерами — плавный переход
const REFRESH_PER_TICK := 2 # Стоящий враг перепроверяет стены понемногу: двери, платформы
const MAX_EXCLUDED := 24
const AIM := 0.7 # Доля пути, на которой взгляд проходит над стеной, если цель сразу за ней
const HEIGHT_BAND := 0.7
const MESH_SEGMENTS := 12

@export var show_distance := 11.0
@export var fade_time := 0.3
@export var body_margin := 0.2 ## Отступ начала сектора от тела

var vision: VisionComponent
var enemy: Node3D
var always_visible := false

var _opacity := 0.0
var _radius := 0.0
var _reach := 0.0
var _mesh_range := 0.0 # Под какую дальность построен меш
var _limit := 0.0 # Дальше сектор не рисуется, края стен там не нужны
var _half_angle := 0.0
var _material: ShaderMaterial
var _query := PhysicsRayQueryParameters3D.new()
var _space: PhysicsDirectSpaceState3D
var _excluded: Array[RID] = []
var _solid := RID() # Последняя стена: повторно её тип не проверяем

# Два последних замера стен: шейдер плавно переходит от прошлого к текущему
var _current := 0
var _origins: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _filled: Array[PackedByteArray] = []
var _eye := Vector3.INF
var _scan_age := SCAN_TICKS # Тактов с последнего замера
var _refresh_slot := 0
var _cells := PackedFloat32Array() # 4 строки RGBA: стены и край первого замера, затем второго
var _cells_changed := false
var _image: Image
var _texture: ImageTexture

# Лучи текущего замера по границам ячеек
var _cast_done := PackedByteArray()
var _distances := PackedFloat32Array()
var _normals := PackedVector3Array()
var _hit_distance := 0.0
var _hit_normal := Vector3.ZERO


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_material = material_override
	_radius = vision.sight_range
	_half_angle = deg_to_rad(vision.sight_angle * 0.5)
	for i in 2:
		var filled := PackedByteArray()
		filled.resize(SLOTS)
		_filled.append(filled)
	_cast_done.resize(SLOTS)
	_distances.resize(SLOTS)
	_normals.resize(SLOTS)
	_cells.resize(SLOTS * 4 * 4)
	_image = Image.create_from_data(SLOTS, 4, false, Image.FORMAT_RGBAF, _cells.to_byte_array())
	_texture = ImageTexture.create_from_image(_image)
	_material.set_shader_parameter("walls", _texture)
	_material.set_shader_parameter("half_angle", _half_angle)
	_material.set_shader_parameter("height_band", HEIGHT_BAND)
	hide()


func _process(delta: float) -> void:
	var player := vision.player_target as Player
	var wanted := false
	if is_instance_valid(player) and enemy.is_unaware() and (always_visible or player.is_crouching):
		wanted = enemy.global_position.distance_to(player.global_position) < show_distance
	_opacity = move_toward(_opacity, 1.0 if wanted else 0.0, delta / fade_time)
	if _opacity <= 0.0:
		visible = false
		return
	if _mesh_range != vision.sight_range:
		_mesh_range = vision.sight_range
		_reach = _mesh_range + 1.0
		mesh = _build_mesh()
	if not visible:
		visible = true
		_origins[_current] = Vector3.INF
		_material.set_shader_parameter("inner_radius", _get_body_radius() + body_margin)
	# Присел — сектор на глазах сжимается: видно, что так незаметнее
	_radius = lerpf(_radius, vision.get_sight_range(), 1.0 - exp(-8.0 * delta))
	var blend := minf((_scan_age + Engine.get_physics_interpolation_fraction()) / SCAN_TICKS, 1.0)
	# Тело врага рисуется сглаженным между тактами физики — сектор должен идти вместе с ним
	var body := enemy.get_global_transform_interpolated()
	var yaw := atan2(body.basis.z.x, body.basis.z.z)
	global_transform = Transform3D(Basis(Vector3.UP, yaw), body.origin)
	_material.set_shader_parameter("opacity", _opacity)
	_material.set_shader_parameter("center", body.origin)
	_material.set_shader_parameter("yaw", yaw)
	_material.set_shader_parameter("sight_radius", _radius)
	_material.set_shader_parameter("awareness", vision.awareness)
	_material.set_shader_parameter("blend", blend)


func _physics_process(_delta: float) -> void:
	if not visible:
		return
	_scan_age += 1
	_space = get_world_3d().direct_space_state
	var origin := enemy.global_position
	var eye := origin + Vector3.UP * _get_ray_height()
	if not _origins[_current].is_finite():
		_start_scan(origin, eye, false)
	elif _scan_age >= SCAN_TICKS and _is_my_tick() and _eye.distance_squared_to(eye) > MOVE_GAP * MOVE_GAP:
		_start_scan(origin, eye, true)
	else:
		_refresh()
	_fill_sector()
	if _cells_changed:
		_cells_changed = false
		_image.set_data(SLOTS, 4, false, Image.FORMAT_RGBAF, _cells.to_byte_array())
		_texture.update(_image)


# Враги щупают стены врозь, а не все в один такт
func _is_my_tick() -> bool:
	return (Engine.get_physics_frames() + get_instance_id()) % SCAN_TICKS == 0


## Та же линия взгляда, что в VisionComponent: от глаз к присевшему или к голове стоящего
func _get_ray_height() -> float:
	var player := vision.player_target as Player
	var crouched := is_instance_valid(player) and player.is_crouching
	var target := vision.player_height_offset if crouched else vision.player_head_offset
	return lerpf(vision.eye_height_offset, target, AIM)


func _start_scan(origin: Vector3, eye: Vector3, smooth: bool) -> void:
	_current = 1 - _current
	_origins[_current] = origin
	_eye = eye
	_limit = maxf(_radius, vision.get_sight_range()) + EDGE
	_scan_age = 0 if smooth else SCAN_TICKS
	_filled[_current].fill(0)
	if not smooth:
		_filled[1 - _current].fill(0)
		_origins[1 - _current] = origin
	_cast_done.fill(0)
	if _excluded.is_empty() or _excluded.size() > MAX_EXCLUDED:
		_excluded.clear()
		_excluded.append((enemy as CollisionObject3D).get_rid())
		if vision.player_target is CollisionObject3D:
			_excluded.append((vision.player_target as CollisionObject3D).get_rid())
		_query.exclude = _excluded
	_material.set_shader_parameter("current_row", _current * 2)
	_material.set_shader_parameter("last_row", 2 - _current * 2)
	_material.set_shader_parameter("current_origin", _origins[_current])
	_material.set_shader_parameter("last_origin", _origins[1 - _current])


func _fill_sector() -> void:
	var filled := _filled[_current]
	var first := _get_first_slot()
	for i in _get_slot_count():
		var slot := posmod(first + i, SLOTS)
		if filled[slot] == 0:
			filled[slot] = 1
			_fill_slot(slot)


func _refresh() -> void:
	for i in REFRESH_PER_TICK:
		_refresh_slot = (_refresh_slot + 1) % _get_slot_count()
		var slot := posmod(_get_first_slot() + _refresh_slot, SLOTS)
		if _cast_done[slot] == 0:
			continue
		var was := _distances[slot]
		_cast_border(slot)
		if absf(was - _distances[slot]) > MOVE_GAP:
			_filled[_current][slot] = 0
			_filled[_current][posmod(slot - 1, SLOTS)] = 0


func _get_first_slot() -> int:
	return floori((enemy.global_rotation.y - _half_angle) / STEP) - MARGIN


func _get_slot_count() -> int:
	return mini(ceili(_half_angle * 2.0 / STEP) + 1 + MARGIN * 2, SLOTS)


# Ячейка — две прямые стены по сторонам от края. Обратная дальность до прямой стены
# почти линейна по углу, поэтому ровная стена остаётся ровной
func _fill_slot(slot: int) -> void:
	var next := (slot + 1) % SLOTS
	if _cast_done[slot] == 0:
		_cast_border(slot)
	if _cast_done[next] == 0:
		_cast_border(next)
	var left := _distances[slot]
	var right := _distances[next]
	var before := left
	var after := right
	var split := 0.5
	if _is_corner(left, _normals[slot], right, _normals[next], slot * STEP, (slot + 1) * STEP):
		var low := float(slot)
		var high := slot + 1.0
		var low_normal := _normals[slot]
		var high_normal := _normals[next]
		for i in SPLIT_STEPS:
			var middle := (low + high) * 0.5
			_cast(middle * STEP)
			var is_left := absf(_hit_distance - before) < absf(_hit_distance - after)
			if not _is_corner(before, low_normal, _hit_distance, _hit_normal, low * STEP, middle * STEP):
				is_left = true
			elif not _is_corner(_hit_distance, _hit_normal, after, high_normal, middle * STEP, high * STEP):
				is_left = false
			if is_left:
				low = middle
				before = _hit_distance
				low_normal = _hit_normal
			else:
				high = middle
				after = _hit_distance
				high_normal = _hit_normal
		split = (low + high) * 0.5 - slot
	else:
		before = 2.0 / (1.0 / left + 1.0 / right)
		after = before
	_write_cell(_current, slot, left, before, after, right, split)
	# В прошлом замере этой ячейки не было — переходить не от чего
	if _filled[1 - _current][slot] == 0:
		_write_cell(1 - _current, slot, left, before, after, right, split)


func _write_cell(scan: int, slot: int, left: float, before: float, after: float, right: float, split: float) -> void:
	var at := (scan * 2 * SLOTS + slot) * 4
	_cells[at] = 1.0 / left
	_cells[at + 1] = 1.0 / before
	_cells[at + 2] = 1.0 / after
	_cells[at + 3] = 1.0 / right
	_cells[at + SLOTS * 4] = split
	_cells_changed = true


# Между лучами что-то обрывается: перепад дальности не объясняется косой стеной
func _is_corner(from: float, from_normal: Vector3, to: float, to_normal: Vector3, from_angle: float, to_angle: float) -> bool:
	if absf(from - to) < CORNER_GAP or minf(from, to) > _limit:
		return false
	if from_normal.dot(to_normal) < 0.99:
		return true
	var along := Vector3(sin(to_angle), 0.0, cos(to_angle)) * to - Vector3(sin(from_angle), 0.0, cos(from_angle)) * from
	return absf(along.dot(from_normal)) > 0.05


func _cast_border(slot: int) -> void:
	_cast(slot * STEP)
	_cast_done[slot] = 1
	_distances[slot] = _hit_distance
	_normals[slot] = _hit_normal


func _cast(angle: float) -> void:
	var direction := Vector3(sin(angle), 0.0, cos(angle))
	_query.from = _eye
	_query.to = _eye + direction * _reach
	var hit := _space.intersect_ray(_query)
	while hit and hit.rid != _solid and _is_see_through(hit.collider):
		_excluded.append(hit.rid)
		_query.exclude = _excluded
		hit = _space.intersect_ray(_query)
	if hit:
		_solid = hit.rid
	_hit_distance = maxf(_eye.distance_to(hit.position), 0.05) if hit else _reach
	_hit_normal = hit.normal if hit else Vector3.ZERO


# Те же исключения, что у зрения врага
func _is_see_through(collider: Object) -> bool:
	if collider is RigidBody3D:
		return true
	var node := collider as Node
	return node and (node.is_in_group(GameConstants.GROUP_ENEMIES) or node.is_in_group(VisionComponent.GROUP_SEE_THROUGH))


# По капсуле и по мешу: у элиты и стража тело шире, и отступ больше
func _get_body_radius() -> float:
	var radius := 0.0
	var shape_node := enemy.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape_node and shape_node.shape is CapsuleShape3D:
		radius = (shape_node.shape as CapsuleShape3D).radius * 1.4
	for node: MeshInstance3D in enemy.find_children("*", "MeshInstance3D", true, false):
		if node.is_visible_in_tree() and not node.top_level and node.mesh:
			var bounds := enemy.global_transform.affine_inverse() * node.global_transform * node.get_aabb()
			radius = maxf(radius, (bounds.size.x + bounds.size.z) * 0.25)
	return radius


# Призма по форме сектора: шейдер считается только на нужных точках экрана, а не во всём кубе
func _build_mesh() -> ArrayMesh:
	var half := minf(_half_angle, PI)
	var is_disc := half >= PI * 0.5 # Тупой сектор невыпуклый — берём круг целиком
	if is_disc:
		half = PI
	var outline := PackedVector2Array()
	if not is_disc:
		outline.append(Vector2.ZERO)
	var segments := MESH_SEGMENTS * (2 if is_disc else 1)
	var radius := vision.sight_range / cos(half / segments)
	for i in segments + (0 if is_disc else 1):
		var angle := lerpf(-half, half, float(i) / segments)
		outline.append(Vector2(sin(angle), cos(angle)) * radius)
	var count := outline.size()
	var vertices := PackedVector3Array()
	for point in outline:
		vertices.append(Vector3(point.x, HEIGHT_BAND, point.y))
	for point in outline:
		vertices.append(Vector3(point.x, -HEIGHT_BAND, point.y))
	var indices := PackedInt32Array()
	for i in range(1, count - 1):
		indices.append_array([0, i + 1, i, count, count + i, count + i + 1])
	for i in count:
		var next := (i + 1) % count
		indices.append_array([i, next, count + i, next, count + next, count + i])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result
