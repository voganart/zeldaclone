extends Node3D

## Убегающий огонёк: подошёл — перелетает на следующую крышу и ждёт. Упал — он никуда не денется.
## Долетел до конца — зажигает окно.

signal solved

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")

@export var route := PackedVector3Array() ## Точки уровня
@export var reach := 4.5
@export var speed := 11.0
@export var window: Node3D

var is_cleared := false

var _next := 0
var _from := Vector3.ZERO
var _way := 1.0
var _time := 0.0
var _ball: MeshInstance3D


func _ready() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.28
	mesh.height = 0.56
	_ball = LOOK.add(self, mesh, Vector3.ZERO, LOOK.paint(Color(1.0, 0.85, 0.45), 2.0))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.45)
	light.omni_range = 7.0
	light.light_energy = 2.5
	add_child(light)
	global_position = route[0]


func _physics_process(delta: float) -> void:
	if is_cleared:
		return
	_time += delta
	_ball.position.y = sin(_time * 3.0) * 0.2
	if _way < 1.0:
		var goal := route[_next]
		_way = minf(_way + delta * speed / maxf(_from.distance_to(goal), 1.0), 1.0)
		global_position = _from.lerp(goal, _way) + Vector3.UP * sin(_way * PI) * 2.0
		if _way >= 1.0 and _next == route.size() - 1:
			is_cleared = true
			window.set_lit(true)
			visible = false
			solved.emit()
		return
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D
	if player and player.global_position.distance_to(global_position) < reach:
		_from = global_position
		_next += 1
		_way = 0.0
