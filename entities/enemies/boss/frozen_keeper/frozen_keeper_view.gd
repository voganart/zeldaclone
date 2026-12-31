extends Node3D

## Вид Хранителя из простых форм по концепту frozen_keeper_C.png: сгорбленный старик в пледах, посох с фонарём, щит из круглой двери.
## Логика (frozen_keeper.gd) ставит pose и shield и зовёт методы. Замена модели — новый узел View с теми же полями.

const SHAPES := preload("res://entities/enemies/boss/titan/titan_shapes.gd")
const TOON := preload("res://assets/models/characters/garden_monsters/garden_palette.tres")
const SMOOTH := preload("res://common/utils/smooth_outline.gd")
const SHIELD_SIZE := 0.8
## Поза: высота таза, наклон спины, голова, рука с посохом (x, z), рука со щитом (x, z)
const POSES := {
	&"stand": [0.0, 0.22, -0.12, Vector2(-0.15, 0.12), Vector2(-0.35, -0.1)],
	&"walk": [0.0, 0.32, -0.2, Vector2(-0.3, 0.12), Vector2(-0.55, -0.05)],
	&"raise": [0.06, -0.12, 0.1, Vector2(-2.3, 0.1), Vector2(-0.3, -0.35)],
	&"slam": [-0.22, 0.6, -0.4, Vector2(-1.0, 0.05), Vector2(-0.2, -0.5)],
	&"brace": [-0.2, 0.1, -0.1, Vector2(0.3, 0.3), Vector2(-0.75, 0.35)],
	&"bash": [-0.1, 0.5, -0.3, Vector2(0.5, 0.35), Vector2(-1.5, 0.45)],
	&"slide": [-0.4, 0.75, -0.6, Vector2(0.9, 0.5), Vector2(0.8, -0.6)],
	&"stun": [-0.5, 0.95, 0.3, Vector2(-0.5, 0.75), Vector2(-0.4, -0.8)],
	&"sit": [-0.62, 0.4, 0.15, Vector2(-0.45, 0.2), Vector2(-0.6, -0.1)],
	&"calm": [0.0, 0.12, 0.0, Vector2(-0.12, 0.12), Vector2(0.0, -0.12)],
	&"reach": [0.0, 0.2, -0.1, Vector2(-0.12, 0.12), Vector2(-1.5, 0.2)],
}

var pose := &"sit"
var shield := true:
	set(value):
		shield = value
		if _shield:
			_shield.visible = value
var plates: Array[Node3D] = []
var is_calm := false

var _paints: Array[ShaderMaterial] = []
var _cold: Array[Color] = []
var _warm: Array[Color] = []
var _eyes := SHAPES.paint(Color("#a8f0ff"), true)
var _light := SHAPES.paint(Color("#ffe9a0"), true)
var _glass := SHAPES.paint(Color(0.72, 0.93, 1.0, 0.45))
var _coat := _toon("#7d88a8", "#6f6a72")
var _plaid := _toon("#84a9c4", "#a8554c")
var _plaid_dark := _toon("#5d7a9c", "#743c48")
var _plaid_line := _toon("#a9c8d6", "#e3b56a")
var _scarf := _toon("#7fb3bd", "#5d9c94")
var _hood := _toon("#939cba", "#8a7a74")
var _skin := _toon("#717c9c", "#d9a184")
var _beard := _toon("#dff4ff", "#eee8e0")
var _wood := _toon("#8a5f48", "#96684c")
var _iron := _toon("#7d8398", "#80808c")
var _ice := _toon("#a6e2f8", "#a6e2f8")
var _frost: Array[Node3D] = [] ## Лёд на одежде: сойдёт после победы
var _hips: Node3D
var _spine: Node3D
var _head: Node3D
var _staff_arm: Node3D
var _staff: Node3D
var _shield_arm: Node3D
var _shield: Node3D
var _boots: Array[Node3D] = []
var _now: Array = POSES[&"sit"].duplicate()
var _flash := 0.0
var _melt := 0.0
var _clock := 0.0
var _shiver := 0.0


