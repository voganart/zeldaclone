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
	super(delta)

func _on_velocity_computed(safe_velocity: Vector3) -> void:
	_wish = Vector3(safe_velocity.x, 0.0, safe_velocity.z)

func leap(push: Vector3, time: float) -> void:
	_lunge = push
	_lunge_time = time
	velocity.y = leap_up
	sfx_hop.play_random()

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
