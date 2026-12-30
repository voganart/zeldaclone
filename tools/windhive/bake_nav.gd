extends SceneTree

## Запекает навигацию Гнезда Ветров в nav_tree.res. Запускать, если подвинул площадки, домики или мостики.
##   godot --headless --path . -s tools/windhive/bake_nav.gd

const LEVEL := "res://levels/Level_03_Windhive.tscn"
const OUT := "res://assets/models/environment/windhive/nav_tree.res"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var level: Node3D = load(LEVEL).instantiate()
	level.set_script(null)
	for child in level.get_children():
		if not child.name in [&"Tree", &"Platforms", &"Bridges", &"Houses", &"Chests", &"MemoryNodes", &"Whistles"]:
			child.free()
	root.add_child(level)
	await physics_frame
	await physics_frame
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 200
	mesh.agent_radius = 0.75
	mesh.agent_max_slope = 35.0
	mesh.region_min_size = 8.0
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, level)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	mesh.take_over_path(OUT)
	print("NAV polygons ", mesh.get_polygon_count(), " saved ", ResourceSaver.save(mesh, OUT))
	quit()
