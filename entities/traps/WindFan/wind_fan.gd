@tool
extends "res://entities/traps/trap.gd"

## Вентилятор дует вдоль -Z и сносит героя и врагов. Перед включением лопасти раскручиваются.

const DRIFT := 0.5 ## Снос, м/с на единицу force (бег героя — 6 м/с)
const HOWL := preload("res://assets/audio/sfx/enemies/blower_blow.wav")

@export var size := Vector3(4, 4, 8)
@export var force := 8.0
@export var on_time := 0.0 ## 0 — дует всегда
@export var off_time := 0.0

var _blades: Node3D
var _streaks: Array[MeshInstance3D] = []
var _spin := 0.0
var _howl := 0.0


func build() -> void:
	frame(Vector2(size.x, size.z), Color("#7fd4e8", 0.8), Vector3(0, 0, -size.z * 0.5))
	var radius := minf(size.x, size.y) * 0.45
	var hub := Vector3(0, radius + 0.2, 0.3)
	var rim := TorusMesh.new()
	rim.inner_radius = radius - 0.1
	rim.outer_radius = radius + 0.15
	part(rim, paint(Color("#5d5488")), hub).rotation.x = PI * 0.5
	box(Vector3(radius * 1.2, 0.35, 0.8), Color("#4a4468"), Vector3(0, 0.17, 0.3))
	_blades = node(hub)
	cylinder(0.25, 0.4, Color("#e8b93c"), Vector3.ZERO, _blades).rotation.x = PI * 0.5
	for i in 4:
		var blade := node(Vector3.ZERO, _blades)
		blade.rotation.z = i * PI * 0.5
		box(Vector3(radius * 0.4, radius * 0.85, 0.08), Color("#f4ecd8"), Vector3(0, radius * 0.48, 0), blade).rotation.y = 0.4
	_streaks.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var mat := paint(Color("#ffffff", 0.5), true)
	for i in 14:
		var streak := box(Vector3(0.05, 0.05, 0.9), Color.WHITE)
		streak.material_override = mat
		streak.position = Vector3(rng.randf_range(-0.45, 0.45) * size.x, rng.randf_range(0.15, 0.9) * size.y, -rng.randf() * size.z)
		_streaks.append(streak)


func step(delta: float) -> void:
	var on := true
	var warn := false
	if on_time > 0.0:
		var t := fposmod(_clock, on_time + off_time)
		on = t < on_time
		warn = not on and t > on_time + off_time - WARN
	_spin = move_toward(_spin, 18.0 if on else 6.0 if warn else 0.0, delta * 25.0)
	_blades.rotate_z(_spin * delta)
	var speed := force * DRIFT
	for streak in _streaks:
		streak.visible = on
		streak.position.z = -fposmod(-streak.position.z + delta * speed * 2.0, size.z)
	if not on:
		_howl = 0.0
		return
	_howl -= delta
	if _howl <= 0.0:
		_howl = 1.4
		sfx(HOWL, global_position, -14.0)
	var push := -global_basis.z.normalized() * speed * delta
	for body in targets():
		var at := to_local(body.global_position)
		if absf(at.x) < size.x * 0.5 and at.z < 0.0 and at.z > -size.z and at.y > -0.5 and at.y < size.y:
			if not (body is Player and (body.is_respawning or body.is_in_water)):
				body.move_and_collide(push)
