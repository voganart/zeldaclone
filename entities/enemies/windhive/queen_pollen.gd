extends Node3D

## Ком пыльцы Королевы: метка ложится на пол и не двигается, потом по дуге прилетает ком.
## Лежит в запасе у Королевы: mark() → launch() → hit(). Урон считает она сама.

signal burst(center: Vector3, radius: float)

const ARC := 1.6 # Насколько дуга выше прямой

var busy := false

var _from := Vector3.ZERO
var _radius := 1.0
var _time := 0.0
var _flight := 1.0
var _wait := 1.0 # Сколько метка заполняется всего: замах и полёт
var _marked := 0.0
var _flying := false
var _rest := 0.0

@onready var _marker: MeshInstance3D = $Marker
@onready var _ball: MeshInstance3D = $Ball
@onready var _trail: CPUParticles3D = $Ball/Trail
@onready var _puff: CPUParticles3D = $Puff


func _ready() -> void:
	top_level = true
	clear()


func prewarm(spot: Vector3) -> void:
	global_position = spot
	visible = true
	scale = Vector3.ONE * 0.01
	_marker.visible = true
	_ball.visible = true
	_trail.emitting = true
	_puff.restart()


## Метка на полу; ком вылетит через windup и упадёт ещё через flight
func mark(center: Vector3, radius: float, windup: float, flight: float) -> void:
	busy = true
	visible = true
	global_position = center
	_radius = radius
	_flight = flight
	_wait = windup + flight
	_marked = 0.0
	_flying = false
	_rest = 0.0
	_marker.visible = true
	_marker.scale = Vector3(radius * 2.0, 1.0, radius * 2.0)
	_marker.set_instance_shader_parameter("progress", 0.0)
	reset_physics_interpolation()
	set_physics_process(true)


func launch(from: Vector3) -> void:
	_from = from
	_time = 0.0
	_flying = true
	_ball.global_position = from
	_ball.reset_physics_interpolation()
	_ball.visible = true
	_trail.emitting = true


func clear() -> void:
	busy = false
	visible = false
	scale = Vector3.ONE
	_flying = false
	_ball.visible = false
	_trail.emitting = false
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	if _rest > 0.0:
		_rest -= delta
		if _rest <= 0.0:
			clear()
		return
	_marked += delta
	_marker.set_instance_shader_parameter("progress", clampf(_marked / _wait, 0.0, 1.0))
	if not _flying:
		return
	_time += delta
	var t := minf(_time / _flight, 1.0)
	_ball.global_position = _from.lerp(global_position + Vector3.UP * 0.3, t) + Vector3.UP * ARC * 4.0 * t * (1.0 - t)
	_ball.rotate_x(delta * 9.0)
	if t >= 1.0:
		_flying = false
		_ball.visible = false
		_trail.emitting = false
		_marker.visible = false
		_puff.restart()
		_rest = 0.9
		burst.emit(global_position, _radius)
