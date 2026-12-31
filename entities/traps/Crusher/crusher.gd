@tool
extends "res://entities/traps/trap.gd"

## Пресс. Дрожит и мигает рамка — вот-вот ударит. Давит и врагов, разбивает их броню.

const BLOCK := 1.4 ## Толщина плиты
const FALL := 0.15
const HOLD := 0.7
const RISE := 0.9
const WARNING := 0.7
const RATTLE := preload("res://assets/audio/sfx/water/stone_rattle.wav")
const IMPACT := preload("res://assets/audio/sfx/combat/slam_impact_02.wav")
const CALM := Color("#e8b93c")
const ALARM := Color("#e8433c")

@export var size := Vector2(3, 3)
@export var height := 4.0 ## Низ поднятой плиты
@export var period := 3.5
@export var delay := 0.0

var _block: Node3D
var _mark: StandardMaterial3D
var _phase := 0 # 0 ждёт, 1 замах, 2 падает, 3 лежит, 4 поднимается


func build() -> void:
	_mark = frame(size + Vector2(0.3, 0.3), CALM)
	for side: int in [-1, 1]:
		var x := side * (size.x * 0.5 + 0.35)
		box(Vector3(0.35, height + BLOCK + 0.6, 0.5), Color("#5d5488"), Vector3(x, (height + BLOCK + 0.6) * 0.5, 0))
	box(Vector3(size.x + 1.1, 0.35, 0.6), Color("#7b6fa8"), Vector3(0, height + BLOCK + 0.75, 0))
	_block = node(Vector3(0, height, 0))
	box(Vector3(size.x, BLOCK, size.y), Color("#8f86b8"), Vector3(0, BLOCK * 0.5, 0), _block)
	box(Vector3(size.x + 0.08, 0.28, size.y + 0.08), Color("#e8433c"), Vector3(0, 0.14, 0), _block)
	cylinder(0.22, 0.9, Color("#c9cfe0"), Vector3(0, BLOCK + 0.45, 0), _block)


func step(_delta: float) -> void:
	# Круг: замах, падение, лежит, подъём, ожидание
	var t := fposmod(_clock - delay, period)
	var phase := 0
	var low := height
	var shake := 0.0
	if t < WARNING:
		phase = 1
		shake = sin(_clock * 55.0) * 0.07
	elif t < WARNING + FALL:
		phase = 2
		low = height * (1.0 - pow((t - WARNING) / FALL, 2.0))
	elif t < WARNING + FALL + HOLD:
		phase = 3
		low = 0.0
	elif t < WARNING + FALL + HOLD + RISE:
		phase = 4
		low = height * (t - WARNING - FALL - HOLD) / RISE
	if phase != _phase:
		_phase = phase
		if phase == 1:
			sfx(RATTLE, _block.global_position, -6.0)
		elif phase == 3:
			sfx(IMPACT, global_position, -2.0)
	_block.position = Vector3(shake, low, 0)
	_mark.albedo_color = ALARM if phase in [2, 3] or (phase == 1 and fposmod(_clock, 0.2) < 0.12) else CALM
	if not phase in [2, 3]:
		return
	for body in targets():
		var at := to_local(body.global_position)
		if absf(at.x) > size.x * 0.5 + 0.2 or absf(at.z) > size.y * 0.5 + 0.2 or at.y < -0.8 or at.y > low + 0.3 or low > 1.8:
			continue
		var out := global_basis * Vector3(at.x, 0, at.z + 0.01)
		if body.has_method("armor_left") and body.armor_left() > 0:
			while body.armor_left() > 0: # Все горшки разом, как о стену
				body.crash(out.normalized())
			_safe[body.get_instance_id()] = _clock + COOLDOWN
		else:
			hurt(body, out, true, 6.0)
