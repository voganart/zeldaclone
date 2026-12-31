extends Node

## Дверь на плитах Отголоска: открыта, пока нажаты все. latch — нажали все разом хоть раз, и открыта навсегда.
## От каждой плиты к двери бегут огоньки: видно, что с чем связано.

signal solved

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")

@export var plates: Array[Node3D] = []
@export var door: Node3D
@export var shift := Vector3(0.0, -6.2, 0.0)
@export var latch := true
@export var opens := 0.35 ## Секунд
@export var closes := 0.9

var is_cleared := false

var _part := 0.0
var _shut: Vector3
var _wires: Array[StandardMaterial3D] = []


func _ready() -> void:
	_shut = door.position
	_wire.call_deferred()


func _wire() -> void:
	for plate in plates:
		var look := LOOK.paint(plate.color.darkened(0.35), 0.2)
		_wires.append(look)
		var from := plate.global_position
		var way := (door.global_position - from) * Vector3(1.0, 0.0, 1.0)
		for i in range(2, int(way.length())):
			var dot := LOOK.box(plate, Vector3(0.22, 0.03, 0.22), Vector3.ZERO, look)
			dot.global_position = from + way.normalized() * i + Vector3.UP * 0.03


func _physics_process(delta: float) -> void:
	var on := true
	for i in plates.size():
		on = on and plates[i].is_pressed
		if i < _wires.size():
			_wires[i].emission_energy_multiplier = 3.0 if plates[i].is_pressed or is_cleared else 0.2
	if on and latch and not is_cleared:
		is_cleared = true
		solved.emit()
	var open := on or is_cleared
	var hero := get_tree().get_first_node_in_group("player") as Node3D
	if not open and hero and _in_way(hero.global_position):
		open = true # Герой в проёме: не закрывать на нём
	_part = move_toward(_part, 1.0 if open else 0.0, delta / (opens if open else closes))
	door.position = _shut + shift * smoothstep(0.0, 1.0, _part)


func _in_way(point: Vector3) -> bool:
	if _part < 0.5:
		return false
	var home := (door.get_parent() as Node3D).to_global(_shut) if door.get_parent() is Node3D else _shut
	var way := (point - home).abs()
	return way.x < door.size.x * 0.5 + 0.7 and way.z < door.size.z * 0.5 + 0.7
