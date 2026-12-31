class_name Enemy
extends CharacterBody3D

## ============================================================================
## ENEMY CONTROLLER
## ============================================================================

# ============================================================================
# EXPORTS
# ============================================================================
const ELITE_PER_ECHO := 0.15 ## В Эхе уровня элита встречается чаще
const LEADER_RANK := 3 ## На Эхе III у каждой группы есть вожак
const LEADER_SPACING := 20.0
const HEALTH_PER_ECHO := 0.4
const SLAM_STUN := 1.2 ## Удар с неба мелочь сносит, а умного врага сбивает с ног: окно для серии

@export_group("Debug")
@export var show_debug_label: bool = true

@export_group("Bestiary")
@export var bestiary_id: StringName ## Страница в дневнике, пусто — без страницы

@export_group("AI Settings")
@export var can_flee: bool = true
@export_range(0.0, 1.0) var flee_health_threshold: float = 0.25
@export_range(0.0, 1.0) var flee_chance: float = 0.3
@export var help_radius: float = 15.0 
@export var fallback_patrol_radius: float = 5.0

@export_group("Difficulty")
## Здоровье растёт с Эхом и зависит от сложности
@export var scales_health: bool = false
## Жакамчи: сложность не трогает, а в Эхе одним ударом сверху их убивает только следующая его ступень
@export var grows_with_echo: bool = false
@export var break_free_hits: int = 0 ## После стольких обычных ударов подряд вырывается, 0 — никогда
@export var break_free_delay: float = 0.3 ## Через столько после последнего из них
@export_range(0.0, 1.0) var break_free_chance: float = 1.0
@export_range(0.0, 1.0) var counter_chance: float = 0.35 ## Вырвался — отвечает ударом, а не отскоком

@export_group("Attack Timing")
## Время удара (сек) для анимаций без Call Method трека `_check_attack_hit`
@export var fallback_attack_hit_times: Dictionary = {
	"Monstr_attack_1": 0.55,
	"Monstr_attack_2": 0.45,
}

@export_group("Elite")
@export_range(0.0, 1.0) var elite_chance: float = 0.15
@export var elite_health_multiplier: float = 1.5
@export var elite_speed_multiplier: float = 1.15
@export var elite_cooldown_multiplier: float = 0.7
@export var elite_scale: float = 1.2
@export var elite_vabo_drop: int = 3
@export var elite_color: Color = Color(1.0, 0.3, 0.1)

@export_group("Navigation Avoidance")
@export var enable_avoidance: bool = true 
@export var agent_radius: float = 0.6 

@export_group("Hit Stop Settings")
@export var hit_stop_lethal_time_scale: float = 0.5
@export var hit_stop_lethal_duration: float = 0.2
@export var hit_stop_local_duration: float = 0.08

@export_group("AI Specific Movement")
# Базовые Walk/Run/Accel/Rotation теперь в MovementComponent!
@export var combat_rotation_speed: float = 20.0 ## Быстрый поворот в бою
@export var attack_rotation_speed: float = 2.0 ## Медленный поворот при ударе
@export_range(0, 180) var strafe_view_angle: float = 45.0

@export var knockback_strength: float = 2.0
@export var knockback_duration: float = 0.5

@export_group("Corpse")
@export var corpse_push: float = 4.5 ## Скорость, с которой тушку отбрасывает от удара
@export var corpse_lift: float = 2.5
@export var corpse_max_speed: float = 7.0 ## Быстрее ни одна часть тела не летит
@export var corpse_max_time: float = 3.0 ## Дольше тушка не катается

@export_group("Footprints")
@export_enum("None:-1", "Boot:0", "Paw:1", "Blob:2") var footprint_kind: int = 1
@export var footprint_scale: float = 1.0

@export_group("Animation Blending")
@export var walk_run_blend_smoothing: float = 4.0
@export_range(0.0, 1.0) var idle_turn_blend: float = 0.2

# ============================================================================
# COMPONENT PROXIES (GETTERS)
# ============================================================================
# Это связывает скрипты состояний (States) с данными компонента
var walk_speed: float:
	get: return movement_component.walk_speed
var run_speed: float:
	get: return movement_component.run_speed
var rotation_speed: float:
	get: return movement_component.rotation_speed
var acceleration: float:
	get: return movement_component.acceleration
var friction: float:
	get: return movement_component.friction

