@tool
extends Node3D

## Мерный столб: огонь внутри стоит на высоте лавы, метка показывает, докуда дойдёт прилив. Перед приливом мигает.

const KIT := preload("res://levels/components/Blockout/level_04/forge_kit.gd")

@export var state := 0 ## При какой ступени лавы он показывает
@export var low := -2.5 ## Отлив и прилив от места столба
@export var high := 1.2

var _fill: MeshInstance3D
var _band := KIT.paint(KIT.HOT, true)
var _lake: Node
var _clock := 0.0


func _ready() -> void:
	var iron := KIT.paint(KIT.IRON)
	KIT.box(self, Vector3(0.9, 0.5, 0.9), iron, Vector3(0, 0.25, 0))
	KIT.box(self, Vector3(0.16, high + 1.6, 0.5), iron, Vector3(-0.32, (high + 1.6) * 0.5, 0))
	KIT.box(self, Vector3(0.16, high + 1.6, 0.5), iron, Vector3(0.32, (high + 1.6) * 0.5, 0))
	KIT.box(self, Vector3(1.1, 0.24, 0.8), iron, Vector3(0, high + 1.7, 0))
	KIT.box(self, Vector3(1.5, 0.2, 0.7), _band, Vector3(0, high, 0))
	KIT.tube(self, 0.0, 0.3, 0.5, _band, Vector3(0, high + 2.3, 0))
	_fill = KIT.box(self, Vector3(0.42, 1.0, 0.36), KIT.paint(Color(1.0, 0.72, 0.2), true))
	set_physics_process(not Engine.is_editor_hint())


func _physics_process(delta: float) -> void:
	if not _lake:
		_lake = get_tree().get_first_node_in_group(&"lava_lake")
		return
	_clock += delta
	var part := inverse_lerp(low, high, _lake.level() - global_position.y) if _lake.state == state else 0.0
	var tall := maxf(clampf(part, 0.0, 1.0) * high, 0.05)
	_fill.scale.y = tall
	_fill.position.y = tall * 0.5
	var alarm: bool = _lake.state == state and _lake.is_warning() and fposmod(_clock, 0.3) < 0.15
	_band.albedo_color = Color.WHITE if alarm else KIT.HOT
