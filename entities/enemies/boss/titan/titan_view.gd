extends Node3D

## Вид Титана: заглушка из простых форм по концепту titan_B.png — кирпичная печь с решёткой, трубой и тёмными руками.
## Логика (titan.gd) зовёт только то, что описано здесь, и ничего не знает о мешах:
## замена модели — новый узел View с теми же полями и методами.
## Каждый кадр логика ставит hands (точки кулаков в мире), palm (ладонь плашмя на полу) и lean (0 прямо, 1 наклонился решёткой вперёд).

enum Heat { HOT, FROZEN, CORE, THAW, CALM }

const SHAPES := preload("res://entities/enemies/boss/titan/titan_shapes.gd")
const PLATES := 12 ## Плиты корки: по одной на очко прочности
const BELLY := 2.6 ## Радиус печи
const WAIST := 1.2 ## Здесь она наклоняется
const MIDDLE := 2.2 ## Середина печи над поясом
const BRICK := { Heat.HOT: Color("#a04432"), Heat.FROZEN: Color("#2f323d"), Heat.CORE: Color("#6b3a36"), Heat.THAW: Color("#7d3d33"), Heat.CALM: Color("#4a4c58") }
const SEAM := { Heat.HOT: Color("#c25c40"), Heat.FROZEN: Color("#3f4452"), Heat.CORE: Color("#85483f"), Heat.THAW: Color("#99503f"), Heat.CALM: Color("#5e616e") }
const GLOW := { Heat.HOT: Color("#ffb02e"), Heat.FROZEN: Color("#565d70"), Heat.CORE: Color("#ff7a2a"), Heat.THAW: Color("#ffb02e"), Heat.CALM: Color("#3c3e4a") }
const HEARTH := { Heat.HOT: Color("#e8561e"), Heat.FROZEN: Color("#14151c"), Heat.CORE: Color("#c23a16"), Heat.THAW: Color("#a83c18"), Heat.CALM: Color("#1c1d26") }

var hands: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var palm: Array[bool] = [false, false]
var lean := 0.0
var legs := false: ## Вылез из чаши
	set(value):
		legs = value
		if is_node_ready():
			_bowl.visible = not value
			_legs.visible = value
var mouth: Vector3: ## Откуда летит плевок
	get: return _spine.to_global(Vector3(0, MIDDLE, 3.2))

var _heat := Heat.HOT
var _brick := SHAPES.paint(BRICK[Heat.HOT])
var _seam := SHAPES.paint(SEAM[Heat.HOT])
var _rock := SHAPES.paint(Color("#35323c"))
var _iron := SHAPES.paint(Color("#5b5a66"))
var _glow := SHAPES.paint(GLOW[Heat.HOT], true)
var _hearth := SHAPES.paint(HEARTH[Heat.HOT], true)
var _fire := SHAPES.paint(Color("#ffd94a"), true)
var _core_paint := SHAPES.paint(Color("#fff4b8"), true)
var _crust_paint := SHAPES.paint(Color("#7e8aa0"))
var _smoke_paint := SHAPES.paint(Color("#b9b6bd"))
var _flash := 0.0
var _lean := 0.0
var _gape := 0.0
var _open := 0.0
var _clock := 0.0
var _spine: Node3D
var _grate: Node3D
var _core: MeshInstance3D
var _bowl: Node3D
var _legs: Node3D
var _anvil: Node3D
var _arms: Array[Dictionary] = []
var _plates: Array[MeshInstance3D] = []
var _flames: Array[MeshInstance3D] = []
var _smoke: Array[MeshInstance3D] = []


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_bowl = _group(self)
	SHAPES.tube(_bowl, 2.9, 3.4, 1.3, _rock, Vector3(0, 0.65, 0), 20)
	SHAPES.tube(_bowl, 3.05, 3.05, 0.1, _glow, Vector3(0, 1.3, 0), 20)
	_legs = _group(self)
	for side: float in [-1.0, 1.0]:
		SHAPES.box(_legs, Vector3(1.2, 1.1, 1.2), _brick, Vector3(side * 1.1, 0.95, 0))
		SHAPES.box(_legs, Vector3(1.5, 0.55, 1.8), _iron, Vector3(side * 1.1, 0.28, 0.2))
	_legs.visible = legs
	_bowl.visible = not legs

	_spine = _group(self, Vector3(0, WAIST, 0))
	_build_belly()
	_build_face()
	for side: float in [1.0, -1.0]: # 0 — левая рука, +X
		_arms.append(_build_arm(side))
	_build_crust()
	_anvil = _group(self)
	SHAPES.box(_anvil, Vector3(0.6, 0.5, 0.5), _iron, Vector3(0, 0.25, 0))
	SHAPES.box(_anvil, Vector3(1.6, 0.4, 0.7), _iron, Vector3(0, 0.65, 0))
	_anvil.visible = false


