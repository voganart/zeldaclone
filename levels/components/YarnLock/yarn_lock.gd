extends Node3D

## Замок на катушках: заведены все сразу — дверь уезжает и больше не закрывается.

signal opened

const SND_DOOR: AudioStream = preload("res://assets/audio/Bluezone_BC0297_stone_impact_041.wav")

@export var spools: Array[Node3D] = []
@export var door: Node3D
@export var door_shift := Vector3(0.0, -4.6, 0.0) ## Куда уезжает дверь
@export var door_time := 1.4

var is_open := false


func _ready() -> void:
	for spool in spools:
		spool.wound.connect(_check)


func _check() -> void:
	if is_open or spools.any(func(spool: Node3D) -> bool: return not spool.is_wound):
		return
	is_open = true
	for spool in spools:
		spool.keep()
	opened.emit()
	if not door:
		return
	AudioManager.play_sfx_3d(SND_DOOR, door.global_position, true, 2.0)
	GameEvents.camera_shake_requested.emit(0.25, 0.3)
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(door, "position", door.position + door_shift, door_time)
