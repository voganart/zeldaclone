extends SkeletonModifier3D

## Живой поворот Стража поверх анимации: стопы стоят на земле, пока корпус вращается,
## и переступают по очереди; таз кренится в поворот, грудь и голова идут к цели раньше ног.

signal foot_landed(point: Vector3)

@export var step_error: float = 0.2 ## Насколько стопа отстаёт от корпуса до шага, м
@export var step_time: float = 0.3 ## Шаг на медленном повороте, с
@export var step_time_fast: float = 0.17 ## Шаг на полной скорости поворота, с
@export var step_lift: float = 0.2
@export var lean_degrees: float = 8.0
@export var look_degrees: float = 26.0 ## Насколько плечи и голова опережают таз
@export var walk_speed: float = 0.35 ## Быстрее этого ноги ведёт анимация шага

class Leg:
	var thigh: int
	var shin: int
	var foot: int
	var side: float
	var planted: Vector3
	var yaw: float
	var from: Vector3
	var from_yaw: float
	var step: float = 1.0 # 1 - стоит

var active_look: float = 1.0 ## 0 — корпус целится ударом, смещать плечи нельзя
var _boss # ancient_guardian.gd
var _legs: Array[Leg] = []
var _root: int
var _spine: int
var _head: int
var _weight: float = 0.0
var _lean: float = 0.0
var _lean_speed: float = 0.0
var _look: float = 0.0
var _look_speed: float = 0.0
var _sway: float = 0.0

func setup(boss: Node3D) -> void:
	_boss = boss
	var skeleton := get_skeleton()
	_root = skeleton.find_bone("root.x")
	_spine = skeleton.find_bone("spine_01.x")
	_head = skeleton.find_bone("head.x")
	for side: String in [".l", ".r"]:
		var leg := Leg.new()
		leg.thigh = skeleton.find_bone("thigh_stretch" + side)
		leg.shin = skeleton.find_bone("leg_stretch" + side)
		leg.foot = skeleton.find_bone("foot" + side)
		leg.side = 1.0 if side == ".l" else -1.0
		_legs.append(leg)

func _process_modification_with_delta(delta: float) -> void:
	if _boss == null or delta <= 0.0:
		return
	var skeleton := get_skeleton()
	var world := skeleton.get_global_transform_interpolated()
	var yaw := world.basis.get_euler().y
	var effort := clampf(absf(_boss.turn_rate) / _boss.turn_speed_max(), 0.0, 1.0)

	var stands: bool = not _boss.is_dead() and Vector2(_boss.velocity.x, _boss.velocity.z).length() < walk_speed
	_weight = move_toward(_weight, 1.0 if stands else 0.0, delta * 6.0)

	var homes: Array[Transform3D] = []
	for leg in _legs:
		homes.append(skeleton.get_bone_global_pose(leg.foot))
	var lift := _update_steps(delta, homes, world, yaw, lerpf(step_time, step_time_fast, effort))
	_update_body(delta, skeleton, effort, lift)
	if _weight <= 0.0:
		return
	for i in _legs.size():
		var leg := _legs[i]
		var home := homes[i]
		var spot := world.affine_inverse() * leg.planted
		spot.y = home.origin.y + sin(PI * leg.step) * step_lift
		var turned := angle_difference(yaw, leg.yaw) * _weight
		_solve_leg(skeleton, leg, Transform3D(Basis(Vector3.UP, turned) * home.basis, home.origin.lerp(spot, _weight)))

