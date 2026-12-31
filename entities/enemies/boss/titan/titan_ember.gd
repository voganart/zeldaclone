extends CharacterBody3D

## Уголёк: выпрыгивает из лавы на островок героя, приседает и толкает. Не ранит, но спихивает в лаву.
## Мелочь: сносится любым сильным ударом, кучкой — ударом сверху.

const SHAPES := preload("res://entities/enemies/boss/titan/titan_shapes.gd")
const SND_WINDUP: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/titan/ember_windup_01.wav"), preload("res://assets/audio/sfx/monsters/titan/ember_windup_02.wav")]
const SND_HIT: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/titan/ember_hurt_01.wav"), preload("res://assets/audio/sfx/monsters/titan/ember_hurt_02.wav")]
const SND_GONE: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/titan/ember_death_01.wav"), preload("res://assets/audio/sfx/monsters/titan/ember_death_02.wav")]

enum Mode { JUMP, CHASE, WINDUP, LUNGE, REST, GONE }

@export var health := 2.0
@export var speed := 2.2
@export var windup_time := 0.6 ## Присел и светлеет: сейчас толкнёт
@export var lunge_length := 2.2
@export var push := 9.0

var footprint_kind := -1
var footprint_scale := 1.0
var home := Vector3.ZERO ## Середина островка
var home_radius := 3.1

var _state := Mode.JUMP
var _time := 0.0
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _way := Vector3.FORWARD
var _pushed := false
var _paint := SHAPES.paint(Color("#ff6a2a"), true)
var _view: Node3D


func _ready() -> void:
	collision_layer = 4
	collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = 0.45
	shape.position.y = 0.45
	shape.name = "CollisionShape3D"
	add_child(shape)
	_view = Node3D.new()
	add_child(_view)
	SHAPES.ball(_view, 0.42, _paint, Vector3(0, 0.42, 0))
	for side: float in [-1.0, 1.0]:
		SHAPES.box(_view, Vector3(0.12, 0.16, 0.08), SHAPES.paint(Color("#3a1c2a")), Vector3(side * 0.15, 0.52, 0.38))
	SHAPES.tube(_view, 0.18, 0.0, 0.4, SHAPES.paint(Color("#ffd050"), true), Vector3(0, 0.98, 0), 6)
	add_to_group(GameConstants.GROUP_ENEMIES)


func jump_in(from: Vector3, to: Vector3) -> void:
	_from = from
	_to = to
	global_position = from
	reset_physics_interpolation()


func is_dead() -> bool:
	return _state == Mode.GONE


func is_in_combat() -> bool:
	return not is_dead()


func hear_alert(_target: Node3D) -> void:
	pass


func receive_push(_push: Vector3) -> void:
	pass


func _go(next: Mode) -> void:
	_state = next
	_time = 0.0


func _physics_process(delta: float) -> void:
	_time += delta
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	var squash := 1.0 + 0.1 * absf(sin(_time * 9.0))
	match _state:
		Mode.JUMP:
			var t := minf(_time / 0.7, 1.0)
			global_position = _from.lerp(_to, t) + Vector3.UP * sin(t * PI) * 2.0
			if t >= 1.0:
				_go(Mode.CHASE)
		Mode.CHASE:
			var goal := home
			if player and _flat(player.global_position - home).length() < home_radius + 0.5:
				goal = player.global_position
			var way := _flat(goal - global_position)
			if way.length() > 0.3:
				_way = way.normalized()
				global_position += _way * speed * delta
			if player and goal == player.global_position and way.length() < 1.9 and absf(player.global_position.y - home.y) < 1.0 and _time > 0.4:
				AudioManager.play_sfx_3d(SND_WINDUP.pick_random(), global_position, true, -4.0)
				_go(Mode.WINDUP)
		Mode.WINDUP:
			squash = lerpf(1.0, 0.6, _time / windup_time)
			_paint.albedo_color = Color("#ff6a2a").lerp(Color("#fff2b0"), _time / windup_time)
			if _time >= windup_time:
				_pushed = false
				_go(Mode.LUNGE)
		Mode.LUNGE:
			global_position += _way * lunge_length / 0.25 * delta
			var gap := player.global_position - global_position if player else Vector3.INF
			if not _pushed and _flat(gap).length() < 0.9 and absf(gap.y) < 0.8:
				_pushed = true
				player.take_damage(0.0, _way * push + Vector3.UP * 2.5)
			if _time >= 0.25:
				_paint.albedo_color = Color("#ff6a2a")
				_go(Mode.REST)
		Mode.REST:
			if _time > 1.1:
				_go(Mode.CHASE)
		Mode.GONE:
			_view.scale = Vector3.ONE * maxf(1.0 - _time * 4.0, 0.01)
			if _time > 0.3:
				queue_free()
			return
	if _state != Mode.JUMP: # С островка сам не падает
		global_position = home + _flat(global_position - home).limit_length(home_radius - 0.2)
	rotation.y = atan2(_way.x, _way.z)
	_view.scale = Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash))


func take_damage(amount: float, knockback: Vector3, is_heavy: bool = false) -> void:
	if is_dead():
		return
	health -= amount
	AudioManager.play_sfx_3d(SND_HIT.pick_random(), global_position, true, -2.0)
	if health <= 0.0 or is_heavy:
		leave()
		return
	global_position += _flat(knockback).limit_length(0.8)
	_go(Mode.REST)


func leave() -> void:
	if is_dead():
		return
	collision_layer = 0
	remove_from_group(GameConstants.GROUP_ENEMIES)
	AudioManager.play_sfx_3d(SND_GONE.pick_random(), global_position, true, -4.0)
	VfxPool.spawn_effect(5, global_position)
	_go(Mode.GONE)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
