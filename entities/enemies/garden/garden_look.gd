extends RefCounted

## Краски и куски для снарядов, луж и обломков Садов. Материалы общие, создаются один раз

const TOON := preload("res://assets/models/characters/garden_monsters/garden_palette.tres")
const OUTLINE := preload("res://assets/_master/x-ray_mat.tres")
const DEBRIS := preload("res://entities/enemies/garden/garden_debris.gd")

const MUD := Color("4c7f5e") # Как ком в лапах у модели
const JELLY := Color("b93660")
const SEED := Color(1.0, 0.86, 0.5)
const MARBLE := Color(0.86, 0.88, 0.92)

static var _paints := {}


static func paint(color: Color, outlined: bool = true) -> ShaderMaterial:
	var key := [color, outlined]
	if not _paints.has(key):
		var material: ShaderMaterial = TOON.duplicate()
		material.set_shader_parameter("albedo_texture", null)
		material.set_shader_parameter("albedo", color)
		material.next_pass = OUTLINE if outlined else null
		_paints[key] = material
	return _paints[key]


static func ball(radius: float, color: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = paint(color)
	return view


## Кусок отлетает и сам исчезает. visual уже должен стоять на своём месте в мире
static func throw_piece(parent: Node, visual: Node3D, size: Vector3, push: Vector3) -> void:
	var piece := DEBRIS.new()
	piece.setup(visual, size, push)
	parent.add_child(piece)