func _toon(cold: String, warm: String) -> ShaderMaterial:
	var paint: ShaderMaterial = TOON.duplicate()
	paint.set_shader_parameter("albedo_texture", null)
	paint.set_shader_parameter("albedo", Color(cold))
	paint.next_pass = null
	_paints.append(paint)
	_cold.append(Color(cold))
	_warm.append(Color(warm))
	return paint


func _ready() -> void:
	_hips = _group(self, Vector3(0, 0.75, 0))
	for side: float in [-1.0, 1.0]:
		var boot := _group(self, Vector3(side * 0.36, 0, 0))
		SHAPES.box(boot, Vector3(0.4, 0.34, 0.75), _wood, Vector3(0, 0.17, 0.12))
		SHAPES.tube(boot, 0.2, 0.2, 0.5, _wood, Vector3(0, 0.5, 0), 7)
		_boots.append(boot)
	_spine = _group(_hips)
	_build_body()
	_build_head()
	_build_staff()
	_build_shield()
	_build_plates()
	for joint: Node3D in [_boots[0], _boots[1], _spine, _head, _staff_arm, _staff, _shield_arm, _shield] + _frost + plates:
		_outline(joint)


func _group(parent: Node3D, pos := Vector3.ZERO) -> Node3D:
	var out := Node3D.new()
	out.position = pos
	parent.add_child(out)
	return out


# Белая обводка: один общий контур на сустав, внутри фигуры её не видно
func _outline(joint: Node3D) -> void:
	var tool := SurfaceTool.new()
	var count := 0
	for child in joint.get_children():
		if child is MeshInstance3D and child.material_override is ShaderMaterial:
			tool.append_from(child.mesh, 0, child.transform)
			count += 1
	if count == 0:
		return
	var copy := MeshInstance3D.new()
	copy.name = "Outline"
	copy.mesh = SMOOTH.build(tool.commit())
	copy.material_override = SMOOTH.OUTLINE
	copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	joint.add_child(copy)


# Сосульки по кругу под кромкой
func _fringe(parent: Node3D, radius: float, height: float, count: int, long: float) -> void:
	var ring := _group(parent)
	for i in count:
		var turn := TAU * i / count
		SHAPES.tube(ring, 0.0, 0.1, long * (0.6 + 0.4 * absf(sin(i * 2.3))), _ice, Vector3(sin(turn) * radius, height - long * 0.35, cos(turn) * radius), 5)
	_frost.append(ring)


func _build_body() -> void:
	SHAPES.tube(_spine, 0.86, 0.6, 1.15, _coat, Vector3(0, 0.2, 0), 9)
	# Пледы в три слоя, у каждого своя кайма
	for layer in 3:
		var low: float = [0.88, 0.84, 0.76][layer]
		var top: float = [0.72, 0.64, 0.42][layer]
		var y: float = [0.42, 0.85, 1.28][layer]
		var turned := _group(_spine)
		turned.rotation = Vector3(0.05 * (layer - 1), layer * 0.35, [0.05, -0.07, 0.04][layer])
		SHAPES.tube(turned, low, top, 0.56, _plaid if layer != 1 else _plaid_dark, Vector3(0, y, 0), 9)
		SHAPES.tube(turned, low + 0.015, low - 0.02, 0.09, _plaid_line, Vector3(0, y - 0.2, 0), 9)
		SHAPES.tube(turned, lerpf(low, top, 0.6) + 0.015, lerpf(low, top, 0.75) + 0.015, 0.06, _plaid_line, Vector3(0, y + 0.08, 0), 9)
		for i in 9: # Клетка: полосы вниз
			var turn := TAU * i / 9.0 + 0.35
			var strip := SHAPES.box(turned, Vector3(0.07, 0.52, 0.03), _plaid_line, Vector3(sin(turn), 0, cos(turn)) * (low + top) * 0.485 + Vector3.UP * y)
			strip.basis = Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -atan2(low - top, 0.56))
		_outline(turned)
	SHAPES.ball(_spine, 0.52, _plaid, Vector3(0, 1.4, -0.32)) # Горб
	SHAPES.tube(_spine, 0.52, 0.44, 0.26, _scarf, Vector3(0, 1.62, 0.1), 9)
	var tail := SHAPES.box(_spine, Vector3(0.4, 1.0, 0.08), _scarf, Vector3(0.12, 1.02, 0.72))
	tail.rotation.x = -0.24
	for i in 4:
		SHAPES.box(_spine, Vector3(0.07, 0.16, 0.05), _scarf, Vector3(-0.03 + i * 0.1, 0.46, 0.86))
	_fringe(_spine, 0.84, -0.36, 13, 0.36)


