extends Node3D

## Плита Отголоска: нажата, пока на ней стоит Тико или его Отголосок-помощник. Что открыть, решает echo_gate.gd.

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")
const SHADES := &"echo_shades"

@export var radius := 1.4
@export var color := Color(0.74, 0.62, 1.0)

var is_pressed := false

var _disc: MeshInstance3D
var _paint: StandardMaterial3D


func _ready() -> void:
	_paint = LOOK.paint(color, 0.25)
	_disc = _add_disc(radius, 0.12, _paint, 0.06)
	_add_disc(radius + 0.25, 0.06, LOOK.paint(color.darkened(0.6)), 0.03)


func _add_disc(wide: float, high: float, look: Material, y: float) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = wide
	mesh.bottom_radius = wide
	mesh.height = high
	return LOOK.add(self, mesh, Vector3.UP * y, look)


func _physics_process(_delta: float) -> void:
	var on := _holds(get_tree().get_first_node_in_group("player") as Node3D)
	for shade in get_tree().get_nodes_in_group(SHADES):
		on = on or (shade.kind == "helper" and _holds(shade))
	if on == is_pressed:
		return
	is_pressed = on
	AudioManager.play_sfx_3d(preload("res://assets/audio/sfx/ui/ui_click.wav"), global_position)
	var tween := create_tween().set_parallel()
	tween.tween_property(_disc, "position:y", 0.02 if on else 0.06, 0.1)
	tween.tween_property(_paint, "emission_energy_multiplier", 2.6 if on else 0.25, 0.1)


func _holds(body: Node3D) -> bool:
	if not body:
		return false
	var way := body.global_position - global_position
	return absf(way.y) < 0.6 and Vector2(way.x, way.z).length() < radius + 0.15
