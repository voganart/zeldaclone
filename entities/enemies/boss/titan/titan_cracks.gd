extends Node3D

## Трещины третьей фазы: корка слетела — пол расходится лучами от Титана. Пока бьёшь ядро, они только светятся.
## Титан разогревается — мигают, потом из них бьёт огонь. Стоять между лучами безопасно.

signal burned(from: Vector3) ## Огонь достал героя

const SHAPES := preload("res://entities/enemies/boss/titan/titan_shapes.gd")
const SND_OPEN := preload("res://assets/audio/sfx/water/stone_crumble.wav")
const SND_FIRE := preload("res://assets/audio/sfx/combat/punch_hit_prop_02.wav")
const RAYS := 7
const STEP := 1.7 ## Длина одного излома, м
const START := 1.8
const WIDTH := 0.3
const HALF := 0.75 ## Ближе к трещине — обожжёт
const HIGH := 1.3 ## Ступни выше — перепрыгнул
const FIRE_TIME := 0.45
const DARK := Color("#7a2a12")
const HOT := Color("#ff7a22")
const FLASH := Color("#ffd65a")

var _lines: Array[PackedVector2Array] = []
var _paint := SHAPES.paint(HOT, true)
var _view: MeshInstance3D
var _flames: Array[MeshInstance3D] = []
var _warm := 0.0
var _whole := 1.0
var _fire := 0.0
var _clock := 0.0


## center — где стоит Титан, в координатах арены; radius — докуда идёт пол
func open(center: Vector3, radius: float) -> void:
	close()
	var turn := randf() * TAU
	for i in RAYS:
		var angle := turn + TAU * i / RAYS
		var spot := Vector2(center.x, center.z) + Vector2.from_angle(angle) * START
		var line := PackedVector2Array([spot])
		while true:
			spot += Vector2.from_angle(angle + randf_range(-0.45, 0.45)) * STEP
			if spot.length() > radius - 0.4:
				break
			line.append(spot)
		if line.size() > 1:
			_lines.append(line)
	_view = SHAPES.part(self, _ribbon(), _paint, Vector3.UP * 0.07)
	_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_paint.albedo_color = FLASH
	create_tween().tween_property(_paint, "albedo_color", HOT, 0.6)
	AudioManager.play_sfx_3d(SND_OPEN, to_global(center), true, 3.0)


func warm(time: float) -> void:
	if _view:
		_warm = time
		_whole = time


func close() -> void:
	_warm = 0.0
	_fire = 0.0
	_lines.clear()
	for flame in _flames:
		flame.queue_free()
	_flames.clear()
	if _view:
		_view.queue_free()
		_view = null


func _physics_process(delta: float) -> void:
	if _warm > 0.0:
		_warm -= delta
		_clock += delta * lerpf(22.0, 8.0, _warm / _whole)
		_paint.albedo_color = DARK.lerp(FLASH, 0.5 + 0.5 * sin(_clock))
		if _warm <= 0.0:
			_burst()
	elif _fire > 0.0:
		_fire -= delta
		for flame in _flames:
			flame.scale.y = maxf(sin(_fire / FIRE_TIME * PI), 0.05)
		_burn()
		if _fire <= 0.0:
			close()


func _burst() -> void:
	_fire = FIRE_TIME
	_paint.albedo_color = FLASH
	for line in _lines:
		for i in line.size():
			_flames.append(SHAPES.tube(self, 0.5, 0.0, 2.2, _paint, Vector3(line[i].x, 0.9, line[i].y), 6))
	AudioManager.play_sfx_3d(SND_FIRE, global_position, true, 4.0)
	GameEvents.camera_shake_requested.emit(0.5, 0.3)


func _burn() -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not player:
		return
	var spot := to_local(player.global_position)
	if spot.y > HIGH or spot.y < -1.0:
		return
	var flat := Vector2(spot.x, spot.z)
	for line in _lines:
		for i in line.size() - 1:
			var near := Geometry2D.get_closest_point_to_segment(flat, line[i], line[i + 1])
			if near.distance_to(flat) < HALF:
				burned.emit(to_global(Vector3(near.x, 0.0, near.y)))
				return


# Ломаная лента, к концу луча сходит на нет
func _ribbon() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for line in _lines:
		for i in line.size() - 1:
			var side := (line[i + 1] - line[i]).orthogonal().normalized()
			var a := side * WIDTH * (1.0 - float(i) / line.size())
			var b := side * WIDTH * (1.0 - float(i + 1) / line.size())
			for spot: Vector2 in [line[i] - a, line[i] + a, line[i + 1] + b, line[i] - a, line[i + 1] + b, line[i + 1] - b]:
				tool.set_normal(Vector3.UP)
				tool.add_vertex(Vector3(spot.x, 0.0, spot.y))
	return tool.commit()
