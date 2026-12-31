extends Node3D

## Клубок в полёте: сам доворачивает на цель, за ним тянется нить. Долетел или промахнулся — вернулся в руку.

signal reached(target: Node3D)
signal returned

const LOOK := preload("res://entities/player/yarn/yarn_look.gd")
const RADIUS := 0.17
const THREAD_STEPS := 14
const THREAD_WIDTH := 0.045
const RETURN_SPEED := 1.5 ## Во сколько раз обратно быстрее

var speed := 24.0
var hand := Callable() ## Где сейчас ладонь
var aim := Callable() ## Где сейчас цель: Callable(target) -> Vector3
var target: Node3D
var goal := Vector3.ZERO ## Куда летит без цели

var _back := false
var _time := 0.0
var _ball: MeshInstance3D
var _thread: MeshInstance3D
var _line := ImmediateMesh.new()


func _ready() -> void:
	top_level = true
	_ball = LOOK.add_mesh(self, LOOK.make_ball(RADIUS))
	_thread = LOOK.add_mesh(self, _line)
	_thread.top_level = true
	_thread.global_transform = Transform3D.IDENTITY
	_thread.custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)


func _physics_process(delta: float) -> void:
	_time += delta
	if target and not is_instance_valid(target):
		target = null
		_back = true
	if target and not _back:
		goal = aim.call(target)
	var to: Vector3 = hand.call() if _back else goal
	var step := speed * delta * (RETURN_SPEED if _back else 1.0)
	var way := to - global_position
	_ball.rotate(Vector3(0.6, 0.0, 0.8), delta * 18.0)
	if way.length() > step:
		global_position += way.normalized() * step
	elif _back:
		returned.emit()
		queue_free()
		return
	else:
		global_position = to
		_back = true
		if target:
			reached.emit(target)
	_draw_thread(hand.call())


# Лента лицом к камере: провисает и дрожит, пока клубок летит
func _draw_thread(from: Vector3) -> void:
	_line.clear_surfaces()
	var camera := get_viewport().get_camera_3d()
	var way := global_position - from
	if not camera or way.length() < 0.1:
		return
	var side := way.normalized().cross(camera.global_basis.z).normalized() * THREAD_WIDTH * 0.5
	_line.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in THREAD_STEPS + 1:
		var part := float(i) / THREAD_STEPS
		var slack := sin(part * PI)
		var point := from + way * part + Vector3.DOWN * slack * way.length() * 0.05 \
			+ side.normalized() * slack * 0.12 * sin(part * 14.0 - _time * 25.0)
		for edge: float in [-1.0, 1.0]:
			_line.surface_set_uv(Vector2(part, edge * 0.5 + 0.5))
			_line.surface_add_vertex(point + side * edge)
	_line.surface_end()
