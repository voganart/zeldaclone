extends SceneTree

# Запекает навигацию островов Level_01 в assets/models/environment/ruins/nav/*.res.
# Запускать после сдвига островов, стен, скал или деревьев; потом build_scene.py --force,
# если сцену ещё собирает скрипт (он подхватит .res вместо .tres).
# godot --path . -s res://tools/ruins/bake_nav.gd

const LEVEL = "res://levels/Level_01.tscn"
const DIR = "res://assets/models/environment/ruins/nav/"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var level: Node3D = load(LEVEL).instantiate()
	level.set_script(null)
	for child in level.get_children():
		if not child.name.begins_with("Island"):
			child.free()
	for folder in ["Enemies", "Zones", "Checkpoints", "Vabo", "Crates", "Chests", "Hints", "BattleArena", "Secrets"]:
		for island in level.get_children():
			if island.has_node(folder):
				island.get_node(folder).free()
	root.add_child(level)
	await physics_frame
	await physics_frame
	for region: NavigationRegion3D in level.find_children("*", "NavigationRegion3D", true, false):
		var mesh := region.navigation_mesh.duplicate() as NavigationMesh
		var source := NavigationMeshSourceGeometryData3D.new()
		NavigationServer3D.parse_source_geometry_data(mesh, source, region)
		NavigationServer3D.bake_from_source_geometry_data(mesh, source)
		var path := DIR + "Nav_%s.res" % region.get_parent().name
		mesh.take_over_path(path)
		ResourceSaver.save(mesh, path)
		print("NAV ", region.get_parent().name, " polygons ", mesh.get_polygon_count())
	quit()
