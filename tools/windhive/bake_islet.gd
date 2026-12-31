extends SceneTree

## Собирает levels/components/Windhive/GlideIslet.tscn из windhive_islet.glb: меш, обводка, столкновения, листва, трава.
##   godot --path . -s tools/windhive/bake_islet.gd   (без --headless: иначе теряются места травинок)

const OUTLINE := preload("res://common/utils/smooth_outline.gd")
const D := "res://assets/models/environment/windhive/"
const W := "res://levels/components/Windhive/"
const SG := "res://assets/models/environment/sunken_gardens/meshes/"


func _initialize() -> void:
	var source: Node = load(D + "windhive_islet.glb").instantiate()
	var raw: MeshInstance3D = source.find_children("*", "MeshInstance3D", true, false)[0]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, raw.mesh.surface_get_arrays(0))
	_store(mesh, "meshes/GlideIslet.res")
	var line: Mesh = OUTLINE.build(raw.mesh)
	_store(line, "meshes/GlideIslet_outline.res")
	var shape := mesh.create_trimesh_shape()
	shape.backface_collision = true
	_store(shape, "meshes/GlideIslet_shape.res")

	var body := StaticBody3D.new()
	body.name = "GlideIslet"
	body.collision_layer = 64
	body.collision_mask = 0
	var view := _mesh(body, body, "Mesh", mesh, load(W + "windhive_palette.tres"))
	_mesh(body, view, "Outline", line, load(W + "windhive_outline.tres")).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hull := CollisionShape3D.new()
	hull.name = "Shape"
	hull.shape = shape
	_add(body, body, hull)
	for tuft: Array in [["FoliageOrange", Vector3(-3.4, 4.1, -0.1), 0.62], ["FoliageRed", Vector3(-4.9, 3.9, -0.3), 0.48], ["FoliageGold", Vector3(-4.1, 4.7, -0.9), 0.42]]:
		var leaves := _mesh(body, body, tuft[0], load(D + "meshes/%s.res" % tuft[0]), load(W + "windhive_palette.tres"))
		leaves.position = tuft[1]
		leaves.scale = Vector3.ONE * tuft[2]
	var random := RandomNumberGenerator.new()
	random.seed = 5
	for kind: Array in [["Grass_A", 46], ["Grass_B", 30], ["Flowers_White", 9], ["Flowers_Pink", 7]]:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = load(SG + kind[0] + ".res")
		many.instance_count = kind[1]
		for i: int in kind[1]:
			var angle := random.randf_range(0.5, TAU - 0.5) # язык обрыва чистый
			var place := Vector3(sin(angle), 0.0, cos(angle)) * 5.3 * sqrt(random.randf_range(0.12, 1.0))
			many.set_instance_transform(i, Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * random.randf_range(0.8, 1.3)), place))
		var grass := MultiMeshInstance3D.new()
		grass.name = kind[0]
		grass.multimesh = many
		grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(body, body, grass)
	var scene := PackedScene.new()
	scene.pack(body)
	print("ISLET ", ResourceSaver.save(scene, W + "GlideIslet.tscn"), " ", mesh.get_aabb())
	body.free()
	source.free()
	quit()


func _store(resource: Resource, path: String) -> void:
	ResourceSaver.save(resource, D + path)
	resource.take_over_path(D + path)


func _add(root_node: Node, parent: Node, child: Node) -> void:
	parent.add_child(child)
	child.owner = root_node


func _mesh(root_node: Node, parent: Node, title: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = title
	view.mesh = mesh
	view.material_override = material
	_add(root_node, parent, view)
	return view
