extends Node3D

## Силуэт человека над Вабо: виден, пока рядом горит фонарь.

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")

@export var height := 1.7
@export var reach := 7.0
@export var lying := false

var _paint: StandardMaterial3D
var _shown := 0.0


func _ready() -> void:
	_paint = LOOK.paint(Color(0.55, 0.85, 1.0, 0.0), 0.7)
	var body := LOOK.capsule(self, height, Vector3.UP * height * 0.5, _paint)
	if lying:
		body.position = Vector3.UP * 0.35
		body.rotation.x = PI * 0.5
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	var near: bool = player and player.lantern.is_lit and player.global_position.distance_to(global_position) < reach
	_shown = move_toward(_shown, 1.0 if near else 0.0, delta * 2.0)
	visible = _shown > 0.0
	_paint.albedo_color.a = _shown * 0.45
	_paint.emission_energy_multiplier = _shown * 0.7
