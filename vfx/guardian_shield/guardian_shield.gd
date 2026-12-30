extends Node3D

## Вид щита Стража: оболочка по силуэту тела, рябь от ударов, разлёт осколками, волна рёва.
## Когда щит держит и когда ломается, решает ancient_guardian.gd.

const SHELL := preload("res://vfx/guardian_shield/shield_shell.gdshader")
const RISE_TIME := 0.55
const FADE_TIME := 0.35
const SHARD_STEP := 5 # Осколком становится каждый пятый треугольник тела
const SHARD_SIZE := 0.24
const SHARD_SPEED := Vector2(3.5, 9.0)
const SHARD_LIFE := 1.5
const WAVE_TIME := 0.5
const WARM_FRAMES := 3
const PULLS := 3
const PULL_RADIUS := 4.5

static var _shell_mesh: ArrayMesh # Тело не меняется, пересчитывать на каждый бой незачем

var _body: MeshInstance3D
var _shell: MeshInstance3D
var _material: ShaderMaterial
var _tween: Tween
var _pull: Tween
var _raised := false
var _crack := 0.0
var _heat := 0.0
var _heat_goal := 0.0
var _crack_goal := 0.0
var _ripples: Array[Vector4] = [Vector4(0, 0, 0, 9), Vector4(0, 0, 0, 9)]
var _next_ripple := 0

@onready var _shards: MeshInstance3D = $Shards
@onready var _dome: MeshInstance3D = $Dome
@onready var _flash: OmniLight3D = $Flash
@onready var _sfx_block: RandomAudioPlayer3D = $SfxBlock
@onready var _sfx_break: RandomAudioPlayer3D = $SfxBreak
@onready var _sfx_rise: RandomAudioPlayer3D = $SfxRise

func setup(body: MeshInstance3D) -> void:
	_body = body
	if _shell_mesh == null:
		_shell_mesh = _build_shell(body.mesh)
	_material = ShaderMaterial.new()
	_material.shader = SHELL
	_material.render_priority = 1
	_shell = MeshInstance3D.new()
	_shell.name = "Shield"
	_shell.mesh = _shell_mesh
	_shell.skin = body.skin
	_shell.layers = body.layers
	_shell.material_override = _material
	_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shell.extra_cull_margin = 1.0
	body.get_parent().add_child(_shell)
	_shell.skeleton = NodePath("..")
	_shell.visible = false
	_dome.visible = false
	_prewarm()

# Пара кадров почти невидимых осколков и купола: первый разлёт не дёрнет картинку
func _prewarm() -> void:
	_burst(Vector3.ZERO)
	_shards.set_instance_shader_parameter("age", SHARD_LIFE * 0.98)
	_dome.visible = true
	_dome.set_instance_shader_parameter("fade", 0.004)
	_shell.visible = true
	_set_level(0.004)
	for i in WARM_FRAMES:
		await get_tree().process_frame
	_shards.visible = false
	_dome.visible = false
	if _tween == null:
		_shell.visible = false

## Щит вырастает от ног к голове. С gather — медленно, и к Стражу трижды стягивается свет
func raise(gather: float = 0.0) -> void:
	_restart()
	_raised = true
	_crack_goal = 0.0
	_crack = 0.0
	_heat_goal = 0.0
	_shell.visible = true
	_set_level(1.0)
	_sfx_rise.play_random()
	_tween.tween_method(_set_rise, 0.0, 1.0, maxf(gather, RISE_TIME)).set_trans(Tween.TRANS_SINE)
	if gather > 0.0:
		_pull_light(gather)

func _pull_light(time: float) -> void:
	if _pull:
		_pull.kill()
	_pull = create_tween()
	var step := time / PULLS
	for i in PULLS:
		_pull.tween_callback(_dome.show)
		_pull.tween_method(func(value: float) -> void:
			_dome.scale = Vector3.ONE * lerpf(PULL_RADIUS, 1.2, value)
			_dome.set_instance_shader_parameter("fade", value * 0.7), 0.0, 1.0, step).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_pull.tween_callback(_dome.hide)

func is_raised() -> bool:
	return _raised

## Щит тихо гаснет: бой прерван
func lower() -> void:
	_raised = false
	if _pull:
		_pull.kill()
		_dome.hide()
	if not _shell.visible:
		return
	_restart()
	_tween.tween_method(_set_level, 1.0, 0.0, FADE_TIME)
	_tween.tween_callback(_shell.hide)

func set_cracked(value: bool) -> void:
	_crack_goal = 1.0 if value else 0.0

## Насколько щит разозлён ударами не вовремя, 0..1
func set_heat(value: float) -> void:
	_heat_goal = value

func block(point: Vector3) -> void:
	_ripples[_next_ripple] = Vector4(point.x, point.y, point.z, 0.0)
	_next_ripple = 1 - _next_ripple
	_sfx_block.global_position = point
	_sfx_block.play_random()

## Щит разлетается осколками; push — куда их сносит ударом
func shatter(push: Vector3) -> void:
	_raised = false
	_restart()
	_shell.visible = false
	_burst(push)
	_shards.visible = true
	_sfx_break.play_random()
	_flash.light_energy = 7.0
	_tween.set_parallel()
	_tween.tween_method(func(value: float) -> void:
		_shards.set_instance_shader_parameter("age", value), 0.0, SHARD_LIFE, SHARD_LIFE)
	_tween.tween_property(_flash, "light_energy", 0.0, 0.4)
	_tween.chain().tween_callback(_shards.hide)

