extends Node3D
## Удар о землю. Пул запускает анимацию "play", она ведёт time, а всё движение считают шейдеры.
## После spawn_effect можно присвоить radius и tier; иначе эффект играет с default_radius и полной силой.

const GRID := 13 # Как GRID в slam_common.gdshaderinc
const EXTENT := 1.2
const RAY_REACH := 3.0
## Ступени удара. slabs, debris, dust - доля камней и клубов, size - их размер; ground - параметры slam_ground.gdshader.
const TIERS: Array[Dictionary] = [
	{ # 0: полная сила без ступеней - Страж и все, кто tier не задаёт
		"slabs": 1.0, "debris": 1.0, "dust": 1.0, "size": 1.0, "sparks": true, "light": 1.0, "crest": true, "fire": 1.0,
		"ground": {"reach": 9.0, "thin": 0.0, "ring_tail": 1.0, "burst_size": 1.0},
	},
	{ # I: пыль и короткие тёмные трещины
		"slabs": 0.0, "debris": 0.45, "dust": 0.8, "size": 0.72, "sparks": false, "light": 0.0, "crest": false, "fire": 0.0,
		"ground": {"reach": 0.5, "thin": 0.012, "ring_tail": 0.0, "burst_size": 0.0},
	},
	{ # II: янтарь в трещинах, кольцо, первые плиты
		"slabs": 0.5, "debris": 0.75, "dust": 0.8, "size": 0.8, "sparks": false, "light": 0.5, "crest": false, "fire": 0.7,
		"ground": {"reach": 0.95, "thin": 0.005, "ring_tail": 0.4, "burst_size": 0.55},
		"hot": Vector3(1.0, 0.66, 0.16), "warm": Vector3(0.95, 0.42, 0.04), "ember": Vector3(0.5, 0.18, 0.015),
		"light_color": Color(1.0, 0.68, 0.28),
	},
	{ # III: красная лава, гребень волны, искры
		"slabs": 1.0, "debris": 1.0, "dust": 1.0, "size": 1.1, "sparks": true, "light": 1.4, "crest": true, "fire": 1.1,
		"ground": {"reach": 9.0, "thin": -0.004, "ring_tail": 1.0, "burst_size": 1.15},
		"hot": Vector3(1.0, 0.33, 0.04), "warm": Vector3(1.0, 0.14, 0.015),
		"light_color": Color(1.0, 0.38, 0.12),
	},
]
# Цвета лавы из slam_common.gdshaderinc
const HOT := Vector3(1.0, 0.54, 0.1)
const WARM := Vector3(1.0, 0.24, 0.025)
const EMBER := Vector3(0.6, 0.045, 0.012)

@export var default_radius: float = 3.0
@export_flags_3d_physics var ground_mask: int = 72
@export var light_energy: float = 2.5

@onready var _ground: MeshInstance3D = $Cracks
@onready var _crest: MeshInstance3D = $Crest
@onready var _slabs: MultiMeshInstance3D = $Slabs
@onready var _debris: MultiMeshInstance3D = $Debris
@onready var _dust: MultiMeshInstance3D = $DustRing
@onready var _sparks: GPUParticles3D = $Sparks
@onready var _light: OmniLight3D = $Glow
@onready var _grass: MeshInstance3D = $GrassCollision
@onready var _light_color: Color = _light.light_color
@onready var _materials: Array[ShaderMaterial] = [
	_ground.material_override, _crest.material_override, _slabs.material_override,
	_debris.material_override, _dust.material_override,
]

var radius: float = 3.0:
	set(value):
		radius = value
		_request_build()

## Ступень I-III: 1-3; 0 - без ступеней, в полную силу
var tier: int = 0:
	set(value):
		tier = clampi(value, 0, TIERS.size() - 1)
		_request_build()

var time: float = 0.0:
	set(value):
		# Время пошло назад - пул запустил экземпляр заново
		if value < time:
			radius = default_radius
			tier = 0
		time = value
		if is_node_ready():
			_apply_time()

var _build_pending: bool = false
var _height: PackedFloat32Array
var _solid: PackedByteArray
var _height_texture: ImageTexture
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_height.resize(GRID * GRID)
	_solid.resize(GRID * GRID)
	_height_texture = ImageTexture.create_from_image(Image.create_empty(GRID, GRID, false, Image.FORMAT_RGF))
	for material in _materials:
		material.set_shader_parameter("heights", _height_texture)
	radius = default_radius
	_apply_time()

# Радиус и позицию задают уже после запуска анимации, поэтому раскладка - в конце кадра
func _request_build() -> void:
	if _build_pending:
		return
	_build_pending = true
	_build.call_deferred()

func _build() -> void:
	_build_pending = false
	if not is_inside_tree():
		return
	_scan_ground()
	var look := TIERS[tier]
	var spin := _rng.randf() * TAU
	for material in _materials:
		material.set_shader_parameter("radius", radius)
		material.set_shader_parameter("spin", spin)
		material.set_shader_parameter("fire", look["fire"])
		material.set_shader_parameter("HOT", look.get("hot", HOT))
		material.set_shader_parameter("WARM", look.get("warm", WARM))
		material.set_shader_parameter("EMBER", look.get("ember", EMBER))
	for key: String in look["ground"]:
		_ground.material_override.set_shader_parameter(key, look["ground"][key])
	# Камни растут медленнее радиуса, иначе на большом ударе они выше героя
	var size: float = sqrt(radius / 3.0) * look["size"]
	_place_slabs(size, look["slabs"])
	_place_debris(size, look["debris"])
	_place_dust(size, look["dust"])
	_sparks.scale = Vector3.ONE * size
	_sparks.visible = look["sparks"]
	_light.light_color = look.get("light_color", _light_color)
	_light.omni_range = radius * 1.7
	_apply_time()

