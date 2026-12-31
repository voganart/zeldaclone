extends "res://entities/enemies/windhive/enemy_windhive_flyer.gd"

## Надувала: глупая птица. Вдыхает — тянет героя к себе, выдыхает — сдувает с площадки, а саму
## отбрасывает назад, и она висит сдутая. Удар на вдохе лопает её, как шарик.
## Взяли в прицел и подходят — бросает дуть и удирает.
## Числа атаки — на узлах StateMachine/Attack, Retreat, Deflated и Popped.

@export_group("Fear")
@export var fear_time: float = 0.2 ## Столько герой подходит с прицелом на ней, прежде чем она бросится бежать, с
@export_range(0.0, 1.0) var knockback_factor: float = 0.4 ## Доля отбрасывания от ударов героя
@export var scary_distance: float = 2.4 ## Герой с прицелом на ней ближе этого пугает, даже если стоит, м

const SOUND := "res://assets/audio/sfx/enemies/blower_%s.wav"
const WIND_WALLS := 8 | 16 | 64 | 256 ## За этим не дует: земля, ящики, стены, препятствия
const CLOSE := 1.8
const STAYS: Array[String] = ["combatstance", "attack", "retreat", "deflated"] ## В бою висит над площадкой: до неё должно быть можно дойти
const EDGE := 0.5
const BEAK := Vector3(0.0, 0.92, 0.7)

@onready var wind: Node3D = $Wind
@onready var _retreat: State = $StateMachine/Retreat

var _fear := 0.0
var _floor_spot := Vector3.INF ## Где под ней в последний раз была площадка


func _ready() -> void:
	set_wind(0.0)
	await super()


func _physics_process(delta: float) -> void:
	if state_name() in STAYS:
		_keep_over_floor()
	super(delta)
	if is_knocked_back or hurt_lock_timer > 0.0 or pending_death or not _may_flee():
		_fear = 0.0
		return
	_fear = _fear + delta if _is_hero_coming() else 0.0
	if _fear >= fear_time:
		_fear = 0.0
		state_machine.change_state("retreat")


func _keep_over_floor() -> void:
	if has_floor(global_position):
		_floor_spot = global_position
		var step := flat(velocity)
		if step.length() > 0.1 and not has_floor(global_position + step.normalized() * EDGE):
			velocity -= step
	elif _floor_spot != Vector3.INF:
		var back := flat(_floor_spot - global_position).normalized() * 3.0
		velocity = Vector3(back.x, velocity.y, back.z)


## Удар героя наметился бы на неё: тот же мягкий прицел, что и у него самого
func is_aimed_at() -> bool:
	return is_instance_valid(player) and global_position.distance_to(player.global_position) <= player.soft_lock_range \
			and player._find_soft_lock_target() == self


func _may_flee() -> bool:
	var state := state_name()
	return _retreat.is_rested() and (state in ["chase", "combatstance"] or state == "attack" and state_machine.current_state.is_inhaling())


# Скорость, а не сдвиг: её собственная тяга в скорость героя не попадает
func _is_hero_coming() -> bool:
	if not is_aimed_at():
		return false
	var gap := flat(global_position - player.global_position)
	if player.is_attacking or state_name() != "attack" and gap.length() < scary_distance: # На вдохе сама его притянула
		return true
	return flat(player.velocity).dot(gap.normalized()) > 1.0


func has_floor(place: Vector3) -> bool:
	return ground_below(place, 4.0) != Vector3.INF


func beak_position() -> Vector3:
	return to_global(BEAK)


func play_sound(sound: String, volume_db: float = 0.0) -> void:
	play_optional(SOUND % sound, volume_db)


## Полосы воздуха: power 0–1, flow 1 — от клюва, −1 — к клюву
func set_wind(power: float, aim: Vector3 = Vector3.FORWARD, flow: float = 1.0, length: float = 1.0, half_angle: float = 20.0) -> void:
	wind.visible = power > 0.01
	if not wind.visible:
		return
	var side := Vector3.UP.cross(aim).normalized()
	var width := tan(deg_to_rad(half_angle)) * length
	wind.global_transform = Transform3D(Basis(side * width, aim * length, side.cross(aim) * width), beak_position())
	for cone: MeshInstance3D in wind.get_children():
		cone.set_instance_shader_parameter(&"power", power)
		cone.set_instance_shader_parameter(&"flow", flow)


## Герой в конусе ветра и ничем не прикрыт
func wind_reaches(aim: Vector3, length: float, half_angle: float) -> bool:
	if not is_instance_valid(player):
		return false
	var beak := beak_position()
	var chest := player.global_position + Vector3.UP * 0.7
	var gap := chest - beak
	# Вплотную герой оказывается под клювом, и угол там уже ничего не значит
	var beside := flat(player.global_position - global_position)
	var close := beside.length() < CLOSE and beside.dot(aim) > 0.0
	if gap.length() > length or not close and gap.length() > 1.0 and rad_to_deg(aim.angle_to(gap)) > half_angle:
		return false
	return ray(beak, chest, WIND_WALLS).is_empty()


# Двигаем самого героя, а не его скорость: на земле её каждый такт заново ставит анимация шага
func push_hero(push: Vector3, delta: float) -> void:
	if player.is_respawning or player.is_in_water or player.in_cutscene or player.debug_flight_active \
			or player.ground_slam_ability.is_slamming:
		return
	var hit: KinematicCollision3D = player.move_and_collide(push * delta)
	if hit:
		player.move_and_collide(hit.get_remainder().slide(hit.get_normal()))


## Отдача уносит назад, но не за край площадки: сдутую должно быть можно догнать
func recoil(back: Vector3, speed: float) -> Vector3:
	if ground_below(global_position + back * 1.2, 4.0) != Vector3.INF:
		return back * speed
	if ground_below(global_position, 4.0) != Vector3.INF or not is_instance_valid(player):
		return Vector3.ZERO
	return flat(player.global_position - global_position).normalized() * 2.5


func take_damage(amount: float, knockback_force: Vector3, is_heavy_attack: bool = false) -> void:
	if is_dead() or state_name() == "popped":
		return
	if state_name() == "attack" and state_machine.current_state.is_inhaling():
		pop(knockback_force)
		return
	super(amount, knockback_force * knockback_factor, is_heavy_attack)


func pop(push: Vector3) -> void:
	_cry_for_help()
	$HitFlash.flash()
	sfx_heavy_hit.play_random()
	VfxPool.spawn_effect(7, global_position + Vector3.UP * 0.8)
	GameEvents.camera_shake_requested.emit(0.45, 0.2)
	state_machine.states["popped"].direction = flat(push)
	state_machine.change_state("popped")
