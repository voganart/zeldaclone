extends Node3D

## Остров лотоса: солнечный луч надо провести по трём зеркалам к кристаллу, тогда раскроется бутон с сундуком.
## Луч настоящий: отражается по углу зеркала, упирается в камни и бутон. Правильные углы считаются
## из расстановки, поэтому зеркала, солнце и кристалл можно двигать прямо на уровне.

signal solved

const EYE := Vector3.UP * 1.35
const MIRROR_RADIUS := 0.42
const CRYSTAL_RADIUS := 0.4
const BLOCKERS := 8 | 64 | 128
const MAX_LENGTH := 22.0
const MAX_BOUNCES := 7
const SOLVE_DELAY := 0.5
const SOUND_CRYSTAL := preload("res://assets/audio/sfx/sfx_ability_unlocked.wav")
const WHEEL := preload("res://levels/components/LotusPuzzle/lotus_wheel.gd")
const CRYSTAL := preload("res://levels/components/LotusPuzzle/lotus_crystal.gd")
const BUD := preload("res://levels/components/LotusPuzzle/lotus_bud.gd")
const BEAM := preload("res://levels/components/LotusPuzzle/beam.tres")

@export var persistent_id: StringName = &"level_02_lotus_light"
@export var chest: Node3D ## Сундук внутри бутона
@export var plants: Node3D ## Трава уровня: под кругами её не рисуем

var is_solved := false

var _wheels: Array[WHEEL] = []
var _beams: Array[MeshInstance3D] = []
var _dirty := true
var _reached := 0
var _on_crystal := false
var _crystal_time := 0.0

@onready var _sun: Node3D = $Sun
@onready var _crystal: CRYSTAL = $Crystal
@onready var _bud: BUD = $Bud
@onready var _spot: MeshInstance3D = $Spot


func _ready() -> void:
	for wheel: WHEEL in $Mirrors.get_children():
		_wheels.append(wheel)
		wheel.turned.connect(func() -> void: _dirty = true)
	is_solved = SaveManager.is_persistent_id_complete(persistent_id)
	_aim_targets()
	_make_beams()
	_clear_plants()
	_show_chest(is_solved)
	if is_solved:
		_bud.open(true)


func _physics_process(delta: float) -> void:
	if _dirty:
		_dirty = false
		_trace()
	if is_solved or not _on_crystal:
		return
	_crystal_time += delta
	if _crystal_time >= SOLVE_DELAY:
		_solve()


# Зеркало смотрит посередине между тем, откуда свет пришёл, и тем, куда должен уйти
func _aim_targets() -> void:
	_sun.look_at(_flat(_wheels[0].global_position, _sun.global_position), Vector3.UP, true)
	for i in _wheels.size():
		var wheel := _wheels[i]
		var from: Vector3 = (_sun if i == 0 else _wheels[i - 1]).global_position
		var to: Vector3 = (_crystal if i == _wheels.size() - 1 else _wheels[i + 1]).global_position
		var here := wheel.global_position
		var normal := here.direction_to(_flat(from, here)) + here.direction_to(_flat(to, here))
		normal = wheel.global_basis.inverse() * normal
		wheel.target_angle = atan2(normal.x, normal.z)
		wheel.place(wheel.target_angle + (0.0 if is_solved else deg_to_rad(wheel.start_offset)))


func _flat(point: Vector3, level: Vector3) -> Vector3:
	return Vector3(point.x, level.y, point.z)


