extends SkeletonModifier3D

## Правая рука бросает клубок: замах за плечо и выпрямленная рука вперёд. Поверх любой анимации.

const BACK := Vector3(-0.5, 0.75, -0.45) ## У скелета правая сторона — минус X
const FORWARD := Vector3(-0.12, 0.25, 1.0)
const THROW_AT := 0.3 ## Доля броска, когда рука уже впереди

var _part := 1.0
var _fist := Vector3.ZERO
var _time := 0.35


func throw(time: float) -> void:
	_time = time
	_part = 0.0
	active = true


## Середина кулака. Позы поверх анимации живут только внутри обновления скелета, поэтому место запоминаем там
func hand() -> Vector3:
	return get_skeleton().global_transform * _fist


func remember() -> void:
	var skeleton := get_skeleton()
	if not skeleton:
		return
	var knuckles := skeleton.get_bone_global_pose(skeleton.find_bone("middle1.r")).origin
	_fist = knuckles.lerp(skeleton.get_bone_global_pose(skeleton.find_bone("middle3.r")).origin, 0.4)


func _physics_process(delta: float) -> void:
	_part = minf(_part + delta / _time, 1.0)
	active = _part < 1.0


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if not skeleton:
		return
	var weight := smoothstep(0.0, 0.12, _part) * (1.0 - smoothstep(0.65, 1.0, _part))
	var aim := BACK.normalized().slerp(FORWARD.normalized(), smoothstep(0.05, THROW_AT, _part))
	var elbow := skeleton.find_bone("forearm_stretch.r")
	CrouchPose.turn(skeleton, skeleton.find_bone("arm_stretch.r"), elbow, aim, weight)
	CrouchPose.turn(skeleton, elbow, skeleton.find_bone("hand.r"), aim, weight)
