extends SceneTree
## Запекает дерево уровня 3 из windtree.glb: меши, обводку, столкновения и сцены levels/components/Windhive/Tree.
##   godot --headless --path . -s tools/windhive/bake_tree.gd
## Свистульки, шишки, арену и площадки не трогает.
const OUTLINE := preload("res://common/utils/smooth_outline.gd")
const D := "res://assets/models/environment/windhive/"
const OUT := "res://levels/components/Windhive/"
var pal: Material
func _initialize() -> void: _run.call_deferred()
func add(r: Node, parent: Node, n: Node) -> void: parent.add_child(n); n.owner = r
func body(name: String, mesh_name: String, outline := true) -> StaticBody3D:
	var b := StaticBody3D.new(); b.name = name; b.collision_layer = 64; b.collision_mask = 0
	visual(b, b, "Mesh", mesh_name, outline); return b
func visual(r: Node, parent: Node, node_name: String, mesh_name: String, outline := true) -> MeshInstance3D:
	var m := MeshInstance3D.new(); m.name = node_name; m.mesh = load(D + "meshes/%s.res" % mesh_name); m.material_override = pal; add(r, parent, m)
	if outline:
		var o := MeshInstance3D.new(); o.name = "Outline"; o.mesh = load(D + "meshes/%s_outline.res" % mesh_name); o.material_override = load("res://levels/components/Windhive/windhive_outline.tres"); o.cast_shadow = 0; add(r, m, o)
	return m
func shape(b: Node, s: Shape3D, pos := Vector3.ZERO, yaw := 0.0, n := "Floor") -> void:
	var c := CollisionShape3D.new(); c.name = n; c.shape = s; c.position = pos; c.rotation.y = yaw; add(b, b, c)
func hull(mesh_name: String) -> Shape3D:
	var path := D + "meshes/%s_shape.res" % mesh_name; var s: ConcavePolygonShape3D = load(D + "meshes/%s.res" % mesh_name).create_trimesh_shape(); s.backface_collision = true
	ResourceSaver.save(s, path); s.take_over_path(path); return s
func box(v: Vector3) -> BoxShape3D: var c := BoxShape3D.new(); c.size = v; return c
func store(b: Node, dir := OUT) -> void:
	var s := PackedScene.new(); s.pack(b); print(b.name, " ", ResourceSaver.save(s, dir + b.name + ".tscn")); b.free()
func _run() -> void:
	pal = load(OUT + "windhive_palette.tres")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "Tree"))
	for file in ["windtree.glb"]:
		var scene: Node = load(D + file).instantiate()
		for m: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.mesh.surface_get_arrays(0))
			var bad := 0
			for nv: Vector3 in m.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]: if not nv.is_finite() or nv.length() < 0.5: bad += 1
			if bad: print("BADNORMAL ", m.name, " ", bad)
			if String(m.name) in ["ConeLimb", "Cone", "ConeLatch", "Throne", "ArenaSpiral", "Feather"]: continue # Арена и потоки не меняются
			ResourceSaver.save(mesh, D + "meshes/%s.res" % m.name); print(m.name, mesh.get_aabb())
			if not String(m.name) in ["CloudSea", "Feather", "ShaftGlow", "ArenaSpiral", "FoliageRed", "FoliageOrange", "FoliageGold", "FallenLeaf"]: ResourceSaver.save(OUTLINE.build(m.mesh), D + "meshes/%s_outline.res" % m.name)
			if String(m.name).begins_with("Branch_"):
				var br := body(m.name, m.name); shape(br, hull(m.name), Vector3.ZERO, 0, "Shape"); store(br, OUT + "Tree/")
		scene.free()
	# Дерево: ствол, крона, остров
	var t := body("WindTree", "Trunk"); shape(t, hull("Trunk"), Vector3.ZERO, 0, "Shape"); visual(t, t, "Boughs", "Boughs"); store(t, OUT + "Tree/")
	var isl := body("TreeIsland", "Island"); shape(isl, hull("Island"), Vector3.ZERO, 0, "Shape"); store(isl, OUT + "Tree/")
	# Заросший вход в шахту
	var dr := body("ShaftDoor", "ShaftDoor"); shape(dr, box(Vector3(2.6, 3.6, 0.9)), Vector3(0, 1.7, 6.1), 0, "Shape")
	var glow := visual(dr, dr, "Glow", "ShaftGlow", false); glow.cast_shadow = 0
	var gm := StandardMaterial3D.new(); gm.shading_mode = 0; gm.albedo_color = Color(1.0, 0.86, 0.5); gm.emission_enabled = true; gm.emission = Color(1.0, 0.8, 0.4); gm.cull_mode = 2; glow.material_override = gm
	var l := OmniLight3D.new(); l.name = "Light"; l.light_color = Color(1.0, 0.82, 0.5); l.light_energy = 1.6; l.omni_range = 4.5; l.position = Vector3(0, 1.5, 7.5); add(dr, dr, l); store(dr, OUT + "Tree/")
	quit()
