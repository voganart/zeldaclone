class_name GroundSlamAbility
extends Node

const FISSURE := preload("res://entities/player/hammer/hammer_fissure.gd")
const TREE_SHAKE := preload("res://vfx/tree_shake/tree_shake.gd")

@export_group("Ground Slam")
@export var slam_damage: float = 2.0 ## Жакамче хватает одного удара
@export var slam_radius: float = 3.0
@export var slam_descent_speed: float = 20.0
@export var slam_knockback: float = 0.3
@export var slam_cooldown: float = 2.0
@export var slam_windup_delay: float = 0.5
@export var slam_acceleration: float = 50.0
@export var slam_min_height: float = 2.5
@export var slam_end_anim_speed: float = 1.5
@export var slam_vfx_index: int = 2
## Ступень I-III (1-3): вид удара и сила тряски
@export_range(1, 3) var slam_tier: int = 1

@export var slam_toss: float = 6.5 ## Как высоко подбрасывает всех вокруг: удар без молота — против толпы

@export_group("Hammer") # С молотом — против одного крепкого: круг уже, урон больше, и трещина бежит вперёд
@export var hammer_radius: float = 0.75 ## Во сколько раз уже круг
@export var hammer_damage: float = 5.0
@export var hammer_toss: float = 3.0
@export var fissure_length: float = 7.0 ## Трещина: бьёт всех на пути, сбивает щиты
@export var fissure_damage: float = 2.0
@export var hammer_windup: float = 1.7 ## Во сколько раз дольше замах: Тико успевает перекувырнуться
@export var hammer_ahead: float = 1.0 ## Молот бьёт в землю перед Тико, м: отсюда идут трещины
@export var hammer_breaks: int = 4 ## Сколько частей брони сбивает: четыре — вся

@export_group("Crowd") # Удар сверху — ответ на толпу мелочи
@export var crowd_size: int = 3 ## Столько врагов одним ударом — уже толпа
@export var crowd_refund: float = 0.75 ## Какую долю перезарядки возвращает толпа

@export_group("Juice & Feedback")
@export var hs_time_scale: float = 0.05
@export var hs_duration: float = 0.15
@export var camera_shake_strength: float = 0.8
@export var camera_shake_duration: float = 0.25
## Тряска при ударе в пустую землю
@export var empty_shake_strength: float = 0.45
## Доля тряски на каждой ступени
@export var tier_shake: PackedFloat32Array = [0.4, 0.7, 1.0]

var is_slamming: bool = false
var is_recovering: bool = false

var cooldown_timer: float = 0.0
var windup_length: float = 0.0
var _windup_timer: float = 0.0
var _fall_time: float = 0.0
var _animation_phase: String = ""
var _impact_processed: bool = false
var _playing_end_anim: bool = false
var is_unlocked: bool = false

var actor: CharacterBody3D
var anim_player: AnimationPlayer

var slam_area: Area3D
var slam_shape: CollisionShape3D

signal cooldown_updated(time_left: float, max_time: float)

func _ready() -> void:
	var parent = get_parent()
	if parent is CharacterBody3D:
		actor = parent
	elif parent.get_parent() is CharacterBody3D:
		actor = parent.get_parent()
	
	if actor:
		anim_player = actor.get_node_or_null("character/AnimationPlayer")
		if not anim_player:
			anim_player = actor.find_child("AnimationPlayer", true, false)
		call_deferred("_setup_slam_area")

func _setup_slam_area() -> void:
	if not is_instance_valid(actor): return

	slam_area = Area3D.new()
	slam_area.name = "SlamDetectionArea"
	actor.add_child(slam_area)
	slam_area.position = Vector3(0, 1.0, 0)
	slam_area.collision_layer = 0 
	slam_area.collision_mask = 0xFFFFFFFF 
	slam_area.monitorable = false 
	slam_area.monitoring = false 
	
	slam_shape = CollisionShape3D.new()
	var sphere = SphereShape3D.new()
	sphere.radius = slam_radius
	slam_shape.shape = sphere
	slam_area.add_child(slam_shape)

func _process(delta: float) -> void:
	if cooldown_timer > 0:
		cooldown_timer -= delta
		cooldown_updated.emit(cooldown_timer, slam_cooldown)
	else:
		if cooldown_timer > -1.0:
			cooldown_updated.emit(0.0, slam_cooldown)
			cooldown_timer = -2.0

