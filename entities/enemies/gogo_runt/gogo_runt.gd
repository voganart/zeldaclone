extends Enemy

## Гоголаец-кусака: ходит прыжками. Навигация задаёт среднюю скорость,
## а тело движется только в полёте — фаза прыжка общая для скорости и анимации.

@export_group("Hop")
@export var hop_time_slow: float = 0.62 ## Длительность прыжка на медленном шаге
@export var hop_time_fast: float = 0.46 ## ...и на бегу
@export var hop_acceleration: float = 70.0
@export var leap_up: float = 3.2 ## Подскок в броске, м/с
@export var dust_min_speed: float = 3.0 ## Медленные прыжки не пылят

@export_group("Death ball")
@export var ball_radius: float = 0.45
@export var ball_kick_speed: float = 6.0 ## Скорость, с которой тушка улетает от последнего удара
@export var ball_kick_up: float = 3.0
@export var ball_bounce: float = 0.6
@export var ball_max_time: float = 4.0 ## Дольше этого мяч не катается

@export_group("Gust") # Рывок героя II катит мелочь за собой
@export var roll_speed: float = 14.0
@export var roll_max_time: float = 0.8
@export var lie_time: float = 1.7 ## Лежит вверх тормашками: успеть подпрыгнуть и ударить сверху

# Фазы из gen_gogo_runt.py: hop(), 24 кадра, полёт 5-17
const HOP_TAKEOFF := 5.0 / 24.0
const HOP_LAND := 17.0 / 24.0
const HOP_ANIM_LENGTH := 0.8
const MIN_SPEED := 0.15
const DUST_VFX := 8
const DUST_DISTANCE_SQ := 14.0 * 14.0
# Окружение, ящики, стены, деревья, препятствия
const BALL_MASK := 8 | 16 | 64 | 128 | 256
const BALL_REST_SPEED := 0.6
const BALL_REST_TIME := 0.35
const BALL_BUMP_SPEED := 2.5

const ROLL_STAND_UP := 0.25
const ROLL_FLOOR_MASK := 8 | 16 | 64

const CROWD_HOP_GAP := 80 # мс: стая не булькает хором

static var _last_hop := 0

@onready var sfx_hop: RandomAudioPlayer3D = $SoundBank/SfxHop

var _wish := Vector3.ZERO
var _hopping := false
var _phase := 0.0
var _mix := 0.0
var _lunge := Vector3.ZERO
var _lunge_time := 0.0
var _ball: RigidBody3D
var _ball_visual: Node3D
var _ball_speed := 0.0
var _squash: Tween
var _roll_left := 0.0
var _lie_left := 0.0
var _roll_target := Vector3.ZERO
var _roll_axis := Vector3.RIGHT
var _roll_angle := 0.0
@onready var _body_rest: Transform3D = $Monstr.transform

func _init() -> void:
	footprint_kind = 2

func _physics_process(delta: float) -> void:
	# Вдалеке физика почти стоит — без этого слизень скакал бы на месте
	if not is_in_combat() and is_instance_valid(player) \
			and global_position.distance_squared_to(player.global_position) > physics_lod_distance_sq:
		_hopping = false
		_blend_hop(delta)
	else:
		_update_hop(delta)
	_update_roll(delta)
	super(delta)

func _on_velocity_computed(safe_velocity: Vector3) -> void:
	_wish = Vector3(safe_velocity.x, 0.0, safe_velocity.z)

func leap(push: Vector3, time: float) -> void:
	_lunge = push
	_lunge_time = time
	velocity.y = leap_up
	sfx_hop.play_random()

## Ветер рывка: катится к точке и пару мгновений лежит. Пока герой летит, точку обновляют каждый кадр
func roll_to(target: Vector3) -> void:
	if is_dead() or pending_death:
		return
	if _lie_left <= 0.0:
		if state_machine.current_state.name == &"Attack":
			AIDirector.return_attack_token(self)
			state_machine.change_state(GameConstants.STATE_CHASE)
		elif is_unaware():
			state_machine.change_state(GameConstants.STATE_CHASE)
		_roll_angle = 0.0
		_hit_chain = 0
		_break_time = -1.0
		_take_off()
	_roll_target = target
	_roll_left = roll_max_time
	_lie_left = lie_time
	hurt_lock_timer = maxf(hurt_lock_timer, roll_max_time + lie_time)
	_set_ai_locked(true)