func _apply_time() -> void:
	for material in _materials:
		material.set_shader_parameter("time", time)
	var look := TIERS[tier]
	_crest.visible = look["crest"] and time < 0.45
	_dust.visible = time < 1.5
	_light.visible = look["light"] > 0.0 and time < 0.9
	_light.light_energy = light_energy * look["light"] * pow(maxf(1.0 - time / 0.9, 0.0), 2.0)
	_grass.scale = Vector3.ONE * lerpf(0.1, 5.0, minf(time * 2.0, 1.0)) * radius / 3.0

func _scan_ground() -> void:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = ground_mask
	var origin := global_position
	var cell := 2.0 * EXTENT * radius / (GRID - 1)
	var half := (GRID - 1) / 2
	_solid.fill(0)
	for i in GRID * GRID:
		var x := (i % GRID - half) * cell
		var z := (i / GRID - half) * cell
		query.from = origin + Vector3(x, RAY_REACH, z)
		query.to = origin + Vector3(x, -RAY_REACH, z)
		var hit := space.intersect_ray(query)
		_height[i] = hit.position.y - origin.y if hit else INF

	# От центра наружу: узел - земля, если он без ступеньки продолжает соседа ближе к центру.
	# Стены, вазы, уступы и обрывы отсекаются; им достаётся высота соседа, чтобы край не загибался
	var data := PackedFloat32Array()
	data.resize(GRID * GRID * 2)
	var step_limit := minf(cell * 0.7 + 0.08, 0.6)
	for ring in half + 1:
		for i in GRID * GRID:
			var ix := i % GRID - half
			var iz := i / GRID - half
			if maxi(absi(ix), absi(iz)) != ring:
				continue
			var inward := (iz - signi(iz) + half) * GRID + ix - signi(ix) + half
			var base := 0.0 if ring == 0 else _height[inward]
			if absf(_height[i] - base) <= step_limit and (ring == 0 or _solid[inward]):
				_solid[i] = 1
			else:
				_height[i] = base
			data[i * 2] = _height[i]
			data[i * 2 + 1] = _solid[i]
	_height_texture.update(Image.create_from_data(GRID, GRID, false, Image.FORMAT_RGF, data.to_byte_array()))

func _node_at(flat: Vector2) -> int:
	var cell := ((flat / (radius * EXTENT) * 0.5 + Vector2(0.5, 0.5)) * (GRID - 1)).round()
	return clampi(int(cell.y), 0, GRID - 1) * GRID + clampi(int(cell.x), 0, GRID - 1)

# Рисуем только часть экземпляров; буфер мультимеша не пересоздаётся
func _use_part(mesh: MultiMesh, share_used: float) -> int:
	mesh.visible_instance_count = roundi(mesh.instance_count * share_used)
	return mesh.visible_instance_count

func _place_slabs(size: float, share_used: float) -> void:
	var mesh := _slabs.multimesh
	var count := _use_part(mesh, share_used)
	for i in count:
		# Внешнее кольцо крупнее, каждый третий камень - мелкий ближе к центру
		var inner := i % 3 == 2
		var angle := (i + _rng.randf_range(-0.3, 0.3)) / count * TAU
		var share := _rng.randf_range(0.4, 0.52) if inner else _rng.randf_range(0.68, 0.9)
		var flat := Vector2(cos(angle), sin(angle)) * radius * share
		var node := _node_at(flat)
		var scale_now := size * (_rng.randf_range(0.5, 0.75) if inner else _rng.randf_range(0.85, 1.45))
		# Плита стоит поперёк луча и завалена наружу
		var basis_now := Basis(Vector3.UP, PI * 0.5 - angle + _rng.randf_range(-0.35, 0.35)) \
			* Basis(Vector3.RIGHT, _rng.randf_range(0.4, 0.85)) \
			* Basis(Vector3.BACK, _rng.randf_range(-0.25, 0.25))
		mesh.set_instance_transform(i, Transform3D(
			basis_now.scaled(Vector3.ONE * scale_now * (1.0 if _solid[node] else 0.001)),
			Vector3(flat.x, _height[node] + 0.08 * scale_now, flat.y)))
		# Камень вылетает, когда до него дошла волна
		mesh.set_instance_custom_data(i, Color(0.32 * (1.0 - sqrt(1.0 - share)), _rng.randf_range(-0.15, 0.25), 0.0, 0.0))

func _place_debris(size: float, share_used: float) -> void:
	var mesh := _debris.multimesh
	var count := _use_part(mesh, share_used)
	for i in count:
		var angle := (i + _rng.randf_range(-0.4, 0.4)) / count * TAU
		var scale_now := size * _rng.randf_range(0.2, 0.55)
		mesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * scale_now), Vector3.ZERO))
		mesh.set_instance_custom_data(i, Color(
			angle, radius * _rng.randf_range(0.5, 1.0), _rng.randf_range(4.0, 7.5), _rng.randf()))

func _place_dust(size: float, share_used: float) -> void:
	var mesh := _dust.multimesh
	var count := _use_part(mesh, share_used)
	for i in count:
		var angle := (i + _rng.randf_range(-0.35, 0.35)) / count * TAU
		var scale_now := size * _rng.randf_range(0.28, 0.58)
		mesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * scale_now), Vector3.ZERO))
		mesh.set_instance_custom_data(i, Color(
			angle, _rng.randf_range(0.88, 1.1), _rng.randf_range(0.02, 0.1), _rng.randf()))