# Возвращает, какая нога в воздухе: -1 правая, 1 левая, 0 обе стоят
func _update_steps(delta: float, homes: Array[Transform3D], world: Transform3D, yaw: float, duration: float) -> float:
	var lagging: Leg = null
	var worst := step_error
	var lift := 0.0
	# Ставим ногу с опережением: пока она летит, корпус довернётся
	var lead: float = _boss.turn_rate * duration * 0.6
	for i in _legs.size():
		var leg := _legs[i]
		var home := world * homes[i].origin
		if _weight <= 0.0:
			leg.planted = home
			leg.yaw = yaw
			leg.step = 1.0
			continue
		if leg.step < 1.0:
			leg.step = minf(leg.step + delta / duration, 1.0)
			var goal := world.origin + (home - world.origin).rotated(Vector3.UP, lead)
			var k := smoothstep(0.0, 1.0, leg.step)
			leg.planted = leg.from.lerp(goal, k)
			leg.yaw = lerp_angle(leg.from_yaw, yaw + lead, k)
			lift = leg.side * sin(PI * leg.step)
			if leg.step >= 1.0:
				foot_landed.emit(leg.planted)
			continue
		var gap := home - leg.planted
		gap.y = 0.0
		var error := gap.length() + absf(angle_difference(yaw, leg.yaw)) * 0.35
		if error > worst:
			worst = error
			lagging = leg
	if lagging and is_zero_approx(lift):
		lagging.step = 0.0
		lagging.from = lagging.planted
		lagging.from_yaw = lagging.yaw
	return lift

func _update_body(delta: float, skeleton: Skeleton3D, effort: float, lift: float) -> void:
	# Пружины: масса догоняет поворот и чуть перелетает на остановке
	var dead: bool = _boss.is_dead()
	var lean_goal: float = 0.0 if dead else signf(_boss.turn_rate) * effort * deg_to_rad(lean_degrees)
	var look_limit := deg_to_rad(look_degrees)
	var look_goal: float = 0.0 if dead else clampf(_boss.look_error * 0.5, -look_limit, look_limit) * active_look
	var step := minf(delta, 0.033)
	_lean_speed += ((lean_goal - _lean) * 90.0 - _lean_speed * 11.0) * step
	_lean += _lean_speed * step
	_look_speed += ((look_goal - _look) * 110.0 - _look_speed * 15.0) * step
	_look += _look_speed * step
	_sway = lerpf(_sway, -lift * 0.07 * _weight, minf(delta * 14.0, 1.0))
	if dead:
		return

	var hips := skeleton.get_bone_global_pose(_root)
	hips.basis = Basis(Vector3.BACK, -_lean + _sway * 0.9) * hips.basis
	hips.origin += Vector3(_sway, -absf(lift) * 0.035 * _weight, 0.0)
	skeleton.set_bone_global_pose(_root, hips)
	_twist(skeleton, _spine, _look * 0.6)
	_twist(skeleton, _head, _look * 0.6)

func _twist(skeleton: Skeleton3D, bone: int, angle: float) -> void:
	var pose := skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(Vector3.UP, angle) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)

# Две кости: бедро и голень тянутся к стопе, колено остаётся в своей плоскости
func _solve_leg(skeleton: Skeleton3D, leg: Leg, foot: Transform3D) -> void:
	var thigh := skeleton.get_bone_global_pose(leg.thigh)
	var shin := skeleton.get_bone_global_pose(leg.shin)
	var ankle := skeleton.get_bone_global_pose(leg.foot).origin
	var upper := thigh.origin.distance_to(shin.origin)
	var lower := shin.origin.distance_to(ankle)
	var to_foot := foot.origin - thigh.origin
	var reach := clampf(to_foot.length(), absf(upper - lower) + 0.01, upper + lower - 0.004)
	var axis := to_foot.normalized()
	var bend := shin.origin - thigh.origin
	bend -= axis * bend.dot(axis)
	bend = bend.normalized() if bend.length() > 0.01 else Vector3.BACK
	var along := (upper * upper + reach * reach - lower * lower) / (2.0 * reach)
	var knee := thigh.origin + axis * along + bend * sqrt(maxf(upper * upper - along * along, 0.0))
	var end := thigh.origin + axis * reach

	var thigh_basis := _aim(shin.origin - thigh.origin, knee - thigh.origin) * thigh.basis
	var shin_basis := _aim(ankle - shin.origin, end - knee) * shin.basis
	skeleton.set_bone_global_pose(leg.thigh, Transform3D(thigh_basis, thigh.origin))
	skeleton.set_bone_global_pose(leg.shin, Transform3D(shin_basis, knee))
	skeleton.set_bone_global_pose(leg.foot, Transform3D(foot.basis, end))

func _aim(from: Vector3, to: Vector3) -> Basis:
	return Basis(Quaternion(from.normalized(), to.normalized()))