func _build_head() -> void:
	_head = _group(_spine, Vector3(0, 1.75, 0.22))
	SHAPES.ball(_head, 0.4, _skin, Vector3(0, 0.22, 0.1))
	var cowl := SHAPES.ball(_head, 0.54, _hood, Vector3(0, 0.28, -0.12))
	cowl.scale = Vector3(1.0, 1.05, 1.0)
	var peak := SHAPES.tube(_head, 0.42, 0.0, 0.75, _hood, Vector3(0, 0.66, -0.26), 7)
	peak.rotation.x = -0.7
	var rim := TorusMesh.new()
	rim.inner_radius = 0.34
	rim.outer_radius = 0.52
	rim.rings = 12
	rim.ring_segments = 6
	SHAPES.part(_head, rim, _hood, Vector3(0, 0.27, 0.22)).rotation.x = PI * 0.5
	SHAPES.ball(_head, 0.1, _skin, Vector3(0, 0.17, 0.54)).scale = Vector3(0.9, 1.0, 1.3) # Нос
	for side: float in [-1.0, 1.0]:
		SHAPES.ball(_head, 0.085, _eyes, Vector3(side * 0.16, 0.29, 0.45)).scale = Vector3(1.1, 0.75, 0.6)
		var brow := SHAPES.box(_head, Vector3(0.26, 0.09, 0.14), _beard, Vector3(side * 0.17, 0.41, 0.46))
		brow.rotation.z = side * 0.35
	for i in 5: # Борода
		var long: float = [0.4, 0.62, 0.8, 0.62, 0.4][i]
		var lock := SHAPES.tube(_head, 0.02, 0.13, long, _beard, Vector3((i - 2) * 0.13, 0.04 - long * 0.5, 0.42 - absf(i - 2) * 0.05), 5)
		lock.rotation.z = (i - 2) * 0.1
	var ring := _group(_head)
	for i in 5:
		SHAPES.tube(ring, 0.0, 0.07, 0.24, _ice, Vector3((i - 2) * 0.16, 0.66 - absf(i - 2) * 0.07, 0.36), 5)
	_frost.append(ring)


func _build_staff() -> void:
	_staff_arm = _group(_spine, Vector3(-0.62, 1.32, 0.05))
	SHAPES.tube(_staff_arm, 0.26, 0.2, 0.85, _coat, Vector3(-0.08, -0.35, 0.05), 7).rotation.z = -0.2
	SHAPES.ball(_staff_arm, 0.2, _skin, Vector3(-0.18, -0.82, 0.08))
	_staff = _group(_staff_arm, Vector3(-0.2, -0.82, 0.2))
	SHAPES.tube(_staff, 0.07, 0.1, 2.7, _wood, Vector3(0, 0.2, 0), 7)
	SHAPES.tube(_staff, 0.0, 0.09, 0.3, _iron, Vector3(0, -1.25, 0), 6)
	SHAPES.tube(_staff, 0.32, 0.26, 0.12, _iron, Vector3(0, 1.6, 0), 6)
	SHAPES.tube(_staff, 0.32, 0.12, 0.2, _iron, Vector3(0, 2.32, 0), 6)
	SHAPES.tube(_staff, 0.28, 0.3, 0.6, _glass, Vector3(0, 1.95, 0), 6)
	SHAPES.ball(_staff, 0.17, _light, Vector3(0, 1.92, 0))
	for i in 6:
		var turn := TAU * (i + 0.5) / 6.0
		SHAPES.box(_staff, Vector3(0.05, 0.62, 0.05), _iron, Vector3(sin(turn) * 0.29, 1.95, cos(turn) * 0.29))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.09
	ring.outer_radius = 0.16
	ring.rings = 10
	ring.ring_segments = 5
	SHAPES.part(_staff, ring, _iron, Vector3(0, 2.52, 0)).rotation.x = PI * 0.5
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("#ffd890")
	lamp.omni_range = 6.0
	lamp.light_energy = 1.2
	lamp.position.y = 1.95
	_staff.add_child(lamp)
	_fringe(_staff, 0.28, 1.5, 6, 0.3)


