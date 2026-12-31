extends Node3D

## Стол вместо босса (заглушка): нажал кнопку — Тико качает головой, стол гаснет, путь открыт.

signal solved

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")

@export var prompt: InteractionArea
@export var caption: Label3D

var is_cleared := false

var _warm: StandardMaterial3D
var _ghost: MeshInstance3D
var _light: OmniLight3D


func _ready() -> void:
	_warm = LOOK.paint(Color(0.95, 0.75, 0.5), 0.35)
	var body := StaticBody3D.new()
	body.collision_layer = 8
	add_child(body)
	LOOK.solid(body, Vector3(3.0, 0.9, 1.6), Vector3.UP * 0.45)
	LOOK.box(self, Vector3(3.0, 0.15, 1.6), Vector3.UP * 0.85, _warm)
	for x: float in [-1.3, 1.3]:
		for z: float in [-0.6, 0.6]:
			LOOK.box(self, Vector3(0.15, 0.8, 0.15), Vector3(x, 0.4, z), _warm)
	for x: float in [-0.8, 0.0, 0.8]:
		LOOK.box(self, Vector3(0.4, 0.12, 0.4), Vector3(x, 0.98, 0.0), _warm)
	LOOK.box(self, Vector3(0.7, 0.45, 0.7), Vector3(0.0, 0.22, 1.5), _warm) # Место для Тико
	_ghost = LOOK.capsule(self, 1.6, Vector3(0.0, 0.8, -1.5), LOOK.paint(Color(1.0, 0.7, 0.6)))
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.75, 0.45)
	_light.light_energy = 3.0
	_light.omni_range = 11.0
	_light.position.y = 3.0
	add_child(_light)
	prompt.interact_callable = _refuse


func _refuse() -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if is_cleared or player.react(&"shake_head") <= 0.0:
		return
	is_cleared = true
	prompt.set_deferred("monitoring", false)
	await get_tree().create_timer(1.0).timeout
	caption.visible = false
	_ghost.visible = false
	var tween := create_tween().set_parallel()
	tween.tween_property(_light, "light_energy", 0.0, 1.2)
	tween.tween_property(_warm, "albedo_color", Color(0.25, 0.25, 0.32), 1.2)
	tween.tween_property(_warm, "emission_energy_multiplier", 0.0, 1.2)
	tween.chain().tween_callback(solved.emit)
