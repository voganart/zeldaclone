@tool
extends "res://entities/traps/trap.gd"

## Поле сосулек: вошёл — они сыплются волнами по всему полу. Сверху их не видно, куда упадут — показывают красные круги.
## В каждом ряду одна клетка всегда чистая, но в каждой волне другая. Прыжок не спасает: бьёт и в воздухе.

const CELL := 1.75
const HIT := 1.0 ## Радиус круга и удара: ряды сдвинуты, стоять между клетками не выйдет
const TALL := 1.6
const FALL := 0.35 ## Полёт, с
const CRACK := preload("res://assets/audio/sfx/glass/glass_break_01.wav")
const SMASH := preload("res://assets/audio/sfx/glass/glass_break_03.wav")
const ALARM := Color("#e8433c", 0.65)

@export var size := Vector2(7, 10)
@export var height := 7.0
@export var period := 1.9 ## Между волнами
@export var warn := 0.95 ## Столько горит круг до падения
@export_range(0.0, 1.0) var thick := 0.8 ## Доля клеток, куда падает

var _cells: Array[Dictionary] = []
var _cols := 1
var _rows := 1
var _next := 0.0
var _free: Array[int] = []
var _rng := RandomNumberGenerator.new()


func build() -> void:
	_cols = maxi(int(size.x / CELL), 1)
	_rows = maxi(int(size.y / CELL), 1)
	_rng.seed = hash(position)
	_cells.clear()
	_free.clear()
	frame(size, Color("#5cc4f0", 0.5))
	for row in _rows:
		_free.append(_rng.randi() % _cols)
		for col in _cols:
			var at := Vector3((col - (_cols - 1) * 0.5 + (0.25 if row % 2 else -0.25)) * CELL, 0, (row - (_rows - 1) * 0.5) * CELL)
			var mark := cylinder(HIT, 0.02, ALARM, at + Vector3.UP * 0.05)
			mark.material_override = paint(ALARM, true)
			mark.visible = false
			var spike := node(at + Vector3.UP * height)
			cylinder(0.0, TALL, Color("#a8e4fa"), Vector3(0, TALL * 0.5, 0), spike, 0.45)
			spike.visible = Engine.is_editor_hint()
			_cells.append({"at": at, "mark": mark, "spike": spike, "drop": -1.0, "row": row, "col": col, "loud": false})


func step(_delta: float) -> void:
	var bodies := targets()
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if player and not player.is_respawning and _clock >= _next:
		var at := to_local(player.global_position)
		if absf(at.x) < size.x * 0.5 + 0.5 and absf(at.z) < size.y * 0.5 + 1.0 and absf(at.y) < 4.0:
			_next = _clock + period
			_wave()
	for cell in _cells:
		if cell["drop"] < 0.0:
			continue
		var left: float = cell["drop"] - _clock
		cell["mark"].scale = Vector3.ONE * clampf(1.0 - left / warn * 0.7, 0.3, 1.0)
		if left > FALL:
			continue
		var tip := height * (1.0 - pow(1.0 - maxf(left, 0.0) / FALL, 2.0))
		cell["spike"].visible = true
		cell["spike"].position = cell["at"] + Vector3.UP * tip
		for body in bodies:
			var way := to_local(body.global_position) - (cell["at"] as Vector3)
			if Vector2(way.x, way.z).length() < HIT and tip < way.y + 1.6 and tip + TALL > way.y:
				hurt(body, global_basis * Vector3(way.x, 0, way.z + 0.01), true, 4.0)
		if left <= 0.0:
			cell["drop"] = -1.0
			cell["mark"].visible = false
			cell["spike"].visible = false
			if cell["loud"]:
				sfx(SMASH, to_global(cell["at"]), -9.0)
				VfxPool.spawn_effect(12, to_global(cell["at"]) + Vector3.UP * 0.2)


func _wave() -> void:
	sfx(CRACK, global_position, -12.0)
	for row in _rows: # Чистая клетка сдвигается на одну: дойти до неё успеваешь всегда
		var shift := 1 if _rng.randf() < 0.5 else -1
		_free[row] = _free[row] + shift if _free[row] + shift >= 0 and _free[row] + shift < _cols else _free[row] - shift
		_free[row] = clampi(_free[row], 0, _cols - 1)
	var count := 0
	for cell in _cells:
		if cell["col"] == _free[cell["row"]] or _rng.randf() > thick or cell["drop"] >= 0.0:
			continue
		cell["drop"] = _clock + warn + _rng.randf() * 0.35
		cell["mark"].visible = true
		cell["loud"] = count % 4 == 0
		count += 1
