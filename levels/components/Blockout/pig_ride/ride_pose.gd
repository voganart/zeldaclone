extends SkeletonModifier3D

## Поза верхом поверх стойки: ноги обнимают бока свинки, руки держатся за шерсть. Ставит и убирает ride.gd.

var weight := 0.0
var lean := 0.2 ## Наклон корпуса вперёд, рад
var tilt := 0.0 ## Наклон вбок на повороте, рад

const THIGH := Vector3(0.78, -0.3, 0.55) ## В сторону, вверх, вперёд
const SHIN := Vector3(0.12, -0.95, -0.28)
const ARM := Vector3(0.3, -0.72, 0.62)
const FOREARM := Vector3(-0.12, -0.35, 0.93)


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if not skeleton or weight <= 0.0:
		return
	CrouchPose.tilt(skeleton, "spine_01.x", lean * weight)
	CrouchPose.tilt(skeleton, "neck.x", -lean * 0.7 * weight)
	var bone := skeleton.find_bone("spine_01.x")
	var pose := skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(Vector3.BACK, tilt * weight) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)
	for side: String in ["l", "r"]:
		var mirror := Vector3(1.0 if side == "l" else -1.0, 1.0, 1.0)
		_turn(skeleton, "thigh_stretch." + side, "leg_stretch." + side, THIGH * mirror)
		_turn(skeleton, "leg_stretch." + side, "foot." + side, SHIN * mirror)
		_turn(skeleton, "arm_stretch." + side, "forearm_stretch." + side, ARM * mirror)
		_turn(skeleton, "forearm_stretch." + side, "hand." + side, FOREARM * mirror)


func _turn(skeleton: Skeleton3D, bone: String, child: String, direction: Vector3) -> void:
	CrouchPose.turn(skeleton, skeleton.find_bone(bone), skeleton.find_bone(child), direction.normalized(), weight)