# ============================================================================
# NODE REFERENCES
# ============================================================================
@onready var movement_component: MovementComponent = $Components/MovementComponent
@onready var anim_controller: AnimationController = $Components/AnimationController
@onready var combat_component: CombatComponent = $Components/CombatComponent 
@onready var attack_component: EnemyAttackComponent = $Components/EnemyAttackComponent
@onready var skeleton: Skeleton3D = $Monstr/root/Skeleton3D
@onready var bone_simulator: PhysicalBoneSimulator3D = get_node_or_null("Monstr/root/Skeleton3D/PhysicalBoneSimulator3D")

@onready var debug_label: Label3D = $DebugLabel
@onready var state_machine: StateMachine = $StateMachine
@onready var vision_component: VisionComponent = $Components/VisionComponent
@onready var health_component: Node = $Components/HealthComponent
@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var alert_indicator = $AlertIndicator

@onready var anim_player: AnimationPlayer = $Monstr/AnimationPlayer
@onready var skeleton_for_ragdoll: Node = bone_simulator.get_parent() if bone_simulator else null
@onready var anim_tree: AnimationTree = $Monstr/AnimationTree 

var vfx_pull: Node3D
@onready var player: Node3D = get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER)
@onready var patrol_zone: Area3D = get_parent() as Area3D
@onready var sfx_hurt_voice: RandomAudioPlayer3D = $SoundBank/SfxHurtVoice
@onready var sfx_flesh_hit: RandomAudioPlayer3D = $SoundBank/SfxFleshHit
@onready var sfx_heavy_hit: RandomAudioPlayer3D = $SoundBank/SfxHeavyHit
@onready var sfx_death_impact: RandomAudioPlayer3D = $SoundBank/SfxDeathImpact
@onready var sfx_attack_voice: RandomAudioPlayer3D = $SoundBank/SfxAttackVoice ## Начало замаха
@onready var sfx_attack_hit: RandomAudioPlayer3D = $SoundBank/SfxAttackHit ## Удар достал игрока
@onready var sfx_strike: RandomAudioPlayer3D = get_node_or_null("SoundBank/SfxStrike") ## Сам удар, даже мимо
@onready var sfx_taunt: RandomAudioPlayer3D = get_node_or_null("SoundBank/SfxTaunt") ## Пугает без урона
@onready var health_bar: EnemyHealthBar = get_node_or_null("HealthBar3D")

# ============================================================================
# SHARED DATA
# ============================================================================
const CROWD_VOICE_GAP := 150 # мс
static var _last_lines: Dictionary = {}
var _speaking: RandomAudioPlayer3D
var is_elite: bool = false
var _in_combat_music: bool = false
var patrol_origin: Vector3 = Vector3.ZERO
var frustrated_cooldown: float = 0.0
var hurt_lock_timer: float = 0.0

var current_movement_blend: float = 0.0
var current_strafe_blend: float = 0.0
var is_knocked_back: bool = false
var pending_death: bool = false
var _last_floor := Vector3(0.0, -INF, 0.0) # Где в последний раз стоял на земле
var _death_push: Vector3 = Vector3.ZERO
var _corpse_bones: Array[PhysicalBone3D] = []
var knockback_timer: float = 0.0
var is_ai_locked: bool = false

const VOID_DEPTH := 12.0 ## Провалился настолько — упал с острова

const RALLY_RING := preload("res://vfx/rally_ring/rally_ring.gd")
var _aura: RALLY_RING

const HIT_CHAIN_TIME := 1.2 ## Реже — уже не «подряд»
const FINISHER_STEP := 2
var _hit_chain := 0
var _hit_chain_time := 0.0
var _break_time := -1.0 ## Сколько осталось до рывка из-под ударов, меньше нуля — не собирается

var physics_update_counter: int = 0
var physics_lod_distance_sq: float = 30.0 * 30.0 
var physics_lod_skip_frames: int = 10 

signal died

