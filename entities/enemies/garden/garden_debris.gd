extends RigidBody3D

## Обломок горшка или колонны: летит, стучит об пол, лежит и пропадает. Никому не мешает

const LOOK_LAYER := 2
const SHRINK_TIME := 0.35
const MASK := 8 | 64

var lie_time := 2.4
var _place := Transform3D.IDENTITY


## Деталь модели на одной кости (маска, рожок) отлетает от тела и дальше падает по физике.
## Сама деталь прячется, в мире остаётся её копия.
static func tear_off(part: MeshInstance3D, bone: StringName, push: Vector3, spin: Vector3, time: float = 5.0) -> RigidBody3D:
	var skeleton := part.get_node(part.skeleton) as Skeleton3D
	var bone_id := skeleton.find_bone(bone)
	var place := skeleton.global_transform * skeleton.get_bone_global_pose(bone_id) * skeleton.get_bone_global_rest(bone_id).affine_inverse()
	var box := part.mesh.get_aabb()
	var copy := MeshInstance3D.new()
	copy.mesh = part.mesh
	copy.layers = LOOK_LAYER
	copy.position = -box.get_center()
	for i in part.mesh.get_surface_count():
		copy.set_surface_override_material(i, part.get_active_material(i))
	var holder := Node3D.new()
	holder.add_child(copy)
	holder.transform = Transform3D(place.basis, place * box.get_center())
	part.visible = false
	var piece := new()
	piece.lie_time = time
	piece.setup(holder, box.size * place.basis.get_scale(), push)
	piece.angular_velocity = spin
	skeleton.get_tree().current_scene.add_child(piece)
	return piece


func setup(visual: Node3D, size: Vector3, push: Vector3) -> void:
	_place = Transform3D(Basis.IDENTITY, visual.global_position) if visual.is_inside_tree() else visual.transform
	var basis_in_world := visual.global_basis if visual.is_inside_tree() else visual.basis
	if visual.get_parent():
		visual.get_parent().remove_child(visual)
	visual.transform = Transform3D(basis_in_world, Vector3.ZERO)
	add_child(visual)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	add_child(collision)
	collision_layer = 0
	collision_mask = MASK
	gravity_scale = 1.8
	angular_damp = 1.5
	linear_velocity = push
	angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))


func _ready() -> void:
	global_transform = _place
	var tween := create_tween()
	tween.tween_interval(lie_time + randf() * 0.4)
	tween.tween_property(get_child(0), "scale", Vector3.ONE * 0.01, SHRINK_TIME)
	tween.tween_callback(queue_free)