func _trace() -> void:
	var points := PackedVector3Array([_sun.global_position + EYE])
	var height := points[0].y
	var way := _sun.global_position.direction_to(_flat(_wheels[0].global_position, _sun.global_position))
	var last: Node3D = _sun
	var hit_wheels: Array[Node3D] = []
	var crystal_hit := false
	var space := get_world_3d().direct_space_state
	for bounce in MAX_BOUNCES:
		var from := points[points.size() - 1]
		var ray := PhysicsRayQueryParameters3D.create(from + way * 0.75, from + way * MAX_LENGTH, BLOCKERS)
		var block := space.intersect_ray(ray)
		var length := from.distance_to(block.position) if block else MAX_LENGTH
		var found: Node3D = null
		for wheel in _wheels:
			var along := _along(from, way, wheel.global_position, MIRROR_RADIUS)
			if wheel != last and along > 0.0 and along < length:
				length = along
				found = wheel
		var to_crystal := _along(from, way, _crystal.global_position, CRYSTAL_RADIUS)
		if to_crystal > 0.0 and to_crystal - 0.5 < length:
			found = null
			crystal_hit = true
			length = to_crystal
		if not found:
			points.append(from + way * length)
			break
		points.append(_flat(found.global_position, from))
		hit_wheels.append(found)
		var normal: Vector3 = found.facing()
		if normal.dot(-way) < 0.12: # Изнанка зеркала свет не отражает
			break
		way = way.bounce(normal).normalized()
		way.y = 0.0
		last = found
	for wheel in _wheels:
		var lit := wheel in hit_wheels
		if lit != wheel.lit:
			wheel.lit = lit
	_draw_beams(points, height)
	_react(hit_wheels.size(), crystal_hit)


# Расстояние вдоль луча до цели или -1, если луч проходит мимо
func _along(from: Vector3, way: Vector3, target: Vector3, radius: float) -> float:
	var offset := _flat(target, from) - from
	var along := offset.dot(way)
	return along if along > 0.3 and (offset - way * along).length() < radius else -1.0


func _react(reached: int, crystal_hit: bool) -> void:
	if crystal_hit != _on_crystal:
		_on_crystal = crystal_hit
		_crystal_time = 0.0
		_crystal.set_lit(crystal_hit or is_solved)
	if reached != _reached:
		_reached = reached
		if not is_solved:
			_bud.stir(reached - 1)


func _solve() -> void:
	is_solved = true
	SaveManager.complete_persistent_id(persistent_id)
	AudioManager.play_sfx_3d(SOUND_CRYSTAL, _crystal.global_position, false)
	VfxPool.spawn_effect(7, _crystal.eye())
	_show_chest(true)
	_bud.open()
	solved.emit()


func _show_chest(on: bool) -> void:
	if not chest:
		return
	chest.visible = on
	var area := chest.get_node_or_null("InteractionArea")
	if area:
		area.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _make_beams() -> void:
	var tube := CylinderMesh.new()
	tube.top_radius = 0.17
	tube.bottom_radius = 0.17
	tube.height = 1.0
	tube.radial_segments = 16
	tube.rings = 1
	tube.cap_top = false
	tube.cap_bottom = false
	for i in MAX_BOUNCES:
		var beam := MeshInstance3D.new()
		beam.mesh = tube
		beam.material_override = BEAM
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		beam.top_level = true
		add_child(beam)
		_beams.append(beam)


func _draw_beams(points: PackedVector3Array, height: float) -> void:
	for i in _beams.size():
		var beam := _beams[i]
		beam.visible = i + 1 < points.size()
		if not beam.visible:
			continue
		var from := points[i]
		var to := points[i + 1]
		var up := (to - from).normalized()
		var side := up.cross(Vector3.UP).normalized()
		beam.global_transform = Transform3D(Basis(side, up * from.distance_to(to), side.cross(up)), (from + to) * 0.5)
	_spot.global_position = _flat(points[points.size() - 1], Vector3.UP * height)
	_spot.visible = points[points.size() - 2].distance_to(points[points.size() - 1]) < MAX_LENGTH - 0.1


func _clear_plants() -> void:
	if not plants:
		return
	var spots: Array[Vector3] = []
	for wheel in _wheels:
		spots.append(Vector3(wheel.global_position.x, wheel.global_position.z, 2.05))
	spots.append(Vector3(_bud.global_position.x, _bud.global_position.z, 1.9))
	for node: Node3D in [_crystal, _sun]:
		spots.append(Vector3(node.global_position.x, node.global_position.z, 1.2))
	for patch in plants.get_children():
		var grid := patch as MultiMeshInstance3D
		if not grid:
			continue
		for i in grid.multimesh.instance_count:
			var place := grid.multimesh.get_instance_transform(i)
			var at := grid.global_transform * place.origin
			for spot in spots:
				if Vector2(at.x - spot.x, at.z - spot.y).length() < spot.z:
					grid.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), place.origin + Vector3.DOWN))
					break