# Точка на печи: turn вокруг (0 — вперёд), rise над серединой, в радианах
func _on_belly(turn: float, rise: float, out := 0.0) -> Vector3:
	return Vector3(sin(turn) * cos(rise), sin(rise), cos(turn) * cos(rise)) * (BELLY + out) + Vector3.UP * MIDDLE


func _build_belly() -> void:
	SHAPES.ball(_spine, BELLY, _brick, Vector3(0, MIDDLE, 0))
	for row in 6: # Кладка: кирпичи вразбежку, спереди место под решётку
		var rise := -0.85 + row * 0.36
		var count := maxi(int(11 * cos(rise)), 5)
		for i in count:
			var turn := TAU * (i + 0.5 * (row % 2)) / count
			if absf(angle_difference(0.0, turn)) < 0.85:
				continue
			var brick := SHAPES.box(_spine, Vector3(1.0, 0.5, 0.2), _seam if (i + row) % 3 else _brick, _on_belly(turn, rise, -0.02))
			brick.basis = Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -rise)
	SHAPES.tube(_spine, 2.68, 2.68, 0.45, _iron, Vector3(0, MIDDLE, 0), 24) # Обруч
	SHAPES.tube(_spine, 0.95, 0.8, 0.7, _iron, Vector3(0, MIDDLE + 2.6, -0.5))
	SHAPES.tube(_spine, 0.7, 0.62, 1.0, _brick, Vector3(0, MIDDLE + 3.4, -0.5))
	SHAPES.tube(_spine, 0.85, 0.85, 0.35, _iron, Vector3(0, MIDDLE + 4.0, -0.5))
	for i in 5:
		_smoke.append(SHAPES.ball(self, 0.7, _smoke_paint))


func _build_face() -> void:
	var front := _group(_spine, Vector3(0, MIDDLE - 0.25, 0))
	var drum := SHAPES.tube(front, 1.75, 1.75, 1.1, _iron, Vector3(0, 0, 2.15), 20)
	drum.rotation.x = PI * 0.5
	var back := SHAPES.tube(front, 1.45, 1.45, 0.06, _hearth, Vector3(0, 0, 2.71), 20)
	back.rotation.x = PI * 0.5
	for i in 12: # Камни рамы
		var turn := TAU * i / 12.0
		var stone := SHAPES.box(front, Vector3(0.78, 0.4, 0.4), _iron, Vector3(sin(turn) * 1.62, cos(turn) * 1.62, 2.75))
		stone.rotation.z = -turn
	for i in 5:
		var tall: float = [0.9, 1.5, 2.1, 1.6, 1.0][i]
		var flame := SHAPES.tube(front, 0.36, 0.0, 1.0, _glow if i % 2 else _fire, Vector3(-0.9 + i * 0.45, -1.0 + tall * 0.5, 2.8), 5)
		flame.scale = Vector3(1.0, tall, 0.3)
		_flames.append(flame)
	_core = SHAPES.ball(front, 0.95, _core_paint, Vector3(0, 0, 2.75))
	_core.visible = false
	_grate = _group(front, Vector3(-1.5, 0, 3.0)) # Петля слева
	for i in 3:
		var at := (i - 1) * 0.72
		var long := 2.0 * sqrt(1.5 * 1.5 - at * at)
		SHAPES.box(_grate, Vector3(0.15, long, 0.14), _iron, Vector3(1.5 + at, 0, 0))
		if i != 1:
			SHAPES.box(_grate, Vector3(long, 0.15, 0.16), _iron, Vector3(1.5, at, 0.04))
	for side: float in [-1.0, 1.0]:
		var spot := _on_belly(side * 0.36, 0.74, 0.0)
		var eye := SHAPES.ball(_spine, 0.46, _glow, spot)
		eye.scale = Vector3(1.0, 0.75, 0.6)
		SHAPES.ball(_spine, 0.15, _rock, spot + Vector3(-side * 0.08, -0.02, 0.3))
		var brow := SHAPES.box(_spine, Vector3(1.15, 0.32, 0.5), _rock, spot + Vector3(0, 0.36, 0.2))
		brow.rotation.z = side * 0.45


