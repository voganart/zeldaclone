@tool
extends Node3D

## Колокольчик: клубок попал — звенит, гриб смотрит на него, а не на проход.

const RING := preload("res://assets/audio/sfx/water/stone_rattle.wav") ## Заглушка звука

@export var ring_time := 7.0

var _left := 0.0
var _swing := Node3D.new()


func _ready() -> void:
	_swing.position.y = 2.6
	add_child(_swing)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(1.0, 0.78, 0.25)
	paint.emission_enabled = true
	paint.emission = Color(0.5, 0.3, 0.05)
	var cup := CylinderMesh.new()
	cup.top_radius = 0.25
	cup.bottom_radius = 0.7
	cup.height = 1.0
	cup.material = paint
	var bell := MeshInstance3D.new()
	bell.mesh = cup
	bell.position.y = -0.6
	_swing.add_child(bell)
	for x: float in [-1.1, 1.1, 0.0]:
		var bar := BoxMesh.new()
		bar.size = Vector3(0.2, 2.7, 0.2) if x else Vector3(2.4, 0.2, 0.2)
		var post := MeshInstance3D.new()
		post.mesh = bar
		post.position = Vector3(x, 1.35 if x else 2.7, 0)
		add_child(post)
	if not Engine.is_editor_hint():
		add_to_group(&"yarn_target")


func aim_point() -> Vector3:
	return _swing.global_position + Vector3.DOWN * 0.6


func can_wind() -> bool:
	return _left <= 0.0


func wind() -> void:
	_left = ring_time
	AudioManager.play_sfx_3d(RING, global_position, true, 0.0)
	get_tree().call_group(&"mushroom_gaze", &"distract", global_position, ring_time)


func _process(delta: float) -> void:
	_left = maxf(_left - delta, 0.0)
	_swing.rotation.z = sin(_left * 14.0) * 0.5 * minf(_left, 1.0)
