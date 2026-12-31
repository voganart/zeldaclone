extends Node3D

## Сердце (заглушка): удар о землю по печати запускает его, светлый шар растёт.

signal solved

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")

@export var seal: Node3D
@export var small := 1.0
@export var big := 6.0
@export var time := 4.0

var is_cleared := false

var _ball: MeshInstance3D
var _light: OmniLight3D


func _ready() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	_ball = LOOK.add(self, mesh, Vector3.ZERO, LOOK.paint(Color(1.0, 0.93, 0.75), 0.4))
	_ball.scale = Vector3.ONE * small
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.9, 0.7)
	_light.omni_range = 40.0
	_light.light_energy = 0.5
	add_child(_light)
	seal.activated.connect(_start)


func _start() -> void:
	is_cleared = true
	var paint: StandardMaterial3D = _ball.mesh.material
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	tween.tween_property(_ball, "scale", Vector3.ONE * big, time)
	tween.tween_property(paint, "emission_energy_multiplier", 2.0, time)
	tween.tween_property(_light, "light_energy", 6.0, time)
	tween.chain().tween_callback(solved.emit)
