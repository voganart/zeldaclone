extends SkeletonModifier3D

## Поза планирования поверх прыжка: корпус вперёд, руки в стороны держат края плаща, ноги назад.
## Здесь же раскрывается сам плащ.

@export var player: Player
@export var cape: Node3D
@export var blend_time := 0.16
@export_range(0.0, 60.0) var lean_degrees := 26.0 ## Наклон всего тела вперёд
@export var arm := Vector3(0.90, 0.40, -0.10) ## Куда смотрит рука: в сторону, вверх, вперёд
@export var thigh := Vector3(0.10, -0.86, -0.50)
@export var shin := Vector3(0.04, -0.66, -0.75)

var _weight := 0.0


func _process(delta: float) -> void:
	_weight = move_toward(_weight, 1.0 if player.glide_ability.is_gliding else 0.0, delta / blend_time)
	active = _weight > 0.0
	cape.spread = _weight


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if not skeleton:
		return
	var weight := smoothstep(0.0, 1.0, _weight)
	var lean := deg_to_rad(lean_degrees) * weight
	CrouchPose.tilt(skeleton, "root.x", lean)
	CrouchPose.tilt(skeleton, "neck.x", -lean * 0.8)
	var sway := sin(Time.get_ticks_msec() * 0.006) * 0.06
	for side: String in ["l", "r"]:
		var mirror := Vector3(1.0 if side == "l" else -1.0, 1.0, 1.0)
		_turn(skeleton, "arm_stretch." + side, "forearm_stretch." + side, arm * mirror, weight)
		_turn(skeleton, "forearm_stretch." + side, "hand." + side, (arm + Vector3(0.0, 0.05, 0.0)) * mirror, weight)
		var swing := Vector3(0.0, 0.0, sway * mirror.x)
		_turn(skeleton, "thigh_stretch." + side, "leg_stretch." + side, thigh * mirror + swing, weight)
		_turn(skeleton, "leg_stretch." + side, "foot." + side, shin * mirror + swing, weight)


static func _turn(skeleton: Skeleton3D, bone: String, child: String, direction: Vector3, weight: float) -> void:
	CrouchPose.turn(skeleton, skeleton.find_bone(bone), skeleton.find_bone(child), direction.normalized(), weight)
