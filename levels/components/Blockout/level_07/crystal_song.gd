extends Node3D

## Кристаллы поют три ноты, герой повторяет ударами. Ошибся — песня сначала.

signal solved

@export var crystals: Array[Node3D] = []
@export var melody: PackedInt32Array = [0, 2, 1]
@export var hear_radius := 11.0
@export var repeat_every := 4.0

var is_cleared := false

var _step := 0
var _wait := 1.0
var _singing := false


func _ready() -> void:
	for crystal in crystals:
		crystal.struck.connect(_on_struck)


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if is_cleared or _singing or not player or player.global_position.distance_to(global_position) > hear_radius:
		return
	_wait -= delta
	if _wait <= 0.0:
		_step = 0
		_sing()


func _sing() -> void:
	_singing = true
	for index in melody:
		crystals[index].sing()
		await get_tree().create_timer(0.7).timeout
	_singing = false
	_wait = repeat_every


func _on_struck(crystal: Node3D) -> void:
	if is_cleared or _singing:
		return
	crystal.sing()
	_wait = repeat_every
	if crystals.find(crystal) != melody[_step]:
		_step = 0
		_wait = 1.0
		GameEvents.camera_shake_requested.emit(0.2, 0.15)
		return
	_step += 1
	if _step == melody.size():
		is_cleared = true
		solved.emit()
