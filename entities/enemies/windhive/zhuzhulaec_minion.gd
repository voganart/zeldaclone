extends CharacterBody3D

## Жужулаец на побегушках у Королевы: кружит, отводится назад и медленно клюёт по прямой.
## Клюют по очереди. Гибели нет: маска слетает, и малыш улетает.

signal gone

enum Mode { COME, CIRCLE, WINDUP, PECK, REST, HURT, UNMASK, LEAVE, FOLLOW }

@export var health := 2.0 ## Удар кулаком снимает 1
@export var damage := 1.0
@export var fly_speed := 3.6 ## Медленнее бега героя: от него можно уйти
@export var circle_radius := 3.4
@export var fly_height := 0.35 ## Низ брюшка над полом героя
@export var peck_every := 3.0 ## Отдых одного жужулайца между клевками
@export var peck_gap := 1.3 ## Не меньше стольких секунд между клевками разных жужулайцев
@export var windup_time := 0.75 ## Замах: отлетает назад и краснеет
@export var peck_length := 2.7 ## Длина броска, м; направление замирает в начале замаха
@export var peck_time := 0.3
@export var peck_radius := 0.75 ## Клюв задевает героя ближе этого

const WINDUP_FRAME := 0.4 # В анимации attack до этой секунды замах
const LOCK_TIME := 0.35 # За столько до броска больше не доворачивается
const WARN := Color(1.0, 0.25, 0.1)
const SND_WINDUP: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/zhuzhulaec_minion/windup_01.wav"), preload("res://assets/audio/sfx/monsters/zhuzhulaec_minion/windup_02.wav")]
const SND_PECK: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/zhuzhulaec_minion/strike_01.wav"), preload("res://assets/audio/sfx/monsters/zhuzhulaec_minion/strike_02.wav")]
const SND_HIT: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/zhuzhulaec/hit_01.wav"), preload("res://assets/audio/sfx/monsters/zhuzhulaec/hit_02.wav"), preload("res://assets/audio/sfx/monsters/zhuzhulaec/hit_03.wav")]
const SND_BYE: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/zhuzhulaec_minion/death_01.wav"), preload("res://assets/audio/sfx/monsters/zhuzhulaec_minion/death_02.wav")]

const DEBRIS := preload("res://entities/enemies/garden/garden_debris.gd")

static var _next_peck := 0 # Общая очередь на клевок, мс

var footprint_kind := -1
var footprint_scale := 1.0
var floor_y := -INF ## Ниже не опускается; Королева ставит пол арены
var follow: Node3D ## Мирный: держится за спиной у Королевы
var follow_offset := Vector3.ZERO

var _state := Mode.COME
var _time := 0.0
var _rest := 0.0
var _side := 1.0
var _phase := randf() * TAU
var _heading := Vector3.FORWARD
var _struck := false

@onready var _player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
@onready var _anim: AnimationPlayer = $Model/AnimationPlayer
@onready var _body: MeshInstance3D = $Model/Zhuzhulaec/Skeleton3D/Body
@onready var _mask: MeshInstance3D = $Model/Zhuzhulaec/Skeleton3D/Mask


func _ready() -> void:
	$Model/Zhuzhulaec/Skeleton3D/Crystal.visible = false # Кристалл — для тех, кто ворует
	_side = 1.0 if randf() < 0.5 else -1.0
	_rest = randf_range(0.8, 2.0)
	_anim.play("fly")
	GameEvents.player_died.connect(leave)


func is_dead() -> bool:
	return _state >= Mode.UNMASK


func _physics_process(delta: float) -> void:
	_time += delta
	_rest -= delta
	match _state:
		Mode.COME, Mode.CIRCLE:
			_circle(delta)
		Mode.WINDUP:
			_windup(delta)
		Mode.PECK:
			_peck(delta)
		Mode.REST:
			_steer(Vector3.ZERO, delta, 8.0)
			if _time > 0.5:
				_go(Mode.CIRCLE, "fly_idle")
		Mode.HURT:
			_steer(Vector3.ZERO, delta, 10.0)
			if _time > 0.45:
				_go(Mode.CIRCLE, "fly_idle")
		Mode.UNMASK:
			_steer(Vector3.ZERO, delta, 6.0)
			if _time > 1.35:
				if follow:
					_go(Mode.FOLLOW, "fly_idle")
				else:
					_go(Mode.LEAVE, "flee")
		Mode.LEAVE:
			var away := _flat(global_position - _player.global_position).normalized() if is_instance_valid(_player) else -global_basis.z
			velocity = velocity.lerp(away * 6.0 + Vector3.UP * 4.5, delta * 3.0)
			_face(away, delta, 8.0)
			if _time > 2.2:
				queue_free()
		Mode.FOLLOW:
			_follow_queen(delta)
	move_and_slide()