# ============================================================================
# INITIALIZATION
# ============================================================================
func _ready() -> void:
	if movement_component:
		movement_component.init(self)
		# Значения по умолчанию для врага (можно менять в Инспекторе сцены Enemy)
		# movement_component.push_force = 15.0 # (Лучше настроить в сцене)
	
	if combat_component:
		combat_component.init(self)
		combat_component.hit_landed.connect(_on_attack_landed)
	
	nav_agent.max_speed = walk_speed
	nav_agent.avoidance_enabled = enable_avoidance
	nav_agent.radius = agent_radius
	nav_agent.neighbor_distance = 10.0 
	nav_agent.time_horizon_obstacles = 1.0 
	nav_agent.time_horizon_agents = 1.0    
	
	if not nav_agent.velocity_computed.is_connected(_on_velocity_computed):
		nav_agent.velocity_computed.connect(_on_velocity_computed)
	
	if not is_in_group(GameConstants.GROUP_ENEMIES):
		add_to_group(GameConstants.GROUP_ENEMIES)
	if not bestiary_id.is_empty():
		add_to_group("bestiary")
	
	state_machine.init(self)
	
	if scales_health or grows_with_echo:
		var difficulty := GameSettings.enemy_health_factor() if scales_health else 1.0
		health_component.max_health = roundf(health_component.max_health * difficulty * (1.0 + HEALTH_PER_ECHO * PlayerData.echo_rank))
		health_component.current_health = health_component.max_health
	if elite_chance > 0.0 and (_must_lead() or randf() < elite_chance + PlayerData.echo_rank * ELITE_PER_ECHO):
		_make_elite()
	
	GraphicsManager.quality_changed.connect(_on_quality_changed)
	
	# До паузы: врага могут убить в первый же кадр, прямо на выходе из портала
	if health_component:
		health_component.died.connect(_on_died)
		health_component.health_changed.connect(_on_health_changed)
	
	await get_tree().process_frame
	if not is_inside_tree() or is_dead(): return
	patrol_origin = global_position
	nav_agent.set_navigation_map(get_world_3d().navigation_map)
	GameEvents.player_died.connect(_on_player_died)
	
	if can_flee:
		can_flee = (randf() <= flee_chance)

	if anim_tree: anim_tree.active = true 
	set_tree_state("alive")
	set_move_mode("normal")
	
	physics_update_counter = randi() % physics_lod_skip_frames
	
	AIDirector.register_enemy(self)
	_stow_ragdoll()

func _on_quality_changed(settings: Dictionary):
	if settings.has("ai_phys_lod_dist_sq"):
		physics_lod_distance_sq = settings["ai_phys_lod_dist_sq"]
	if settings.has("ai_phys_lod_skip"):
		physics_lod_skip_frames = settings["ai_phys_lod_skip"]
	print("Enemy %s: Physics LODs updated." % name)

func _exit_tree() -> void:
	set_combat_music(false)
	AIDirector.release_slot(self)
	AIDirector.unregister_enemy(self)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER)

	if is_on_floor():
		_last_floor = global_position
	elif global_position.y < _last_floor.y - VOID_DEPTH:
		_die_in_void()
		return

	if hurt_lock_timer > 0:
		hurt_lock_timer = max(hurt_lock_timer - delta, 0.0)
	_update_break_free(delta)

	if is_instance_valid(player):
		var dist_sq = global_position.distance_squared_to(player.global_position)
		if dist_sq > physics_lod_distance_sq: 
			physics_update_counter += 1
			if physics_update_counter < physics_lod_skip_frames:
				if not is_on_floor():
					movement_component.apply_gravity(delta)
					move_and_slide()
				return 
			else:
				physics_update_counter = 0 

	if show_debug_label and debug_label:
		debug_label.visible = true
		_update_debug_info()
	elif debug_label:
		debug_label.visible = false
		
	if movement_component:
		movement_component.apply_gravity(delta)

	if is_knocked_back:
		if knockback_timer > 0:
			knockback_timer -= delta
		
		# Торможение при откидывании (используем friction из компонента)
		var friction_val = friction if movement_component else 2.0
		velocity.x = move_toward(velocity.x, 0, friction_val * delta)
		velocity.z = move_toward(velocity.z, 0, friction_val * delta)
		
		move_and_slide()
		update_movement_animation(delta) # машина состояний заперта, ноги гасим сами
		if knockback_timer <= 0 and is_on_floor():
			is_knocked_back = false
			velocity = Vector3.ZERO
			if pending_death:
				_finalize_death()
				return
			if hurt_lock_timer <= 0:
				_set_ai_locked(false)
		return

	if hurt_lock_timer > 0:
		if movement_component:
			movement_component.apply_gravity(delta)
		velocity.x = move_toward(velocity.x, 0, friction * delta)
		velocity.z = move_toward(velocity.z, 0, friction * delta)
		move_and_slide()
		update_movement_animation(delta)
		return
	elif is_ai_locked:
		_set_ai_locked(false)

	if frustrated_cooldown > 0:
		frustrated_cooldown -= delta

	var state_name = state_machine.current_state.name.to_lower()
	if state_name != "dead":
		move_and_slide()
		
	if movement_component:
		movement_component.handle_pushing(false)

## Удар и получение удара видно всегда: их анимацию не прореживаем
func needs_smooth_animation() -> bool:
	return is_knocked_back or hurt_lock_timer > 0.0 or state_machine.current_state.name in [&"Attack", &"Guard", &"Evade"]

