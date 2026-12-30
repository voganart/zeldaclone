extends SceneTree

# Собирает levels/components/Level01Plants/Level01Plants.tscn: рассадка растений второго уровня
# по островам первого. Высоты берутся лучами по загруженному уровню, поэтому после сдвига
# островов, деревьев или блоков скрипт нужно запустить снова (с окном: без него MultiMesh пуст):
# godot --path . -s res://tools/gen_level01_plants.gd

const LEVEL = "res://levels/Level_01.tscn"
const OUTPUT = "res://levels/components/Level01Plants/Level01Plants.tscn"
const MESHES = "res://assets/models/environment/sunken_gardens/meshes/%s.res"
const GREEN_MATERIAL = "res://assets/materials/level01_plants/Mat_level01_foliage.tres"

const SEED: int = 101
const ISLAND_LAYER: int = 8
# Слой 32 занят объёмами OcclusionVolume
const SOLID_MASK: int = 0x7fffffff
const ARENA_CENTER = Vector2(92.6, 65.9)
const ARENA_RADIUS: float = 11.8

# Радиус поиска и число куртин
const ZONES = {
	"Zone01": {"radius": 20.0, "clumps": 52},
	"Zone02": {"radius": 20.0, "clumps": 52},
	"Zone03": {"radius": 17.0, "clumps": 38},
	"Zone04": {"radius": 17.0, "clumps": 38},
	"GuardYard": {"radius": 17.0, "clumps": 34},
	"Zone05": {"radius": 12.0, "clumps": 20},
	"Zone06": {"radius": 17.0, "clumps": 34},
}
# Дальности как на втором уровне. x: масштаб от, y: до
const PLANTS = {
	"Grass_A": {"range": 42.0, "scale": Vector2(0.85, 1.25), "green": true},
	"Grass_B": {"range": 50.0, "scale": Vector2(1.0, 1.5), "green": true},
	"BigLeaf_A": {"range": 60.0, "scale": Vector2(0.65, 0.95), "green": true},
	"Flowers_Pink": {"range": 60.0, "scale": Vector2(0.8, 1.15), "green": false},
	"Flowers_White": {"range": 60.0, "scale": Vector2(0.8, 1.15), "green": false},
}
# Отступ от детей этих узлов уровня
const CLEARANCE = {"Chests": 2.4, "MemoryNodes": 2.6, "Collectables": 1.1, "Obstacles": 2.2, "Enemies": 1.5, "GuardYard": 1.5}

var _space: PhysicsDirectSpaceState3D
var _rng := RandomNumberGenerator.new()
# (x, z, радиус), куда ничего не сажаем
var _keep_out: Array[Vector3] = []
var _trees: Array[Vector2] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# Сохранения и настройки игрока не трогаем
	root.get_node("SaveManager").save_path = "user://gen_plants_save.json"
	root.get_node("GameSettings").settings_path = "user://gen_plants_settings.cfg"
	change_scene_to_file(LEVEL)
	while not current_scene:
		await process_frame
	for i in 60:
		await physics_frame
	_space = current_scene.get_world_3d().direct_space_state
	_collect_obstacles()

	var plants := Node3D.new()
	plants.name = "Level01Plants"
	_rng.seed = SEED
	for zone_name in ZONES:
		_build_zone(plants, zone_name)
	var scene := PackedScene.new()
	scene.pack(plants)
	print("Level01Plants: ", error_string(ResourceSaver.save(scene, OUTPUT)))
	plants.free()
	quit()

func _collect_obstacles() -> void:
	for path in CLEARANCE:
		var parent := current_scene.get_node_or_null(path)
		if parent:
			for node in parent.get_children():
				_add_keep_out(node, CLEARANCE[path])
	for node in current_scene.find_children("breakable_object", "", true, false):
		for crate in node.get_children():
			_add_keep_out(crate, 1.5)
	_add_keep_out(current_scene.get_node("PlayerStart"), 2.5)
	for seal in current_scene.find_children("SlamSeal*", "Node3D", true, false):
		_add_keep_out(seal, 3.2)
	for node in get_nodes_in_group("level_detail_objects"):
		if node.has_node("Crown/LeavesMultiMesh"):
			_trees.append(Vector2(node.global_position.x, node.global_position.z))

func _add_keep_out(node: Node, clearance: float) -> void:
	if node is Node3D:
		_keep_out.append(Vector3(node.global_position.x, node.global_position.z, clearance))

