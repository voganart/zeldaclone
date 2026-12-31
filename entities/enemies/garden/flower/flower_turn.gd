extends SkeletonModifier3D

## Цветок стоит на месте: к герою поворачивается стебель с бутоном, корни в полу не двигаются.

const STEM := "stem1"

var yaw := 0.0

var _bone := -1


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if _bone < 0:
		_bone = skeleton.find_bone(STEM)
	var pose := skeleton.get_bone_global_pose(_bone)
	pose.basis = Basis(Vector3.UP, yaw) * pose.basis
	skeleton.set_bone_global_pose(_bone, pose)