func set_animation_process_mode(is_manual: bool):
	if anim_tree:
		if is_manual:
			anim_tree.process_callback = AnimationPlayer.ANIMATION_PROCESS_MANUAL
		else:
			anim_tree.process_callback = AnimationPlayer.ANIMATION_PROCESS_PHYSICS

func manual_animation_advance(delta: float):
	if anim_tree and anim_tree.process_callback == AnimationPlayer.ANIMATION_PROCESS_MANUAL:
		anim_tree.advance(delta)

func _on_visible_on_screen_notifier_3d_screen_entered():
	# У трупа дерево выключено рэгдоллом — не включаем обратно
	if anim_tree and not is_dead():
		anim_tree.active = true

func _on_visible_on_screen_notifier_3d_screen_exited():
	if anim_tree:
		anim_tree.active = false

# ============================================================================
# MOVEMENT HELPERS
# ============================================================================
## Видит игрока прямо сейчас. Сквозь стены не чует даже вплотную
func sees_player() -> bool:
	return is_instance_valid(player) and vision_component.can_see_target(player)

## Игрок рядом по прямой, но идти к нему в обход: между нами стена
func is_player_walled_off(detour_ratio: float = 1.6) -> bool:
	if not is_instance_valid(player):
		return false
	var path := NavigationServer3D.map_get_path(
		nav_agent.get_navigation_map(), global_position, player.global_position, true)
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length > global_position.distance_to(player.global_position) * detour_ratio + 1.0

func move_toward_path() -> void:
	if nav_agent.is_navigation_finished():
		nav_agent.set_velocity(Vector3.ZERO)
		return
	
	var next_pos = nav_agent.get_next_path_position()
	var direction = (next_pos - global_position).normalized()
	direction.y = 0
	
	var desired_velocity = direction * nav_agent.max_speed
	nav_agent.set_velocity(desired_velocity)

func _on_velocity_computed(safe_velocity: Vector3) -> void:
	if is_knocked_back: return
	
	var target_vel = safe_velocity
	target_vel.y = velocity.y
	
	
	# ИСПОЛЬЗУЕМ ACCELERATION ИЗ КОМПОНЕНТА!
	# Это обеспечивает плавный разгон и остановку согласно настройкам.
	var accel = acceleration if movement_component else 20.0
	velocity = velocity.move_toward(target_vel, accel * get_physics_process_delta_time())

func handle_rotation(delta: float, target_override: Vector3 = Vector3.ZERO, speed_override: float = -1.0) -> void:
	var look_dir: Vector2 = Vector2.ZERO
	
	if target_override != Vector3.ZERO:
		var dir_3d = (target_override - global_position).normalized()
		look_dir = Vector2(dir_3d.x, dir_3d.z)
	elif velocity.length_squared() > 0.1:
		look_dir = Vector2(velocity.x, velocity.z).normalized()
	else:
		return

	# Если speed_override не задан, используем базовый rotation_speed из компонента
	var current_speed = speed_override
	if current_speed <= 0:
		current_speed = rotation_speed # Геттер берет из компонента
		
	if look_dir.length_squared() > 0.001:
		var target_angle = atan2(look_dir.x, look_dir.y)
		rotation.y = lerp_angle(rotation.y, target_angle, current_speed * delta)

func receive_push(push: Vector3) -> void:
	velocity += push

## Бросок на удар: летит со скоростью push в течение time секунд
func leap(push: Vector3, _time: float) -> void:
	velocity = Vector3(push.x, velocity.y, push.z)

func _set_ai_locked(locked: bool) -> void:
	if is_ai_locked == locked:
		return
	is_ai_locked = locked
	state_machine.set_process(not locked)
	state_machine.set_physics_process(not locked)
	if locked:
		nav_agent.set_velocity(Vector3.ZERO)

# ============================================================================
# ANIMATION & STATE WRAPPERS
# ============================================================================
func set_tree_state(state_name: String):
	anim_controller.set_state(state_name)

func set_move_mode(mode_name: String):
	anim_controller.set_move_mode(mode_name)

func set_locomotion_blend(value: float):
	anim_controller.set_locomotion_blend(value)
	anim_tree.set("parameters/chase_blend/blend_position", value)

func set_strafe_blend(value: float):
	anim_tree.set("parameters/strafe_blend/blend_position", value)

func trigger_attack_oneshot(attack_name: String):
	var idx = 0
	if "2" in attack_name: idx = 1
	if "3" in attack_name: idx = 2
	anim_controller.trigger_attack(idx)

func trigger_hit_oneshot():
	anim_controller.trigger_hit()

func trigger_knockdown_oneshot():
	anim_tree.set(GameConstants.TREE_ONE_SHOT_KNOCKDOWN, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)

