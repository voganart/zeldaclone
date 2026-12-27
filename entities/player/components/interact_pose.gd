extends SkeletonModifier3D

## Руки возятся с предметом перед грудью. Работает поверх любой позы, в том числе приседа.

@export var player: Player
@export var blend_time := 0.18
@export var speed := 7.5 ## Скорость движения рук, рад/с
@export_range(0.0, 40.0) var lean_degrees := 14.0 ## Наклон к предмету, когда Тико стоит
@export var upper_arm := Vector3(0.3, -0.62, 0.72) ## Куда смотрит плечо: в сторону, вверх, вперёд
@export var forearm := Vector3(-0.3, 0.12, 0.95)
@export var reach := Vector3(0.22, 0.34, 0.2) ## Размах кистей

var _weight := 0.0
var _time := 0.0


func _process(delta: float) -> void:
	_weight = move_toward(_weight, 1.0 if player.interaction_cast.is_active else 0.0, delta / blend_time)
	active = _weight > 0.0
	_time = _time + delta if active else 0.0


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if not skeleton:
		return
	var weight := smoothstep(0.0, 1.0, _weight)
	if not player.is_crouching:
		CrouchPose.tilt(skeleton, "spine_01.x", deg_to_rad(lean_degrees) * weight)
	CrouchPose.tilt(skeleton, "head.x", deg_to_rad(8.0) * weight)
	_work(skeleton, "l", 1.0, _time * speed, weight)
	_work(skeleton, "r", -1.0, _time * speed + PI * 0.8, weight)


# Кисти ходят по небольшим кругам вразнобой: одна тянет, другая придерживает
func _work(skeleton: Skeleton3D, side: String, outward: float, phase: float, weight: float) -> void:
	var arm := skeleton.find_bone("arm_stretch." + side)
	var elbow := skeleton.find_bone("forearm_stretch." + side)
	var hand := skeleton.find_bone("hand." + side)
	var mirror := Vector3(outward, 1.0, 1.0)
	var sway := Vector3(cos(phase) * reach.x, sin(phase) * reach.y, cos(phase * 0.5) * reach.z)
	CrouchPose.turn(skeleton, arm, elbow, (upper_arm * mirror + sway * 0.35).normalized(), weight)
	CrouchPose.turn(skeleton, elbow, hand, (forearm * mirror + sway).normalized(), weight)
