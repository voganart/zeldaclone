extends Node3D

## Кристалл-приёмник: синий и тусклый, от луча загорается

var _tween: Tween

@onready var _gem: MeshInstance3D = $Gem
@onready var _light: OmniLight3D = $Light


func _ready() -> void:
	_gem.material_override = _gem.material_override.duplicate()


func eye() -> Vector3:
	return global_position + Vector3.UP * 1.35


func set_lit(on: bool) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel()
	_tween.tween_property(_gem.material_override, "emission_energy_multiplier", 1.5 if on else 0.05, 0.35)
	_tween.tween_property(_light, "light_energy", 3.0 if on else 0.0, 0.35)
