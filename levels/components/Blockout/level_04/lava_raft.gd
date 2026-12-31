@tool
extends AnimatableBody3D

## Плита корки плавает на лаве: прилив поднимает её вместе с тобой. Живёт, пока лава на ступени state.

const KIT := preload("res://levels/components/Blockout/level_04/forge_kit.gd")
const THICK := 0.5
const FLOAT := 0.35 ## Верх над лавой

@export var radius := 2.1
@export var state := 1
@export var drift := Vector3(0, 0, 0) ## Плавает туда-сюда вдоль этого сдвига
@export var period := 8.0
@export var delay := 0.0

var current_velocity := Vector3.ZERO ## Читает герой при прыжке

var _home := Vector3.ZERO
var _clock := 0.0
var _lake: Node


func _ready() -> void:
	collision_layer = 8
	collision_mask = 0
	KIT.tube(self, radius * 0.85, radius, THICK, KIT.paint(Color("#6d5a68")), Vector3.DOWN * THICK * 0.5)
	KIT.ring(self, radius + 0.05, 0.22, KIT.paint(KIT.HOT, true), Vector3.DOWN * FLOAT)
	var tube := CylinderShape3D.new()
	tube.radius = radius
	tube.height = THICK
	var shape := CollisionShape3D.new()
	shape.shape = tube
	shape.position.y = -THICK * 0.5
	add_child(shape)
	_home = global_position
	set_physics_process(not Engine.is_editor_hint())


func _physics_process(delta: float) -> void:
	if not _lake:
		_lake = get_tree().get_first_node_in_group(&"lava_lake")
		return
	visible = _lake.state >= state
	collision_layer = 8 if visible else 0
	_clock += delta
	var spot := _home + drift * sin(TAU * (_clock + delay) / period)
	spot.y = _lake.level() + FLOAT + sin(_clock * 1.7 + delay) * 0.05
	current_velocity = (spot - global_position) / delta
	if current_velocity.length() > 30.0:
		current_velocity = Vector3.ZERO
	global_position = spot
