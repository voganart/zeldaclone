extends Node

signal prewarm_finished

const PREWARM_FRAMES := 3

## Индексы сцен — публичный контракт: 0 blood, 1 crate, 2 slam, 3 heal, 4 vabo, 5 jump_dust,
## 6 hit_impact, 7 hit_impact_heavy, 8 roll_dust, 9 dash_burst, 10 perfect_dodge,
## 11 enemy_portal, 12 stone_crumble, 13 water_splash.
@export var effect_scenes: Array[PackedScene] = []
## Максимум экземпляров на индекс. 0 — не пулить (инстанс + queue_free).
@export var pool_sizes: PackedInt32Array = PackedInt32Array()
## Через сколько секунд экземпляр возвращается в пул (или удаляется).
@export var effect_lifetimes: PackedFloat32Array = PackedFloat32Array()
## Значения для индексов, которых нет в массивах выше.
@export var default_pool_size: int = 4
@export var effect_lifetime: float = 2.5

# Экземпляры живут под самим автолоадом, поэтому смена сцены и смерть
# родителя их не удаляют. Привязанные эффекты следуют за целью в _process.
class PooledEffect:
	var node: Node3D
	var particles: Array = []
	var animation: AnimationPlayer
	var animation_name: StringName
	var time_left: float = 0.0
	var spawn_order: int = 0
	var scene_id: int = 0
	var target = null
	var target_offset: Vector3 = Vector3.ZERO

var _pools: Array[Array] = []
var _active: Array[PooledEffect] = []
var _spawn_counter: int = 0
var _prewarm_completed: bool = false
var _prewarm_in_progress: bool = false

func _ready():
	add_to_group("vfx_pool")
	for i in effect_scenes.size():
		_pools.append([])
	set_process(false)

func _process(delta: float) -> void:
	var scene_id := _get_scene_id()
	for i in range(_active.size() - 1, -1, -1):
		var entry := _active[i]
		entry.time_left -= delta
		if entry.time_left <= 0.0 or entry.scene_id != scene_id or not is_instance_valid(entry.node):
			_release(entry)
			_active.remove_at(i)
		elif entry.target != null:
			_follow_target(entry)

	if _active.is_empty():
		set_process(false)

func prewarm_all_effects() -> void:
	if _prewarm_completed:
		return
	if _prewarm_in_progress:
		await prewarm_finished
		return
	if not is_instance_valid(get_tree().current_scene):
		return

	_prewarm_in_progress = true
	var prewarm_position := Vector3.ZERO
	var camera := get_viewport().get_camera_3d()
	if camera:
		prewarm_position = camera.global_position - camera.global_transform.basis.z * 3.0

	# Показываем по одному экземпляру каждого эффекта, чтобы скомпилировались шейдеры
	var transient_effects: Array = []
	for effect_idx in effect_scenes.size():
		if not effect_scenes[effect_idx]:
			continue
		while _pools[effect_idx].size() < _get_pool_size(effect_idx):
			_pools[effect_idx].append(_create_entry(effect_idx))
		var effect = spawn_effect(effect_idx, prewarm_position)
		if _get_pool_size(effect_idx) <= 0:
			transient_effects.append(effect)

	for i in PREWARM_FRAMES:
		await RenderingServer.frame_post_draw
	await get_tree().process_frame

	for effect in transient_effects:
		if is_instance_valid(effect):
			effect.queue_free()
	for entry in _active:
		_release(entry)
	_active.clear()

	_prewarm_completed = true
	_prewarm_in_progress = false
	prewarm_finished.emit()

## Возвращает узел эффекта (не хранить: экземпляр будет переиспользован).
func spawn_effect(effect_idx: int, position: Vector3, rotation: Vector3 = Vector3.ZERO) -> Node3D:
	if not _is_valid_index(effect_idx):
		return null
	if _get_pool_size(effect_idx) <= 0:
		return _spawn_transient(effect_idx, get_tree().current_scene, position, rotation, true)

	var entry := _acquire(effect_idx)
	entry.target = null
	entry.node.global_position = position
	entry.node.global_rotation = rotation
	_play(entry, effect_idx)
	return entry.node

func spawn_attached_effect(effect_idx: int, parent: Node3D, local_offset: Vector3 = Vector3.ZERO) -> Node3D:
	if not _is_valid_index(effect_idx):
		return null
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	if _get_pool_size(effect_idx) <= 0:
		return _spawn_transient(effect_idx, parent, local_offset, Vector3.ZERO, false)

	var entry := _acquire(effect_idx)
	entry.target = parent
	entry.target_offset = local_offset
	_follow_target(entry)
	_play(entry, effect_idx)
	return entry.node

