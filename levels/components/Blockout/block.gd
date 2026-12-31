@tool
extends StaticBody3D

## Кубик для блокинга: размер, форма и цвет правятся прямо в инспекторе, столкновения и навигация сами.
## Начало координат — середина ВЕРХА: высота узла и есть высота пола.

const GRID := preload("res://levels/components/Blockout/block_grid.gdshader")
const SIDES := 20
const NAV_EDGE := 0.7

@export var size := Vector3(4, 1, 4):
	set(value):
		size = value
		_build()
@export_enum("box", "cylinder", "ramp") var form := "box": ## ramp поднимается к -Z
	set(value):
		form = value
		_build()
@export var color := Color(0.7, 0.68, 0.75):
	set(value):
		color = value
		_build()
@export var walk := false ## Враги ходят по верху этого кубика


func _ready() -> void:
	_build()
	if walk and not Engine.is_editor_hint():
		_add_navigation()


func _build() -> void:
	if not is_node_ready():
		return
	var mesh: PrimitiveMesh
	var turn := Basis.IDENTITY
	match form:
		"cylinder":
			var tube := CylinderMesh.new()
			tube.top_radius = size.x * 0.5
			tube.bottom_radius = size.x * 0.5
			tube.height = size.y
			tube.radial_segments = SIDES
			tube.rings = 1
			mesh = tube
		"ramp":
			var wedge := PrismMesh.new()
			wedge.left_to_right = 0.0
			wedge.size = Vector3(size.z, size.y, size.x)
			mesh = wedge
			turn = Basis(Vector3.UP, -PI * 0.5)
		_:
			var box := BoxMesh.new()
			box.size = size
			mesh = box
	var paint := ShaderMaterial.new()
	paint.shader = GRID
	paint.set_shader_parameter("color", color)
	mesh.material = paint
	$Mesh.mesh = mesh
	$Mesh.transform = Transform3D(turn, Vector3.DOWN * size.y * 0.5)
	$Shape.shape = mesh.create_convex_shape()
	$Shape.transform = $Mesh.transform


func _add_navigation() -> void:
	var nav := NavigationMesh.new()
	var map := get_world_3d().navigation_map
	nav.cell_size = NavigationServer3D.map_get_cell_size(map)
	nav.cell_height = NavigationServer3D.map_get_cell_height(map)
	var points := PackedVector3Array()
	var half := Vector2(size.x * 0.5 - NAV_EDGE, size.z * 0.5 - NAV_EDGE)
	if form == "cylinder":
		for i in SIDES:
			points.append(Vector3(sin(TAU * i / SIDES), 0.0, cos(TAU * i / SIDES)) * half.x)
	else:
		points.append(Vector3(-half.x, 0, -half.y))
		points.append(Vector3(-half.x, 0, half.y))
		points.append(Vector3(half.x, 0, half.y))
		points.append(Vector3(half.x, 0, -half.y))
	nav.vertices = points
	nav.add_polygon(PackedInt32Array(range(points.size())))
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nav
	add_child(region)
