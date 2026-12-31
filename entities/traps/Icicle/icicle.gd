@tool
extends "res://entities/traps/trap.gd"

## Сосулька ждёт наверху. Кто встал под ней — дрожит, краснеет метка, потом падает.

const SIZE := 1.6
const TRIGGER := 1.2
const GRAVITY := 30.0
const CRACK := preload("res://assets/audio/sfx/glass/glass_break_01.wav")
const SMASH := preload("res://assets/audio/sfx/glass/glass_break_03.wav")
const CALM := Color("#5cc4f0", 0.35)
const ALARM := Color("#e8433c", 0.65)

@export var height := 6.0 ## Где висит остриё
@export var respawn := 4.0

var _spike: Node3D
var _mark: StandardMaterial3D
var _state := 0 # 0 висит, 1 дрожит, 2 падает, 3 разбита
var _time := 0.0


func build() -> void:
	var mark := cylinder(0.9, 0.02, Color.WHITE, Vector3(0, 0.02, 0))
	_mark = paint(CALM, true)
	mark.material_override = _mark
	ball(0.8, Color("#8f86b8"), Vector3(0, height + SIZE + 0.2, 0)).scale.y = 0.45
	_spike = node(Vector3(0, height, 0))
	cylinder(0.0, SIZE, Color("#a8e4fa"), Vector3(0, SIZE * 0.5, 0), _spike, 0.45)
	cylinder(0.0, SIZE * 0.55, Color("#d8f6ff"), Vector3(0.35, SIZE * 0.72, 0.15), _spike, 0.2)
	cylinder(0.0, SIZE * 0.45, Color("#d8f6ff"), Vector3(-0.32, SIZE * 0.78, -0.2), _spike, 0.18)


func step(delta: float) -> void:
	_time += delta
	match _state:
		0:
			_spike.scale = _spike.scale.move_toward(Vector3.ONE, delta * 2.0)
			for body in targets():
				var at := to_local(body.global_position)
				if Vector2(at.x, at.z).length() < TRIGGER and at.y < height and at.y > -1.0 and _spike.scale.x >= 1.0:
					_next(1)
					sfx(CRACK, _spike.global_position, -10.0)
					return
		1:
			_spike.position = Vector3(sin(_clock * 50.0) * 0.08, height, cos(_clock * 43.0) * 0.08)
			_mark.albedo_color = ALARM
			if _time >= WARN:
				_next(2)
		2:
			var tip := height - 0.5 * GRAVITY * _time * _time
			_spike.position = Vector3(0, maxf(tip, 0.0), 0)
			for body in targets():
				var at := to_local(body.global_position)
				if Vector2(at.x, at.z).length() < 0.85 and tip < at.y + 1.6 and tip + SIZE > at.y:
					hurt(body, global_basis * Vector3(at.x, 0, at.z + 0.01), true, 4.0)
			if tip <= 0.0:
				_next(3)
				_spike.visible = false
				_mark.albedo_color = CALM
				sfx(SMASH, global_position, -4.0)
				VfxPool.spawn_effect(12, global_position + Vector3.UP * 0.3)
		3:
			if _time >= respawn:
				_next(0)
				_spike.visible = true
				_spike.position = Vector3(0, height, 0)
				_spike.scale = Vector3.ONE * 0.05


func _next(state: int) -> void:
	_state = state
	_time = 0.0