# --- Вспомогательные функции ---

func _is_valid_index(effect_idx: int) -> bool:
	if effect_idx < 0 or effect_idx >= effect_scenes.size() or not effect_scenes[effect_idx]:
		printerr("VfxPool: Invalid effect index or scene not set: ", effect_idx)
		return false
	return true

func _get_pool_size(effect_idx: int) -> int:
	return pool_sizes[effect_idx] if effect_idx < pool_sizes.size() else default_pool_size

func _get_lifetime(effect_idx: int) -> float:
	return effect_lifetimes[effect_idx] if effect_idx < effect_lifetimes.size() else effect_lifetime

func _get_scene_id() -> int:
	var scene = get_tree().current_scene
	return scene.get_instance_id() if is_instance_valid(scene) else 0

func _acquire(effect_idx: int) -> PooledEffect:
	var pool: Array = _pools[effect_idx]
	var oldest: PooledEffect = null
	for i in range(pool.size() - 1, -1, -1):
		var entry: PooledEffect = pool[i]
		if not is_instance_valid(entry.node) or entry.node.is_queued_for_deletion():
			_active.erase(entry)
			pool.remove_at(i)
			continue
		if entry.time_left <= 0.0:
			return entry
		if oldest == null or entry.spawn_order < oldest.spawn_order:
			oldest = entry

	if oldest != null and pool.size() >= _get_pool_size(effect_idx):
		return oldest

	var new_entry := _create_entry(effect_idx)
	pool.append(new_entry)
	return new_entry

func _create_entry(effect_idx: int) -> PooledEffect:
	var entry := PooledEffect.new()
	entry.node = effect_scenes[effect_idx].instantiate() as Node3D
	entry.node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	entry.node.visible = false
	_collect_particles(entry.node, entry.particles)

	entry.animation = entry.node.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if entry.animation:
		if entry.animation.has_animation("play"):
			entry.animation_name = &"play"
		elif entry.animation.has_animation("default"):
			entry.animation_name = &"default"
		elif not entry.animation.get_animation_list().is_empty():
			entry.animation_name = entry.animation.get_animation_list()[0]

	add_child(entry.node)
	return entry

func _collect_particles(node: Node, result: Array) -> void:
	if node is GPUParticles3D or node is CPUParticles3D:
		node.one_shot = true
		result.append(node)
	for child in node.get_children():
		_collect_particles(child, result)

func _play(entry: PooledEffect, effect_idx: int) -> void:
	if not _active.has(entry):
		_active.append(entry)
	_spawn_counter += 1
	entry.spawn_order = _spawn_counter
	entry.time_left = _get_lifetime(effect_idx)
	entry.scene_id = _get_scene_id()

	entry.node.visible = true
	entry.node.reset_physics_interpolation()
	for particles in entry.particles:
		particles.restart()
	if entry.animation and entry.animation_name != &"":
		entry.animation.stop(true)
		entry.animation.play(entry.animation_name)
		# Сразу применяем первый кадр, чтобы не мелькнуло состояние прошлого запуска
		entry.animation.seek(0.0, true)
	set_process(true)

func _release(entry: PooledEffect) -> void:
	entry.time_left = 0.0
	entry.target = null
	if not is_instance_valid(entry.node):
		return
	entry.node.visible = false
	if entry.animation:
		# keep_state: обычный stop() применил бы первый кадр и снова включил частицы
		entry.animation.stop(true)

func _follow_target(entry: PooledEffect) -> void:
	# Цель погибла или вышла из дерева: эффект доигрывает на последнем месте
	if not is_instance_valid(entry.target) or not entry.target.is_inside_tree():
		entry.target = null
		return
	var target_transform: Transform3D = entry.target.get_global_transform_interpolated()
	entry.node.global_position = target_transform * entry.target_offset
	if absf(target_transform.basis.determinant()) > 0.0001:
		entry.node.global_basis = target_transform.basis.orthonormalized()

# CrateExplosion перестраивает своё дерево в RigidBody-осколки и сам себя удаляет,
# перезапустить его нельзя.
func _spawn_transient(effect_idx: int, parent: Node, position: Vector3, rotation: Vector3, is_global: bool) -> Node3D:
	if not is_instance_valid(parent):
		return null
	var effect := effect_scenes[effect_idx].instantiate() as Node3D
	effect.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(effect)
	if is_global:
		effect.global_position = position
		effect.global_rotation = rotation
	else:
		effect.position = position

	var particles: Array = []
	_collect_particles(effect, particles)
	for node in particles:
		node.emitting = true
	get_tree().create_timer(_get_lifetime(effect_idx), false).timeout.connect(effect.queue_free)
	return effect
