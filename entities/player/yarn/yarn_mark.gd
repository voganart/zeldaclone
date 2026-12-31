extends MeshInstance3D

## Метка на цели клубка: светлое кольцо лицом к камере. Пока клубок не готов — бледная и мелкая.

const SIZE := 0.5

var _show := 0.0


func _ready() -> void:
	top_level = true
	var ring := TorusMesh.new()
	ring.inner_radius = 0.42
	ring.outer_radius = 0.5
	ring.rings = 28
	ring.ring_segments = 6
	mesh = ring
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.no_depth_test = true
	paint.disable_fog = true
	paint.render_priority = 2
	material_override = paint
	visible = false


## point — Vector3.INF, если цели нет
func follow(point: Vector3, ready_to_throw: bool) -> void:
	var on := point.is_finite()
	visible = on
	if not on:
		_show = 0.0
		return
	_show = move_toward(_show, 1.0, get_physics_process_delta_time() / 0.12)
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	# Кольцо лежит в плоскости XZ: ставим его осью Y к камере
	var to_camera := (camera.global_position - point).normalized()
	var right := Vector3.UP.cross(to_camera).normalized()
	var size := SIZE * (1.0 if ready_to_throw else 0.6) * (1.6 - 0.6 * _show) * clampf(camera.global_position.distance_to(point) / 9.0, 0.8, 2.0)
	global_transform = Transform3D(Basis(right, to_camera, right.cross(to_camera)).scaled(Vector3.ONE * size), point)
	(material_override as StandardMaterial3D).albedo_color = Color(0.8, 1.0, 0.94, (0.95 if ready_to_throw else 0.4) * _show)