func _build_shield() -> void:
	_shield_arm = _group(_spine, Vector3(0.62, 1.32, 0.05))
	SHAPES.tube(_shield_arm, 0.26, 0.2, 0.85, _coat, Vector3(0.08, -0.35, 0.05), 7).rotation.z = 0.2
	SHAPES.ball(_shield_arm, 0.2, _skin, Vector3(0.18, -0.82, 0.08))
	_shield = _group(_shield_arm, Vector3(0.24, -0.72, 0.42))
	_shield.scale = Vector3.ONE * SHIELD_SIZE
	for i in 5: # Доски круглой двери
		var at := (i - 2) * 0.36
		SHAPES.box(_shield, Vector3(0.34, 2.0 * sqrt(1.0 - at * at), 0.12), _wood, Vector3(at, 0, 0))
	var rim := TorusMesh.new()
	rim.inner_radius = 0.9
	rim.outer_radius = 1.12
	rim.rings = 12
	rim.ring_segments = 6
	SHAPES.part(_shield, rim, _iron).rotation.x = PI * 0.5
	for y: float in [-0.5, 0.5]: # Петли
		SHAPES.box(_shield, Vector3(1.1, 0.16, 0.08), _iron, Vector3(0.45, y, 0.1))
		SHAPES.tube(_shield, 0.1, 0.1, 0.34, _iron, Vector3(1.04, y, 0.08), 6)
	SHAPES.ball(_shield, 0.15, _iron, Vector3(-0.55, 0.05, 0.12))
	var knob := TorusMesh.new() # Кольцо-ручка
	knob.inner_radius = 0.13
	knob.outer_radius = 0.2
	knob.rings = 10
	knob.ring_segments = 5
	SHAPES.part(_shield, knob, _iron, Vector3(-0.55, -0.12, 0.2)).rotation.x = PI * 0.5
	for i in 9:
		var turn := TAU * i / 9.0
		var shard := SHAPES.tube(_shield, 0.17, 0.0, 0.55, _ice, Vector3(sin(turn), cos(turn), 0.08) * Vector3(0.98, 0.98, 1.0), 5)
		shard.rotation.z = -turn + (PI if i % 2 else 0.0)


# Три ледяные плиты на горбу: в них и бить
func _build_plates() -> void:
	for i in 3:
		var side := i - 1.0
		var plate := _group(_spine, Vector3(side * 0.52, 1.12 + (0.22 if i == 1 else 0.0), -0.84 + absf(side) * 0.2))
		plate.rotation = Vector3(0.25, PI - side * 0.55, side * 0.12)
		SHAPES.box(plate, Vector3(0.56, 0.95, 0.24), _ice)
		var top := SHAPES.tube(plate, 0.26, 0.0, 0.7, _ice, Vector3(0, 0.7, 0.06), 5)
		top.rotation.x = 0.35
		var low := SHAPES.tube(plate, 0.22, 0.0, 0.5, _ice, Vector3(0.05, -0.05, 0.24), 5)
		low.rotation.x = 1.2
		plates.append(plate)


