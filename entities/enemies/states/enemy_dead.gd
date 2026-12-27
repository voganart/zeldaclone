extends State

## Ближе этого к камере тушка становится прозрачной и не закрывает обзор
const CAMERA_CLEAR := 1.4
const CAMERA_FADE := 3.0

var enemy: Enemy
var _corpse_meshes: Array[MeshInstance3D] = []

func _ready() -> void:
	set_process(false)

func enter() -> void:
	set_process(true)
	enemy = entity as Enemy
	if enemy.has_node("AlertIndicator"):
		enemy.get_node("AlertIndicator").queue_free()
	AIDirector.release_slot(enemy)
	AIDirector.return_attack_token(enemy)
	
	# Полная остановка логики
	enemy.set_physics_process(false)
	
	# Выключаем хитбоксы атаки
	if enemy.combat_component:
		enemy.combat_component._stop_hitbox_monitoring()
	
	_collect_meshes(enemy, _corpse_meshes)
	
	# --- RAGDOLL START ---
	
	# Рассчитываем направление удара
	var knockback_force = enemy.velocity # Враг уже летит от удара (take_damage задает velocity)
	
	# Если скорость маленькая, добавим дефолтный пинок назад
	if knockback_force.length() < 1.0:
		knockback_force = -enemy.global_transform.basis.z * 5.0
	
	# Запускаем физику
	enemy.activate_ragdoll(knockback_force)
	
	# ---------------------
	
	# Ждем, пока тушка наваляется
	if enemy.has_method("wait_ragdoll_settle"):
		await enemy.wait_ragdoll_settle()
	else:
		await get_tree().create_timer(4.0).timeout
	
	_fade_out_and_free()

# Свой _process: машину состояний у оглушённого врага останавливают
func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera or not enemy.is_inside_tree():
		return
	var distance := camera.global_position.distance_to(enemy.corpse_center())
	var hidden := 1.0 - smoothstep(CAMERA_CLEAR, CAMERA_FADE, distance)
	for mesh in _corpse_meshes:
		if is_instance_valid(mesh):
			mesh.transparency = hidden

func _fade_out_and_free() -> void:
	var meshes_to_fade: Array[MeshInstance3D] = []
	var materials_to_fade: Array[Material] = []
	_collect_meshes(enemy, meshes_to_fade)
	
	# 1. Создаем дубликаты материалов для растворения
	for mesh in meshes_to_fade:
		for surface in mesh.get_surface_override_material_count():
			var mat = mesh.get_active_material(surface)
			if not (mat is ShaderMaterial or mat is BaseMaterial3D):
				continue
			var new_mat: Material = mat.duplicate()
			new_mat.next_pass = null # обводка не растворяется — убираем сразу
			if new_mat is BaseMaterial3D:
				new_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mesh.set_surface_override_material(surface, new_mat)
			materials_to_fade.append(new_mat)

	# 2. Анимация растворения
	if materials_to_fade.size() > 0:
		var t: float = 0.0
		var fade_speed: float = 0.5
		while t < 1.0:
			if not is_instance_valid(enemy) or not enemy.is_inside_tree(): return
			var dt = get_process_delta_time()
			t += dt * fade_speed
			for mat in materials_to_fade:
				if mat is ShaderMaterial:
					mat.set_shader_parameter("dissolve_amount", t)
				elif mat is BaseMaterial3D:
					mat.albedo_color.a = 1.0 - t
			await get_tree().process_frame
			
	# 3. БЕЗОПАСНОЕ УДАЛЕНИЕ (FIX)
	if is_instance_valid(enemy):
		# Сначала отключаем меши и очищаем материалы, чтобы RenderingServer перестал их трогать
		for mesh in meshes_to_fade:
			if is_instance_valid(mesh):
				mesh.visible = false # Скрываем, чтобы не рендерился
				for surface in mesh.get_surface_override_material_count():
					mesh.set_surface_override_material(surface, null) # Убираем ссылку на материал
		
		# Ждем 1 кадр, чтобы RenderingServer обновил состояние и "забыл" про эти материалы
		await get_tree().process_frame
		
		# Теперь удаляем саму ноду
		if is_instance_valid(enemy):
			enemy.queue_free()

func _collect_meshes(node: Node, result: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		if "Debug" not in node.name:
			result.append(node)
	for child in node.get_children():
		_collect_meshes(child, result)
