extends Node3D
## Вид ударного кольца Стража: раскалённая полоса, огненный гребень, вздыбленные плиты, искры и пыль.
## Удар считает shockwave_ring.gd, он же ведёт радиус; всё движение - в шейдерах.

const ANGLES := 128
const ROWS := 26 # Как ROWS, R_MIN и R_STEP в wave_common.gdshaderinc
const R_MIN := 1.5
const R_STEP := 0.5
const SCAN_AHEAD := 1.3 # Рельеф снимаем кольцами чуть впереди волны, а не весь сразу
const HEIGHT_UP := 0.6 # Пол выше или ниже волна не бьёт - там её и не рисуем
const HEIGHT_DOWN := 1.05

const PLATES := preload("res://vfx/guardian_wave/guardian_plates.png")
const SLAB := preload("res://vfx/guardian_slam/guardian_spike.obj")
const CHUNK := preload("res://vfx/VfxGroundSlam/slam_chunk.obj")
const PUFF := preload("res://vfx/VfxGroundSlam/slam_puff.obj")

@export_flags_3d_physics var ground_mask: int = 72
@export var light_energy: float = 2.2

static var _meshes := {} # Сетки общие для всех волн

var _data: PackedFloat32Array
var _texture: ImageTexture
var _next_row := 0
var _parts: Array[GeometryInstance3D] = []

@onready var _light: OmniLight3D = $Glow
@onready var _rumble: AudioStreamPlayer3D = $Glow/Rumble

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _meshes.is_empty():
		_meshes = {
			"Ground": _strip(144, [0.0, 0.15, 0.3, 0.45, 0.6, 0.72, 0.8, 0.86, 0.93, 1.0], 1),
			"Crest": _strip(160, [0.0, 1.0], 2),
			"Slabs": _multimesh(SLAB, 150, 0.65, 1.15),
			"Debris": _multimesh(CHUNK, 90, 0.12, 0.24),
			"Dust": _multimesh(PUFF, 30, 0.3, 0.6),
		}
	_data.resize(ANGLES * ROWS * 2)
	_texture = ImageTexture.create_from_image(Image.create_empty(ANGLES, ROWS, false, Image.FORMAT_RGF))
	for part_name: String in _meshes:
		var part := get_node(part_name) as GeometryInstance3D
		var material := part.material_override.duplicate() as ShaderMaterial
		material.set_shader_parameter("heights", _texture)
		part.material_override = material
		part.custom_aabb = AABB(Vector3(-15, -2, -15), Vector3(30, 5, 30))
		if part is MultiMeshInstance3D:
			part.multimesh = _meshes[part_name]
		else:
			part.mesh = _meshes[part_name]
		_parts.append(part)
	visible = false

func launch(speed: float, limit: float) -> void:
	_data.fill(0.0)
	_next_row = 0
	for part in _parts:
		var material := part.material_override as ShaderMaterial
		material.set_shader_parameter("speed", speed)
		material.set_shader_parameter("limit", limit)
	visible = true
	_rumble.play()

## Рисует волну с опасной полосой вокруг радиуса front; level 0..1 — высота огня
func advance(front: float, level: float) -> void:
	_scan_to(front + SCAN_AHEAD)
	_set_front(front, level)
	# Один огонёк на всю волну: бежит по фронту там, где игрок
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D
	var to_player := player.global_position - global_position if player else Vector3.FORWARD
	to_player.y = 0.0
	_light.position = to_player.normalized() * front + Vector3.UP * 0.55
	_light.light_energy = light_energy * level

## Нулевая волна на пару кадров: видеокарта готовит шейдеры до первого удара
func prewarm() -> void:
	_set_front(R_MIN, 0.0)
	_light.light_energy = 0.001
	visible = true

func stop() -> void:
	visible = false
	_rumble.stop()

func _set_front(front: float, level: float) -> void:
	for part in _parts:
		part.set_instance_shader_parameter("front", front)
		part.set_instance_shader_parameter("level", level)

func _scan_to(radius: float) -> void:
	var limit := mini(ceili((radius - R_MIN) / R_STEP) + 1, ROWS)
	if _next_row >= limit:
		return
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = ground_mask
	while _next_row < limit:
		var r := R_MIN + _next_row * R_STEP
		for i in ANGLES:
			# Центр текселя: иначе картинка сдвинута на пол-угла
			var angle := TAU * (i + 0.5) / ANGLES
			var flat := global_position + Vector3(cos(angle) * r, 0.0, sin(angle) * r)
			query.from = flat + Vector3.UP * (HEIGHT_UP + 0.5)
			query.to = flat + Vector3.DOWN * HEIGHT_DOWN
			var hit := space.intersect_ray(query)
			var height: float = hit.position.y - global_position.y if hit else INF
			var at := (_next_row * ANGLES + i) * 2
			var is_floor: bool = height <= HEIGHT_UP and hit.normal.y > 0.5
			if is_floor:
				_data[at] = height
			elif _next_row > 0:
				_data[at] = _data[at - ANGLES * 2] # край полосы у стены не загибается
			_data[at + 1] = 1.0 if is_floor else 0.0
		_next_row += 1
	_texture.update(Image.create_from_data(ANGLES, ROWS, false, Image.FORMAT_RGF, _data.to_byte_array()))

# Кольцо-лента: UV.x - угол, UV.y - поперёк, UV2.x - номер ряда
static func _strip(segments: int, across: Array[float], layers: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var indices := PackedInt32Array()
	var row := across.size()
	for layer in layers:
		for i in segments + 1:
			var angle := TAU * i / segments
			for j in row:
				vertices.append(Vector3(cos(angle), 0.0, sin(angle)) * (1.0 + across[j]))
				normals.append(Vector3.UP)
				uv.append(Vector2(float(i) / segments, across[j]))
				uv2.append(Vector2(layer, 0.0))
				if i < segments and j < row - 1:
					var at := (layer * (segments + 1) + i) * row + j
					indices.append_array([at, at + row + 1, at + row, at, at + 1, at + row + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

static func _multimesh(mesh: Mesh, count: int, size_min: float, size_max: float) -> MultiMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var result := MultiMesh.new()
	result.transform_format = MultiMesh.TRANSFORM_3D
	result.use_custom_data = true
	result.mesh = mesh
	result.instance_count = count
	for i in count:
		result.set_instance_transform(i, Transform3D.IDENTITY)
		result.set_instance_custom_data(i, Color(
			TAU * (i + rng.randf_range(-0.4, 0.4)) / count, fmod(i * 0.618034, 1.0),
			rng.randf_range(size_min, size_max), rng.randf()))
	return result
