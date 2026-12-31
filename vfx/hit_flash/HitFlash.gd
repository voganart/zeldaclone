extends Node

@export var mesh_path: NodePath
@export var extra_meshes: Array[NodePath] ## Вспыхивают вместе с основным: голова героя
@export var flash_color: Color = Color(1, 1, 1) # Белая вспышка обычно выглядит сочнее
@export var flash_time := 0.15

var mesh_instance: MeshInstance3D

var _meshes: Array[MeshInstance3D]

func _ready():
	mesh_instance = get_node(mesh_path)
	_meshes.append(mesh_instance)
	for path in extra_meshes:
		_meshes.append(get_node(path))
	
	# Нам не нужно искать материал или назначать его.
	# Мы предполагаем, что на меше УЖЕ висит твой крутой шейдер.

func flash():
	_meshes = _meshes.filter(func(mesh) -> bool: return is_instance_valid(mesh))
	if _meshes.is_empty():
		return

	# Сбрасываем предыдущий твин, если спамим ударами
	var tween = create_tween()
	
	# 1. Устанавливаем цвет вспышки для ЭТОГО конкретного монстра
	# Используем set_instance_shader_parameter
	for mesh in _meshes:
		mesh.set_instance_shader_parameter("hit_flash_color", flash_color)
	
	# 2. Анимируем силу вспышки от 1.0 до 0.0
	# В шейдере мы поставили дефолт 0.0, поэтому вспышка исчезнет сама.
	tween.tween_method(
		func(val):
			for mesh in _meshes:
				if is_instance_valid(mesh): # Горшок брони мог уже отлететь
					mesh.set_instance_shader_parameter("hit_flash_strength", val),
		1.0, # Начинаем с полной яркости
		0.0, # Уходим в ноль
		flash_time
	)