func trigger_angry_seek(time: float):
	anim_tree.set(GameConstants.TREE_ANGRY_SEEK, time)

func update_movement_animation(delta: float, is_turning_in_place: bool = false) -> void:
	var current_state_name = state_machine.current_state.name.to_lower()
	var horizontal_velocity = Vector3(velocity.x, 0, velocity.z)
	var speed_length = horizontal_velocity.length()

	var should_force_idle = is_knocked_back or current_state_name == "hit"
	if current_state_name == "attack" and speed_length < 0.5:
		should_force_idle = true

	if should_force_idle:
		current_movement_blend = move_toward(current_movement_blend, 0.0, delta * 5.0)
		set_locomotion_blend(current_movement_blend)
		return

	var local_velocity = global_transform.basis.inverse() * horizontal_velocity
	
	if current_state_name == "combatstance":
		var strafe_val = clamp(local_velocity.x / walk_speed, -1.0, 1.0)
		current_strafe_blend = lerp(current_strafe_blend, -strafe_val, walk_run_blend_smoothing * delta)
		set_strafe_blend(current_strafe_blend)

	# Ходьба/бег считаются и в стойке: при сближении она переключается в режим "chase"
	var target_val = 0.0
	var is_moving_backwards = local_velocity.z < -0.1
	
	if speed_length < 0.1:
		target_val = idle_turn_blend if is_turning_in_place else 0.0
	else:
		if is_moving_backwards:
			var back_intensity = clamp(speed_length / walk_speed, 0.0, 1.0)
			target_val = -back_intensity 
		else:
			if speed_length <= walk_speed * 1.2:
				target_val = clamp(speed_length / walk_speed, 0.0, 1.0)
			else:
				target_val = 1.0 + clamp((speed_length - walk_speed) / (run_speed - walk_speed), 0.0, 1.0)

	current_movement_blend = lerp(current_movement_blend, target_val, walk_run_blend_smoothing * delta)
	set_locomotion_blend(current_movement_blend)

# ============================================================================
# COMBAT & DAMAGE
# ============================================================================

func _check_attack_hit() -> void:
	if combat_component:
		combat_component.activate_hitbox_check(0.1)

## Рот у чудовища один: новая реплика обрывает прежнюю. Одинаковые реплики толпы
## в один миг не складываются, кроме always — по ним игрок читает атаку
func say(voice: RandomAudioPlayer3D, always: bool = false) -> void:
	var now := Time.get_ticks_msec()
	if not always and now - int(_last_lines.get(voice.name, -CROWD_VOICE_GAP)) < CROWD_VOICE_GAP:
		return
	_last_lines[voice.name] = now
	if is_instance_valid(_speaking):
		_speaking.stop()
	_speaking = voice
	voice.play_random()

func _on_attack_landed(_contact: Vector3, _is_heavy: bool, is_prop: bool) -> void:
	# Сигнал приходит и когда игрок увернулся перекатом
	if is_prop or not is_instance_valid(player) or player.is_invincible or player.ground_slam_ability.is_slamming:
		return
	sfx_attack_hit.play_random()

