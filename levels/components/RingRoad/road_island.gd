extends StaticBody3D

## Остров дороги колец. crowd — сколько Жакамч ждёт на нём; толпу ставит road_level.gd

const NAV_SIDES := 20

@export var mesh: Mesh ## Верх острова на высоте 0
@export var radius := 6.5
@export var crowd := 0


func _ready() -> void:
	$Mesh.mesh = mesh
	var shape := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for point in mesh.get_faces(): # Столкновения — верхняя шайба: конус снизу герою не нужен
		if point.y > -1.8 and Vector2(point.x, point.z).length() > radius * 0.5:
			points.append(point)
	shape.points = points
	$Shape.shape = shape
	_add_navigation()


func _add_navigation() -> void:
	var nav := NavigationMesh.new()
	var map := get_world_3d().navigation_map
	nav.cell_size = NavigationServer3D.map_get_cell_size(map)
	nav.cell_height = NavigationServer3D.map_get_cell_height(map)
	var points := PackedVector3Array()
	var ring := PackedInt32Array()
	for i in NAV_SIDES:
		var turn := TAU * i / NAV_SIDES
		points.append(Vector3(sin(turn), 0.0, cos(turn)) * (radius * 0.9 - 0.9))
		ring.append(i)
	nav.vertices = points
	nav.add_polygon(ring)
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nav
	add_child(region)


func holds(point: Vector3) -> bool:
	var away := point - global_position
	return away.y > -1.0 and Vector2(away.x, away.z).length() < radius
