extends AnimatableBody3D

## Лифт заводят ключом, выбитым из машины. Заведён — ходит вверх и вниз.

signal started

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")

@export var machine: Node3D ## Из этой машины ключ
@export var prompt: InteractionArea
@export var size := Vector3(4.0, 0.5, 4.0)
@export var rise := 7.0
@export var travel := 3.0
@export var pause := 2.5

var has_key := false
var is_running := false
var current_velocity := Vector3.ZERO ## Читает герой: прыжок с движущегося пола

var _time := 0.0
var _home: Vector3
var _key: MeshInstance3D


func _ready() -> void:
	collision_layer = 8
	collision_mask = 0
	_home = position
	LOOK.solid(self, size, Vector3.DOWN * size.y * 0.5)
	LOOK.box(self, size, Vector3.DOWN * size.y * 0.5, LOOK.paint(Color(0.85, 0.65, 0.35)))
	_key = LOOK.box(prompt, Vector3(0.7, 0.35, 0.15), Vector3.UP * 0.6, LOOK.paint(Color(1.0, 0.8, 0.25), 0.8))
	_key.visible = false
	machine.stopped.connect(func() -> void:
		has_key = true
		prompt.set_prompt("interact", "ui_interact"))
	prompt.set_prompt("", "blockout_need_key")
	prompt.interact_callable = _wind


func _wind() -> void:
	if not has_key or is_running:
		return
	is_running = true
	_key.visible = true
	prompt.set_deferred("monitoring", false)
	started.emit()


func _physics_process(delta: float) -> void:
	if not is_running:
		return
	_time = fmod(_time + delta, 2.0 * (travel + pause))
	var up := clampf((_time - 1.0) / travel, 0.0, 1.0) # Секунда, чтобы встать на лифт
	var down := clampf((_time - 1.0 - travel - pause) / travel, 0.0, 1.0)
	var next := _home + Vector3.UP * rise * (smoothstep(0.0, 1.0, up) - smoothstep(0.0, 1.0, down))
	current_velocity = (next - position) / delta
	position = next
	_key.rotation.z += delta * 4.0
