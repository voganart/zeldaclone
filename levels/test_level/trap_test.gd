extends "res://levels/level_01.gd"

## Полигон ловушек. Навмеш печётся по полу из узла Track, чтобы Жакамчи бегали за героем.


func _ready() -> void:
	var nav := NavigationMesh.new()
	nav.agent_radius = 0.5
	nav.cell_size = 0.25
	var data := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav, data, $Track)
	NavigationServer3D.bake_from_source_geometry_data(nav, data)
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nav
	add_child(region)
	await super()
