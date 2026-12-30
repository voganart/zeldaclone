extends Node3D

## Блок врага: поднятые руки и щит из пластин. Гаснет от удара и рассыпается, когда пробит;
## над оглушённым кружат звёзды.

const SHADER := preload("res://vfx/guard_shield/guard_shield.gdshader")
const POSE := preload("res://vfx/guard_shield/guard_pose.gd")
const SFX_BLOCK := preload("res://assets/audio/Bluezone_BC0297_stone_impact_041.wav")
const SFX_BREAK := preload("res://assets/audio/Bluezone_BC0297_stone_impact_hammer_015.wav")
const COLUMNS := 5
const ROWS := 3
const RADIUS := 1.05
const ARC := 1.15 ## Полуугол по горизонтали, рад
const BOTTOM := 0.35
const TOP := 1.95
const STAR_COUNT := 3
const STAR_HEIGHT := 2.45

static var _plates: ArrayMesh
static var _star: ArrayMesh
static var _material: ShaderMaterial
static var _star_material: StandardMaterial3D

var _mesh: MeshInstance3D
var _stars: Node3D
var _pose: POSE
var _tween: Tween
var _flash: Tween
var _raised := false


func _ready() -> void:
	if not _plates:
		_build_shared()
	_mesh = MeshInstance3D.new()
	_mesh.mesh = _plates
	_mesh.material_override = _material
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.visible = false
	add_child(_mesh)
	_stars = Node3D.new()
	_stars.position.y = STAR_HEIGHT
	_stars.visible = false
	add_child(_stars)
	for i in STAR_COUNT:
		var star := MeshInstance3D.new()
		star.mesh = _star
		star.material_override = _star_material
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		star.position = Vector3(0.45, 0.0, 0.0).rotated(Vector3.UP, TAU * i / STAR_COUNT)
		_stars.add_child(star)
	set_process(false)


func _process(delta: float) -> void:
	_stars.rotate_y(delta * 5.0)


func raise(skeleton: Skeleton3D) -> void:
	if not _pose:
		_pose = POSE.new()
		_pose.influence = 0.0
		skeleton.add_child(_pose)
	_raised = true
	_mesh.visible = true
	_mesh.scale = Vector3.ONE * 0.3
	_mesh.set_instance_shader_parameter(&"burst", 0.0)
	_mesh.set_instance_shader_parameter(&"flash", 0.0)
	_mesh.set_instance_shader_parameter(&"opacity", 1.0)
	_restart().set_parallel()
	_tween.tween_property(_mesh, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_pose, "influence", 1.0, 0.15)


func absorb() -> void:
	AudioManager.play_sfx_3d(SFX_BLOCK, global_position + Vector3.UP, true, -4.0)
	if _flash:
		_flash.kill()
	_flash = create_tween().set_parallel()
	_flash.tween_method(_set_flash, 1.0, 0.0, 0.3)
	# Щит вминается к телу и отпружинивает, руки отбрасывает
	_flash.tween_property(_mesh, "scale", Vector3.ONE, 0.35).from(Vector3(1.12, 0.92, 0.6))\
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_flash.tween_property(_pose, "jolt", 0.0, 0.3).from(1.0).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func shatter(stun_time: float) -> void:
	_raised = false
	AudioManager.play_sfx_3d(SFX_BREAK, global_position + Vector3.UP, true, 0.0)
	GameEvents.camera_shake_requested.emit(0.4, 0.2)
	_restart().set_parallel()
	_tween.tween_property(_pose, "influence", 0.0, 0.08)
	_tween.tween_method(func(value: float) -> void: _mesh.set_instance_shader_parameter(&"burst", value), 0.0, 1.0, 0.45)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_method(func(value: float) -> void: _mesh.set_instance_shader_parameter(&"opacity", value), 1.0, 0.0, 0.45)\
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_stars.visible = true
	set_process(true)
	_tween.chain().tween_callback(_mesh.hide)
	_tween.chain().tween_interval(maxf(stun_time - 0.45, 0.1))
	_tween.chain().tween_callback(clear)


func lower() -> void:
	if not _raised:
		return
	_raised = false
	_restart().set_parallel()
	_tween.tween_property(_pose, "influence", 0.0, 0.15)
	_tween.tween_property(_mesh, "scale", Vector3.ONE * 0.3, 0.15)
	_tween.chain().tween_callback(_mesh.hide)


## Враг погиб или пришёл в себя
func clear() -> void:
	_stars.hide()
	if _pose:
		_pose.influence = 0.0
	set_process(false)


func _set_flash(value: float) -> void:
	_mesh.set_instance_shader_parameter(&"flash", value)


func _restart() -> Tween:
	if _flash:
		_flash.kill()
	_set_flash(0.0)
	if _pose:
		_pose.jolt = 0.0
	if _tween:
		_tween.kill()
	_stars.hide()
	set_process(false)
	_tween = create_tween()
	return _tween


# Пластины шахматкой по дуге перед врагом. У каждой свой набор вершин, чтобы щит мог рассыпаться
static func _build_shared() -> void:
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := ARC * 2.0 / COLUMNS
	var height := (TOP - BOTTOM) / ROWS
	for row in ROWS:
		for column in COLUMNS:
			var side := absi(column - COLUMNS / 2)
			if side == 2 and row != 1: # Скруглённые углы
				continue
			var angle := -ARC + step * (column + 0.5)
			var bulge := 1.0 - 0.16 * absf(row - 1.0)
			var center := Vector3(sin(angle) * RADIUS * bulge, BOTTOM + height * (row + 0.5), cos(angle) * RADIUS * bulge)
			var normal := Vector3(sin(angle), (row - 1.0) * 0.35, cos(angle)).normalized()
			var right := Vector3.UP.cross(normal).normalized()
			var up := normal.cross(right)
			var number := fposmod(float(row * 7 + column * 3) * 0.37, 1.0)
			var corners: Array[Vector3] = []
			for i in 6: # Шестигранная пластина
				var turn := TAU * i / 6.0
				corners.append(center + right * cos(turn) * step * RADIUS * 0.6 + up * sin(turn) * height * 0.56)
			for i in 6:
				for point: Array in [[center, 0.3], [corners[(i + 1) % 6], 0.0], [corners[i], 0.0]]:
					tool.set_normal(normal)
					tool.set_uv2(Vector2(point[1], number))
					tool.add_vertex(point[0])
	_plates = tool.commit()

	_star_material = StandardMaterial3D.new()
	_star_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_star_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_star_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_star_material.albedo_color = Color(1.0, 0.85, 0.25)
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 10:
		for point: Vector3 in [Vector3.ZERO, _star_point(i + 1), _star_point(i)]:
			tool.set_normal(Vector3.BACK)
			tool.add_vertex(point)
	_star = tool.commit()


static func _star_point(index: int) -> Vector3:
	var turn := TAU * index / 10.0
	return Vector3(sin(turn), cos(turn), 0.0) * (0.17 if index % 2 == 0 else 0.075)
