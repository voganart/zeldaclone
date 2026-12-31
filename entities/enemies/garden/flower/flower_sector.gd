extends Node3D

## Один из шести секторов зала: горит, потом из него разом встают корни. Смотрит вдоль своей оси +Z.

signal struck(sector: Node3D)

enum Step { REST, MARK, STAND, LEAVE }

const HALF_ANGLE := PI / 6.0
const SHADER := preload("res://entities/enemies/garden/flower/flower_sector.gdshader")
const ROOT_MODEL := preload("res://assets/models/characters/flower_boss/FlowerRoot.glb")
const DEPTH := 2.7 # На столько корни спрятаны под полом
const RISE_TIME := 0.12
const LEAVE_TIME := 0.35
const ROWS: Array[Vector2] = [Vector2(4.0, 2), Vector2(6.2, 3), Vector2(8.5, 4), Vector2(10.8, 5), Vector2(12.6, 5)] # Расстояние от стебля и сколько корней в ряду

var _step := Step.REST
var _time := 0.0
var _mark := 1.0
var _stay := 1.0
var _mark_view: MeshInstance3D
var _roots := Node3D.new()


func setup(paint: Material, radius: float) -> void:
	_mark_view = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0
	_mark_view.mesh = plane
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.render_priority = 5
	_mark_view.material_override = material
	_mark_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mark_view.position.y = 0.07
	add_child(_mark_view)
	add_child(_roots)
	var model := ROOT_MODEL.instantiate()
	for part: String in ["Body", "Outline"]:
		var source := model.find_child(part, true, false) as MeshInstance3D
		var view := MultiMeshInstance3D.new()
		view.multimesh = MultiMesh.new()
		view.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		view.multimesh.mesh = source.mesh
		view.multimesh.instance_count = _count()
		view.material_override = paint if part == "Body" else source.get_active_material(0)
		_place(view.multimesh)
		_roots.add_child(view)
	model.free()
	_rest()


func is_busy() -> bool:
	return _step != Step.REST


func strike(mark_time: float, stay_time: float) -> void:
	_mark = mark_time
	_stay = stay_time
	_time = 0.0
	_step = Step.MARK
	_mark_view.visible = true
	_mark_view.set_instance_shader_parameter("strength", 1.0)


## Можно ли задеть: корни торчат, точка в секторе и не выше них
func catches(point: Vector3) -> bool:
	if _step != Step.STAND:
		return false
	var local := to_local(point)
	return local.y < 1.25 and Vector2(local.x, local.z).length() > 1.8 and absf(atan2(local.x, local.z)) < HALF_ANGLE


func cancel() -> void:
	if _step == Step.STAND:
		_leave()
	elif _step == Step.MARK:
		_rest()


func _physics_process(delta: float) -> void:
	_time += delta
	match _step:
		Step.MARK:
			_mark_view.set_instance_shader_parameter("progress", _time / _mark)
			if _time >= _mark:
				_step = Step.STAND
				_time = 0.0
				_roots.visible = true
				struck.emit(self)
		Step.STAND:
			_roots.position.y = -DEPTH * (1.0 - smoothstep(0.0, 1.0, _time / RISE_TIME))
			_mark_view.set_instance_shader_parameter("strength", maxf(1.0 - _time * 4.0, 0.0))
			if _time >= _stay:
				_leave()
		Step.LEAVE:
			_roots.position.y = -DEPTH * smoothstep(0.0, 1.0, _time / LEAVE_TIME)
			if _time >= LEAVE_TIME:
				_rest()


func _leave() -> void:
	_step = Step.LEAVE
	_time = 0.0
	_mark_view.visible = false


func _rest() -> void:
	_step = Step.REST
	_mark_view.visible = false
	_roots.visible = false
	_roots.position.y = -DEPTH


func _count() -> int:
	var sum := 0
	for row in ROWS:
		sum += int(row.y)
	return sum


func _place(mesh: MultiMesh) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 7 # Тело и обводка встают одинаково
	var i := 0
	for row in ROWS:
		for k in int(row.y):
			var angle := HALF_ANGLE * 0.86 * (2.0 * (k + 0.5) / row.y - 1.0) + random.randf_range(-0.03, 0.03)
			var away := row.x + random.randf_range(-0.35, 0.35)
			var turned := Basis(Vector3.UP, random.randf() * TAU).scaled_local(Vector3.ONE * random.randf_range(0.8, 1.15))
			mesh.set_instance_transform(i, Transform3D(turned, Vector3(sin(angle) * away, 0.0, cos(angle) * away)))
			i += 1
