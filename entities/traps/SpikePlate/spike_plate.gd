@tool
extends "res://entities/traps/trap.gd"

## Шипы из плиты. Перед выходом рамка краснеет, а кончики дрожат. Проходится по ритму, перекатом, прыжком.

const UP_HEIGHT := 0.8
const SOUND := preload("res://assets/audio/sfx/water/stone_rattle.wav")
const STRIKE := preload("res://assets/audio/sfx/combat/sword_whoosh_02.wav")
const CALM := Color("#e8b93c")
const ALARM := Color("#e8433c")

@export var size := Vector2(3, 3)
@export var period := 3.0 ## Полный круг, с
@export var up_time := 1.0 ## Сколько шипы стоят
@export var delay := 0.0 ## Сдвиг по кругу, с
@export var on_step := false ## Выскакивают через 0,6 с после шага

var _spikes: Node3D
var _mark: StandardMaterial3D
var _stepped := -1.0
var _phase := 0 # 0 покой, 1 замах, 2 шипы


func build() -> void:
	box(Vector3(size.x, 0.04, size.y), Color("#6d7385"), Vector3(0, 0.0, 0))
	_mark = frame(size, CALM)
	_spikes = node(Vector3(0, -UP_HEIGHT, 0))
	var nx := maxi(1, int(size.x / 0.75))
	var nz := maxi(1, int(size.y / 0.75))
	for i in nx:
		for k in nz:
			var at := Vector3((i + 0.5) / nx * size.x - size.x * 0.5, 0, (k + 0.5) / nz * size.y - size.y * 0.5)
			cylinder(0.16, 0.03, Color("#343746"), at + Vector3(0, 0.035, 0))
			cylinder(0.13, UP_HEIGHT, Color("#dfe6f2"), at + Vector3(0, UP_HEIGHT * 0.5, 0), _spikes, 0.0)
	_spikes.visible = Engine.is_editor_hint()
	if Engine.is_editor_hint():
		_spikes.position.y = 0.0


func step(delta: float) -> void:
	var phase := _current_phase()
	if phase != _phase:
		_phase = phase
		if phase == 1:
			sfx(SOUND, global_position, -10.0)
		elif phase == 2:
			sfx(STRIKE, global_position)
	_mark.albedo_color = ALARM if phase == 2 or (phase == 1 and fposmod(_clock, 0.2) < 0.12) else CALM
	var height := -UP_HEIGHT
	if phase == 1:
		height = -UP_HEIGHT + 0.14 + sin(_clock * 60.0) * 0.03
	elif phase == 2:
		height = 0.0
	_spikes.position.y = move_toward(_spikes.position.y, height, delta * 12.0)
	_spikes.visible = _spikes.position.y > -UP_HEIGHT + 0.01
	if phase != 2:
		return
	for body in targets():
		var at := to_local(body.global_position)
		if _inside(at) and at.y < UP_HEIGHT - 0.1:
			hurt(body, global_basis * Vector3(at.x, 0, at.z + 0.01))


func _inside(at: Vector3) -> bool:
	return absf(at.x) < size.x * 0.5 and absf(at.z) < size.y * 0.5 and at.y > -0.8


func _current_phase() -> int:
	if not on_step:
		var t := fposmod(_clock - delay, period)
		return 1 if t < WARN else 2 if t < WARN + up_time else 0
	if _stepped >= 0.0:
		var since := _clock - _stepped
		if since < WARN:
			return 1
		if since < WARN + up_time:
			return 2
		if since < WARN + up_time + 0.8: # Отдых, чтобы успеть сойти
			return 0
		_stepped = -1.0
	for body in targets():
		var at := to_local(body.global_position)
		if _inside(at) and at.y < 0.3:
			_stepped = _clock
			return 1
	return 0
