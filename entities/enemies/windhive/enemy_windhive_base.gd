extends Enemy

## Общее для обычных врагов Гнезда Ветров. Поведение — в состояниях, а клипы модели играем
## напрямую из AnimationPlayer: дерево анимаций старых врагов рассчитано на другой скелет.

@export_group("Corpse")
@export var corpse_time: float = 1.7 ## Сколько лежит тушка, прежде чем раствориться

const CALM_STATES: Array[String] = ["idle", "patrol", "search", "frustrated", "flee"]
const FLOOR_MASK := 8 | 64
const CORPSE_GRAVITY := 22.0

var _loop_clip: StringName


func _ready() -> void:
	await super()
	anim_tree.active = false


## time — за сколько секунд проиграть клип целиком, 0 — со своей скоростью
func play_clip(clip: StringName, time: float = 0.0, blend: float = 0.15) -> void:
	if anim_player.current_animation == clip and anim_player.get_animation(clip).loop_mode == Animation.LOOP_NONE:
		anim_player.stop(true) # Иначе повторный удар не начнётся сначала
	anim_player.play(clip, blend, anim_player.get_animation(clip).length / time if time > 0.0 else 1.0)


## Клип действия: после толчка обычный круг поверх него не включится
func play_action(clip: StringName, time: float = 0.0) -> void:
	_loop_clip = &""
	play_clip(clip, time)


## Клип, к которому враг возвращается, когда вздрогнул от удара
func play_loop(clip: StringName, speed: float = 1.0) -> void:
	_loop_clip = clip
	anim_player.play(clip, 0.2, speed)


## Звук, которого может ещё не быть в проекте
func play_optional(path: String, volume_db: float = 0.0) -> void:
	if ResourceLoader.exists(path):
		AudioManager.play_sfx_3d(load(path), global_position, true, volume_db)


func state_name() -> String:
	return state_machine.current_state.name.to_lower() if state_machine.current_state else ""


func hear_alert(_target: Node3D) -> void:
	if state_name() in CALM_STATES:
		state_machine.change_state(GameConstants.STATE_CHASE)


func _set_ai_locked(locked: bool) -> void:
	var was_locked := is_ai_locked
	super(locked)
	if was_locked and not locked and not is_dead() and not _loop_clip.is_empty():
		play_loop(_loop_clip)


static func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func ray(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask, [get_rid()]))


# ----------------------------------------------------------------------------
# Дерева анимаций нет: его команды превращаем в клипы
# ----------------------------------------------------------------------------
func set_tree_state(_state: String) -> void:
	pass

func set_move_mode(_mode: String) -> void:
	pass

func set_locomotion_blend(_value: float) -> void:
	pass

func set_strafe_blend(_value: float) -> void:
	pass

func trigger_attack_oneshot(_attack: String) -> void:
	pass

func trigger_angry_seek(_time: float) -> void:
	pass

func trigger_hit_oneshot() -> void:
	play_clip(&"hit", 0.0, 0.05)

func trigger_knockdown_oneshot() -> void:
	trigger_hit_oneshot()

func update_movement_animation(_delta: float, _is_turning_in_place: bool = false) -> void:
	pass


# ----------------------------------------------------------------------------
# Смерть: вместо рэгдолла клип и простое падение
# ----------------------------------------------------------------------------
func activate_ragdoll(force_vector: Vector3) -> void:
	$CollisionShape3D.set_deferred("disabled", true)
	play_clip(&"death", 0.0, 0.08)
	velocity = flat(force_vector).limit_length(corpse_push) + Vector3.UP * corpse_lift


func corpse_center() -> Vector3:
	return global_position + Vector3.UP * 0.5


func wait_ragdoll_settle() -> void:
	var elapsed := 0.0
	while elapsed < corpse_time:
		await get_tree().physics_frame
		if not is_inside_tree():
			return
		var delta := get_physics_process_delta_time()
		elapsed += delta
		velocity.y -= CORPSE_GRAVITY * delta
		var step := velocity * delta
		var chest := global_position + Vector3.UP * 0.5
		if ray(chest, chest + flat(step) * 4.0, FLOOR_MASK):
			velocity.x = 0.0
			velocity.z = 0.0
			step = Vector3.UP * step.y
		var ground := ray(chest, global_position + Vector3.UP * minf(step.y, 0.0) + Vector3.DOWN * 0.02, FLOOR_MASK)
		if ground:
			global_position = Vector3(global_position.x + step.x, ground.position.y, global_position.z + step.z)
			velocity = flat(velocity).move_toward(Vector3.ZERO, 12.0 * delta)
		else:
			global_position += step


func ground_ahead(way: Vector3, distance: float) -> bool:
	var place := global_position + flat(way).normalized() * distance + Vector3.UP * 0.6
	return not ray(place, place + Vector3.DOWN * 1.6, FLOOR_MASK).is_empty()
