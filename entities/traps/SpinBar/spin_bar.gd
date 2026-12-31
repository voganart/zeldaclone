@tool
extends "res://entities/traps/trap.gd"

## Балка крутится вокруг столба. Низкая (оранжевая) — перепрыгни, высокая (синяя) — перекатись под ней.

const RADIUS := 0.22
const LOW_Y := 0.45
const HIGH_Y := 1.35
const WHOOSH := preload("res://assets/audio/sfx/combat/punch_whoosh_heavy_01.wav")

@export var length := 5.0 ## Плечо в каждую сторону
@export var speed := 60.0 ## Градусов в секунду
@export var high := false

var _rotor: Node3D
var _half := 0


func build() -> void:
	var y := HIGH_Y if high else LOW_Y
	var tint := Color("#4f7ee8") if high else Color("#f08a32")
	var mesh := TorusMesh.new()
	mesh.inner_radius = length - 0.15
	mesh.outer_radius = length
	mesh.rings = 48
	mesh.ring_segments = 3
	part(mesh, paint(Color(tint, 0.6), true), Vector3(0, 0.02, 0)).scale.y = 0.15
	cylinder(0.4, y + 0.55, Color("#5d5488"), Vector3(0, (y + 0.55) * 0.5, 0))
	ball(0.3, Color("#e8b93c"), Vector3(0, y + 0.75, 0))
	_rotor = node(Vector3(0, y, 0))
	cylinder(RADIUS, length * 2.0, tint, Vector3.ZERO, _rotor).rotation.z = PI * 0.5
	for side: int in [-1, 1]:
		ball(RADIUS + 0.12, Color("#e8433c"), Vector3(side * length, 0, 0), _rotor)
		for i in int(length) - 1:
			cylinder(RADIUS + 0.02, 0.2, Color("#f4ecd8"), Vector3(side * (i + 1.2), 0, 0), _rotor).rotation.z = PI * 0.5


func step(delta: float) -> void:
	_rotor.rotate_y(deg_to_rad(speed) * delta)
	var half := int(floorf(_clock * absf(speed) / 180.0))
	if half != _half:
		_half = half
		sfx(WHOOSH, global_position, -10.0)
	var arm := Vector3.RIGHT.rotated(Vector3.UP, _rotor.rotation.y)
	for body in targets():
		var at := to_local(body.global_position)
		var flat := Vector3(at.x, 0, at.z)
		var along := flat.dot(arm)
		var aside := flat - arm * along
		if absf(along) > length + 0.3 or absf(along) < 0.4 or aside.length() > RADIUS + 0.3:
			continue
		if at.y < -0.8 or at.y > (HIGH_Y + 0.15 if high else LOW_Y + 0.15):
			continue
		# Отбрасывает туда, куда метёт балка
		var sweep := Vector3.UP.cross(arm * signf(along)) * signf(speed)
		hurt(body, global_basis * sweep)
