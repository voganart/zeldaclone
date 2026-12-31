@tool
extends RefCounted

## Простые формы и краски для кузницы, шлюзов и лавы уровня 4.

const HOT := Color(1.0, 0.5, 0.12)
const IRON := Color(0.34, 0.37, 0.48)
const GOOD := Color(0.45, 1.0, 0.45)
const DUST := 12
const SPARKS := 0
const CLANG: Array[AudioStream] = [
	preload("res://assets/audio/sfx/combat/punch_hit_prop_01.wav"),
	preload("res://assets/audio/sfx/combat/punch_hit_prop_03.wav"),
]
const THUD: AudioStream = preload("res://assets/audio/sfx/combat/slam_impact_01.wav")
const BOOM: AudioStream = preload("res://assets/audio/sfx/combat/slam_impact_03.wav")
const RATTLE: AudioStream = preload("res://assets/audio/sfx/water/stone_rattle.wav")
const CRUMBLE: AudioStream = preload("res://assets/audio/sfx/water/stone_crumble.wav")
const HISS: AudioStream = preload("res://assets/audio/sfx/enemies/blower_inhale.wav")
const BLOW: AudioStream = preload("res://assets/audio/sfx/enemies/blower_blow.wav")
const CHIME: AudioStream = preload("res://assets/audio/sfx/SFX_Item_Pickup_Heart.wav")


static func paint(color: Color, glow := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glow:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


static func part(parent: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = mat
	view.position = at
	parent.add_child(view)
	return view


static func box(parent: Node3D, size: Vector3, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return part(parent, mesh, mat, at)


static func tube(parent: Node3D, bottom: float, top: float, height: float, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 1
	return part(parent, mesh, mat, at)


static func ring(parent: Node3D, radius: float, thick: float, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thick * 0.5
	mesh.outer_radius = radius + thick * 0.5
	mesh.rings = 40
	mesh.ring_segments = 8
	return part(parent, mesh, mat, at)


static func solid(parent: Node3D, size: Vector3, at: Vector3) -> CollisionShape3D:
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box_shape
	shape.position = at
	parent.add_child(shape)
	return shape


static func hero(node: Node) -> Player:
	return node.get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player


## Герой рядом и нажал удар
static func struck(player: Player, at: Vector3, reach: float) -> bool:
	return player.input_handler.input_enabled and not player.is_respawning \
			and player.global_position.distance_to(at) < reach \
			and Input.is_action_just_pressed(GameConstants.INPUT_ATTACK_PRIMARY)