func _build_arm(side: float) -> Dictionary:
	var shoulder := _group(_spine, Vector3(side * 2.75, MIDDLE + 0.75, 0.2))
	SHAPES.ball(shoulder, 0.95, _rock)
	_crack(shoulder, Vector3(side * 0.5, 0.2, 0.8), 0.9)
	var fist := _group(self)
	var closed := SHAPES.box(fist, Vector3(2.0, 1.7, 2.0), _rock)
	_crack(closed, Vector3(0.1, 0.1, 1.0), 1.2)
	_crack(closed, Vector3(1.0, 0.1, 0.0), 1.1, PI * 0.5)
	_crack(closed, Vector3(-1.0, 0.1, 0.0), 1.1, PI * 0.5)
	SHAPES.box(closed, Vector3(1.7, 1.75, 0.3), _iron, Vector3(0, 0.1, -1.0))
	var open := SHAPES.box(fist, Vector3(1.0, 1.0, 3.2), _rock)
	SHAPES.box(open, Vector3(1.04, 0.2, 3.24), _glow, Vector3(0, -0.35, 0))
	return {
		"side": side, "shoulder": shoulder, "fist": fist, "closed": closed, "open": open,
		"upper": SHAPES.tube(self, 0.55, 0.7, 1.0, _rock, Vector3.ZERO, 7),
		"fore": SHAPES.tube(self, 0.75, 0.55, 1.0, _rock, Vector3.ZERO, 7),
		"veins": [SHAPES.tube(self, 0.74, 0.66, 1.0, _glow, Vector3.ZERO, 7), SHAPES.tube(self, 0.8, 0.74, 1.0, _glow, Vector3.ZERO, 7)],
	}


# Трещина с лавой: три луча из одной точки
func _crack(parent: Node3D, at: Vector3, long: float, yaw := 0.0) -> void:
	var star := _group(parent, at)
	star.rotation.y = yaw
	for i in 3:
		var turn := TAU * i / 3.0 + 0.4
		var ray := SHAPES.box(star, Vector3(0.12, long * 0.6, 0.1), _glow, Vector3(-sin(turn), cos(turn), 0) * long * 0.3)
		ray.rotation.z = turn


func _build_crust() -> void:
	for i in PLATES: # Восемь на печи, по две на кулаках
		var plate: MeshInstance3D
		if i % 3 < 2:
			var side := 1.0 if i % 2 else -1.0
			var turn := side * (0.95 + (i % 4) * 0.12)
			var rise := -0.6 + (i / 3) * 0.42
			plate = SHAPES.box(_spine, Vector3(1.3, 1.1, 0.4), _crust_paint, _on_belly(turn, rise, 0.1))
			plate.basis = Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -rise) * Basis(Vector3.BACK, (i % 5 - 2) * 0.12)
		else:
			plate = SHAPES.box(_arms[(i / 3) % 2].fist, Vector3(1.1, 0.35, 2.2), _crust_paint, Vector3(0.55 if i < 6 else -0.55, 0.9, 0))
		plate.visible = false
		_plates.append(plate)


func _group(parent: Node3D, pos := Vector3.ZERO) -> Node3D:
	var out := Node3D.new()
	out.position = pos
	parent.add_child(out)
	return out


## Раскалён, застыл (огонь погас), ядро открыто (решётка настежь), разогревается, остыл навсегда
func set_heat(heat: Heat) -> void:
	_heat = heat
	_core.visible = heat == Heat.CORE
	_anvil.visible = heat == Heat.CALM
	if heat != Heat.FROZEN:
		for plate in _plates:
			plate.visible = false


## Сколько корки цело, 0..1: лишние плиты отваливаются
func set_crust(share: float) -> void:
	var left := ceili(share * PLATES)
	for i in PLATES:
		if i < left:
			_plates[i].visible = true
		elif _plates[i].visible:
			_plates[i].visible = false
			_drop_plate(_plates[i])


func flash() -> void:
	_flash = 1.0


## Огонь рвётся из-за решётки: сейчас плюнет или зарычит
func gape(time: float) -> void:
	_gape = time


