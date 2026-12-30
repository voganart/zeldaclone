extends Node3D

## Зеркальный лотос на поворотном круге. Герой упирается в ручку и толкает её бегом: круг тяжёлый,
## разгоняется не сразу и докатывается сам. Скорость считаем вручную, а не шарниром: ручка никогда
## не толкает героя, а упирается в него, поэтому прижать его к стене или вдавить в неё нельзя.
## Правильный угол даёт LotusPuzzle. Ловушка у этого угла работает, только пока на зеркало падает луч.

signal turned
signal latched

const SOUND_ROLL := preload("res://assets/audio/sfx/water/stone_rattle.wav")
const SOUND_LATCH := preload("res://assets/audio/metalLatch.ogg")
const SOUND_CHIME := preload("res://assets/audio/sfx/ui/ui_start.wav")
const SOUND_STOP := preload("res://assets/audio/sfx/combat/punch_hit_prop_01.wav")
const HERO_RADIUS := 0.5
const HANDLE_HALF := 0.075
const KNOB_HALF := 0.19
const KNOB_FROM := 1.47
const REACH := Vector2(0.35, 1.95) ## Где вдоль ручки можно упереться

@export_group("Вес")
@export var push_accel := 3.4 ## Разгон от толчка на расстоянии 1 м от оси, рад/с²
@export var dry_friction := 0.9 ## Трение, которое останавливает круг
@export var drag := 0.35 ## Чем быстрее, тем сильнее тормозит
@export var max_speed := 3.4
@export var roll_speed := 7.0 ## Перекат в ручку толкает как бег с такой скоростью
@export_group("Доводка")
@export var catch_degrees := 11.0
@export var catch_pull := 16.0
@export var catch_drag := 7.0
@export var hold_time := 0.35 ## Столько надо давить, чтобы сорвать защёлку

@export_group("Загадка")
@export var start_offset := 20.0 ## На сколько градусов зеркало сбито в начале

var angle := 0.0
var speed := 0.0
var target_angle := 0.0
var lit := false: set = _set_lit
var is_latched := false

var _hold := 0.0
var _free := false ## Только что сорвали: пока не выйдет из зоны, не ловим
var _player: Player
var _tween: Tween

@onready var _turn: AnimatableBody3D = $Turn
@onready var _mesh: MeshInstance3D = $Turn/Mesh
@onready var _disc: MeshInstance3D = $Turn/Disc
@onready var _flash: OmniLight3D = $Flash
@onready var _roll: AudioStreamPlayer3D = $Roll


func _ready() -> void:
	_disc.material_override = _disc.material_override.duplicate()
	_roll.stream = SOUND_ROLL
	lit = false


func place(new_angle: float) -> void:
	angle = wrapf(new_angle, -PI, PI)
	is_latched = false
	_free = false
	speed = 0.0
	_turn.rotation.y = angle
	_turn.reset_physics_interpolation()


## Куда смотрит зеркало
func facing() -> Vector3:
	return (global_basis * Vector3(sin(angle), 0.0, cos(angle))).normalized()


func eye() -> Vector3:
	return global_position + Vector3.UP * 1.35


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player
		return
	var before := angle
	var push := _hero_push()
	if is_latched:
		_hold = _hold + delta if push != 0.0 else 0.0
		if _hold < hold_time:
			_update_roll_sound()
			return
		is_latched = false
		_free = true
	speed += push * delta
	speed -= speed * drag * delta
	if push == 0.0 and absf(speed) < 0.3: # Сорвал и передумал: зеркало вернётся само
		_free = false
	if not _catch(delta) or absf(speed) > 0.5: # На медленном ходу в ловушке трения нет: иначе зеркало встанет, чуть не доехав
		speed = move_toward(speed, 0.0, dry_friction * delta)
	speed = clampf(speed, -max_speed, max_speed)
	_stop_at_hero(delta)
	if speed != 0.0:
		angle = wrapf(angle + speed * delta, -PI, PI)
		_turn.rotation.y = angle
	_update_roll_sound()
	if angle != before:
		turned.emit()


