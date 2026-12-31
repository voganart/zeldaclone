extends StaticBody3D

## Ледяной зубец с крюком, на крюке — большая сосулька. Поворот узла: +Z смотрит в середину арены.
## Сосулька падает только от удара посохом рядом и больше не нарастает: их шесть на весь бой.

signal landed(at: Vector3, drawn: bool)

const SHAPES := preload("res://entities/enemies/boss/titan/titan_shapes.gd")
const LOOK := preload("res://entities/enemies/garden/garden_look.gd")
const CRACK := preload("res://assets/audio/sfx/glass/glass_break_01.wav")
const SMASH := preload("res://assets/audio/sfx/glass/glass_break_03.wav")
const RADIUS := 1.15
const HANG := Vector3(0, 6.3, 2.5) ## Где висит сосулька
const LONG := 2.2
const PATH: Array[Vector3] = [Vector3(0, -0.2, 0), Vector3(0, 2.6, -0.15), Vector3(0, 4.9, 0.6), Vector3(0, 6.5, 2.5)]
const THICK: Array[float] = [1.2, 0.95, 0.62, 0.3]

var hanging := true

var _view: Node3D
var _spike: Node3D
var _mark: MeshInstance3D
var _paint := SHAPES.paint(Color(0.36, 0.77, 0.94, 0.35), true)


func _ready() -> void:
	collision_layer = 8
	collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = CylinderShape3D.new()
	shape.shape.radius = RADIUS
	shape.shape.height = 5.0
	shape.position.y = 2.5
	add_child(shape)
	_view = Node3D.new()
	add_child(_view)
	var ice := LOOK.paint(Color("#7cc0e4"), false)
	for i in 3:
		var way := PATH[i + 1] - PATH[i]
		var piece := SHAPES.tube(_view, THICK[i], THICK[i + 1], way.length() + 0.15, ice, (PATH[i] + PATH[i + 1]) * 0.5, 6)
		piece.quaternion = Quaternion(Vector3.UP, way.normalized())
	for i in 5: # Мелкие зубчики у подножия
		var turn := TAU * i / 5.0 + 0.4
		var small := SHAPES.tube(_view, 0.4, 0.0, 1.5 - 0.15 * i, LOOK.paint(Color("#b4e2f4"), false), Vector3(sin(turn) * 1.0, 0.5, cos(turn) * 1.0), 5)
		small.rotation = Vector3(cos(turn) * 0.35, 0, -sin(turn) * 0.35)
	_mark = SHAPES.tube(self, 1.3, 1.3, 0.03, _paint, Vector3(HANG.x, 0.04, HANG.z), 20)
	_spike = Node3D.new()
	_spike.position = HANG
	add_child(_spike)
	var white := LOOK.paint(Color("#d8f6ff"))
	SHAPES.tube(_spike, 0.0, 0.55, LONG, white, Vector3(0, -LONG * 0.5, 0), 6)
	SHAPES.tube(_spike, 0.0, 0.26, LONG * 0.6, white, Vector3(0.42, -LONG * 0.3, 0.1), 5)
	SHAPES.tube(_spike, 0.0, 0.24, LONG * 0.5, white, Vector3(-0.4, -LONG * 0.25, -0.12), 5)


func spot() -> Vector3:
	return to_global(Vector3(HANG.x, 0, HANG.z))


## Сорвать. goal — на кого падает, INF — просто вниз
func drop(goal := Vector3.INF) -> void:
	if not hanging:
		return
	hanging = false
	AudioManager.play_sfx_3d(CRACK, _spike.global_position, true, 2.0)
	_paint.albedo_color = Color(0.91, 0.26, 0.23, 0.6)
	var land := spot() if goal == Vector3.INF else Vector3(goal.x, global_position.y, goal.z)
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	for i in 4:
		tween.tween_property(_spike, "position", HANG + Vector3(0.12 if i % 2 else -0.12, 0, 0), 0.06)
	tween.tween_property(_spike, "global_position", land + Vector3.UP * (LONG + 0.9), 0.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func() -> void:
		_spike.visible = false
		_mark.visible = false
		AudioManager.play_sfx_3d(SMASH, land, true, 4.0)
		VfxPool.spawn_effect(12, land + Vector3.UP * 1.5)
		landed.emit(land, goal != Vector3.INF))


## Хранитель врезался
func shake() -> void:
	var tween := create_tween()
	for i in 6:
		tween.tween_property(_view, "position", Vector3(0.14 if i % 2 else -0.14, 0, 0.08), 0.04)
	tween.tween_property(_view, "position", Vector3.ZERO, 0.05)
