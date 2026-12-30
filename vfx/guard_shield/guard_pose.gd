extends SkeletonModifier3D

## Поза блока: предплечья подняты перед лицом. Накладывается поверх любой анимации по influence

const ARMS: Array[Dictionary] = [
	{"upper": "arm_stretch.r", "lower": "forearm_stretch.r", "side": -1.0},
	{"upper": "arm_stretch.l", "lower": "forearm_stretch.l", "side": 1.0},
]
const UPPER := Vector3(0.35, -0.1, 1.0) ## Плечо: вперёд и чуть в сторону
var jolt := 0.0 ## 1 — руки отбило ударом к лицу

const LOWER := Vector3(-0.35, 1.0, 0.25) ## Предплечье: вверх и к середине

const UPPER_HIT := Vector3(0.7, 0.45, 0.35)
const LOWER_HIT := Vector3(-0.1, 0.8, -0.6)


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if not skeleton:
		return
	for arm in ARMS:
		_aim(skeleton, skeleton.find_bone(arm["upper"]), UPPER.lerp(UPPER_HIT, jolt) * Vector3(arm["side"], 1.0, 1.0))
		_aim(skeleton, skeleton.find_bone(arm["lower"]), LOWER.lerp(LOWER_HIT, jolt) * Vector3(arm["side"], 1.0, 1.0))


# Кость смотрит вдоль своей +Y
func _aim(skeleton: Skeleton3D, bone: int, direction: Vector3) -> void:
	if bone < 0:
		return
	var pose := skeleton.get_bone_global_pose(bone)
	var turn := Quaternion(pose.basis.y.normalized(), direction.normalized())
	pose.basis = Basis(turn) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)
