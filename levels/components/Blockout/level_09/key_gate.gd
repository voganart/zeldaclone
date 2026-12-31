extends Node3D

## Ворота на три ключа: в каждом цехе выключил голема — загорелась лампа. Горят все — событие solved.

signal solved

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")

@export var sources: Array[Node] = [] ## Големы цехов: сигнал stopped, поле is_cleared

var is_cleared := false

var _lamps: Array[StandardMaterial3D] = []


func _ready() -> void:
	for i in sources.size():
		var paint := LOOK.paint(Color(0.35, 0.33, 0.36))
		_lamps.append(paint)
		LOOK.box(self, Vector3(1.0, 1.0, 0.3), Vector3((i - (sources.size() - 1) * 0.5) * 1.8, 0.0, 0.0), paint)
		sources[i].stopped.connect(_light.bind(i))
		if sources[i].is_cleared:
			_light(i)


func _light(index: int) -> void:
	var paint := _lamps[index]
	paint.albedo_color = Color(1.0, 0.8, 0.25)
	paint.emission_enabled = true
	paint.emission = paint.albedo_color
	paint.emission_energy_multiplier = 1.8
	GameEvents.camera_shake_requested.emit(0.2, 0.3)
	if not is_cleared and _lamps.all(func(lamp: StandardMaterial3D) -> bool: return lamp.emission_enabled):
		is_cleared = true
		solved.emit()