func _build_zone(plants: Node3D, zone_name: String) -> void:
	var zone: Dictionary = ZONES[zone_name]
	var island: Node3D = current_scene.get_node(zone_name).find_child("island", true, false)
	var center := Vector2(island.global_position.x, island.global_position.z)
	var transforms := {}
	for plant in PLANTS:
		transforms[plant] = []

	var clumps: Array[Vector2] = []
	var tries := 0
	while clumps.size() < zone["clumps"] and tries < 6000:
		tries += 1
		var point := center + Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * float(zone["radius"])
		if clumps.any(func(other): return other.distance_to(point) < 2.3):
			continue
		if _ground(point, island).is_empty():
			continue
		# За стенами, куда игрок не ходит, хватает редких куртин
		if not _near_route(point) and _rng.randf() > 0.25:
			continue
		# Середина прохода остаётся чистой: куртины жмутся к деревьям, камням и кромке
		var sheltered := _is_sheltered(point, island)
		if not sheltered and _rng.randf() > 0.08:
			continue
		clumps.append(point)
		_plant_clump(transforms, point, island, sheltered)

	var parent := Node3D.new()
	parent.name = zone_name
	plants.add_child(parent)
	parent.owner = plants
	for plant in PLANTS:
		if not transforms[plant].is_empty():
			_add_multimesh(parent, plants, plant, transforms[plant])
	print(zone_name, " clumps ", clumps.size(), " ", PLANTS.keys().map(func(key): return transforms[key].size()))

func _plant_clump(transforms: Dictionary, point: Vector2, island: Node3D, sheltered: bool) -> void:
	var tall := "Grass_B" if sheltered else "Grass_A"
	var radius := _rng.randf_range(0.8, 1.5)
	for i in _rng.randi_range(6, 11):
		_plant(transforms[tall], tall, _around(point, radius * 0.75), island)
	for i in _rng.randi_range(4, 8):
		_plant(transforms["Grass_A"], "Grass_A", _around(point, radius * 1.5), island)
	if _rng.randf() < 0.55:
		var flowers := "Flowers_White" if _rng.randf() < 0.6 else "Flowers_Pink"
		var offset := _around(point, radius)
		for i in _rng.randi_range(2, 5):
			_plant(transforms[flowers], flowers, _around(offset, 0.9), island)
	if sheltered and _rng.randf() < 0.3:
		_plant(transforms["BigLeaf_A"], "BigLeaf_A", _around(point, 0.6), island)

func _plant(list: Array, plant: String, point: Vector2, island: Node3D) -> void:
	var hit := _ground(point, island)
	if hit.is_empty():
		return
	var up: Vector3 = Vector3.UP.lerp(hit["normal"], 0.6).normalized()
	var limits: Vector2 = PLANTS[plant]["scale"]
	var size := _rng.randf_range(limits.x, limits.y)
	var basis := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, _rng.randf() * TAU)
	list.append(Transform3D(basis.scaled(Vector3.ONE * size), hit["position"] + Vector3.DOWN * 0.04))

## Точка на земле острова или пустой словарь, если там препятствие, кромка или склон
func _ground(point: Vector2, island: Node3D) -> Dictionary:
	if point.distance_to(ARENA_CENTER) < ARENA_RADIUS:
		return {}
	for area in _keep_out:
		if point.distance_to(Vector2(area.x, area.y)) < area.z:
			return {}
	var hit := _cast_down(point, island)
	if hit.is_empty() or hit["normal"].y < 0.8:
		return {}
	for i in 6:
		var near := _cast_down(point + Vector2.from_angle(i * TAU / 6.0) * 0.45, island)
		if near.is_empty() or absf(near["position"].y - hit["position"].y) > 0.35:
			return {}
	return hit

func _cast_down(point: Vector2, island: Node3D) -> Dictionary:
	var top := island.global_position.y + 12.0
	var query := PhysicsRayQueryParameters3D.create(
			Vector3(point.x, top, point.y), Vector3(point.x, top - 16.0, point.y), SOLID_MASK)
	var hit := _space.intersect_ray(query)
	if hit.is_empty() or not hit["collider"].collision_layer & ISLAND_LAYER:
		return {}
	return hit

## Сундуки, осколки, ящики и враги стоят там, где ходит игрок
func _near_route(point: Vector2) -> bool:
	return _keep_out.any(func(area): return point.distance_to(Vector2(area.x, area.y)) < 7.0)

func _is_sheltered(point: Vector2, island: Node3D) -> bool:
	for tree in _trees:
		if tree.distance_to(point) < 3.2:
			return true
	# Рядом с блоком или кромкой луч вниз не находит земли острова
	for i in 8:
		if _cast_down(point + Vector2.from_angle(i * TAU / 8.0) * 1.6, island).is_empty():
			return true
	return false

func _around(point: Vector2, radius: float) -> Vector2:
	return point + Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * radius

func _add_multimesh(parent: Node3D, scene_root: Node3D, plant: String, transforms: Array) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = load(MESHES % plant)
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.name = plant
	node.multimesh = multimesh
	if PLANTS[plant]["green"]:
		node.material_override = load(GREEN_MATERIAL)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.visibility_range_end = PLANTS[plant]["range"]
	node.visibility_range_end_margin = PLANTS[plant]["range"] * 0.15
	# Набор один на весь остров, без плавного ухода он пропадал бы разом
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(node)
	node.owner = scene_root
