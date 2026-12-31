@tool
extends "res://entities/traps/trap.gd"

## Огромный ком катится по дороге сверху вниз во всю её ширину. Спастись — в нише или перекатом сквозь него.

const RUMBLE := preload("res://assets/audio/sfx/water/stone_crumble.wav")
const HIT := preload("res://assets/audio/sfx/combat/punch_hit_heavy_03.wav")

@export var route := PackedVector3Array() ## Путь сверху вниз, от места узла
@export var radius := 2.9
@export var speed := 9.0
@export var period := 6.0 ## Новый ком через столько секунд
@export var delay := 0.0

var _balls: Array[Node3D] = []
var _marks := PackedFloat32Array() ## Сколько метров пути до каждой точки
var _length := 0.0
var _rumble := 0.0


func build() -> void:
	_balls.clear()
	_marks = PackedFloat32Array([0.0])
	_length = 0.0
	for i in range(1, route.size()):
		_length += route[i].distance_to(route[i - 1])
		_marks.append(_length)
	if route.size() < 2:
		return
	for i in range(2, route.size() - 1, 3): # Красные чёрточки: здесь катится
		var way := (route[i] - route[i - 1]).normalized()
		var dash := box(Vector3(0.35, 0.03, 1.4), Color("#e8433c", 0.6), route[i] + Vector3.UP * 0.06)
		dash.basis = Basis.looking_at(way)
	for i in ceili(_length / speed / period):
		var holder := node()
		ball(radius, Color("#eef4fb"), Vector3.ZERO, holder)
		for turn: Vector3 in [Vector3.ZERO, Vector3(PI * 0.5, 0, 0), Vector3(0, 0, PI * 0.5)]:
			var band := TorusMesh.new()
			band.inner_radius = radius - 0.15
			band.outer_radius = radius + 0.06
			part(band, paint(Color("#8fb4dc")), Vector3.ZERO, holder).rotation = turn
		holder.visible = false
		_balls.append(holder)


func step(delta: float) -> void:
	_rumble -= delta
	var bodies := targets()
	for i in _balls.size():
		var time := fposmod(_clock - delay - i * period, period * _balls.size())
		var far := time * speed
		var view := _balls[i]
		view.visible = far < _length
		if not view.visible:
			continue
		var k := clampi(_marks.bsearch(far), 1, route.size() - 1)
		var way := (route[k] - route[k - 1]).normalized()
		var size := clampf(minf(far, _length - far) / 2.0, 0.1, 1.0)
		var spot := route[k - 1].lerp(route[k], inverse_lerp(_marks[k - 1], _marks[k], far))
		view.basis = Basis(way.cross(Vector3.UP).normalized(), -speed / radius * delta) * view.basis.orthonormalized()
		view.scale = Vector3.ONE * size
		view.position = spot + Vector3.UP * radius * size
		var here := to_global(spot)
		if _rumble <= 0.0:
			sfx(RUMBLE, here, -8.0)
		for body in bodies:
			var gap := body.global_position - here
			if gap.y > -1.0 and gap.y < radius * 1.8 and gap.slide(Vector3.UP).length() < radius * size + 0.25:
				if hurt(body, global_basis * way, true, 4.0):
					sfx(HIT, body.global_position)
	if _rumble <= 0.0:
		_rumble = 0.9
