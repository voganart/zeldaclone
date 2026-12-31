extends SkeletonModifier3D

## Ноги и корпус для удара с воздуха. Руки и клинок держит меч (sword.gd, hold_pose).
## Направления — от лица Тико: x вправо, y вверх, z вперёд.

enum Kind { AIM, DIVE }

const LEGS: Dictionary[Kind, Array] = { # Правое бедро, правая голень, левое бедро, левая голень
	Kind.AIM: [Vector3(0.2, -0.45, 0.9), Vector3(0.05, -0.95, -0.25), Vector3(-0.15, -0.85, -0.5), Vector3(-0.05, -0.45, -0.9)],
	Kind.DIVE: [Vector3(0.22, -0.95, -0.15), Vector3(0.1, -0.75, -0.65), Vector3(-0.22, -0.9, 0.3), Vector3(-0.1, -0.7, -0.7)],
}

var kind := Kind.AIM
var weight := 0.0


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if not skeleton or weight <= 0.0:
		return
	if kind == Kind.AIM:
		var chest := skeleton.find_bone("spine_02.x")
		var pose := skeleton.get_bone_global_pose(chest)
		pose.basis = Basis(Vector3.UP, -0.6 * weight) * pose.basis # Правое плечо назад, как у фехтовальщика
		skeleton.set_bone_global_pose(chest, pose)
	var legs: Array = LEGS[kind]
	for i in 2:
		var side := "r" if i == 0 else "l"
		var thigh := skeleton.find_bone("thigh_stretch." + side)
		var shin := skeleton.find_bone("leg_stretch." + side)
		CrouchPose.turn(skeleton, thigh, shin, _side(legs[i * 2]).normalized(), weight)
		CrouchPose.turn(skeleton, shin, skeleton.find_bone("foot." + side), _side(legs[i * 2 + 1]).normalized(), weight)


static func _side(v: Vector3) -> Vector3:
	return Vector3(-v.x, v.y, v.z) # У скелета правая сторона — минус X
