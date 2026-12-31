extends Node

## Ветки, стены и крыши не загораживают героя: растворяются, только пока правда стоят между ним и камерой.
## Проверяют лучи от камеры к герою по самим моделям: у крон и крыш столкновений часто нет.
## Один узел на уровень. Каждый кадр отдаёт место героя в общие материалы дерева; нет узла — нет эффекта.
## Прячутся только предметы с материалами из списка, тени от них остаются.

enum Mode { OFF, CIRCLE, ABOVE } ## CIRCLE — вырез кругом вокруг героя, ABOVE — круг в полтора раза шире; домики и тогда режутся узко

@export var mode := Mode.ABOVE
@export_range(0.1, 0.8, 0.01) var radius := 0.33 ## Радиус круга в долях высоты экрана
@export_range(0.01, 0.4, 0.01) var softness := 0.08 ## Ширина мягкого края, там же
@export_range(0.5, 4.0, 0.1) var clearance := 1.3 ## На столько метров выше ног героя ничего не прячется: борт и ящики целы
@export var fade_time := 0.3 ## Плавное включение и выключение, с
@export var max_camera_distance := 14.0 ## Камера ролика дальше этого от героя — выреза нет
@export var hold := 0.35 ## Столько ещё не возвращается, когда герой уже виден: край не мигает
@export var whole_level := false ## Сам собирает материалы всего уровня, а не только из списка ниже
@export var materials: Array[ShaderMaterial] = [
	preload("res://levels/components/Windhive/windhive_palette.tres"),
	preload("res://levels/components/Windhive/windhive_outline.tres"),
]

const CUT_MATERIAL := preload("res://common/utils/cut_material.gd")
const HEIGHT_EASE := 8.0 # Высота среза догоняет прыжки мягко, край не прыгает

const LOOK_EVERY := 0.08
const SORT_EVERY := 1.0
const NEAR := 26.0
const SHORT := 0.45 ## Луч не доходит до героя: стена за спиной не в счёт
const POINTS: Array[float] = [0.6, 1.1, 1.6]

var _strength := 0.0
var _blocked := 0.0
var _hidden_time := 0.0
var _look_left := 0.0
var _sort_left := 0.0
var _solids: Array[GeometryInstance3D] = []
var _near: Array[GeometryInstance3D] = []
var _shapes: Dictionary[Mesh, TriangleMesh] = {}
var _height := 0.0
var _player: Node3D
var _targets: Array[ShaderMaterial] = []


func _ready() -> void:
	for material in materials:
		_targets.append(material)
		if material.next_pass is ShaderMaterial:
			_targets.append(material.next_pass)
	if whole_level:
		if not get_parent().is_node_ready():
			await get_parent().ready
		for material in CUT_MATERIAL.prepare(get_parent()):
			if material not in _targets:
				_targets.append(material)
	if not get_parent().is_node_ready():
		await get_parent().ready
	_collect(get_parent())
	_send(&"cut_radius", radius)
	_send(&"cut_softness", softness)


func _exit_tree() -> void:
	_send(&"cut_blocked", 0.0)
	_send(&"cut_strength", 0.0) # Материалы общие: без узла деревья снова обычные


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D
		if not _player:
			return
		_height = _player.global_position.y
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var feet := _player.get_global_transform_interpolated().origin
	var wanted := mode != Mode.OFF and camera.global_position.distance_to(feet) < max_camera_distance
	_strength = move_toward(_strength, 1.0 if wanted else 0.0, delta / fade_time)
	_height = lerpf(_height, feet.y, 1.0 - exp(-HEIGHT_EASE * delta)) if absf(feet.y - _height) < 6.0 else feet.y
	_send(&"cut_strength", _strength)
	if _strength <= 0.0:
		return
	_send(&"cut_hero", feet + Vector3.UP)
	_send(&"cut_height", _height + clearance)
	_look_left -= delta
	_sort_left -= delta
	if _sort_left <= 0.0:
		_sort_left = SORT_EVERY
		_sort(feet)
	if _look_left <= 0.0:
		_look_left = LOOK_EVERY
		if _is_hidden(camera.global_position, feet):
			_hidden_time = hold
	_hidden_time -= delta
	_blocked = move_toward(_blocked, 1.0 if _hidden_time > 0.0 else 0.0, delta / fade_time)
	_send(&"cut_blocked", _blocked)
	if mode != Mode.OFF:
		_send(&"cut_whole", 1.0 if mode == Mode.ABOVE else 0.0)


func _send(parameter: StringName, value: Variant) -> void:
	for material in _targets:
		material.set_shader_parameter(parameter, value)


# Всё, что умеет растворяться
func _collect(node: Node) -> void:
	if node is CharacterBody3D or node is RigidBody3D or node is CanvasItem:
		return
	if node is MeshInstance3D and node.mesh or node is MultiMeshInstance3D and node.multimesh and node.multimesh.mesh:
		if _can_hide(node):
			_solids.append(node)
	for child in node.get_children():
		_collect(child)


func _can_hide(node: GeometryInstance3D) -> bool:
	if node.material_override:
		return node.material_override in _targets
	var mesh: Mesh = node.mesh if node is MeshInstance3D else node.multimesh.mesh
	for i in mesh.get_surface_count():
		var material: Material = node.get_active_material(i) if node is MeshInstance3D else mesh.surface_get_material(i)
		if material in _targets:
			return true
	return false


func _sort(feet: Vector3) -> void:
	_near.clear()
	for node in _solids:
		if is_instance_valid(node) and node.is_visible_in_tree():
			var box: AABB = node.global_transform * node.get_aabb()
			if box.grow(NEAR).has_point(feet):
				_near.append(node)


# Закрыты хотя бы две точки героя из трёх: тонкая ветка не в счёт
func _is_hidden(from: Vector3, feet: Vector3) -> bool:
	var closed := 0
	for up in POINTS:
		var to := feet + Vector3.UP * up
		to -= (to - from).normalized() * SHORT
		if _is_crossed(from, to):
			closed += 1
	return closed >= 2


func _is_crossed(from: Vector3, to: Vector3) -> bool:
	for node in _near:
		if not is_instance_valid(node) or not node.is_visible_in_tree():
			continue
		var back := node.global_transform.affine_inverse()
		var a := back * from
		var b := back * to
		if node.get_aabb().intersects_segment(a, b) == null and not node.get_aabb().has_point(a):
			continue
		if node is MeshInstance3D:
			if _hits(node.mesh, a, b, node.global_transform):
				return true
			continue
		var many: MultiMesh = node.multimesh
		var box := many.mesh.get_aabb()
		for i in many.visible_instance_count if many.visible_instance_count >= 0 else many.instance_count:
			var place := many.get_instance_transform(i)
			var turn := place.affine_inverse()
			if box.intersects_segment(turn * a, turn * b) != null and _hits(many.mesh, turn * a, turn * b, node.global_transform * place):
				return true
	return false


# Ниже cut_height ничего не прячется, поэтому и попадание туда не считаем
func _hits(mesh: Mesh, a: Vector3, b: Vector3, place: Transform3D) -> bool:
	if not _shapes.has(mesh):
		_shapes[mesh] = mesh.generate_triangle_mesh()
	if not _shapes[mesh]:
		return false
	var hit := _shapes[mesh].intersect_segment(a, b)
	return not hit.is_empty() and (place * (hit.position as Vector3)).y > _height + clearance
