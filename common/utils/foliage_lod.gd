extends Node

# Центральный LOD листвы. Один узел на игру, создаётся из graphics_manager.gd.
# MultiMesh листвы общий для всех деревьев одного типа, поэтому visible_instance_count
# трогать нельзя: вместо этого узлу подменяется весь MultiMesh на прореженный вариант,
# тоже общий для всех деревьев этого типа.

const DETAIL_GROUP = "level_detail_objects"
const LEAVES_PATH = "Crown/LeavesMultiMesh"

const UPDATE_INTERVAL = 0.2
# Ближний уровень возвращается на 12% раньше порога, чтобы LOD не мигал на границе
const HYSTERESIS = 0.88

# Уровень N берёт каждый LOD_STRIDES[N]-й лист и немного увеличивает его,
# чтобы силуэт кроны не редел
const LOD_STRIDES: Array[int] = [1, 2, 4]
const LOD_LEAF_SCALE: Array[float] = [1.0, 1.12, 1.3]

const TRANSFORM_FLOATS = 12

var _lod_dists: Array[float] = [35.0, 70.0]
var _shadow_dist: float = 45.0

var _entries: Array[Dictionary] = []
var _known_ids: Dictionary = {}
var _variants: Dictionary = {}
var _time_left: float = 0.0

func _process(delta: float) -> void:
	_time_left -= delta
	if _time_left > 0.0:
		return
	_time_left = UPDATE_INTERVAL
	_update_lods()

func configure(settings: Dictionary) -> void:
	_lod_dists = settings["leaf_lod_dists"]
	_shadow_dist = settings["leaf_shadow_dist"]
	_collect_trees()
	_time_left = UPDATE_INTERVAL
	_update_lods()

func _collect_trees() -> void:
	var alive: Array[Dictionary] = []
	_known_ids.clear()
	for entry in _entries:
		if is_instance_valid(entry["leaves"]):
			alive.append(entry)
			_known_ids[entry["leaves"].get_instance_id()] = true
	_entries = alive
	if _entries.is_empty():
		_variants.clear()

	for node in get_tree().get_nodes_in_group(DETAIL_GROUP):
		var leaves = node.get_node_or_null(LEAVES_PATH) as MultiMeshInstance3D
		if not leaves or not leaves.multimesh:
			continue
		if _known_ids.has(leaves.get_instance_id()):
			continue
		_known_ids[leaves.get_instance_id()] = true
		_entries.append({
			"leaves": leaves,
			"variants": _get_variants(leaves.multimesh),
			"position": leaves.global_transform * leaves.get_aabb().get_center(),
			"lod": 0,
			"shadow": true,
		})

func _update_lods() -> void:
	if _entries.is_empty():
		return
	var camera = get_viewport().get_camera_3d()
	if not camera:
		return
	var camera_pos = camera.global_position

	for entry in _entries:
		var leaves = entry["leaves"]
		if not is_instance_valid(leaves):
			continue
		var dist: float = camera_pos.distance_to(entry["position"])

		var lod = _pick_lod(dist, entry["lod"])
		if lod != entry["lod"]:
			entry["lod"] = lod
			leaves.multimesh = entry["variants"][lod]

		# Тень вдали остаётся: её даёт меш Crown в режиме SHADOWS_ONLY
		var shadow_limit = _shadow_dist if entry["shadow"] else _shadow_dist * HYSTERESIS
		var shadow = dist < shadow_limit
		if shadow != entry["shadow"]:
			entry["shadow"] = shadow
			leaves.cast_shadow = (
				GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)

func _pick_lod(dist: float, current: int) -> int:
	var lod = 0
	for i in range(_lod_dists.size()):
		# Порог, за который уже перешли, для возврата назад сдвинут ближе
		var limit = _lod_dists[i] * (HYSTERESIS if current > i else 1.0)
		if dist >= limit:
			lod = i + 1
	return lod

func _get_variants(source: MultiMesh) -> Array:
	if not _variants.has(source):
		var list = [source]
		for i in range(1, LOD_STRIDES.size()):
			list.append(_build_variant(source, LOD_STRIDES[i], LOD_LEAF_SCALE[i]))
		_variants[source] = list
	return _variants[source]

func _build_variant(source: MultiMesh, stride: int, leaf_scale: float) -> MultiMesh:
	var source_buffer = source.buffer
	var floats = TRANSFORM_FLOATS
	if source.use_colors:
		floats += 4
	if source.use_custom_data:
		floats += 4

	var count = source.instance_count / stride
	if source.transform_format != MultiMesh.TRANSFORM_3D or count == 0 \
			or source_buffer.size() != source.instance_count * floats:
		return source

	# Листья в буфере лежат в случайном порядке (tree_generator.gd),
	# поэтому выборка с шагом равномерна по всей кроне
	var buffer = PackedFloat32Array()
	buffer.resize(count * floats)
	for i in range(count):
		var from = i * stride * floats
		var to = i * floats
		for j in range(floats):
			var value = source_buffer[from + j]
			# 3 строки по 4 числа: basis и origin (каждое 4-е), масштабируем только basis
			if j < TRANSFORM_FLOATS and j % 4 != 3:
				value *= leaf_scale
			buffer[to + j] = value

	var result = MultiMesh.new()
	result.transform_format = MultiMesh.TRANSFORM_3D
	result.use_colors = source.use_colors
	result.use_custom_data = source.use_custom_data
	result.mesh = source.mesh
	result.instance_count = count
	result.buffer = buffer
	return result