## Сколько плит цело: лишние разлетаются, новые нарастают
func set_plates(count: int) -> void:
	for i in 3:
		var plate := plates[[0, 2, 1][i]]
		if i < 3 - count:
			if plate.visible:
				plate.visible = false
				_shatter(plate.global_position, 5, _ice)
		elif not plate.visible:
			plate.visible = true
			plate.scale = Vector3.ONE * 0.05
			create_tween().tween_property(plate, "scale", Vector3.ONE, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func break_shield() -> void:
	if not shield:
		return
	_shatter(_shield.global_position, 6, _ice)
	_shatter(_shield.global_position, 5, _wood)
	shield = false


func grow_shield() -> void:
	shield = true
	_shield.scale = Vector3.ONE * 0.05
	create_tween().tween_property(_shield, "scale", Vector3.ONE * SHIELD_SIZE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _shatter(from: Vector3, count: int, paint: Material) -> void:
	VfxPool.spawn_effect(12, from)
	for i in count:
		var piece := SHAPES.box(get_parent().get_parent(), Vector3(0.3, 0.42, 0.14) * randf_range(0.6, 1.2), paint)
		piece.global_position = from
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * i / count + randf()) * randf_range(1.0, 2.6)
		var land := from + way
		land.y = global_position.y + 0.08
		var fall := piece.create_tween()
		fall.tween_property(piece, "global_position", from + way * 0.45 + Vector3.UP * 0.7, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		fall.tween_property(piece, "global_position", land, 0.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		fall.tween_property(piece, "scale", Vector3.ONE * 0.01, 0.5).set_delay(0.6)
		fall.tween_callback(piece.queue_free)
		piece.create_tween().tween_property(piece, "rotation", Vector3(randf(), randf(), randf()) * 9.0, 0.5)


func flash() -> void:
	_flash = 1.0


func shiver(time: float) -> void:
	_shiver = time


## Лёд сходит, старик теплеет. at_once — уже победили раньше
func melt(at_once := false) -> void:
	is_calm = true
	shield = false
	for plate in plates:
		plate.visible = false
	_eyes.albedo_color = Color("#3a2a30")
	if not at_once:
		for ring in _frost:
			_shatter(ring.global_position, 5, _ice)
	for ring in _frost:
		ring.visible = false
	if at_once:
		_melt = 1.0


func _process(delta: float) -> void:
	_clock += delta
	_flash = move_toward(_flash, 0.0, delta * 6.0)
	_shiver = maxf(_shiver - delta, 0.0)
	_melt = move_toward(_melt, 1.0 if is_calm else 0.0, delta * 0.7)
	for i in _paints.size():
		_paints[i].set_shader_parameter("albedo", _cold[i].lerp(_warm[i], _melt).lerp(Color.WHITE, _flash * 0.7))
	var speed := 1.0 - exp(-(16.0 if pose in [&"slam", &"bash"] else 8.0) * delta)
	var goal: Array = POSES[pose]
	for i in goal.size():
		_now[i] = lerp(_now[i], goal[i], speed)
	var stride := sin(_clock * 7.0) if pose == &"walk" else 0.0
	var breath := sin(_clock * 1.8) * 0.03
	_hips.position = Vector3(sin(_clock * 60.0) * 0.04 if _shiver > 0.0 else 0.0, 0.75 + _now[0] + absf(stride) * 0.06, 0)
	_spine.rotation = Vector3(_now[1] + breath, 0, stride * 0.06)
	_head.rotation = Vector3(_now[2] - breath, 0, sin(_clock * 5.0) * 0.2 if pose == &"stun" else 0.0)
	_staff_arm.rotation = Vector3(_now[3].x, 0, -_now[3].y)
	# Посох стоит прямо, пока рука не замахнулась
	_staff.rotation.x = -_now[1] - _now[3].x * (1.0 if pose not in [&"raise", &"slam", &"slide"] else 0.45)
	_shield_arm.rotation = Vector3(_now[4].x, 0, _now[4].y * -1.0)
	_shield.rotation.x = -_now[1] - _now[4].x
	for i in 2:
		var step := stride * (1.0 if i else -1.0)
		var sits := clampf(-_now[0] / 0.62, 0.0, 1.0) if pose == &"sit" else 0.0
		_boots[i].position = Vector3((i * 2 - 1) * 0.36, maxf(step, 0.0) * 0.16, step * 0.3 + sits * 0.55)
