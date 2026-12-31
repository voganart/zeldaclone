extends Node

## Ветки и вышки не загораживают героя: всё, что выше него и ближе к камере, растворяется.
## Один узел на уровень. Каждый кадр отдаёт место героя в общие материалы дерева; нет узла — нет эффекта.
## Прячутся только предметы с материалами из списка, тени от них остаются.

enum Mode { OFF, CIRCLE, ABOVE } ## CIRCLE — вырез кругом вокруг героя, ABOVE — исчезает всё, что сверху; домики и тогда режутся только кругом

@export var mode := Mode.ABOVE
@export_range(0.1, 0.8, 0.01) var radius := 0.33 ## Радиус круга в долях высоты экрана
@export_range(0.01, 0.4, 0.01) var softness := 0.08 ## Ширина мягкого края, там же
@export_range(0.5, 4.0, 0.1) var clearance := 1.3 ## На столько метров выше ног героя ничего не прячется: борт и ящики целы
@export var fade_time := 0.3 ## Плавное включение и выключение, с
@export var max_camera_distance := 14.0 ## Камера ролика дальше этого от героя — выреза нет
@export var behind := 1.0 ## Прячется и то, что над головой: на столько метров за героем
@export var whole_level := false ## Сам собирает материалы всего уровня, а не только из списка ниже
@export var materials: Array[ShaderMaterial] = [
	preload("res://levels/components/Windhive/windhive_palette.tres"),
	preload("res://levels/components/Windhive/windhive_outline.tres"),
]

const CUT_MATERIAL := preload("res://common/utils/cut_material.gd")
const HEIGHT_EASE := 8.0 # Высота среза догоняет прыжки мягко, край не прыгает

var _strength := 0.0
var _height := 0.0
var _player: Node3D
var _targets: Array[ShaderMaterial] = []


func _ready() -> void:
	for material in materials:
		_targets.append(material)
		if material.next_pass is ShaderMaterial:
			_targets.append(material.next_pass)
	if whole_level:
		if not get_parent().is_node_ready():
			await get_parent().ready
		for material in CUT_MATERIAL.prepare(get_parent()):
			if material not in _targets:
				_targets.append(material)
	_send(&"cut_behind", behind)
	_send(&"cut_radius", radius)
	_send(&"cut_softness", softness)


func _exit_tree() -> void:
	_send(&"cut_strength", 0.0) # Материалы общие: без узла деревья снова обычные


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D
		if not _player:
			return
		_height = _player.global_position.y
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var feet := _player.get_global_transform_interpolated().origin
	var wanted := mode != Mode.OFF and camera.global_position.distance_to(feet) < max_camera_distance
	_strength = move_toward(_strength, 1.0 if wanted else 0.0, delta / fade_time)
	_height = lerpf(_height, feet.y, 1.0 - exp(-HEIGHT_EASE * delta)) if absf(feet.y - _height) < 6.0 else feet.y
	_send(&"cut_strength", _strength)
	if _strength <= 0.0:
		return
	_send(&"cut_hero", feet + Vector3.UP)
	_send(&"cut_height", _height + clearance)
	if mode != Mode.OFF:
		_send(&"cut_whole", 1.0 if mode == Mode.ABOVE else 0.0)


func _send(parameter: StringName, value: Variant) -> void:
	for material in _targets:
		material.set_shader_parameter(parameter, value)