func take_damage(amount: float, knockback_force: Vector3, is_heavy_attack: bool = false) -> void:
	if is_dead(): return
	frustrated_cooldown = 0.0
	
	_cry_for_help()
	
	var guard: State = state_machine.current_state if state_machine.current_state.name == &"Guard" else null
	var guard_broken := false
	if guard and is_instance_valid(player) and guard.covers(player.global_position):
		if not is_heavy_attack:
			guard.absorb()
			return
		guard.shatter()
		guard_broken = true
	
	var is_lethal = (health_component.current_health - amount) <= 0
	var is_attacking = state_machine.current_state.name.to_lower() == "attack"

	if is_lethal:
		trigger_knockdown_oneshot()
		hurt_lock_timer = 0.5
		# died приходит прямо из health_component.take_damage: рэгдолл берёт направление из velocity
		velocity = Vector3(knockback_force.x, 0.0, knockback_force.z).normalized() * 5.0
		_death_push = velocity
	elif not is_lethal:
		if is_heavy_attack:
			# Тяжелая атака всегда сбивает врага с ног и прерывает атаку
			if is_attacking:
				AIDirector.return_attack_token(self)
				state_machine.change_state(GameConstants.STATE_CHASE)
			trigger_knockdown_oneshot()
			hurt_lock_timer = maxf(hurt_lock_timer, guard.break_stun if guard_broken else SLAM_STUN if player_slammed() else 0.5)
			_plan_break_free(hurt_lock_timer)
		else:
			# --- ИСПРАВЛЕНИЕ ЗДЕСЬ ---
			# Hyper Armor: Если враг атакует, обычный удар НЕ вызывает анимацию боли (Hit),
			# и, следовательно, НЕ прерывает его атаку.
			if is_attacking:
				# Урон проходит, вспышка есть, но анимация продолжается.
				# Это позволит врагу завершить удар и нанести урон игроку (Trade).
				pass
			else:
				# Если враг просто стоит/бежит, он вздрагивает.
				trigger_hit_oneshot()
				_count_hit()
				hurt_lock_timer = maxf(hurt_lock_timer, 0.2)
			# -------------------------

	$HitFlash.flash()
	if is_lethal:
		VfxPool.spawn_effect(0, global_position + Vector3(0, 0.8, 0))
		say(sfx_death_impact)
	else:
		say(sfx_hurt_voice)
	if is_lethal or is_heavy_attack:
		sfx_heavy_hit.play_random()
	else:
		sfx_flesh_hit.play_random()
	
	if health_component:
		health_component.take_damage(amount)
		
	state_machine.current_state.on_damage_taken(is_heavy_attack)
	# Ударили спокойного — он в бою, даже если игрок стоит вне его области
	if not is_lethal and is_unaware():
		state_machine.change_state(GameConstants.STATE_CHASE)
	
	var final_force = knockback_force
	
	if is_lethal:
		if final_force.length() < 1.0:
			final_force = -global_transform.basis.z * 5.0
		final_force.y = max(final_force.y, 6.0) 
		
		var horiz = Vector2(final_force.x, final_force.z)
		if horiz.length() < 3.0:
			horiz = horiz.normalized() * 5.0
			final_force.x = horiz.x
			final_force.z = horiz.y

	if final_force.length() > 0.5:
		velocity = final_force
		is_knocked_back = true
		knockback_timer = 0.2 

	if hurt_lock_timer > 0 or is_knocked_back:
		_set_ai_locked(true)

func player_slammed() -> bool:
	return is_instance_valid(player) and player.ground_slam_ability.is_recovering

# ----------------------------------------------------------------------------
# Отпор: безответно врага не забить
# ----------------------------------------------------------------------------
func _count_hit() -> void:
	if hurt_lock_timer > 0.3: # Оглушён: бьют безнаказанно
		return
	_hit_chain += 1
	_hit_chain_time = HIT_CHAIN_TIME
	if _hit_chain >= break_free_hits and randf() < break_free_chance:
		_plan_break_free(break_free_delay)

func _plan_break_free(delay: float) -> void:
	if break_free_hits <= 0:
		return
	_hit_chain = 0
	_break_time = delay

func _update_break_free(delta: float) -> void:
	_hit_chain_time -= delta
	if _hit_chain_time <= 0.0:
		_hit_chain = 0
	if _break_time < 0.0:
		return
	_break_time -= delta
	if _break_time >= 0.0:
		return
	# Третий удар серии уже летит — от него не уйти
	if is_instance_valid(player) and player.is_attacking and player.state_machine.current_state.get(&"step") == FINISHER_STEP:
		_break_time = 0.0
		return
	if not pending_death:
		_break_free()

func _break_free() -> void:
	if not is_instance_valid(player) or not state_machine.current_state.name in [&"Chase", &"CombatStance"]:
		return
	hurt_lock_timer = 0.0
	is_knocked_back = false
	knockback_timer = 0.0
	_set_ai_locked(false)
	var close: bool = global_position.distance_to(player.global_position) < attack_component.attack_range
	if can_guard() and randf() < attack_component.guard_chance:
		state_machine.change_state("guard")
	elif close and randf() < counter_chance and AIDirector.request_attack_token(self):
		state_machine.change_state(GameConstants.STATE_ATTACK)
	else:
		state_machine.change_state("evade")

## Блок появляется у врагов, только когда игроку уже есть чем его пробить
func can_guard() -> bool:
	return attack_component.guard_chance > 0.0 and state_machine.states.has("guard") and PlayerData.is_ability_unlocked(&"3_hit_combo")

func _cry_for_help() -> void:
	var enemies = get_tree().get_nodes_in_group(GameConstants.GROUP_ENEMIES)
	for enemy in enemies:
		if enemy == self or not is_instance_valid(enemy) or enemy.is_dead():
			continue
		var dist = global_position.distance_to(enemy.global_position)
		if dist <= help_radius:
			enemy.hear_alert(player)

