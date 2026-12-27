class_name CrouchPose
extends SkeletonModifier3D

## Поза приседа поверх любой анимации: таз ниже, колени сгибаются, корпус вперёд.
## Ступни идут за ходьбой, только шаг короче: иначе заднее колено уходит в землю.
## Руки согнуты перед собой. На кувырок из приседа поза отпускает тело в клубок и снова
## собирает его внизу: Тико не встаёт ни до, ни после.

@export var player: Player
@export var drop := 0.17 ## На сколько опускается таз, м
@export var walk_drop := 0.12 ## То же на ходу
@export_range(0.1, 1.0) var stride := 0.65 ## Доля длины и высоты обычного шага
@export_range(0.0, 60.0) var lean_degrees := 34.0 ## Наклон корпуса вперёд
@export var blend_time := 0.16

@export_group("Arms")
@export var upper_arm := Vector3(0.36, -0.92, 0.05) ## Куда смотрит плечо: в сторону, вверх, вперёд
@export var forearm := Vector3(-0.22, -0.2, 0.95) ## Куда смотрит предплечье
@export var arm_swing := 0.5 ## Взмах на ходу, в долях шага противоположной ноги

@export_group("Roll")
@export_range(0.0, 0.5) var roll_in := 0.3 ## Доля кувырка, за которую присед переходит в клубок
@export_range(0.5, 0.8) var roll_out := 0.56 ## Доля кувырка, с которой клубок раскрывается в присед

const FOOT_HEIGHT := 0.1 # Лодыжка стоящей ноги над землёй

var _weight := 0.0
var _walk := 0.0


func _process(delta: float) -> void:
	var low := player.is_crouching or player.crouch_after_roll
	_weight = move_toward(_weight, 1.0 if low else 0.0, delta / blend_time)
	active = _weight > 0.0
	influence = _roll_influence() if player.is_rolling else 1.0
	var moving := Vector2(player.velocity.x, player.velocity.z).length() > 0.2
	_walk = move_toward(_walk, 1.0 if moving else 0.0, delta / blend_time)


func _roll_influence() -> float:
	var progress := player.roll_progress
	return maxf(1.0 - smoothstep(0.0, roll_in, progress), smoothstep(roll_out, roll_out + 0.2, progress))


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if not skeleton:
		return
	var weight := smoothstep(0.0, 1.0, _weight)
	var feet: Array[Transform3D] = []
	for side: String in ["l", "r"]:
		feet.append(skeleton.get_bone_global_pose(skeleton.find_bone("foot." + side)))

	var root := skeleton.find_bone("root.x")
	var pose := skeleton.get_bone_global_pose(root)
	pose.origin += Vector3(0.0, -lerpf(drop, walk_drop, _walk), -0.05) * weight
	skeleton.set_bone_global_pose(root, pose)
	var step := lerpf(1.0, stride, weight * _walk)
	for i in feet.size():
		var foot := feet[i].origin
		foot.z = pose.origin.z + (foot.z - pose.origin.z) * step
		foot.y = FOOT_HEIGHT + (foot.y - FOOT_HEIGHT) * step
		feet[i].origin = foot

	var lean := deg_to_rad(lean_degrees) * weight
	tilt(skeleton, "spine_01.x", lean * 0.6)
	tilt(skeleton, "spine_02.x", lean * 0.4)
	tilt(skeleton, "neck.x", -lean * 0.75)

	_bend_leg(skeleton, "l", feet[0])
	_bend_leg(skeleton, "r", feet[1])
	_bend_arm(skeleton, "l", 1.0, (feet[1].origin.z - pose.origin.z) * _walk, weight)
	_bend_arm(skeleton, "r", -1.0, (feet[0].origin.z - pose.origin.z) * _walk, weight)


static func tilt(skeleton: Skeleton3D, bone_name: String, angle: float) -> void:
	var bone := skeleton.find_bone(bone_name)
	var pose := skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(Vector3.RIGHT, angle) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)


# Двухзвенная нога: колени параллельны, оба смотрят прямо вперёд
func _bend_leg(skeleton: Skeleton3D, side: String, foot_pose: Transform3D) -> void:
	var thigh := skeleton.find_bone("thigh_stretch." + side)
	var shin := skeleton.find_bone("leg_stretch." + side)
	var foot := skeleton.find_bone("foot." + side)
	var hip := skeleton.get_bone_global_pose(thigh).origin
	var knee := skeleton.get_bone_global_pose(shin).origin
	var upper := hip.distance_to(knee)
	var lower := knee.distance_to(skeleton.get_bone_global_pose(foot).origin)

	var to_foot := foot_pose.origin - hip
	var reach := clampf(to_foot.length(), absf(upper - lower) + 0.01, upper + lower - 0.001)
	var axis := to_foot.normalized()
	var forward := Vector3.BACK
	var pole := (forward - axis * forward.dot(axis)).normalized()
	var along := (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var out := sqrt(maxf(upper * upper - along * along, 0.0))
	var new_knee := hip + axis * along + pole * out

	aim(skeleton, thigh, shin, new_knee)
	aim(skeleton, shin, foot, foot_pose.origin)
	var pose := skeleton.get_bone_global_pose(foot)
	pose.basis = foot_pose.basis
	skeleton.set_bone_global_pose(foot, pose)


# Кисти держатся перед животом, на ходу слегка качаются навстречу ногам
func _bend_arm(skeleton: Skeleton3D, side: String, outward: float, step: float, weight: float) -> void:
	var arm := skeleton.find_bone("arm_stretch." + side)
	var elbow := skeleton.find_bone("forearm_stretch." + side)
	var hand := skeleton.find_bone("hand." + side)
	var mirror := Vector3(outward, 1.0, 1.0)
	var swing := Vector3(0.0, 0.0, step * arm_swing)
	turn(skeleton, arm, elbow, (upper_arm * mirror + swing).normalized(), weight)
	turn(skeleton, elbow, hand, (forearm * mirror + swing).normalized(), weight)


static func turn(skeleton: Skeleton3D, bone: int, child: int, direction: Vector3, weight: float) -> void:
	var from := skeleton.get_bone_global_pose(bone).origin
	var current := (skeleton.get_bone_global_pose(child).origin - from).normalized()
	aim(skeleton, bone, child, from + current.slerp(direction, weight))


static func aim(skeleton: Skeleton3D, bone: int, child: int, target: Vector3) -> void:
	var pose := skeleton.get_bone_global_pose(bone)
	var from := (skeleton.get_bone_global_pose(child).origin - pose.origin).normalized()
	var to := (target - pose.origin).normalized()
	pose.basis = Basis(Quaternion(from, to)) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)