func _update_roll(delta: float) -> void:
	if _lie_left <= 0.0 or _ball:
		return
	if _roll_left > 0.0:
		_roll_left -= delta
		var way := _roll_target - global_position
		way.y = 0.0
		var direction := way.normalized()
		if _roll_left <= 0.0 or is_knocked_back or way.length() < 0.2 or not _has_floor_ahead(direction):
			_roll_left = 0.0
			hurt_lock_timer = _lie_left
			if not is_knocked_back:
				velocity = Vector3(0.0, velocity.y, 0.0)
				VfxPool.spawn_effect(DUST_VFX, global_position)
		else:
			var speed := minf(roll_speed, way.length() / delta)
			velocity.x = direction.x * speed
			velocity.z = direction.z * speed
			_roll_axis = (global_basis.inverse() * Vector3.UP.cross(direction)).normalized()
			_roll_angle += speed * delta / ball_radius
	else:
		_lie_left -= delta
		if _lie_left <= 0.0:
			$Monstr.transform = _body_rest
			return
		# Лежит вверх тормашками и качается, под конец перекатывается на ноги
		var standing := _lie_left < ROLL_STAND_UP
		var rest := roundf(_roll_angle / TAU) * TAU if standing else floorf(_roll_angle / TAU) * TAU + PI
		_roll_angle = lerpf(_roll_angle, rest, 1.0 - exp(-14.0 * delta))
	var sway := sin(_lie_left * 11.0) * 0.16 if _roll_left <= 0.0 and _lie_left > ROLL_STAND_UP else 0.0
	var center := Vector3.UP * ball_radius
	var turn := Basis(_roll_axis, _roll_angle + sway)
	$Monstr.transform = Transform3D(turn, center - turn * center) * _body_rest

# С острова ветер не сдувает: на краю мелочь останавливается
func _has_floor_ahead(direction: Vector3) -> bool:
	var from := global_position + direction * 0.7 + Vector3.UP * 0.5
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 1.8, ROLL_FLOOR_MASK)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _update_hop(delta: float) -> void:
	if is_knocked_back or hurt_lock_timer > 0.0:
		_hopping = false
		_lunge_time = 0.0
		_blend_hop(delta)
		return

	var speed := _wish.length()
	var planar := Vector3.ZERO
	if _lunge_time > 0.0:
		_lunge_time -= delta
		_hopping = false
		planar = _lunge if _lunge_time > 0.0 else _lunge * 0.2
		velocity.x = planar.x
		velocity.z = planar.z
	elif _hopping or (speed > MIN_SPEED and is_on_floor()):
		if not _hopping:
			_hopping = true
			_phase = 0.0
		var pace := clampf(inverse_lerp(1.0, run_speed, speed), 0.0, 1.0)
		var was_airborne := _phase < HOP_LAND
		var was_grounded := _phase < HOP_TAKEOFF
		_phase += delta / lerpf(hop_time_slow, hop_time_fast, pace)
		if was_grounded and _phase >= HOP_TAKEOFF:
			_take_off()
		if was_airborne and _phase >= HOP_LAND:
			_land(speed)
		if _phase >= 1.0:
			_hopping = speed > MIN_SPEED
			_phase = _phase - 1.0 if _hopping else 0.0
		if _hopping and _phase >= HOP_TAKEOFF and _phase < HOP_LAND:
			planar = _wish / (HOP_LAND - HOP_TAKEOFF)
	velocity.x = move_toward(velocity.x, planar.x, hop_acceleration * delta)
	velocity.z = move_toward(velocity.z, planar.z, hop_acceleration * delta)
	_blend_hop(delta)

