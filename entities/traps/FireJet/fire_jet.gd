@tool
extends "res://entities/traps/trap.gd"

## Струя вдоль -Z. Перед выбросом из сопла идёт дымок и оно разгорается.

const NOZZLE := 0.7 ## Высота струи
const HALF := 0.6
const HISS := preload("res://assets/audio/sfx/enemies/blower_inhale.wav")
const BLOW := preload("res://assets/audio/sfx/enemies/blower_blow.wav")
const COLORS := {
	"fire": [Color("#ff8a2a"), Color("#ffd23c")],
	"steam": [Color("#d8e4f2"), Color("#ffffff")],
	"ice": [Color("#5cc4f0"), Color("#d4f4ff")],
}

@export var length := 5.0
@export var on_time := 1.2
@export var off_time := 1.8
@export var delay := 0.0
@export_enum("fire", "steam", "ice") var kind := "fire"

var _puffs: Array[MeshInstance3D] = []
var _smoke: Array[MeshInstance3D] = []
var _mouth: StandardMaterial3D
var _phase := 0 # 0 покой, 1 замах, 2 бьёт


func build() -> void:
	var tint: Color = COLORS[kind][0]
	box(Vector3(HALF * 2.0, 0.03, length), Color(tint, 0.35), Vector3(0, 0.02, -length * 0.5))
	box(Vector3(0.9, NOZZLE + 0.2, 0.7), Color("#5d5488"), Vector3(0, (NOZZLE + 0.2) * 0.5, 0.35))
	var ring := cylinder(0.3, 0.25, tint, Vector3(0, NOZZLE, -0.05))
	ring.rotation.x = PI * 0.5
	_mouth = ring.material_override
	_puffs.clear()
	_smoke.clear()
	var count := maxi(4, int(length * 2.5))
	for i in count:
		var k := float(i) / (count - 1)
		var puff := ball(lerpf(0.22, 0.55, k), tint, Vector3(0, NOZZLE, -0.3 - k * (length - 0.7)))
		puff.material_override = paint(Color(COLORS[kind][i % 2], 0.8), true)
		puff.visible = Engine.is_editor_hint()
		_puffs.append(puff)
	for i in 3:
		var smoke := ball(0.14, tint)
		smoke.material_override = paint(Color(COLORS[kind][1], 0.7), true)
		smoke.visible = false
		_smoke.append(smoke)


func step(_delta: float) -> void:
	var period := on_time + off_time
	var t := fposmod(_clock - delay, period)
	var phase := 2 if t < on_time else 1 if t > period - WARN else 0
	if phase != _phase:
		_phase = phase
		if phase == 1:
			sfx(HISS, global_position, -8.0)
		elif phase == 2:
			sfx(BLOW, global_position, -4.0)
	var tint: Color = COLORS[kind][0]
	_mouth.albedo_color = Color.WHITE if phase == 1 and fposmod(_clock, 0.2) < 0.1 else tint
	# Струя выстреливает от сопла и так же уходит
	var reach := clampf(t / 0.15, 0.0, 1.0) if phase == 2 else 0.0
	for i in _puffs.size():
		var puff := _puffs[i]
		puff.visible = phase == 2 and float(i) / _puffs.size() <= reach
		puff.scale = Vector3.ONE * (1.0 + sin(_clock * 25.0 + i * 1.7) * 0.18)
		puff.position.x = sin(_clock * 17.0 + i * 2.3) * 0.08
	for i in _smoke.size():
		var k := fposmod(_clock * 2.0 + i / 3.0, 1.0)
		_smoke[i].visible = phase == 1
		_smoke[i].position = Vector3(sin(i * 2.0 + _clock * 4.0) * 0.15, NOZZLE + k * 0.6, -0.25 - k * 0.5)
		_smoke[i].scale = Vector3.ONE * (0.6 + k)
	if phase != 2:
		return
	for body in targets():
		var at := to_local(body.global_position)
		if absf(at.x) < HALF + 0.25 and at.z < 0.0 and at.z > -length * reach - 0.2 and at.y < NOZZLE + 0.6 and at.y > -1.2:
			hurt(body, global_basis * Vector3(signf(at.x + 0.01), 0, -0.3))
