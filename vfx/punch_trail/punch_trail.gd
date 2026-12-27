extends Node3D

## Лента-шлейф за кулаком. Повесить узлом под кисть (BoneAttachment3D),
## вызывать start() в начале активной фазы удара и stop() в конце.

const MAX_POINTS := 12
const SUBDIVISIONS := 3

@export var color: Color = Color(1.3, 1.05, 0.5, 0.85):
	set(value):
		color = value
		if _material:
			_material.albedo_color = value
## Ширина у кулака, к хвосту сходит в ноль
@export_range(0.01, 1.0, 0.01) var width: float = 0.3
## Сколько секунд живёт точка ленты (длина шлейфа)
@export_range(0.05, 0.6, 0.01) var lifetime: float = 0.14

var _material: StandardMaterial3D
var _mesh: ImmediateMesh
var _mesh_instance: MeshInstance3D
# Индекс 0 — текущее положение кулака, дальше к хвосту. Размер массивов постоянный.
var _positions := PackedVector3Array()
var _ages := PackedFloat32Array()
var _count: int = 0
var _emitting: bool = false

func _ready() -> void:
	_positions.resize(MAX_POINTS)
	_ages.resize(MAX_POINTS)

	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.vertex_color_use_as_albedo = true
	_material.disable_receive_shadows = true
	_material.disable_fog = true
	_material.albedo_color = color

	_mesh = ImmediateMesh.new()
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.mesh = _mesh
	_mesh_instance.material_override = _material
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_instance.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mesh_instance.top_level = true
	_mesh_instance.visible = false
	add_child(_mesh_instance)
	_mesh_instance.global_transform = Transform3D.IDENTITY

	process_priority = 100 # После анимации и движения владельца
	set_process(false)

func start() -> void:
	if _emitting:
		return
	_emitting = true
	_count = 0
	_mesh.clear_surfaces()
	_mesh_instance.visible = true
	set_process(true)

func stop() -> void:
	_emitting = false

func _process(delta: float) -> void:
	for i in _count:
		_ages[i] += delta

	if _emitting:
		_push_head(get_global_transform_interpolated().origin)

	while _count > 0 and _ages[_count - 1] >= lifetime:
		_count -= 1

	if _count < 2:
		_mesh.clear_surfaces()
		if not _emitting:
			_mesh_instance.visible = false
			set_process(false)
		return

	_rebuild_mesh()

func _push_head(head: Vector3) -> void:
	# Фиксируем прежнюю голову не чаще интервала, чтобы при высоком FPS хватало точек
	if _count < 2 or _ages[1] >= lifetime / float(MAX_POINTS - 2):
		_count = mini(_count + 1, MAX_POINTS)
		for i in range(_count - 1, 0, -1):
			_positions[i] = _positions[i - 1]
			_ages[i] = _ages[i - 1]
	_positions[0] = head
	_ages[0] = 0.0

func _rebuild_mesh() -> void:
	_mesh.clear_surfaces()
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var camera_transform := camera.get_global_transform_interpolated()

	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var last := _count - 1
	var previous := _positions[0]
	for step in last * SUBDIVISIONS + 1:
		var i := mini(floori(step / float(SUBDIVISIONS)), last - 1)
		var weight := step / float(SUBDIVISIONS) - i
		var point := _positions[i].cubic_interpolate(
			_positions[i + 1],
			_positions[maxi(i - 1, 0)],
			_positions[mini(i + 2, last)],
			weight
		)
		var tangent := point - previous if step > 0 else _positions[1] - _positions[0]
		previous = point

		var side := tangent.cross(camera_transform.origin - point)
		if side.length_squared() < 0.0000001:
			side = camera_transform.basis.x
		var fade := clampf(1.0 - lerpf(_ages[i], _ages[i + 1], weight) / lifetime, 0.0, 1.0)
		side = side.normalized() * width * 0.5 * fade

		_mesh.surface_set_color(Color(1.0, 1.0, 1.0, fade))
		_mesh.surface_add_vertex(point + side)
		_mesh.surface_add_vertex(point - side)
	_mesh.surface_end()
