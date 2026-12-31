extends Node

## Запись пути Тико для Отголосков: каждый кадр физики — место, поза костей, оружие в руках, и отдельно каждый удар.
## Одна на уровень, создаёт её первый Отголосок. Самого героя не трогает, только читает.

const GROUP := &"echo_trail"
const GHOST := preload("res://levels/components/Blockout/level_07/echo_ghost.gdshader")
const DEPTH := preload("res://levels/components/Blockout/level_07/echo_depth.gdshader")
const KEEP := 260 ## Кадров в памяти
const STRIKES: Dictionary[StringName, float] = {&"Attack": 1.5, &"Slam": 3.0, &"Plunge": 2.0, &"Storm": 3.0} ## Приём -> радиус метки
const SWING := 0.28 ## От начала удара до касания: метка ложится там, куда он вынес героя
const BEFORE := 26 ## Кадров приёма до касания и после
const AFTER := 24
const FLOORS := 8 | 64 | 256

var tick := 0
var rest := {} ## Поза, когда герой просто стоит
var strikes: Array[Dictionary] = [] ## tick, spot, radius, kind, clip

var _frames: Array[Dictionary] = []
var _player: Player
var _skeleton: Skeleton3D
var _parts: Array[MeshInstance3D] = [] ## Оружие и фонарь: без костей
var _skins: Array[MeshInstance3D] = []
var _pose: Array[Transform3D] = []
var _last := &""
var _last_time := 0.0
var _swing := -1.0
var _flying := &""


static func of(node: Node) -> Node:
	var found := node.get_tree().get_first_node_in_group(GROUP)
	if not found:
		found = (load("res://levels/components/Blockout/level_07/echo_trail.gd") as GDScript).new()
		found.name = "EchoTrail"
		found.add_to_group(GROUP)
		found.process_physics_priority = -10
		node.get_tree().current_scene.add_child(found)
	return found


func is_ready() -> bool:
	return not rest.is_empty()


func get_player() -> Player:
	return _player


## Кадр, каким он был ago кадров назад
func frame(ago: int) -> Dictionary:
	return _frames[_frames.size() - 1 - ago] if ago < _frames.size() else {}


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player):
		_find_hero()
		return
	if _pose.is_empty():
		return
	tick += 1
	var state := _player.state_machine.current_state
	var parts: Array[Transform3D] = []
	var seen: Array[bool] = []
	for part in _parts:
		parts.append(_player._mesh.global_transform.affine_inverse() * part.global_transform)
		seen.append(part.is_visible_in_tree())
	var shot := {"at": _player._mesh.global_transform, "pose": _pose.duplicate(), "parts": parts, "seen": seen}
	_frames.append(shot)
	if _frames.size() > KEEP:
		_frames.pop_front()
	if rest.is_empty() or (state.name == &"Move" and _player.is_on_floor() and _player.velocity.length() < 0.1 and tick % 20 == 0):
		rest = shot
	for strike in strikes:
		if tick - strike["tick"] <= AFTER:
			strike["clip"].append(shot)
	_watch(state, delta)


func _find_hero() -> void:
	_player = get_tree().get_first_node_in_group("player") as Player
	if not _player or not _player.is_node_ready():
		_player = null
		return
	_skeleton = _player.get_node("character/root/Skeleton3D")
	_skeleton.skeleton_updated.connect(_read_pose)
	for mesh: MeshInstance3D in _skeleton.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh is not ArrayMesh or mesh.name == "Outline":
			continue
		if mesh.skin:
			_skins.append(mesh)
		else:
			_parts.append(mesh)


# Здесь кости уже после всех модификаторов: такими их видно
func _read_pose() -> void:
	_pose.resize(_skeleton.get_bone_count())
	for i in _pose.size():
		_pose[i] = _skeleton.get_bone_pose(i)


func _watch(state: State, delta: float) -> void:
	var id := state.name
	if id == &"Attack":
		if _last != id or state.elapsed_time < _last_time:
			_swing = SWING
		_last_time = state.elapsed_time
	elif STRIKES.has(id) and _last != id:
		_flying = id
	if _swing >= 0.0:
		_swing -= delta
		if _swing < 0.0:
			_strike(&"Attack")
	if _flying != &"" and (_player.is_on_floor() or id != _flying):
		_strike(_flying)
		_flying = &""
	_last = id


func _strike(kind: StringName) -> void:
	var forward := _player.global_basis.z.slide(Vector3.UP).normalized()
	var spot := _player.global_position + (forward * 0.7 if kind == &"Attack" else Vector3.ZERO)
	var ray := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 0.5, spot + Vector3.DOWN * 9.0, FLOORS)
	var floor_hit := _player.get_world_3d().direct_space_state.intersect_ray(ray)
	if floor_hit:
		spot.y = floor_hit.position.y
	strikes.append({"tick": tick, "spot": spot, "radius": STRIKES[kind], "kind": kind, "clip": _frames.slice(-BEFORE)})
	if strikes.size() > 12:
		strikes.pop_front()


# ----------------------------------------------------------------------------
# Прозрачная копия
# ----------------------------------------------------------------------------
static func paint(color: Color, body := 0.34, glow := 1.0) -> ShaderMaterial:
	var depth := ShaderMaterial.new()
	depth.shader = DEPTH
	var ghost := ShaderMaterial.new()
	ghost.shader = GHOST
	ghost.render_priority = 1
	ghost.set_shader_parameter("color", color)
	ghost.set_shader_parameter("body", body)
	ghost.set_shader_parameter("glow", glow)
	depth.next_pass = ghost
	return depth


## Те же меши и скелет, что у героя. cape — отдельная краска плаща, если нужна
func make_ghost(look: Material, cape: Material = null) -> Node3D:
	var root := Node3D.new()
	var bones := Skeleton3D.new()
	bones.name = "Bones"
	for i in _skeleton.get_bone_count():
		bones.add_bone(_skeleton.get_bone_name(i))
	for i in _skeleton.get_bone_count():
		bones.set_bone_parent(i, _skeleton.get_bone_parent(i))
		bones.set_bone_rest(i, _skeleton.get_bone_rest(i))
	root.add_child(bones)
	bones.transform = _player._mesh.global_transform.affine_inverse() * _skeleton.global_transform
	for source in _skins:
		var copy := _copy(source, look)
		copy.skin = source.skin
		copy.transform = source.transform
		bones.add_child(copy)
		copy.skeleton = NodePath("..")
	var parts := Node3D.new()
	parts.name = "Parts"
	root.add_child(parts)
	for source in _parts:
		parts.add_child(_copy(source, cape if cape and source.get_parent().name == "Cape" else look))
	return root


func _copy(source: MeshInstance3D, look: Material) -> MeshInstance3D:
	var copy := MeshInstance3D.new()
	copy.mesh = source.mesh
	copy.material_override = look
	copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return copy


func apply(ghost: Node3D, shot: Dictionary) -> void:
	var bones: Skeleton3D = ghost.get_node("Bones")
	var pose: Array[Transform3D] = shot["pose"]
	for i in pose.size():
		bones.set_bone_pose(i, pose[i])
	var parts := ghost.get_node("Parts")
	for i in parts.get_child_count():
		var part: MeshInstance3D = parts.get_child(i)
		part.transform = shot["parts"][i]
		part.visible = shot["seen"][i]
		if part.mesh != _parts[i].mesh:
			part.mesh = _parts[i].mesh # Плащ каждый кадр новый
