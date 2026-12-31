@tool
extends "res://entities/traps/trap.gd"

## Бревно на канатах качается поперёк X. Путь виден полосой на полу, перед проходом — свист.

const LOG_RADIUS := 0.6
const LOG_LENGTH := 2.4
const BOTTOM := 1.0 ## Центр бревна в нижней точке
const WHOOSH := preload("res://assets/audio/sfx/combat/punch_whoosh_heavy_02.wav")
const HIT := preload("res://assets/audio/sfx/combat/punch_hit_heavy_01.wav")

@export var height := 6.0 ## Высота подвеса
@export var swing := 60.0 ## Размах в одну сторону, градусы
@export var period := 3.0 ## Туда и обратно, с
@export var delay := 0.0

var _arm: Node3D
var _last_side := 0.0


func build() -> void:
	var rope := height - BOTTOM
	var reach := rope * sin(deg_to_rad(swing)) + LOG_RADIUS
	box(Vector3(reach * 2.0, 0.03, LOG_LENGTH), Color("#e8b93c", 0.45), Vector3(0, 0.02, 0))
	for side: int in [-1, 1]: # Столбы за краем размаха, уходят вниз и в бездну
		var x := side * (reach + 0.8)
		box(Vector3(0.6, height + 4.4, 0.6), Color("#7b6fa8"), Vector3(x, (height + 0.4 - 4.0) * 0.5, 0))
		box(Vector3(0.9, 0.3, 0.9), Color("#e8b93c"), Vector3(x, height + 0.55, 0))
	box(Vector3(reach * 2.0 + 2.2, 0.4, 0.4), Color("#5d5488"), Vector3(0, height + 0.2, 0))
	_arm = node(Vector3(0, height, 0))
	for z: float in [-0.8, 0.8]:
		cylinder(0.06, rope, Color("#e9dcb4"), Vector3(0, -rope * 0.5, z), _arm)
	var beam := node(Vector3(0, -rope, 0), _arm)
	cylinder(LOG_RADIUS, LOG_LENGTH, Color("#d9774a"), Vector3.ZERO, beam).rotation.x = PI * 0.5
	for z: float in [-1.0, 0.0, 1.0]:
		cylinder(LOG_RADIUS + 0.05, 0.22, Color("#4a5078"), Vector3(0, 0, z), beam).rotation.x = PI * 0.5


func step(_delta: float) -> void:
	var turn := TAU * (_clock - delay) / period
	var angle := deg_to_rad(swing) * sin(turn)
	var toward := signf(cos(turn)) # Куда летит по X
	_arm.rotation.z = angle
	# Свист в крайней точке: через четверть круга бревно будет посередине
	if toward != _last_side:
		_last_side = toward
		sfx(WHOOSH, to_global(Vector3(0, BOTTOM, 0)), -4.0)
	var rope := height - BOTTOM
	var center := Vector3(sin(angle) * rope, height - cos(angle) * rope, 0)
	for body in targets():
		var at := to_local(body.global_position)
		if absf(at.z) < LOG_LENGTH * 0.5 + 0.35 and absf(at.x - center.x) < LOG_RADIUS + 0.35 \
				and at.y < center.y + LOG_RADIUS and at.y + 1.6 > center.y - LOG_RADIUS:
			if hurt(body, global_basis * Vector3(toward, 0, 0), true):
				sfx(HIT, body.global_position)
