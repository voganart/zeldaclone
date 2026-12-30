extends "garden_shot.gd"

## Ком грязи: метка на полу, полёт навесом, шлепок и лужа. Урон — только в метке и только в миг падения

const TELEGRAPH := preload("res://vfx/attack_telegraph/attack_telegraph.gd")
const SPLAT := preload("res://assets/audio/sfx/water/splash_02.wav")
const GRAVITY := 12.0 # Выше — и ком уйдёт за верх кадра
const RADIUS := 0.36

var _data # enemy_shmyakalaec_attack.gd: размеры и лужа
var _target := Vector3.ZERO
var _from := Vector3.ZERO
var _speed := Vector3.ZERO
var _time := 0.0
var _flight := 1.0
var _wait := 0.0
var _flying := false
var _mark: TELEGRAPH
var _view: MeshInstance3D


func setup(from_whom: Node3D, data: State, target: Vector3) -> void:
	shooter = from_whom
	_data = data
	_target = target


func _ready() -> void:
	_mark = TELEGRAPH.new()
	add_child(_mark)
	_mark.aim(Transform3D(Basis.IDENTITY, _target), -_data.hit_radius, _data.hit_radius, _data.hit_radius)
	_mark.appear()
	_view = LOOK.ball(RADIUS, LOOK.MUD)
	_view.visible = false
	add_child(_view)


func launch(from: Vector3, flight: float) -> void:
	_from = from
	_flight = flight
	_speed = (_target - from) / flight + Vector3.UP * GRAVITY * flight * 0.5
	global_position = from
	reset_physics_interpolation()
	_view.visible = true
	_wait = _time
	_time = 0.0
	_flying = true


## Хозяина сбили до броска
func drop() -> void:
	set_physics_process(false)
	_mark.cancel()
	get_tree().create_timer(0.3).timeout.connect(queue_free)


func _physics_process(delta: float) -> void:
	_time += delta
	if deflected:
		_view.rotate_x(20.0 * delta)
		fly_back(delta)
		return
	if not _flying:
		_mark.set_progress(_time / (_time + _data.flight_time + _data.mark_before) * 0.5)
		return
	_mark.set_progress((_wait + _time) / (_wait + _flight))
	global_position = _from + _speed * _time + Vector3.DOWN * GRAVITY * _time * _time * 0.5
	_view.rotate_x(7.0 * delta)
	if try_deflect():
		_mark.cancel()
	elif _time >= _flight:
		_splat()


func _splat() -> void:
	_mark.strike()
	_mark.reparent(get_parent()) # Вспышка метки доигрывает без кома
	get_tree().create_timer(0.4).timeout.connect(_mark.queue_free)
	var player := get_player()
	if player and _mark.contains(player.global_position):
		hurt_player(player, 1.0, shooter.global_position if is_instance_valid(shooter) else _from, 5.0)
	VfxPool.spawn_effect(13, _target + Vector3.UP * 0.1)
	PUDDLE.spill(get_parent(), _target, _data.puddle_radius, _data.puddle_time, _data.puddle_slow, LOOK.MUD, true)
	play_sound(SPLAT, 2.0, 0.8)
	queue_free()
