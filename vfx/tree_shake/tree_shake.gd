extends Node3D

## Дерево или куст рядом с ударом о землю: гнётся от него, пружинит обратно и теряет листья.
## Узел добавляется к растению при первом ударе и остаётся с ним.

const NODE_NAME := "TreeShake"
const LEAVES := preload("res://vfx/falling_leaves/FallingLeaves.tscn")
const BURST_SHADER := preload("res://vfx/tree_shake/leaf_burst_process.gdshader")
const REACH := 3.0 ## Во сколько раз дальше радиуса удара отзываются деревья
const TRUNK_LEAN := 0.10 ## Наклон ствола, радианы
const CROWN_LEAN := 0.19
const STIFFNESS := 95.0
const DAMPING := 6.5
const LEAF_COUNT := 44
const LEAF_LIFETIME := 2.4

var _trunk: Node3D
var _crown: Node3D
var _trunk_rest := Transform3D.IDENTITY
var _crown_rest := Transform3D.IDENTITY
var _burst: GPUParticles3D
var _lean := Vector2.ZERO # Наклон в мировых XZ, 1 — полный
var _speed := Vector2.ZERO


static func shake_around(tree: SceneTree, center: Vector3, slam_radius: float) -> void:
	var reach := slam_radius * REACH
	for plant: Node in tree.get_nodes_in_group("level_detail_objects"):
		if not plant is Node3D or not plant.has_node("Crown/LeavesMultiMesh"):
			continue
		var offset: Vector3 = plant.global_position - center
		if absf(offset.y) > 4.0:
			continue
		var distance := Vector2(offset.x, offset.z).length()
		if distance > reach:
			continue
		var shake: Node3D = plant.get_node_or_null(NODE_NAME)
		if not shake:
			shake = new()
			shake.name = NODE_NAME
			plant.add_child(shake)
		shake.hit(offset, 1.0 - smoothstep(slam_radius * 0.6, reach, distance))


func _ready() -> void:
	_trunk = get_parent().get_node_or_null("Trunk")
	_crown = get_parent().get_node("Crown")
	if _trunk:
		_trunk_rest = _trunk.transform
	_crown_rest = _crown.transform
	_make_burst()
	set_physics_process(false)


func hit(offset: Vector3, strength: float) -> void:
	var direction := Vector2(offset.x, offset.z).normalized()
	# Скорость, при которой пружина отклонится примерно на strength
	_speed += direction * strength * sqrt(STIFFNESS) * 1.5
	set_physics_process(true)
	if not _burst or not _burst.visible:
		return
	_burst.amount_ratio = clampf(strength, 0.25, 1.0)
	_burst.process_material.set_shader_parameter("push", Vector3(direction.x, 0.0, direction.y) * lerpf(0.4, 1.0, strength))
	_burst.restart()


func _physics_process(delta: float) -> void:
	_speed += (-_lean * STIFFNESS - _speed * DAMPING) * delta
	_lean = (_lean + _speed * delta).limit_length(1.4)
	if _lean.length() < 0.004 and _speed.length() < 0.03:
		_lean = Vector2.ZERO
		_speed = Vector2.ZERO
		set_physics_process(false)
	_apply(_trunk, _trunk_rest, TRUNK_LEAN)
	_apply(_crown, _crown_rest, CROWN_LEAN if _trunk else CROWN_LEAN * 1.6)


# Наклон вокруг основания: низ стоит на месте, верх уходит дальше всего
func _apply(part: Node3D, rest: Transform3D, amount: float) -> void:
	if not part:
		return
	var angle := _lean.length() * amount
	if angle < 0.0001:
		part.transform = rest
		return
	var axis := (get_parent() as Node3D).global_basis.inverse() * Vector3(_lean.y, 0.0, -_lean.x)
	part.transform = Transform3D(Basis(axis.normalized(), angle), Vector3.ZERO) * rest


func _make_burst() -> void:
	var falling := get_parent().get_node_or_null("FallingLeaves") as GPUParticles3D
	_burst = LEAVES.instantiate()
	_burst.set_script(null)
	_burst.name = "LeafBurst"
	_burst.amount = LEAF_COUNT
	_burst.lifetime = LEAF_LIFETIME
	_burst.one_shot = true
	_burst.explosiveness = 0.92
	_burst.preprocess = 0.0
	_burst.emitting = false
	_burst.visibility_aabb = AABB(Vector3(-9, -2, -9), Vector3(18, 10, 18))
	var process := ShaderMaterial.new()
	process.shader = BURST_SHADER
	_burst.process_material = process
	if falling:
		_burst.material_override = falling.material_override
		_burst.visible = falling.visible # Выключено пресетом графики
	else:
		# Куст низкий, крона у самой земли
		process.set_shader_parameter("crown_center", Vector3(0.0, 0.9, 0.0))
		process.set_shader_parameter("crown_radius", Vector3(1.1, 0.7, 1.1))
	add_child(_burst)
