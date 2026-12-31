@tool
extends Node3D

## Доска с порядком окон. Зажгли в этом порядке — путь открыт, ошиблись — все гаснут.
## hidden — эту дощечку оторвали: цвет находят по тому, что осталось. shows — дощечек нет вовсе, порядок показывают сами окна.

signal solved

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")
const SND_STEP := preload("res://assets/audio/sfx/ui/ui_click.wav") ## Заглушка звука
const SHOW_ON := 0.7
const SHOW_OFF := 0.3
const SHOW_REST := 4.0

@export var windows: Array[Node3D] = [] ## В том порядке, в каком их гасили
@export var hidden := -1
@export var shows := false
@export var show_reach := 7.0 ## Тико подошёл так близко — окна показывают порядок

var is_cleared := false

var _step := 0
var _rest := 0.0
var _showing := false


func _ready() -> void:
	var wood := LOOK.paint(Color(0.45, 0.38, 0.4))
	var width := windows.size() * 0.8 + 0.4
	LOOK.box(self, Vector3(width, 1.2, 0.15), Vector3.UP * 1.6, wood)
	for side: float in [-1.0, 1.0]:
		LOOK.box(self, Vector3(0.15, 1.2, 0.15), Vector3(side * (width * 0.5 - 0.2), 0.5, 0.0), wood)
	for i in windows.size():
		var at := Vector3((i - (windows.size() - 1) * 0.5) * 0.8, 1.6, 0.1)
		if shows or i == hidden:
			LOOK.box(self, Vector3(0.5, 0.06, 0.06), at, LOOK.paint(Color(0.25, 0.22, 0.26)))
		else:
			LOOK.box(self, Vector3(0.55, 0.55 - i * 0.08, 0.1), at, LOOK.paint(windows[i].color, 0.5))
		if not Engine.is_editor_hint():
			windows[i].touched.connect(_on_touched)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or not shows or is_cleared or _showing or _step > 0:
		return
	_rest -= delta
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D
	if _rest <= 0.0 and player and player.global_position.distance_to(global_position) < show_reach:
		_show_order()


func _show_order() -> void:
	_showing = true
	for window in windows:
		window.set_lit(true)
		AudioManager.play_sfx_3d(SND_STEP, window.global_position, true, 0.0)
		await get_tree().create_timer(SHOW_ON).timeout
		window.set_lit(false)
		await get_tree().create_timer(SHOW_OFF).timeout
	_showing = false
	_rest = SHOW_REST


func _on_touched(window: Node3D) -> void:
	if is_cleared:
		return
	if _showing or window != windows[_step]:
		_step = 0
		await get_tree().create_timer(0.5).timeout
		for other in windows:
			other.set_lit(false)
		return
	_step += 1
	if _step == windows.size():
		is_cleared = true
		solved.emit()