# === НОВАЯ ФУНКЦИЯ СБРОСА ===
func reset_state() -> void:
	is_slamming = false
	is_recovering = false
	_impact_processed = false
	_playing_end_anim = false
	
	if slam_area:
		slam_area.monitoring = false
		
	# Возвращаем коллизию с врагами (слой 3), если она была отключена
	if actor:
		actor.set_collision_mask_value(3, true)
# ============================

func can_slam() -> bool:
	if not is_unlocked: return false
	if PlayerData.held_weapon() == &"yarn": return false # С клубком кнопка удара бросает его
	if actor.plunge_ability.is_ready_weapon(): return false # С мечом с воздуха другой удар
	if is_slamming or is_recovering: return false
	if actor.is_on_floor(): return false
	if cooldown_timer > 0: return false
	if "current_jump_count" in actor and actor.current_jump_count < 2:
		return false
	
	var space_state = actor.get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(actor.global_position, actor.global_position + Vector3(0, -slam_min_height, 0))
	query.exclude = [actor]
	var result = space_state.intersect_ray(query)
	if result: return false
	return true

## Доля замаха: 0 — начал, 1 — падает
func windup_share() -> float:
	return 1.0 - clampf(_windup_timer / maxf(windup_length, 0.01), 0.0, 1.0)

func is_winding_up() -> bool:
	return is_slamming and _windup_timer > 0.0

## Радиус с учётом молота в руках
func get_radius() -> float:
	return slam_radius * (hammer_radius if actor.hammer.is_equipped() else 1.0)

func start_slam() -> void:
	if not can_slam(): return
	
	is_slamming = true
	is_recovering = false
	cooldown_timer = slam_cooldown
	windup_length = slam_windup_delay * (hammer_windup if actor.hammer.is_equipped() else 1.0)
	_windup_timer = windup_length
	_fall_time = 0.0
	_animation_phase = "start"
	_impact_processed = false
	_playing_end_anim = false
	
	if slam_shape and slam_shape.shape is SphereShape3D:
		slam_shape.shape.radius = get_radius()
	
	if slam_area:
		slam_area.monitoring = true
	
	actor.set_collision_mask_value(3, false)
	actor.velocity = Vector3.ZERO
	
	if actor.has_method("set_slam_state"):
		actor.set_slam_state("start")

func update_physics(delta: float) -> bool:
	if is_recovering:
		actor.velocity.x = move_toward(actor.velocity.x, 0, 1.0)
		actor.velocity.z = move_toward(actor.velocity.z, 0, 1.0)
		return true

	if not is_slamming: return false
	
	_break_objects_below()

	if actor.is_on_floor() and not _impact_processed:
		_perform_impact()
		return true
		
	if _windup_timer > 0:
		_windup_timer -= delta
		actor.velocity = Vector3.ZERO
		if _windup_timer <= 0:
			_animation_phase = "mid"
			if actor.has_method("set_slam_state"):
				actor.set_slam_state("mid")
		return true
	
	_fall_time += delta
	var current_speed = 5.0 * exp(slam_acceleration * _fall_time)
	current_speed = min(current_speed, slam_descent_speed)
	
	actor.velocity.x = 0
	actor.velocity.z = 0
	actor.velocity.y = - current_speed
	
	_check_ground_proximity()
	return true

func _break_objects_below() -> void:
	var space_state = actor.get_world_3d().direct_space_state
	var shape = SphereShape3D.new()
	shape.radius = 0.5 
	var params = PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis(), actor.global_position + Vector3(0, -1.0, 0))
	params.exclude = [actor]
	params.collision_mask = 0xFFFFFFFF 
	var results = space_state.intersect_shape(params)
	
	for result in results:
		var body = result.collider
		if not is_instance_valid(body): continue
		if body is RigidBody3D or body is BreakableObject:
			if body.has_method("take_damage"):
				body.take_damage(999.0, Vector3.DOWN * 10.0, true)
				if body.has_method("set_collision_layer_value"):
					body.collision_layer = 0
					body.collision_mask = 0
				elif body is CollisionObject3D:
					body.collision_layer = 0
					body.collision_mask = 0

func _check_ground_proximity() -> void:
	if _playing_end_anim: return
	if _animation_phase != "mid": return
	
	var space_state = actor.get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(actor.global_position, actor.global_position + Vector3(0, 1.5, 0))
	query.exclude = [actor]
	var result = space_state.intersect_ray(query)
	
	if result:
		_animation_phase = "end"
		_playing_end_anim = true
		if actor.has_method("set_slam_state"):
			actor.set_slam_state("end")