func _drop_plate(plate: MeshInstance3D) -> void:
	var piece := SHAPES.part(get_parent().get_parent(), plate.mesh, _crust_paint)
	piece.global_transform = plate.global_transform
	var away := (plate.global_position - global_position).slide(Vector3.UP).normalized() * 2.5
	var land := piece.global_position + away
	land.y = global_position.y + 0.1
	var fall := piece.create_tween().set_parallel()
	fall.tween_property(piece, "global_position", land, 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fall.tween_property(piece, "rotation", piece.rotation + Vector3(3, 1, 4), 0.6)
	fall.chain().tween_property(piece, "scale", Vector3.ONE * 0.01, 0.5).set_delay(0.8)
	fall.chain().tween_callback(piece.queue_free)


func _process(delta: float) -> void:
	_clock += delta
	_flash = move_toward(_flash, 0.0, delta * 6.0)
	_gape = maxf(_gape - delta, 0.0)
	_lean = lerpf(_lean, lean, 1.0 - exp(-7.0 * delta))
	var ease_in := 1.0 - exp(-8.0 * delta)
	var pulse := 0.5 + 0.5 * sin(_clock * (14.0 if _heat == Heat.THAW else 3.0))
	_blend(_brick, BRICK, ease_in, _flash)
	_blend(_seam, SEAM, ease_in, _flash)
	_glow.albedo_color = _glow.albedo_color.lerp((GLOW[_heat] as Color).darkened(0.25 * pulse), ease_in)
	_blend(_hearth, HEARTH, ease_in, 0.0)
	_core.scale = Vector3.ONE * (1.0 + 0.12 * sin(_clock * 12.0))
	_open = lerpf(_open, 1.0 if _heat == Heat.CORE else 0.0, ease_in)
	_grate.rotation.y = -_open * 2.1
	var burning := _heat == Heat.HOT or _heat == Heat.THAW
	for i in _flames.size():
		_flames[i].visible = burning
		var wave := 1.0 + 0.2 * sin(_clock * 9.0 + i * 1.7)
		_flames[i].scale.z = 1.6 if _gape > 0.0 else 0.3
		_flames[i].scale.x = wave * (1.4 if _gape > 0.0 else 1.0)
	for i in _smoke.size():
		var part := fposmod(_clock * 0.35 + i / 5.0, 1.0)
		_smoke[i].visible = burning
		_smoke[i].global_position = _spine.to_global(Vector3(0, MIDDLE + 4.2, -0.5)) + Vector3(sin(part * 5.0 + i) * 0.4 + part, part * 3.0, 0)
		_smoke[i].scale = Vector3.ONE * maxf(sin(part * PI) * 1.2, 0.02)
	_spine.rotation.x = _lean * 0.6
	_spine.position.y = WAIST + (0.04 * sin(_clock * 2.0) if burning else 0.0)
	for i in 2:
		_place_arm(i)
	if _anvil.visible:
		_anvil.global_position = hands[0] + Vector3.UP * 0.5


func _blend(paint: StandardMaterial3D, colors: Dictionary, weight: float, white: float) -> void:
	paint.albedo_color = paint.albedo_color.lerp((colors[_heat] as Color).lerp(Color.WHITE, white * 0.8), weight if white < 0.5 else 1.0)


func _place_arm(index: int) -> void:
	var arm := _arms[index]
	var from: Vector3 = arm.shoulder.global_position
	var to := hands[index]
	var way := to - from
	var flat := way.slide(Vector3.UP)
	var elbow: Vector3
	if palm[index]: # Предплечье лежит на полу почти от самой чаши
		elbow = Vector3(global_position.x, to.y + 0.1, global_position.z) + flat.normalized() * 4.4
	else:
		var out: Vector3 = global_basis.x * arm.side
		elbow = from.lerp(to, 0.5) + out * 0.8 + Vector3.UP * clampf(5.0 - way.length() * 0.3, 0.3, 1.6)
	_stretch(arm.upper, from, elbow)
	_stretch(arm.fore, elbow, to)
	_stretch(arm.veins[0], elbow.lerp(to, 0.3), elbow.lerp(to, 0.35))
	_stretch(arm.veins[1], elbow.lerp(to, 0.08), elbow.lerp(to, 0.13))
	arm.fist.global_position = to
	if flat.length() > 0.1:
		arm.fist.global_rotation = Vector3(0, atan2(flat.x, flat.z), 0)
	arm.closed.visible = not palm[index]
	arm.open.visible = palm[index]


static func _stretch(mesh: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var way := to - from
	var up := way.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	mesh.global_transform = Transform3D(Basis(side, up * maxf(way.length(), 0.05), side.cross(up)), (from + to) * 0.5)