func hear_alert(_target: Node3D) -> void:
	if is_dead(): return
	var current_state = state_machine.current_state.name.to_lower()
	if current_state in ["attack", "chase", "combatstance", "guard", "evade", "hit", "dead"]:
		return
	state_machine.change_state(GameConstants.STATE_CHASE)

func _on_died() -> void:
	if is_knocked_back:
		pending_death = true
		return
	_finalize_death()

# Сброшенному с острова приземляться некуда: без этого его смерть не засчитают алтарь и арена
func _die_in_void() -> void:
	if is_dead():
		return
	is_knocked_back = false
	global_position = _last_floor # Добыча остаётся на краю
	velocity = Vector3.ZERO
	visible = false
	if pending_death:
		_finalize_death()
	else:
		health_component.current_health = 0.0

func _finalize_death() -> void:
	pending_death = false
	AIDirector.return_attack_token(self)
	AIDirector.release_slot(self)
	set_combat_music(false)
	emit_signal("died")
	if health_bar: health_bar.visible = false
	if combat_component: combat_component._stop_hitbox_monitoring()
	
	# --- НОВОЕ: СПАВН ЛУТА ---
	# Спавним Вабо (индекс 1)
	# Шанс дропа 100% для теста, потом можно сделать рандом
	if ItemPool.has_method("spawn_item"):
		for i in (elite_vabo_drop if is_elite else 1):
			var pickup = ItemPool.spawn_item(1, global_position + Vector3(0, 0.5, 0))
			
			# Делаем красивый вылет (если предмет заспавнился)
			if pickup:
				var rng_dir = Vector3(randf_range(-1, 1), 5.0, randf_range(-1, 1)).normalized()
				pickup.apply_impulse(rng_dir * 5.0)
	# -------------------------
	
	state_machine.change_state(GameConstants.STATE_DEAD)

# ============================================================================
# UI & MISC
# ============================================================================
func _on_health_changed(new_health: float, _max_hp: float) -> void:
	if health_bar and health_component:
		health_bar.update_health(new_health, health_component.get_max_health())
	
	if not can_flee: return
	var max_hp = health_component.get_max_health()
	if max_hp <= 0: return
	
	var current_state_name = state_machine.current_state.name.to_lower()
	if current_state_name == "dead" or current_state_name == "flee": return
	
	if (new_health / max_hp) <= flee_health_threshold:
		state_machine.change_state("flee")
		
func _on_player_died() -> void:
	if state_machine.current_state.name.to_lower() == GameConstants.STATE_DEAD: return
	player = null
	state_machine.change_state(GameConstants.STATE_PATROL)

func is_dead() -> bool:
	if state_machine and state_machine.current_state:
		return state_machine.current_state.name.to_lower() == GameConstants.STATE_DEAD
	return false

func _update_debug_info() -> void:
	var state_name = "None"
	if state_machine.current_state:
		state_name = state_machine.current_state.name
	
	var raw_move_mode = anim_tree.get("parameters/move_mode/transition_request")
	var move_mode_idx = 0
	if typeof(raw_move_mode) == TYPE_INT:
		move_mode_idx = raw_move_mode
	
	var move_mode_str = "Normal"
	if move_mode_idx == 1: move_mode_str = "Strafe"
	elif move_mode_idx == 2: move_mode_str = "Chase"
	
	var hp = 0
	if health_component: hp = ceil(health_component.current_health)
	
	debug_label.text = "State: %s\nMode: %s\nHP: %d" % [state_name, move_mode_str, hp]
	
	if state_name.to_lower() == "attack": debug_label.modulate = Color.RED
	elif state_name.to_lower() == "chase": debug_label.modulate = Color.ORANGE
	elif state_name.to_lower() == "patrol": debug_label.modulate = Color.GREEN
	else: debug_label.modulate = Color.WHITE
	
# Кости рэгдолла нужны только мёртвому: у живого полтора десятка тел зря ездят за скелетом
func _stow_ragdoll() -> void:
	if bone_simulator and bone_simulator.get_parent() == skeleton_for_ragdoll:
		skeleton_for_ragdoll.remove_child(bone_simulator)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(bone_simulator) and not bone_simulator.is_inside_tree():
		bone_simulator.free()