## Купол от рёва раздувается до radius
func pulse(radius: float) -> void:
	if _pull:
		_pull.kill()
	_dome.visible = true
	var tween := create_tween().set_parallel()
	tween.tween_method(func(value: float) -> void:
		_dome.scale = Vector3.ONE * value, 0.8, radius, WAVE_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(value: float) -> void:
		_dome.set_instance_shader_parameter("fade", value), 1.0, 0.0, WAVE_TIME).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(_dome.hide)

func _process(delta: float) -> void:
	if _shell == null or not _shell.visible:
		return
	_crack = move_toward(_crack, _crack_goal, delta * 6.0)
	_heat = move_toward(_heat, _heat_goal, delta * 5.0)
	_material.set_shader_parameter("crack", _crack)
	_material.set_shader_parameter("heat", _heat)
	for i in 2:
		_ripples[i].w += delta
		_material.set_shader_parameter("ripple_a" if i == 0 else "ripple_b", _ripples[i])

func _restart() -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_shards.visible = false
	_flash.light_energy = 0.0
	_set_rise(1.0)

func _set_level(value: float) -> void:
	_material.set_shader_parameter("level", value)

func _set_rise(value: float) -> void:
	_material.set_shader_parameter("rise", value)

# Тело гранёное, у каждой грани свои нормали: раздутое по ним, оно распалось бы на куски.
# Поэтому у оболочки нормали общие на точку
static func _build_shell(source: Mesh) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var sums := {}
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in vertices.size():
			var key := Vector3i((vertices[i] * 500.0).round())
			sums[key] = sums.get(key, Vector3.ZERO) + normals[i]
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var smooth_normals := PackedVector3Array()
		var rest := PackedFloat32Array()
		for v in vertices:
			smooth_normals.append((sums[Vector3i((v * 500.0).round())] as Vector3).normalized())
			rest.append_array([v.x, v.y, v.z])
		var shell := []
		shell.resize(Mesh.ARRAY_MAX)
		shell[Mesh.ARRAY_VERTEX] = vertices
		shell[Mesh.ARRAY_NORMAL] = smooth_normals
		shell[Mesh.ARRAY_CUSTOM0] = rest
		shell[Mesh.ARRAY_BONES] = arrays[Mesh.ARRAY_BONES]
		shell[Mesh.ARRAY_WEIGHTS] = arrays[Mesh.ARRAY_WEIGHTS]
		shell[Mesh.ARRAY_INDEX] = arrays[Mesh.ARRAY_INDEX]
		var flags := Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		if arrays[Mesh.ARRAY_BONES].size() == vertices.size() * 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shell, [], {}, flags)
	return mesh

# Осколки рождаются там, где сейчас тело: берём позу скелета
func _burst(push: Vector3) -> void:
	var skeleton := _body.get_parent() as Skeleton3D
	var skin := _body.skin
	var bones: Array[Transform3D] = []
	for i in skin.get_bind_count():
		var bone := skin.get_bind_bone(i)
		if bone < 0:
			bone = skeleton.find_bone(skin.get_bind_name(i))
		bones.append(skeleton.global_transform * skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(i))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	tool.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var middle := global_position + Vector3.UP * 1.7
	for surface in _shell_mesh.get_surface_count():
		var arrays := _shell_mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var per_vertex := weights.size() / vertices.size()
		for at in range(0, indices.size(), 3 * SHARD_STEP):
			var v := indices[at]
			var best := 0
			for k in per_vertex:
				if weights[v * per_vertex + k] > weights[v * per_vertex + best]:
					best = k
			var center := bones[arrays[Mesh.ARRAY_BONES][v * per_vertex + best]] * vertices[v]
			_add_shard(tool, center, (center - middle).normalized(), push)
	_shards.global_transform = Transform3D.IDENTITY
	_shards.mesh = tool.commit()

func _add_shard(tool: SurfaceTool, center: Vector3, out: Vector3, push: Vector3) -> void:
	var velocity := out * randf_range(SHARD_SPEED.x, SHARD_SPEED.y) + push * randf_range(0.3, 1.0)
	velocity.y += randf_range(0.5, 3.0)
	var side := out.cross(Vector3.UP).normalized()
	if side.is_zero_approx():
		side = Vector3.RIGHT
	var up := side.cross(out).normalized()
	var turn := randf() * TAU
	var size := SHARD_SIZE * randf_range(0.45, 1.5)
	for k in 3:
		var angle := turn + TAU * k / 3.0 + randf_range(-0.5, 0.5)
		tool.set_custom(0, Color(center.x, center.y, center.z, global_position.y))
		tool.set_custom(1, Color(velocity.x, velocity.y, velocity.z, randf_range(0.2, 1.0)))
		tool.set_uv(Vector2(float(k == 1), float(k == 2)))
		tool.set_normal(out)
		tool.add_vertex(center + (side * cos(angle) + up * sin(angle)) * size * (1.7 if k == 0 else 1.0))