func _circle(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	var from_hero := _flat(global_position - _player.global_position)
	var spot := from_hero.normalized().rotated(Vector3.UP, 0.5 * _side) * circle_radius
	var goal := _player.global_position + spot
	goal.y = _flight_y()
	_steer((goal - global_position).limit_length(1.0) * fly_speed, delta, 7.0)
	_face(-from_hero, delta, 7.0)
	if _state == Mode.COME:
		if from_hero.length() < circle_radius + 1.0:
			_go(Mode.CIRCLE, "fly_idle")
		return
	var level := absf(global_position.y - goal.y) < 0.7
	if _rest <= 0.0 and level and from_hero.length() < circle_radius + 0.6 and Time.get_ticks_msec() >= _next_peck:
		_next_peck = Time.get_ticks_msec() + int((peck_gap + windup_time) * 1000.0)
		_heading = -from_hero.normalized()
		_go(Mode.WINDUP, "attack", WINDUP_FRAME / windup_time)
		_sound(SND_WINDUP)


func _windup(delta: float) -> void:
	if _time < windup_time - LOCK_TIME and is_instance_valid(_player):
		_heading = _flat(_player.global_position - global_position).normalized()
	_face(_heading, delta, 12.0)
	_steer(-_heading * 0.9, delta, 6.0)
	_glow(_time / windup_time * (0.45 + 0.25 * sin(_time * 30.0)))
	if _time >= windup_time:
		_state = Mode.PECK
		_time = 0.0
		_struck = false
		_anim.speed_scale = 0.8
		velocity = _heading * peck_length / peck_time
		_sound(SND_PECK)


func _peck(delta: float) -> void:
	if _time > peck_time:
		velocity = velocity.lerp(Vector3.ZERO, delta * 14.0)
		_glow(0.0)
		if _time > peck_time + 0.35:
			_rest = peck_every * randf_range(0.8, 1.3) * GameSettings.enemy_pause_factor()
			_side = -_side
			_go(Mode.REST, "fly_idle")
		return
	if _struck or not is_instance_valid(_player):
		return
	var beak := global_position + _heading * 0.45
	var gap := _player.global_position - beak
	if _flat(gap).length() < peck_radius and absf(gap.y) < 1.5:
		_struck = true
		_player.take_damage(damage, _heading * 4.0 + Vector3.UP * 2.0)


func take_damage(amount: float, knockback: Vector3, is_heavy: bool = false) -> void:
	if is_dead():
		return
	health -= amount
	_glow(0.0)
	$HitFlash.flash()
	_sound(SND_HIT)
	velocity = _flat(knockback).limit_length(7.0)
	if health > 0.0 and not is_heavy:
		_rest = maxf(_rest, 1.0)
		_go(Mode.HURT, "hit")
		return
	leave()


func receive_push(push: Vector3) -> void:
	velocity += push


## Маска слетает, малыш больше не дерётся: улетает или держится за Королевой
func leave() -> void:
	if is_dead():
		return
	collision_layer = 0
	remove_from_group(GameConstants.GROUP_ENEMIES)
	_glow(0.0)
	_sound(SND_BYE)
	_go(Mode.UNMASK, "mask_off")
	DEBRIS.tear_off(_mask, &"mask", velocity * 0.5 + global_basis.z * 2.2 + Vector3.UP * 3.5, Vector3(randf_range(5, 9), randf_range(-3, 3), randf_range(-6, 6)))
	gone.emit()


func join(queen: Node3D, offset: Vector3) -> void:
	follow = queen
	follow_offset = offset
	leave()


func _follow_queen(delta: float) -> void:
	if not is_instance_valid(follow):
		return
	var goal := follow.to_global(follow_offset) + Vector3.UP * sin(_time * 2.0 + _phase) * 0.15
	_steer((goal - global_position).limit_length(1.0) * 5.0, delta, 5.0)
	_face(follow.global_basis.z, delta, 5.0)


func _flight_y() -> float:
	return maxf(_player.global_position.y, floor_y) + fly_height + sin(_time * 2.6 + _phase) * 0.12


func _steer(wanted: Vector3, delta: float, sharpness: float) -> void:
	velocity = velocity.lerp(wanted, minf(delta * sharpness, 1.0))


func _face(direction: Vector3, delta: float, speed: float) -> void:
	if direction.length_squared() > 0.001:
		rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), minf(delta * speed, 1.0))


func _go(state: Mode, animation: StringName, speed := 1.0) -> void:
	_state = state
	_time = 0.0
	_anim.speed_scale = speed
	_anim.play(animation, 0.12)


func _glow(strength: float) -> void:
	_body.set_instance_shader_parameter("hit_flash_color", WARN)
	_body.set_instance_shader_parameter("hit_flash_strength", strength)


func _sound(list: Array[AudioStream]) -> void:
	AudioManager.play_sfx_3d(list.pick_random(), global_position, true, -2.0)


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