func _blend_hop(delta: float) -> void:
	_mix = move_toward(_mix, 1.0 if _hopping else 0.0, delta * 12.0)
	anim_tree.set("parameters/HopMix/blend_amount", _mix)
	if _hopping:
		var gait := clampf(inverse_lerp(walk_speed * 0.7, run_speed, _wish.length()), 0.0, 1.0)
		anim_tree.set("parameters/HopGait/blend_amount", gait)
		anim_tree.set("parameters/HopSeek/seek_request", _phase * HOP_ANIM_LENGTH)

func _take_off() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_hop >= CROWD_HOP_GAP:
		_last_hop = now
		sfx_hop.play_random()

func _land(speed: float) -> void:
	Footprints.stamp(self, footprint_kind)
	if speed < dust_min_speed or not is_instance_valid(player):
		return
	if global_position.distance_squared_to(player.global_position) < DUST_DISTANCE_SQ:
		VfxPool.spawn_effect(DUST_VFX, global_position)

# Прыжок ведёт _update_hop: шаги и стрейфы двуногих здесь не нужны
func update_movement_animation(_delta: float, _is_turning_in_place: bool = false) -> void:
	pass

# Костей почти нет, поэтому вместо рэгдолла тушка становится мячом
func activate_ragdoll(force_vector: Vector3) -> void:
	$CollisionShape3D.set_deferred("disabled", true)
	nav_agent.velocity = Vector3.ZERO
	anim_tree.active = false

	var shape := SphereShape3D.new()
	shape.radius = ball_radius
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var surface := PhysicsMaterial.new()
	surface.bounce = ball_bounce
	surface.friction = 0.6

	_ball = RigidBody3D.new()
	_ball.name = "DeathBall"
	_ball.collision_layer = 0
	_ball.collision_mask = BALL_MASK
	_ball.physics_material_override = surface
	_ball.linear_damp = 0.9
	_ball.angular_damp = 3.0
	_ball.gravity_scale = 1.6
	_ball.continuous_cd = true
	_ball.contact_monitor = true
	_ball.max_contacts_reported = 2
	_ball.add_child(collision)
	add_child(_ball)
	_ball.global_position = global_position + Vector3.UP * ball_radius

	# Сжатие от ударов — на отдельном узле в центре мяча, вращение тушки его не портит
	_ball_visual = Node3D.new()
	_ball.add_child(_ball_visual)
	$Monstr.reparent(_ball_visual)

	var direction := Vector3(force_vector.x, 0.0, force_vector.z).normalized()
	_ball.linear_velocity = direction * ball_kick_speed + Vector3.UP * ball_kick_up
	_ball.angular_velocity = Vector3.UP.cross(direction) * ball_kick_speed / ball_radius * 0.6
	_ball_speed = ball_kick_speed
	_ball.body_entered.connect(_on_ball_bumped)

func corpse_center() -> Vector3:
	return _ball.global_position if _ball else super()

# Ждём, пока мяч докатится: чем сильнее удар, тем дольше он живёт
func wait_ragdoll_settle() -> void:
	var elapsed := 0.0
	var rest := 0.0
	while elapsed < ball_max_time and rest < BALL_REST_TIME:
		await get_tree().physics_frame
		if not is_inside_tree():
			return
		var delta := get_physics_process_delta_time()
		_ball_speed = _ball.linear_velocity.length()
		elapsed += delta
		rest = rest + delta if _ball_speed < BALL_REST_SPEED else 0.0

func _on_ball_bumped(_body: Node) -> void:
	# _ball_speed — скорость до столкновения, с прошлого кадра
	if _ball_speed < BALL_BUMP_SPEED:
		return
	var power := clampf(_ball_speed / ball_kick_speed, 0.2, 1.0)
	if _squash:
		_squash.kill()
	_squash = create_tween()
	_squash.tween_property(_ball_visual, "scale", Vector3.ONE * (1.0 - 0.28 * power), 0.05)
	_squash.tween_property(_ball_visual, "scale", Vector3.ONE, 0.35)\
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	sfx_flesh_hit.global_position = _ball.global_position
	sfx_flesh_hit.play_random()
	if power > 0.4:
		VfxPool.spawn_effect(DUST_VFX, _ball.global_position + Vector3.DOWN * ball_radius)

func _on_visible_on_screen_notifier_3d_screen_entered() -> void:
	anim_tree.active = true
