@tool
extends "res://entities/traps/trap.gd"

## Шар выкатывается по дорожке вдоль -Z. Сначала появляется у начала и дрожит.

const RADIUS := 0.8
const SPEED := 6.0
const WARNING := 0.7
const RATTLE := preload("res://assets/audio/sfx/water/stone_rattle.wav")
const ROLL := preload("res://assets/audio/sfx/water/stone_crumble.wav")
const HIT := preload("res://assets/audio/sfx/combat/punch_hit_heavy_03.wav")

@export var path := 12.0
@export var period := 4.0
@export var delay := 0.0

var _ball: Node3D
var _spin: Node3D
var _phase := 0


func build() -> void:
	box(Vector3(RADIUS * 2.0, 0.03, path), Color("#e8b93c", 0.35), Vector3(0, 0.02, -path * 0.5))
	for side: int in [-1, 1]:
		box(Vector3(0.12, 0.12, path), Color("#5d5488"), Vector3(side * (RADIUS + 0.06), 0.06, -path * 0.5))
		box(Vector3(0.3, 1.9, 0.5), Color("#5d5488"), Vector3(side * (RADIUS + 0.2), 0.95, 0.3))
	box(Vector3(RADIUS * 2.0 + 0.7, 0.35, 0.6), Color("#e8433c"), Vector3(0, 2.0, 0.3))
	_ball = node(Vector3(0, RADIUS, 0))
	_spin = node(Vector3.ZERO, _ball)
	ball(RADIUS, Color("#b86fd0"), Vector3.ZERO, _spin)
	var band := TorusMesh.new()
	band.inner_radius = RADIUS - 0.08
	band.outer_radius = RADIUS + 0.06
	for axis: Vector3 in [Vector3.ZERO, Vector3(0, 0, PI * 0.5)]:
		part(band, paint(Color("#f4ecd8")), Vector3.ZERO, _spin).rotation = axis
	_ball.visible = Engine.is_editor_hint()


func step(delta: float) -> void:
	var t := fposmod(_clock - delay, period)
	var travel := minf(path / SPEED, period - WARNING - 0.1)
	var phase := 1 if t < WARNING else 2 if t < WARNING + travel else 0
	if phase != _phase:
		_phase = phase
		if phase == 1:
			sfx(RATTLE, global_position, -6.0)
		elif phase == 2:
			sfx(ROLL, global_position, -4.0)
	_ball.visible = phase != 0
	if phase == 0:
		return
	var z := 0.0
	var size := 1.0
	if phase == 1:
		size = minf(1.0, t / 0.3)
		_ball.position = Vector3(sin(_clock * 45.0) * 0.07, RADIUS, 0)
	else:
		z = -path * (t - WARNING) / travel
		size = minf(1.0, (path + z) / 0.8 + 0.3)
		_ball.position = Vector3(0, RADIUS * size, z)
		_spin.rotate_x(-path / travel / RADIUS * delta)
	_ball.scale = Vector3.ONE * size
	if phase != 2:
		return
	for body in targets():
		var at := to_local(body.global_position)
		if Vector2(at.x, at.z - z).length() < RADIUS + 0.3 and at.y < RADIUS * 2.0 - 0.2 and at.y > -0.8:
			if hurt(body, global_basis * Vector3(signf(at.x + 0.01) * 0.6, 0, -1), true, 4.0):
				sfx(HIT, body.global_position)
