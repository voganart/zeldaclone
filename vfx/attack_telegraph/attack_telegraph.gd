extends MeshInstance3D

## Дорожка на земле: куда и на какую площадь придётся удар. Заполняется к моменту удара.
## Урон проверяет contains() — та же форма, что нарисована.

const MATERIAL := preload("res://vfx/attack_telegraph/attack_telegraph.tres") ## Цвета — здесь
const HEIGHT_DOWN := 0.6
const HEIGHT_UP := 0.9 ## Кто подпрыгнул выше — не задет
const FADE_IN := 0.08
const FADE_OUT := 0.18

var _start := 0.0
var _end := 1.0
var _half_width := 0.5
var _opacity := 0.0:
	set(value):
		_opacity = value
		visible = value > 0.0
		set_instance_shader_parameter(&"opacity", value)
var _tween: Tween


func _init() -> void:
	top_level = true
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	material_override = MATERIAL
	sorting_offset = -20.0 # Раньше обводок персонажей
	mesh = BoxMesh.new()


func appear() -> void:
	set_progress(0.0)
	set_instance_shader_parameter(&"flash", 0.0)
	_fade(1.0, FADE_IN)


## place: начало в ногах врага, +Z вдоль броска
func aim(place: Transform3D, start: float, end: float, half_width: float) -> void:
	_start = start
	_end = maxf(end, start + half_width * 2.0)
	_half_width = half_width
	global_transform = place
	var size := Vector3(half_width * 2.0, 1.0, _end - _start)
	mesh.size = size
	# Меш от центра, а дорожка от ног: сдвигаем не узел, а границы в шейдере
	global_position = place * Vector3(0.0, 0.0, (_start + _end) * 0.5)
	var half := (_end - _start) * 0.5
	set_instance_shader_parameter(&"lane", Vector3(-half, half, half_width))


func set_progress(value: float) -> void:
	set_instance_shader_parameter(&"progress", clampf(value, 0.0, 1.0))


func contains(point: Vector3) -> bool:
	var local := global_transform.affine_inverse() * point
	if local.y < -HEIGHT_DOWN or local.y > HEIGHT_UP:
		return false
	var half := (_end - _start) * 0.5 - _half_width
	return Vector2(local.x, local.z - clampf(local.z, -half, half)).length() <= _half_width


func strike() -> void:
	set_progress(1.0)
	set_instance_shader_parameter(&"flash", 1.0)
	_fade(0.0, FADE_OUT)


func cancel() -> void:
	if visible:
		_fade(0.0, FADE_OUT)


func _fade(target: float, time: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "_opacity", target, time)
