extends "res://levels/test_level/queen_arena_test.gd"

## Проба: что делать с ветками над героем. F7 — без эффекта / A вырез кругом / B исчезает всё, что сверху.

const NAMES: Array[String] = ["без эффекта", "A: вырез вокруг героя", "B: исчезает всё, что сверху"]

@export var cut: Node
@export var label: Label


func _ready() -> void:
	super()
	show_mode(cut.mode)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and event.keycode == KEY_F7:
		show_mode((cut.mode + 1) % NAMES.size())


func show_mode(mode: int) -> void:
	cut.mode = mode
	label.text = "F7 — " + NAMES[mode]
