@tool
extends "res://levels/components/Blockout/block.gd"

## Конвейер: кубик блокинга, который везёт всех, кто на нём стоит. flip — каждые столько секунд меняет сторону, перед этим мигает красным.

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")
const GAP := 2.2
const WARN := 0.9
const CALM := Color(1.0, 0.8, 0.25)
const ALARM := Color(1.0, 0.25, 0.15)

@export var push := Vector3(2.0, 0.0, 0.0) ## Куда и как быстро, м/с
@export var flip := 0.0

var _arrows: Array[MeshInstance3D] = []
var _paint: StandardMaterial3D
var _way := 1.0
var _time := 0.0
var _run := 0.0


func _ready() -> void:
	super()
	if Engine.is_editor_hint():
		return
	_paint = LOOK.paint(CALM, 0.5)
	var along := push.normalized()
	var across := along.cross(Vector3.UP)
	var length := absf(along.dot(size))
	var wide := absf(across.dot(size))
	for i in int(length / GAP):
		var mesh := PrismMesh.new()
		mesh.size = Vector3(minf(wide * 0.5, 3.0), 0.8, 0.03)
		var arrow := LOOK.add(self, mesh, Vector3.ZERO, _paint)
		arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_arrows.append(arrow)
	for side: float in [-1.0, 1.0]: # Борта видно издалека
		LOOK.box(self, (along.abs() * length + across.abs() * 0.15) + Vector3.UP * 0.08, across * side * (wide * 0.5 - 0.1), _paint)
	_drive()


func _drive() -> void:
	constant_linear_velocity = push * _way
	for arrow in _arrows:
		var along := push.normalized() * _way
		arrow.basis = Basis(along.cross(Vector3.UP), along, Vector3.UP)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if flip > 0.0:
		_time += delta
		var hot := _time > flip - WARN and fmod(_time, 0.24) < 0.14
		_paint.albedo_color = ALARM if hot else CALM
		_paint.emission = _paint.albedo_color
		if _time >= flip:
			_time = 0.0
			_way = -_way
			_drive()
	_run += push.length() * _way * delta
	var along := push.normalized()
	var length := _arrows.size() * GAP
	for i in _arrows.size():
		_arrows[i].position = along * (fposmod(i * GAP + _run, length) - length * 0.5) + Vector3.UP * 0.03