func activate_ragdoll(force_vector: Vector3) -> void:
	$CollisionShape3D.set_deferred("disabled", true)
	nav_agent.velocity = Vector3.ZERO
	
	if anim_tree:
		anim_tree.active = false
	if anim_player:
		anim_player.stop()
	
	if bone_simulator:
		if not bone_simulator.is_inside_tree():
			skeleton_for_ragdoll.add_child(bone_simulator)
		if not _death_push.is_zero_approx():
			force_vector = _death_push
		var push := Vector3(force_vector.x, 0.0, force_vector.z).normalized()
		var spin := Vector3.UP.cross(push) * 1.5
		for child in bone_simulator.get_children():
			if child is PhysicalBone3D:
				_corpse_bones.append(child)
				child.bounce = 0.0
				child.friction = 0.9
				child.linear_damp = 0.4
				child.angular_damp = 3.0
		bone_simulator.physical_bones_start_simulation()
		# Толкаем всё тело сразу: толчок в одну кость растягивает суставы
		var center := global_position + Vector3.UP * 0.6
		for bone in _corpse_bones:
			bone.linear_velocity = push * corpse_push + Vector3.UP * corpse_lift + spin.cross(bone.global_position - center)
	else:
		printerr("ERROR: PhysicalBoneSimulator3D не найден! Проверь путь в скрипте!")

func corpse_center() -> Vector3:
	return _corpse_bones[0].global_position if not _corpse_bones.is_empty() else global_position + Vector3.UP * 0.5

# Тушка улеглась или вышло время — замирает, чтобы не дрожать
func wait_ragdoll_settle() -> void:
	if _corpse_bones.is_empty():
		await get_tree().create_timer(4.0).timeout
		return
	var elapsed := 0.0
	var rest := 0.0
	while elapsed < corpse_max_time and rest < 0.4:
		await get_tree().physics_frame
		if not is_inside_tree():
			return
		var delta := get_physics_process_delta_time()
		var fastest := 0.0
		for bone in _corpse_bones:
			bone.linear_velocity = bone.linear_velocity.limit_length(corpse_max_speed)
			bone.angular_velocity = bone.angular_velocity.limit_length(12.0)
			fastest = maxf(fastest, bone.linear_velocity.length())
		elapsed += delta
		rest = rest + delta if fastest < 0.35 else 0.0
	for bone in _corpse_bones:
		PhysicsServer3D.body_set_mode(bone.get_rid(), PhysicsServer3D.BODY_MODE_STATIC)
	await get_tree().create_timer(1.0).timeout


# Эхо III: рядом ещё нет вожака — им становится этот
func _must_lead() -> bool:
	if PlayerData.echo_rank < LEADER_RANK:
		return false
	for enemy in get_tree().get_nodes_in_group(GameConstants.GROUP_ENEMIES):
		if enemy != self and enemy is Enemy and enemy.is_elite and enemy.global_position.distance_to(global_position) < LEADER_SPACING:
			return false
	return true

## Вожак подбадривает своих
func rally() -> void:
	say(sfx_taunt, true)
	alert_indicator.play_aggro()
	if not _aura:
		_aura = RALLY_RING.new()
		add_child(_aura)
	_aura.play(elite_color)

# Элита: заряжена Ткакамчей — крупнее, крепче, быстрее, щедрее на Вабо.
func _make_elite() -> void:
	is_elite = true
	$Monstr.scale *= elite_scale
	health_component.max_health *= elite_health_multiplier
	health_component.current_health = health_component.max_health
	movement_component.run_speed *= elite_speed_multiplier
	movement_component.walk_speed *= elite_speed_multiplier
	attack_component.attack_cooldown *= elite_cooldown_multiplier
	var glow := OmniLight3D.new()
	glow.light_color = elite_color
	glow.light_energy = 2.0
	glow.omni_range = 3.0
	glow.position = Vector3(0, 1.2, 0)
	add_child(glow)


# Каждый враг добавляет/убирает себя из боевой музыки ровно один раз.
func set_combat_music(value: bool) -> void:
	if _in_combat_music == value:
		return
	_in_combat_music = value
	MusicBrain.set_combat_state(value)

## Спокоен и не заметил игрока: на такого действует удар исподтишка
func is_unaware() -> bool:
	if is_dead() or _in_combat_music or not state_machine.current_state:
		return false
	return state_machine.current_state.name.to_lower() in ["idle", "patrol"]

## Потерял игрока и бежит туда, где видел его в последний раз
func is_hunting() -> bool:
	return state_machine.states.has(GameConstants.STATE_SEARCH) and state_machine.current_state.name.to_lower() == GameConstants.STATE_CHASE and not sees_player()

func is_in_combat() -> bool:
	return _in_combat_music



# DEBUG: заморозка ИИ из панели F10
func set_debug_frozen(frozen: bool) -> void:
	state_machine.set_process(not frozen)
	state_machine.set_physics_process(not frozen)
	if frozen:
		nav_agent.set_velocity(Vector3.ZERO)
		velocity = Vector3.ZERO
		AIDirector.return_attack_token(self)
		AIDirector.release_slot(self)
