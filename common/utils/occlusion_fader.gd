extends Node

# Можно назначить вручную, но если пусто - найдем сами
@export var player: Node3D
@export var fade_speed: float = 2.0
@export var fade_opacity: float = 0.5
# Слой 32 (Occlusion)
@export_flags_3d_physics var collision_mask: int = 2147483648 

# Запросы к физике идут ~12 раз в секунду, сама прозрачность меняется каждый тик
const QUERY_INTERVAL = 0.08
const MAX_RAY_HITS = 3

# instance_id дерева -> { "alpha": float, "geometry": Array[GeometryInstance3D] }
var fading_trees = {} 

var _active_trees = {}
var _query_time_left: float = 0.0
var _point_query: PhysicsPointQueryParameters3D
var _ray_query: PhysicsRayQueryParameters3D

func _ready() -> void:
	_point_query = PhysicsPointQueryParameters3D.new()
	_point_query.collision_mask = collision_mask
	_point_query.collide_with_areas = true 
	_point_query.collide_with_bodies = false 

	_ray_query = PhysicsRayQueryParameters3D.new()
	_ray_query.collision_mask = collision_mask
	_ray_query.collide_with_areas = true
	_ray_query.collide_with_bodies = true 

func _physics_process(delta: float):
	_query_time_left -= delta
	if _query_time_left <= 0.0:
		_query_time_left = QUERY_INTERVAL
		_update_active_trees()

	if not fading_trees.is_empty():
		_process_fading(delta)

func _update_active_trees() -> void:
	# --- ЛЕНИВЫЙ ПОИСК ИГРОКА ---
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player")
		if not player: return
	# -----------------------------

	var camera = get_viewport().get_camera_3d()
	if not camera: return
	
	var space_state = player.get_world_3d().direct_space_state
	var camera_pos = camera.global_position
	_active_trees.clear()
	
	# 1. Проверка: Камера ВНУТРИ листвы
	_point_query.position = camera_pos
	for res in space_state.intersect_point(_point_query, 8):
		_mark_active(res.collider)
	
	# 2. Проверка: Листва ПЕРЕКРЫВАЕТ вид
	_ray_query.from = camera_pos
	_ray_query.to = player.global_position + Vector3(0, 1.5, 0)
	var exclusions: Array[RID] = [player.get_rid()]
	
	for i in range(MAX_RAY_HITS):
		_ray_query.exclude = exclusions
		var ray_result = space_state.intersect_ray(_ray_query)
		if ray_result.is_empty():
			break
		_mark_active(ray_result.collider)
		exclusions.append(ray_result.rid)

func _mark_active(collider: Node) -> void:
	var root = _get_tree_root(collider)
	if not root: return
	
	var id = root.get_instance_id()
	_active_trees[id] = true
	if not fading_trees.has(id):
		var geometry: Array[GeometryInstance3D] = []
		_collect_geometry(root, geometry)
		fading_trees[id] = {"alpha": 1.0, "geometry": geometry}

func _get_tree_root(collider: Node) -> Node3D:
	if collider.name == "OcclusionVolume":
		return collider.get_parent()
	return collider as Node3D

func _process_fading(delta: float):
	for id in fading_trees.keys():
		var entry = fading_trees[id]
		var is_active = _active_trees.has(id)
		var target_alpha = fade_opacity if is_active else 1.0
		var alpha = move_toward(entry["alpha"], target_alpha, delta * fade_speed)
		
		if not is_active and alpha >= 0.99:
			alpha = 1.0
			fading_trees.erase(id)
		
		if alpha != entry["alpha"]:
			entry["alpha"] = alpha
			_apply_opacity(entry["geometry"], alpha)

func _apply_opacity(geometry: Array, alpha: float) -> void:
	for node in geometry:
		if is_instance_valid(node):
			node.set_instance_shader_parameter("dither_opacity", alpha)

func _collect_geometry(node: Node, result: Array[GeometryInstance3D]) -> void:
	if node is GeometryInstance3D and _uses_shader_material(node):
		result.append(node)
	for child in node.get_children():
		_collect_geometry(child, result)

func _uses_shader_material(node: GeometryInstance3D) -> bool:
	if node is MeshInstance3D:
		return node.get_active_material(0) is ShaderMaterial
	if node is MultiMeshInstance3D:
		if node.material_override is ShaderMaterial:
			return true
		if node.multimesh and node.multimesh.mesh:
			return node.multimesh.mesh.surface_get_material(0) is ShaderMaterial
		return false
	if node is CSGShape3D:
		return node.material is ShaderMaterial
	return false
