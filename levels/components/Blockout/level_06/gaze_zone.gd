@tool
extends Node3D

## Участок, который гриб осматривает: свет ходит по детям-отметкам. Герой ближе всех к этому участку — гриб смотрит сюда.

@export var size := Vector3(24, 12, 24) ## Внутри гриб замечает ещё и рывок с полётом
@export var look_time := 1.2 ## Стоит на каждой отметке
@export var doze_time := 3.5 ## Дремлет после круга; 0 — не дремлет никогда
@export var speed := 0.0 ## Скорость света здесь; 0 — как у гриба
@export var active := true
@export var zone_group := &"gaze_zones" ## Чей это участок: у второго глаза свои
@export var back := Vector3.ZERO ## Заметил — вернёт сюда (точка уровня); ноль — к точке сохранения


func _ready() -> void:
	add_to_group(zone_group)


func gap_to(point: Vector3) -> float:
	var out := (to_local(point)).abs() - size * 0.5
	return out.max(Vector3.ZERO).length()