# Место героя относительно ручки: x — вдоль неё от оси, y — вбок
func _hero_at_handle() -> Vector2:
	var offset := _turn.global_basis.inverse() * (_player.global_position - global_position)
	return Vector2(-offset.z, offset.x) if offset.y > -0.6 and offset.y < 0.8 else Vector2(-1.0, 0.0)


func _gap(at: Vector2) -> float:
	return absf(at.y) - HERO_RADIUS - (KNOB_HALF if at.x > KNOB_FROM else HANDLE_HALF)


# Герой упёрся и давит: чем быстрее бежит относительно ручки и чем дальше от оси, тем сильнее
func _hero_push() -> float:
	var at := _hero_at_handle()
	if at.x < REACH.x or at.x > REACH.y or _gap(at) > 0.14 or not _player.is_on_floor():
		return 0.0
	var side := signf(at.y)
	var wish := _player.get_movement_vector()
	var pace := _player.run_speed if _player.is_running or _player.is_trying_to_run or _player.is_auto_running else _player.base_speed
	if _player.is_rolling:
		pace = roll_speed
	var toward := Vector3(wish.x, 0.0, wish.y).dot(_turn.global_basis.x.normalized() * -side) * pace
	var lead := toward - speed * side * at.x
	return side * push_accel * at.x * clampf(lead / 1.5, 0.0, 1.0) if toward > 0.3 else 0.0


# Ручка докатилась до героя: он тяжелее, круг встаёт
func _stop_at_hero(delta: float) -> void:
	var at := _hero_at_handle()
	if at.x < 0.0 or at.x > REACH.y or signf(at.y) == signf(speed) or speed == 0.0:
		return
	if _gap(at) > absf(speed) * at.x * delta + 0.03:
		return
	if absf(speed) > 0.8:
		AudioManager.play_sfx_3d(SOUND_STOP, _player.global_position, true, -8.0)
	speed *= -0.12


## Зеркало у верного угла: тянем и гасим. true — ловушка держит
func _catch(delta: float) -> bool:
	var error := wrapf(target_angle - angle, -PI, PI)
	var zone := deg_to_rad(catch_degrees)
	if absf(error) > zone:
		_free = false
	if not lit or _free or absf(error) > zone:
		return false
	speed += error * catch_pull * delta
	speed -= speed * minf(catch_drag * delta, 1.0)
	if absf(error) < 0.03 and absf(speed) < 0.75:
		_latch()
	return true


func _latch() -> void:
	speed = 0.0
	angle = target_angle
	_turn.rotation.y = angle
	is_latched = true
	_hold = 0.0
	AudioManager.play_sfx_3d(SOUND_LATCH, global_position, false)
	AudioManager.play_sfx_3d(SOUND_CHIME, global_position, false, -6.0)
	VfxPool.spawn_effect(7, eye())
	if _tween:
		_tween.kill()
	_flash.light_energy = 5.0
	_mesh.scale = Vector3(1.1, 0.92, 1.1)
	_tween = create_tween().set_parallel()
	_tween.tween_property(_flash, "light_energy", 0.0, 0.7)
	_tween.tween_property(_mesh, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	latched.emit()
	turned.emit()


func _set_lit(value: bool) -> void:
	lit = value
	if _disc:
		_disc.material_override.emission_energy_multiplier = 1.0 if lit else 0.12


func _update_roll_sound() -> void:
	var pace := absf(speed)
	if pace < 0.12:
		_roll.stop()
		return
	_roll.volume_db = lerpf(-22.0, -7.0, clampf(pace / 2.5, 0.0, 1.0))
	_roll.pitch_scale = lerpf(0.55, 0.95, clampf(pace / max_speed, 0.0, 1.0))
	if not _roll.playing:
		_roll.play()
