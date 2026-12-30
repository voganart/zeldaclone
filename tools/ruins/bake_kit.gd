extends SceneTree

# Раскладывает ruins_kit.glb и ruins_islands.glb на готовые .res и .tscn: материалы проекта,
# столкновения, листва новых деревьев, скалы уровня с коллизией и библиотека стен старого уровня.
# Запуск после tools/blender/gen_ruins.py и импорта (с окном: без него MultiMesh пуст):
# godot --path . -s res://tools/ruins/bake_kit.gd

const DIR = "res://assets/models/environment/ruins/"
const MATERIALS = {
	"RuinIsland": DIR + "materials/Mat_ruins_island.tres",
	"RuinStone": DIR + "materials/Mat_ruins_stone.tres",
	"RuinProps": DIR + "materials/Mat_ruins_props.tres",
	"RuinWood": "res://assets/materials/Mat_wood_planks_04.tres",
	"RuinThorn": DIR + "materials/Mat_ruins_thorn.tres",
	"RuinBark": "res://assets/materials/Mat_bark_11_1k.tres",
	"RuinVine": "res://assets/materials/Trees/WallFoliage.tres",
	"RuinCrown": "res://assets/materials/Trees/TreeShader.tres",
}
const WALL_LAYER: int = 64
const ISLAND_LAYER: int = 8
const ROCK_LAYER: int = 128
# Кладка и мебель с точной коллизией; остальное из набора — только меши
const SOLID = ["Wall_Arch", "Wall_Window", "Wall_Broken", "Wall_Low", "Pillar_Full", "Pillar_Broken", "Oven", "Table", "Shelf", "Gear_Big", "Pipe", "Pot_Whole", "Rubble"]
const ROCKS_DIR = "res://assets/models/environment/rocks-meshes/"
const ROCK_LOOKS = {"moss": "Mat_ruins_rock_moss", "clean": "Mat_ruins_rock_clean", "layered": "Mat_ruins_rock_layered"}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for sub in ["meshes", "rocks", "nav", "plants"]:
		DirAccess.make_dir_recursive_absolute(DIR + sub)
	for file in ["ruins_kit.glb", "ruins_islands.glb"]:
		var scene: Node = load(DIR + file).instantiate()
		for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			_bake_mesh(node.name, node.mesh)
		scene.free()
	_bake_rocks()
	_bake_tree("Tree3", 1100, {"": "", "_cool": "Mat_ruins_leaves_cool"}, 0.22)
	_bake_tree("Tree4", 1300, {"": "", "_warm": "Mat_ruins_leaves_warm", "_blossom": "Blossom"}, 0.34)
	_bake_wall_library()
	print("BAKE done")
	quit()

func _bake_mesh(piece: String, source: Mesh) -> void:
	var mesh: ArrayMesh = source.duplicate()
	for i in mesh.get_surface_count():
		mesh.surface_set_material(i, load(MATERIALS[mesh.surface_get_material(i).resource_name]))
	mesh.resource_name = piece
	var path := DIR + "meshes/%s.res" % piece
	mesh.take_over_path(path)
	ResourceSaver.save(mesh, path)
	if piece.begins_with("Island") or piece.begins_with("Shortcut"):
		_save_body(piece, mesh, ISLAND_LAYER, 31, mesh.create_trimesh_shape(), DIR + piece + ".tscn")
	elif piece in SOLID:
		_save_body(piece, mesh, WALL_LAYER, 0, mesh.create_trimesh_shape(), DIR + piece + ".tscn")

func _save_body(piece: String, mesh: Mesh, layer: int, mask: int, shape: Shape3D, path: String, material: Material = null) -> void:
	var body := StaticBody3D.new()
	body.name = piece
	body.collision_layer = layer
	body.collision_mask = mask
	var view := MeshInstance3D.new()
	view.name = "Mesh"
	view.mesh = mesh
	view.material_override = material
	body.add_child(view)
	view.owner = body
	var solid := CollisionShape3D.new()
	solid.name = "CollisionShape3D"
	solid.shape = shape
	body.add_child(solid)
	solid.owner = body
	_save(body, path)

