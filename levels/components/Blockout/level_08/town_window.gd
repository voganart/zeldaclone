@tool
extends Node3D

## Окно: подошёл с зажжённым фонарём — загорелось.

signal touched(window: Node3D)

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")
const DARK := Color(0.12, 0.13, 0.2)

@export var color := Color(1.0, 0.8, 0.4) ## Цвет рамы: он же на доске
@export var reach := 2.6
@export var hold := 0.5 ## Сколько держать фонарь рядом

var is_lit := false

var _held := 0.0
var _spent := false ## Погасло при Тико: снова загорится, только если отойти и вернуться
var _glass: StandardMaterial3D
var _light: OmniLight3D


func _ready() -> void:
	_glass = LOOK.paint(DARK, 0.01)
	LOOK.box(self, Vector3(1.9, 1.6, 0.12), Vector3.ZERO, LOOK.paint(color, 0.35))
	LOOK.box(self, Vector3(1.5, 1.2, 0.16), Vector3.ZERO, _glass)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.8, 0.45)
	_light.omni_range = 6.0
	_light.light_energy = 0.0
	_light.position.z = -0.8
	add_child(_light)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or is_lit:
		return
	var player := get_tree().get_first_node_in_group("player") as Player
	if player and player.lantern.is_lit and player.global_position.distance_to(global_position + Vector3.DOWN * 1.4) < reach:
		_held += delta
		if _held >= hold and not _spent:
			_spent = true
			set_lit(true)
			touched.emit(self)
	else:
		_held = 0.0
		_spent = false


func set_lit(value: bool) -> void:
	is_lit = value
	_held = 0.0
	var tone := Color(1.0, 0.82, 0.45) if value else DARK
	_glass.albedo_color = tone
	_glass.emission = tone
	_glass.emission_energy_multiplier = 1.6 if value else 0.01
	_light.light_energy = 2.0 if value else 0.0