func _perform_impact() -> void:
	if _impact_processed: return
	_impact_processed = true
	
	is_slamming = false
	is_recovering = true
	
	if actor.get("sfx_slam_impact"):
		actor.sfx_slam_impact.play_random()
	
	if not _playing_end_anim:
		if actor.has_method("set_slam_state"):
			actor.set_slam_state("end")
	
	var anim_len = 1.0
	if anim_player and anim_player.has_animation(GameConstants.ANIM_PLAYER_SLAM_END):
		anim_len = anim_player.get_animation(GameConstants.ANIM_PLAYER_SLAM_END).length
	
	var wait_time = anim_len / slam_end_anim_speed
	
	_spawn_impact_vfx()
	TREE_SHAKE.shake_around(actor.get_tree(), actor.global_position, get_radius())
	_deal_damage() 
	for seal in actor.get_tree().get_nodes_in_group("slam_seals"):
		if actor.global_position.distance_to(seal.global_position) < seal.radius:
			seal.on_ground_slam()
	
	if slam_area:
		slam_area.monitoring = false
	
	actor.set_collision_mask_value(3, true)
	print("Slam Impact!")
	
	await get_tree().create_timer(wait_time).timeout
	if not is_instance_valid(actor): return
	
	is_recovering = false
	_playing_end_anim = false

func _spawn_impact_vfx() -> void:
	var place := actor.global_position
	var with_hammer: bool = actor.hammer.is_equipped()
	if with_hammer:
		place += actor.global_basis.z.slide(Vector3.UP).normalized() * hammer_ahead
	var vfx = VfxPool.spawn_effect(slam_vfx_index, place)
	if vfx:
		# Экземпляр общий с боссом и прошлыми ударами: размер и ступень задаём каждый раз
		vfx.radius = get_radius()
		vfx.tier = maxi(slam_tier, 2) if with_hammer else slam_tier # Молот тяжелее: трещины всегда светятся

func _deal_damage() -> void:
	if not slam_area: return
	
	var bodies = slam_area.get_overlapping_bodies()
	
	var targets_hit = 0
	var beaten := 0
	var with_hammer: bool = actor.hammer.is_equipped()
	var struck: Array[Node3D] = []
	
	for body in bodies:
		if not is_instance_valid(body): continue
		if body == actor: continue
		
		if body.has_method("take_damage"):
			targets_hit += 1 
			
			var push_dir = (body.global_position - actor.global_position).normalized()
			var knockback_vec = push_dir * 8.0 
			knockback_vec.y = hammer_toss if with_hammer else slam_toss
			struck.append(body)
			
			if body.has_method("receive_push"):
				body.receive_push(push_dir * 3.0)
			elif body is RigidBody3D:
				body.apply_central_impulse(push_dir * 10.0) 
			
			var was_alive: bool = body.is_in_group(GameConstants.GROUP_ENEMIES) and body.has_method("is_dead") and not body.is_dead()
			var breaks: Variant = body.get(&"slam_breaks") if actor.hammer.is_equipped() else null
			if breaks != null:
				body.set(&"slam_breaks", hammer_breaks)
			body.take_damage(hammer_damage if with_hammer else slam_damage, knockback_vec, true)
			if breaks != null and is_instance_valid(body):
				body.set(&"slam_breaks", breaks)
			if was_alive and (body.is_dead() or body is Enemy and body.health_component.current_health <= 0.0):
				beaten += 1
	
	if with_hammer:
		FISSURE.launch(actor, fissure_length, fissure_damage, hammer_ahead, struck)
	if beaten >= crowd_size:
		_reward_crowd(beaten)
	var shake := tier_shake[slam_tier - 1]
	if targets_hit > 0:
		GameEvents.camera_shake_requested.emit(camera_shake_strength * shake, camera_shake_duration)
		GameManager.hit_stop_smooth(hs_time_scale, hs_duration, 0.0, 0.1)
	else:
		GameEvents.camera_shake_requested.emit(empty_shake_strength * shake, camera_shake_duration)

# Чем больше врагов под одним ударом, тем щедрее: Вабо сверх обычного и почти готовый следующий удар
func _reward_crowd(beaten: int) -> void:
	cooldown_timer *= 1.0 - crowd_refund
	GameEvents.save_feedback_requested.emit(StringName(tr("slam_crowd") % beaten))
	for i in beaten - crowd_size + 1:
		var pickup = ItemPool.spawn_item(1, actor.global_position + Vector3.UP)
		if pickup:
			pickup.apply_impulse(Vector3(randf_range(-1.0, 1.0), 5.0, randf_range(-1.0, 1.0)).normalized() * 5.0)
