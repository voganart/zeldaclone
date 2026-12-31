@tool
extends Node3D

## Общее для ловушек: вид из простых форм, урон герою и врагам, звук.
## Зоны считаются по координатам, без столкновений: ловушка не мешает ходить и не сбивает точку возврата.

const WARN := 0.6 ## Столько виден замах до удара, с
const KNOCK := 8.0
const COOLDOWN := 1.1 ## Второй раз то же тело ранит не раньше
const HEARD := 20.0 ## Дальше от героя ловушка молчит

var _view: Node3D
var _clock := 0.0
var _safe := {}
var _sig := ""


func _ready() -> void:
	rebuild()
	set_process(Engine.is_editor_hint())


## Только в редакторе: поменяли поле — перерисовать
func _process(_delta: float) -> void:
	if Engine.is_editor_hint() and _signature() != _sig:
		rebuild()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_clock += delta
	step(delta)


func rebuild() -> void:
	if _view:
		_view.free()
	_view = Node3D.new()
	add_child(_view)
	build()
	_sig = _signature()


func build() -> void:
	pass


func step(_delta: float) -> void:
	pass


func _signature() -> String:
	var values := []
	for prop in get_script().get_script_property_list():
		if prop.usage & PROPERTY_USAGE_EDITOR and prop.usage & PROPERTY_USAGE_STORAGE:
			values.append(get(prop.name))
	return str(values)


# ----------------------------------------------------------------------------
# Урон
# ----------------------------------------------------------------------------
## Герой и живые враги
func targets() -> Array[Node3D]:
	var out: Array[Node3D] = []
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D
	if player:
		out.append(player)
	for enemy in get_tree().get_nodes_in_group(GameConstants.GROUP_ENEMIES):
		if enemy is Enemy and not enemy.is_dead():
			out.append(enemy)
	return out


## push — направление отброса по земле. Перекат неуязвим: это решает сам герой в take_damage
func hurt(body: Node3D, push: Vector3, heavy := false, enemy_damage := 3.0) -> bool:
	var id := body.get_instance_id()
	if _safe.get(id, 0.0) > _clock:
		return false
	var dodged: bool = body is Player and body.is_invincible
	_safe[id] = _clock + (0.4 if dodged else COOLDOWN)
	var force := push.slide(Vector3.UP).normalized() * KNOCK + Vector3.UP * 3.0
	if body is Player:
		body.take_damage(1.0, force, heavy)
		if dodged:
			return false
		GameEvents.camera_shake_requested.emit(0.25, 0.15)
	else:
		body.take_damage(enemy_damage, force, heavy)
	return true


func sfx(stream: AudioStream, at: Vector3, volume_db := -6.0) -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D
	if player and player.global_position.distance_to(at) < HEARD:
		AudioManager.play_sfx_3d(stream, at, true, volume_db)


# ----------------------------------------------------------------------------
# Простые формы
# ----------------------------------------------------------------------------
func paint(color: Color, glow := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func part(mesh: Mesh, material: Material, pos := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = material
	view.position = pos
	(parent if parent else _view).add_child(view)
	return view


func box(size: Vector3, color: Color, pos := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return part(mesh, paint(color), pos, parent)


func cylinder(radius: float, height: float, color: Color, pos := Vector3.ZERO, parent: Node3D = null, top := -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0.0 else top
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 1
	return part(mesh, paint(color), pos, parent)


func ball(radius: float, color: Color, pos := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	return part(mesh, paint(color), pos, parent)


func node(pos := Vector3.ZERO, parent: Node3D = null) -> Node3D:
	var out := Node3D.new()
	out.position = pos
	(parent if parent else _view).add_child(out)
	return out


## Плоская метка на полу: четыре полосы по краю зоны
func frame(size: Vector2, color: Color, center := Vector3.ZERO, width := 0.18) -> StandardMaterial3D:
	var mat := paint(color, true)
	for side: int in [-1, 1]:
		var across := BoxMesh.new()
		across.size = Vector3(size.x, 0.03, width)
		part(across, mat, center + Vector3(0, 0.03, side * (size.y - width) * 0.5))
		var along := BoxMesh.new()
		along.size = Vector3(width, 0.03, size.y - width * 2.0)
		part(along, mat, center + Vector3(side * (size.x - width) * 0.5, 0.03, 0))
	return mat
