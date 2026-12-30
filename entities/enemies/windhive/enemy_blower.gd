extends "res://entities/enemies/windhive/enemy_windhive_flyer.gd"

## Надувала: глупая птица. Вдыхает — тянет героя к себе, выдыхает — сдувает с площадки, а саму
## отбрасывает назад, и она висит сдутая. Удар на вдохе лопает её, как шарик.
## Числа атаки — на узлах StateMachine/Attack, Deflated и Popped.

const SOUND := "res://assets/audio/sfx/enemies/blower_%s.wav"
const WIND_WALLS := 8 | 16 | 64 | 256 ## За этим не дует: земля, ящики, стены, препятствия
const BEAK := Vector3(0.0, 0.92, 0.7)

@onready var wind: Node3D = $Wind


func _ready() -> void:
	set_wind(0.0)
	await super()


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
	if gap.length() > length or gap.length() > 1.0 and rad_to_deg(aim.angle_to(gap)) > half_angle:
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
	super(amount, knockback_force, is_heavy_attack)


func pop(push: Vector3) -> void:
	_cry_for_help()
	$HitFlash.flash()
	sfx_heavy_hit.play_random()
	VfxPool.spawn_effect(7, global_position + Vector3.UP * 0.8)
	GameEvents.camera_shake_requested.emit(0.45, 0.2)
	state_machine.states["popped"].direction = flat(push)
	state_machine.change_state("popped")
