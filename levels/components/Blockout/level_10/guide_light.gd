extends Node3D

## Столб света, который показывает, куда идти: загорается по событию и гаснет, когда герой дошёл.

const BEACON := preload("res://vfx/beacon/Beacon.tscn")

@export var source: Node
@export var event := &"solved"
@export var text_key: StringName ## Что сказать, когда загорелся
@export var color := Color(1.0, 0.85, 0.45)
@export var height := 40.0
@export var width := 3.0
@export var reach := 4.0

var _light: Node3D


func _ready() -> void:
	set_physics_process(false)
	source.connect(event, _shine, CONNECT_ONE_SHOT)


func _shine() -> void:
	_light = BEACON.instantiate()
	add_child(_light)
	_light.color = color
	_light.height = height
	_light.width = width
	_light.strength = 0.0
	create_tween().tween_property(_light, "strength", 1.5, 1.5)
	if not text_key.is_empty():
		GameEvents.save_feedback_requested.emit(text_key)
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D
	if player and player.global_position.distance_to(global_position) < reach:
		set_physics_process(false)
		var tween := create_tween()
		tween.tween_property(_light, "strength", 0.0, 0.8)