func _save(node: Node, path: String) -> void:
	var packed := PackedScene.new()
	packed.pack(node)
	var error := ResourceSaver.save(packed, path)
	if error != OK:
		print("BAKE fail ", path, " ", error)
	node.free()

func _bake_rocks() -> void:
	for file in ResourceLoader.list_directory(ROCKS_DIR):
		if not file.ends_with(".res") or file.ends_with("_shape.res"):
			continue
		var mesh: Mesh = load(ROCKS_DIR + file)
		var id := file.get_basename().trim_prefix("rocks_Cube_")
		for look: String in ROCK_LOOKS:
			var piece := "Rock_%s_%s" % [id, look]
			var shape := mesh.create_convex_shape(true, true)
			_save_body(piece, mesh, ROCK_LAYER, 0, shape, DIR + "rocks/%s.tscn" % piece, load(DIR + "materials/%s.tres" % ROCK_LOOKS[look]))

func _bake_tree(piece: String, leaves: int, looks: Dictionary, trunk_radius: float) -> void:
	var tree := StaticBody3D.new()
	tree.name = piece
	tree.collision_layer = ROCK_LAYER
	tree.collision_mask = 63
	tree.set_script(load("res://common/utils/tree_generator.gd"))
	tree.set("leaf_mesh", load("res://assets/models/environment/LeafBasePlane.tres"))
	tree.set("leaf_count", leaves)
	tree.add_to_group("level_detail_objects", true)
	root.add_child(tree)
	var trunk := MeshInstance3D.new()
	trunk.name = "Trunk"
	trunk.mesh = load(DIR + "meshes/%s_Trunk.res" % piece)
	tree.add_child(trunk)
	var crown := MeshInstance3D.new()
	crown.name = "Crown"
	crown.mesh = load(DIR + "meshes/%s_Crown.res" % piece)
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	tree.add_child(crown)
	tree.call("generate_leaves")
	var solid := CollisionShape3D.new()
	solid.name = "CollisionShape3D"
	var capsule := CylinderShape3D.new()
	capsule.radius = trunk_radius
	capsule.height = 2.4
	solid.shape = capsule
	solid.position.y = 1.1
	tree.add_child(solid)
	var volume := Area3D.new()
	volume.name = "OcclusionVolume"
	volume.collision_layer = 1 << 31
	volume.collision_mask = 0
	tree.add_child(volume)
	var ball := CollisionShape3D.new()
	ball.name = "CollisionShape3D"
	var sphere := SphereShape3D.new()
	sphere.radius = 2.4
	ball.shape = sphere
	ball.position.y = 3.2
	volume.add_child(ball)
	var falling: Node = load("res://vfx/falling_leaves/FallingLeaves.tscn").instantiate()
	tree.add_child(falling)
	var foliage: MultiMeshInstance3D = crown.get_node("LeavesMultiMesh")
	for node: Node in [trunk, crown, foliage, solid, volume, ball, falling]:
		node.owner = tree
	for suffix: String in looks:
		var material: Material = null
		if looks[suffix] == "Blossom":
			material = load("res://assets/materials/sunken_gardens/Mat_leaves_blossom.tres")
		elif looks[suffix]:
			material = load(DIR + "materials/%s.tres" % looks[suffix])
		tree.name = piece + suffix
		crown.set_surface_override_material(0, material)
		foliage.material_override = material
		var packed := PackedScene.new()
		packed.pack(tree)
		ResourceSaver.save(packed, DIR + "%s%s.tscn" % [piece, suffix])
	tree.free()

# Стены старого уровня жили внутри его сцены. Здесь та же библиотека, но отдельным файлом
func _bake_wall_library() -> void:
	var level: Node = load("res://levels/old/Level_01_old.tscn").instantiate()
	var library: MeshLibrary = level.get_node("Zone02/GridMap").mesh_library.duplicate(true)
	ResourceSaver.save(library, DIR + "ruins_walls.res")
	level.free()
