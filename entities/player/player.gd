class_name Player
extends CharacterBody3D

@onready var _mesh: Node3D = $character

# ============================================================================
# EXPORTS & CONFIG
# ============================================================================
@export_group("Debug & Unlocks")
@export var debug_unlock_double_jump: bool = false
@export var debug_unlock_air_dash: bool = false
@export var debug_unlock_ground_slam: bool = false
@export var debug_unlock_roll: bool = false
@export var debug_unlock_3_hit_combo: bool = false
@export var debug_flight_available: bool = true
@export_range(5.0, 200.0, 5.0) var debug_flight_speed: float = 30.0
@export_range(1.0, 10.0, 0.5) var debug_flight_boost: float = 3.0
@export_range(1.0, 25.0, 1.0) var debug_flight_speed_step: float = 5.0

@export_group("Respawn Settings")
@export var absolute_fall_limit: float = -100.0 
@export var safe_fall_distance: float = 12.0
@export var void_check_distance: float = 30.0
@export var fall_damage: float = 1.0 
@export var safe_ground_margin: float = 1.5 
@export var respawn_fade_duration: float = 0.5 
@export var respawn_hold_time: float = 0.8 

@export_group("Idle Animations")
@export var enable_idle_dance: bool = true 
@export var idle_dance_time: float = 10.0 

@export_group("Root Motion Tweaks")
@export var rm_walk_anim_speed: float = 1.0 
@export var rm_run_anim_speed: float = 1.3 

@export_group("Auto Run")
@export var auto_run_latch_time: float = 0.3
@export var crouch_speed: float = 1.8 ## Скорость в приседе
@export var crouch_footstep_db: float = -11.0 ## Насколько тише шаги в приседе

@export_group("Animation Blending")
@export var blend_value_walk: float = 0.5 
@export var blend_value_run: float = 1.0
@export var stopping_threshold: float = 0.6 

@export_group("Combat Assist")
@export var soft_lock_range: float = 4.0 
@export var soft_lock_angle: float = 90.0 
@export var wall_pushback_force: float = 5.0

@export_group("Perfect Dodge")
@export var perfect_dodge_window: float = 0.3 # Секунды с начала Roll
@export var perfect_dodge_slowmo_scale: float = 0.45
@export var perfect_dodge_slowmo_time: float = 0.1
@export var perfect_charge_damage_multiplier: float = 2.0
@export var perfect_charge_lifetime: float = 5.0
@export var perfect_charge_color: Color = Color(1.0, 0.25, 0.08)
 
# --- COMPONENTS ---
@onready var anim_controller: AnimationController = $Components/AnimationController 
@onready var movement_component: MovementComponent = $Components/MovementComponent
@onready var combat_component: CombatComponent = $Components/CombatComponent 
@onready var health_component: Node = $Components/HealthComponent
@onready var input_handler: PlayerInput = $PlayerInput
@onready var state_machine: StateMachine = $StateMachine
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
var default_col_height: float = 2.0
var default_col_y: float = 1.0
var default_capsule_radius: float = 0.5

var roll_col_height: float = 0.9
var roll_col_y: float = 0.45 

# Abilities
@onready var air_dash_ability: AirDashAbility = $Abilities/AirDashAbility
@onready var glide_ability: Node = $Abilities/GlideAbility
## Следы, см. Footprints.Kind
var footprint_kind := 0
var footprint_scale := 1.0

@onready var interaction_cast: Node = $InteractionCast
@onready var cape: Node3D = $character/root/Skeleton3D/Cape
@onready var ground_slam_ability: GroundSlamAbility = $Abilities/GroundSlamAbility
@onready var plunge_ability: Node = $Abilities/PlungeAbility
@onready var yarn_storm: Node = $Abilities/YarnStorm
@onready var amulet: AmuletGlow = $character/root/Skeleton3D/AmuletGlow
@onready var face: HeroFace = $character/root/Skeleton3D/Hero_head
@onready var reactions: SkeletonModifier3D = $character/root/Skeleton3D/HeroReactions
@onready var lantern: SkeletonModifier3D = $character/root/Skeleton3D/Lantern
@onready var sword: SkeletonModifier3D = $character/root/Skeleton3D/Sword
@onready var hammer: SkeletonModifier3D = $character/root/Skeleton3D/Hammer
@onready var roll_ability: RollAbility = $Abilities/RollAbility
# ------------------
var _upgrade_base: Dictionary[StringName, float] = {} # Значения из инспектора, до покупок

@onready var anim_player: AnimationPlayer = $character/AnimationPlayer
@onready var anim_tree: AnimationTree = $character/AnimationTree

@onready var attack_timer: Timer = $FirstAttackTimer

@onready var sfx_footsteps = $SoundBank/SfxFootsteps
@onready var _footstep_volume: float = sfx_footsteps.volume_db
@onready var sfx_attack = $SoundBank/SfxAttack
@onready var sfx_jump = $SoundBank/SfxJump
@onready var sfx_roll = $SoundBank/SfxRoll
@onready var sfx_hurt = $SoundBank/SfxHurt
@onready var sfx_dash = $SoundBank/SfxDash
@onready var sfx_slam_impact = $SoundBank/SfxSlamImpact
@onready var sfx_attack_heavy = $SoundBank/SfxAttackHeavy
@onready var sfx_prop_hit = $SoundBank/SfxPropHit
@onready var sfx_perfect_dodge = $SoundBank/SfxPerfectDodge
@onready var sfx_land = $SoundBank/SfxLand

@onready var shape_cast: ShapeCast3D = get_node_or_null("RollSafetyCast")
@onready var wall_detector: ShapeCast3D = $AttackWallDetector 

# === ДАННЫЕ ДЛЯ РЕСПАВНА ===
var last_safe_global_position: Vector3 = Vector3.ZERO
var last_safe_platform: Node3D = null 
var last_safe_local_position: Vector3 = Vector3.ZERO
var safe_pos_timer: float = 0.0 
# ===========================

var movement_input: Vector2 = Vector2.ZERO
var is_running: bool = false
var is_trying_to_run: bool = false
var is_auto_running: bool = false
var is_crouching: bool = false
var crouch_after_roll: bool = false
var is_stopping: bool = false
var shift_pressed_time: float = 0.0

var is_rolling: bool = false 
var thrust_ready := false ## Удар начат из переката с мечом: вместо взмаха — укол
var roll_progress: float = 0.0 ## 0 — начало кувырка, 1 — конец
var is_invincible: bool = false
var roll_threshold: float = 0.18 
var roll_start_msec: int = 0
var perfect_dodge_used: bool = false
var has_perfect_charge: bool = false
var _charge_lights: Array[OmniLight3D] = []
var _charge_expire_timer: SceneTreeTimer

var current_knockback_timer: float = 0.0
var is_knockbacked: bool = false
var is_knockback_stun: bool = false
var is_in_water: bool = false ## Упал в воду, барахтается на поверхности
var _water_y: float = 0.0
var _water_time: float = 0.0
var is_respawning: bool = false 

var current_movement_blend: float = 0.0
var target_movement_blend: float = 0.0
var current_time_scale: float = 1.0

var current_rm_velocity: Vector3 = Vector3.ZERO
var current_wall_push_velocity: Vector3 = Vector3.ZERO

var root_motion_speed_factor: float = 1.0
var in_cutscene := false ## Идёт ролик: ранить нельзя

const PUNCH_TRAIL_SCRIPT = preload("res://vfx/punch_trail/punch_trail.gd")
var _punch_trails: Array[Node3D] = []

var cached_camera: Camera3D = null
var debug_flight_active: bool = false

# Геттеры свойств
var base_speed: float:
	get: return movement_component.walk_speed 
var run_speed: float:
	get: return movement_component.run_speed
var current_jump_count: int:
	get: return movement_component.current_jump_count
	set(val): movement_component.current_jump_count = val
var is_attacking: bool:
	get: return combat_component.is_attacking
	set(val): 
		combat_component.is_attacking = val
		if wall_detector: wall_detector.enabled = val 
var can_attack: bool:
	get: return combat_component.can_attack and PlayerData.is_ability_unlocked(&"punch") and PlayerData.held_weapon() != &"yarn"
	set(val): combat_component.can_attack = val
var combo_count: int:
	get: return combat_component.combo_count
	set(val): combat_component.combo_count = val
var primary_attack_speed: float:
	get: return combat_component.primary_attack_speed
var attack_cooldown: float:
	get: return combat_component.attack_cooldown
var kb_strength_normal: float:
	get: return combat_component.kb_strength_normal
var kb_height_normal: float:
	get: return combat_component.kb_height_normal
var kb_strength_finisher: float:
	get: return combat_component.kb_strength_finisher
var kb_height_finisher: float:
	get: return combat_component.kb_height_finisher
var combo_window_time: float:
	get: return combat_component.combo_window_time
var combo_cooldown_after_combo: float:
	get: return combat_component.combo_cooldown_after_combo
var has_hyper_armor: bool:
	get: return combat_component.has_hyper_armor
	set(val): combat_component.has_hyper_armor = val
var current_attack_damage: float:
	get: return combat_component.current_attack_damage
	set(val): combat_component.current_attack_damage = val
var current_knockback_strength: float:
	get: return combat_component.current_knockback_strength
	set(val): combat_component.current_knockback_strength = val
var current_knockback_height: float:
	get: return combat_component.current_knockback_height
	set(val): combat_component.current_knockback_height = val
var current_attack_knockback_enabled: bool:
	get: return combat_component.current_attack_knockback_enabled
	set(val): combat_component.current_attack_knockback_enabled = val
var combo_reset_timer: Timer:
	get: return combat_component.combo_reset_timer
var combo_cooldown_active: bool:
	get: return not combat_component.combo_cooldown_timer.is_stopped()
	set(val): pass
var hitbox_active_timer: float:
	get: return combat_component.hitbox_active_timer
	set(val): combat_component.hitbox_active_timer = val
var hit_enemies_current_attack: Dictionary:
	get: return combat_component.hit_enemies_current_attack
	set(val): combat_component.hit_enemies_current_attack = val
var knockback_duration: float:
	get: return combat_component.knockback_duration
var running_attack_impulse: float:
	get: return combat_component.running_attack_impulse
var walking_attack_impulse: float:
	get: return combat_component.walking_attack_impulse
var attack_rotation_influence: float:
	get: return combat_component.attack_rotation_influence
var attack_roll_cancel_threshold: float:
	get: return combat_component.attack_roll_cancel_threshold
var current_roll_charges: int:
	get: return roll_ability.current_roll_charges
	set(val): roll_ability.current_roll_charges = val
var roll_max_charges: int:
	get: return roll_ability.roll_max_charges
var roll_regen_timer: float:
	get: return roll_ability.roll_regen_timer
var roll_cooldown: float:
	get: return roll_ability.roll_cooldown
var roll_min_speed: float:
	get: return roll_ability.roll_min_speed
var roll_max_speed: float:
	get: return roll_ability.roll_max_speed
var roll_control: float:
	get: return roll_ability.roll_control
var roll_jump_cancel_threshold: float:
	get: return roll_ability.roll_jump_cancel_threshold
var roll_interval_timer: float:
	get: return roll_ability.roll_interval_timer
	set(val): roll_ability.roll_interval_timer = val

signal roll_charges_changed(current: int, max_val: int)

func _ready() -> void:
	last_safe_global_position = global_position 
	movement_component.init(self)
	combat_component.init(self)
	combat_component.hit_landed.connect(_on_hit_landed)
	PlayerData.upgrade_changed.connect(func(_id: StringName, _level: int) -> void: apply_upgrades())
	_setup_punch_trails()
	
	if collision_shape and collision_shape.shape is CapsuleShape3D:
		default_col_height = collision_shape.shape.height
		default_col_y = collision_shape.position.y
		default_capsule_radius = collision_shape.shape.radius
		
		roll_col_height = default_col_height / 2.0
		roll_col_y = default_col_y / 2.0
	
	call_deferred("_setup_roll_safety_cast")

	if roll_ability:
		roll_ability.roll_charges_changed.connect(func(c, m): roll_charges_changed.emit(c, m))

	if health_component:
		health_component.health_changed.connect(_on_health_changed)
		health_component.died.connect(_on_died)
		_on_health_changed(health_component.get_health(), health_component.get_max_health())

	state_machine.init(self)
	
	_apply_unlocks()

func _apply_unlocks() -> void:
	if health_component:
		health_component.max_health = PlayerData.max_health
		health_component.current_health = PlayerData.max_health
	if movement_component:
		var has_double_jump := debug_unlock_double_jump \
			or PlayerData.is_ability_unlocked(&"double_jump")
		movement_component.max_jump_count = 2 if has_double_jump else 1
	if air_dash_ability:
		air_dash_ability.is_unlocked = debug_unlock_air_dash \
			or PlayerData.is_ability_unlocked(&"air_dash")
	glide_ability.is_unlocked = PlayerData.is_ability_unlocked(&"glide")
	cape.visible = air_dash_ability.is_unlocked or glide_ability.is_unlocked # Плащ и есть рывок в полёте
	if ground_slam_ability:
		ground_slam_ability.is_unlocked = debug_unlock_ground_slam \
			or PlayerData.is_ability_unlocked(&"ground_slam")
	if roll_ability:
		roll_ability.is_unlocked = debug_unlock_roll \
			or PlayerData.is_ability_unlocked(&"roll_ability")
	if combat_component:
		var has_finisher := debug_unlock_3_hit_combo \
			or PlayerData.is_ability_unlocked(&"3_hit_combo")
		combat_component.max_combo_hits = 3 if has_finisher else 1
	apply_upgrades()


## Улучшения из Лавки памяти: всегда от исходных значений, повторный вызов ничего не удваивает
func apply_upgrades() -> void:
	if health_component:
		health_component.max_health = PlayerData.max_health
	if combat_component:
		combat_component.damage_multiplier = get_upgrade_value(&"power", PlayerData.get_upgrade_level(&"power"))
	var slam_level := PlayerData.get_upgrade_level(&"slam")
	ground_slam_ability.slam_tier = slam_level + 1
	for part: StringName in [&"slam_radius", &"slam_cooldown", &"slam_damage"]:
		ground_slam_ability.set(part, get_upgrade_value(&"slam", slam_level, part))
	set_plunge_tier(PlayerData.get_upgrade_level(&"plunge"))
	roll_ability.set_max_charges(int(get_upgrade_value(&"roll", PlayerData.get_upgrade_level(&"roll"))))
	var dash_level := PlayerData.get_upgrade_level(&"dash_distance")
	air_dash_ability.air_dash_distance = get_upgrade_value(&"dash_distance", dash_level)
	air_dash_ability.air_dash_cooldown = get_upgrade_value(&"dash_distance", dash_level, &"dash_cooldown")
	air_dash_ability.air_dash_charges = int(get_upgrade_value(&"dash_distance", dash_level, &"dash_charges"))
	air_dash_ability.gathers_small_fry = dash_level >= 1


## Удар мечом с воздуха: 0 — ещё не куплен, работает удар о землю
func set_plunge_tier(level: int) -> void:
	plunge_ability.tier = level
	for part: StringName in [&"plunge_damage", &"plunge_reach", &"plunge_cooldown"]:
		plunge_ability.set(part, get_upgrade_value(&"plunge", level, part))


## Чему равно улучшаемое значение на этом уровне покупки.
## part — если улучшение меняет сразу несколько значений (удар о землю)
func get_upgrade_value(id: StringName, level: int, part: StringName = id) -> float:
	if id == &"heart":
		return PlayerData.max_health + level - PlayerData.get_upgrade_level(id)
	if _upgrade_base.is_empty():
		_upgrade_base = {
			&"power": combat_component.damage_multiplier,
			&"slam_radius": ground_slam_ability.slam_radius,
			&"slam_cooldown": ground_slam_ability.slam_cooldown,
			&"slam_damage": ground_slam_ability.slam_damage,
			&"dash_distance": air_dash_ability.air_dash_distance,
			&"plunge_damage": plunge_ability.plunge_damage,
			&"plunge_reach": plunge_ability.plunge_reach,
			&"plunge_cooldown": plunge_ability.plunge_cooldown,
			&"dash_cooldown": air_dash_ability.air_dash_cooldown,
			&"dash_charges": air_dash_ability.air_dash_charges,
			&"roll": roll_ability.roll_max_charges,
		}
	return _upgrade_base[part] * PlayerData.get_upgrade_factor(id, level, part)


func refresh_progression_from_player_data() -> void:
	_apply_unlocks()


func unlock_ability(ability_name: String) -> bool:
	print("Player unlocking: ", ability_name)
	var normalized_name := ability_name
	if normalized_name == "combo_finisher":
		normalized_name = "3_hit_combo"
	if not PlayerData.unlock_ability(StringName(normalized_name)):
		return false

	match normalized_name:
		"punch":
			pass # Спрашивает can_attack

		"lantern":
			pass # Появляется на поясе сам, см. lantern.gd

		"sword":
			pass # Появляется за спиной сам, см. sword.gd

		"hammer":
			pass # То же, см. hammer.gd

		"roll_ability":
			if roll_ability: roll_ability.is_unlocked = true
		
		"double_jump":
			if movement_component: movement_component.unlock_double_jump()
				
		"ground_slam":
			if ground_slam_ability: ground_slam_ability.is_unlocked = true
				
		"air_dash":
			if air_dash_ability: air_dash_ability.is_unlocked = true
			cape.unfold()
			
		"glide":
			glide_ability.is_unlocked = true
			if not cape.visible: cape.unfold()

		"3_hit_combo":
			if combat_component: 
				combat_component.max_combo_hits = 3
				print("3-Hit Combo Unlocked!")
		_:
			return false

	SaveManager.save_permanent_event()
	return true

func _setup_roll_safety_cast() -> void:
	if not shape_cast:
		shape_cast = ShapeCast3D.new()
		shape_cast.name = "RollSafetyCast"
		add_child(shape_cast)
		shape_cast.add_exception(self)
	
	shape_cast.collision_mask = 256
	shape_cast.position = Vector3(0, default_col_y + 0.02, 0)
	shape_cast.target_position = Vector3(0, 0.01, 0)
	
	var standing_capsule := CapsuleShape3D.new()
	standing_capsule.height = default_col_height
	standing_capsule.radius = default_capsule_radius
	shape_cast.shape = standing_capsule
	
	shape_cast.enabled = false 
	shape_cast.clear_exceptions()
	shape_cast.add_exception(self)

func _process(delta: float) -> void:
	_update_stun_timer(delta)
	
	if has_node("/root/SimpleGrass"):
		var grass_manager = get_node("/root/SimpleGrass")
		grass_manager.set_player_position(global_position)

func _unhandled_input(event: InputEvent) -> void:
	if DebugTools.is_gameplay_input_blocked():
		return
	if (
		debug_flight_active
		and event is InputEventMouseButton
		and event.pressed
	):
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_adjust_debug_flight_speed(1.0)
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_adjust_debug_flight_speed(-1.0)
			get_viewport().set_input_as_handled()
			return

	if (
		debug_flight_available
		and event.is_action_pressed(GameConstants.INPUT_DEBUG_FLIGHT_TOGGLE)
	):
		_toggle_debug_flight()
		get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	if debug_flight_active:
		_debug_flight_physics(delta)
		return

	if is_in_water:
		_float_in_water(delta)
		return

	if is_respawning: 
		# === ЛОГИКА "ПРИЛИПАНИЯ" ПРИ РЕСПАВНЕ ===
		# Если мы висим над движущейся платформой, обновляем позицию, чтобы не отставать
		if is_instance_valid(last_safe_platform):
			var target_pos = last_safe_platform.to_global(last_safe_local_position)
			target_pos.y += 0.5 # Держим высоту, чтобы не провалиться
			global_position = target_pos
		# ========================================
		return

	var is_root_motion = false
	if state_machine.current_state and state_machine.current_state.is_root_motion:
		is_root_motion = true
		var rm_pos = anim_controller.get_root_motion_position()
		var rm_rot = anim_controller.get_root_motion_rotation()
		
		var state_name = state_machine.current_state.name.to_lower()
		var is_locomotion = state_name == "move"
		
		if is_locomotion:
			rot_char(delta)
			var velocity_vector = (global_transform.basis * rm_pos) / delta
			current_rm_velocity.x = velocity_vector.x
			current_rm_velocity.z = velocity_vector.z
		else:
			var current_transform = global_transform
			global_transform = current_transform * Transform3D(Basis(rm_rot), Vector3.ZERO)
			
			if state_name == "roll" and roll_control > 0.0:
				var input_dir = get_movement_vector() 
				if input_dir.length_squared() > 0.01:
					var target_angle = atan2(input_dir.x, input_dir.y)
					var steer_speed = movement_component.rotation_speed * roll_control
					rotation.y = lerp_angle(rotation.y, target_angle, steer_speed * delta)
			
			var velocity_vector = (global_transform.basis * rm_pos) / delta
			current_rm_velocity.x = velocity_vector.x * root_motion_speed_factor
			current_rm_velocity.z = velocity_vector.z * root_motion_speed_factor
	else:
		current_rm_velocity = Vector3.ZERO

	if is_knockback_stun:
		apply_gravity(delta)
		velocity.x = move_toward(velocity.x, 0, 5.0 * delta)
		velocity.z = move_toward(velocity.z, 0, 5.0 * delta)
		move_and_slide()
		return
		
	RenderingServer.global_shader_parameter_set(GameConstants.SHADER_PARAM_PLAYER_POS, global_transform.origin)
	
	if is_root_motion:
		velocity.x = current_rm_velocity.x
		velocity.z = current_rm_velocity.z

		if is_on_wall() and current_movement_blend < 0.1 and input_handler.move_vector.length() > 0.1:
			var manual_push = get_movement_vector() 
			if manual_push.length_squared() > 0.01:
				var push_vec3 = Vector3(manual_push.x, 0, manual_push.y).normalized() * 2.0
				velocity.x = push_vec3.x
				velocity.z = push_vec3.z
		
		_handle_wall_pushback(delta)
		apply_gravity(delta)
		move_and_slide()
	else:
		move_and_slide()
	
	movement_component.handle_pushing(is_rolling)

	if is_on_floor():
		safe_pos_timer += delta
		if safe_pos_timer > 0.2:
			_check_and_update_safe_position()
			safe_pos_timer = 0.0
	else:
		safe_pos_timer = 0.0

	_check_fall_logic()

func _toggle_debug_flight() -> void:
	debug_flight_active = not debug_flight_active
	velocity = Vector3.ZERO
	if collision_shape:
		collision_shape.set_deferred("disabled", debug_flight_active)
	print("Debug flight: ", "ON" if debug_flight_active else "OFF")

func _adjust_debug_flight_speed(direction: float) -> void:
	debug_flight_speed = clampf(
		debug_flight_speed + direction * debug_flight_speed_step,
		5.0,
		200.0
	)
	print("Debug flight speed: ", debug_flight_speed)

func _debug_flight_physics(delta: float) -> void:
	if not is_instance_valid(cached_camera):
		cached_camera = get_viewport().get_camera_3d()

	var input_vector := Input.get_vector(
		GameConstants.INPUT_MOVE_LEFT,
		GameConstants.INPUT_MOVE_RIGHT,
		GameConstants.INPUT_MOVE_UP,
		GameConstants.INPUT_MOVE_DOWN
	)
	var direction := Vector3.ZERO
	if cached_camera:
		var camera_basis := cached_camera.global_transform.basis
		direction = (
			camera_basis.x * input_vector.x
			+ -camera_basis.z * -input_vector.y
		)
	else:
		direction = Vector3(input_vector.x, 0.0, input_vector.y)

	if Input.is_action_pressed(GameConstants.INPUT_JUMP):
		direction += Vector3.UP
	if Input.is_action_pressed(GameConstants.INPUT_CROUCH):
		direction += Vector3.DOWN
	if not direction.is_zero_approx():
		direction = direction.normalized()

	var speed := debug_flight_speed
	if Input.is_action_pressed(GameConstants.INPUT_RUN):
		speed *= debug_flight_boost
	global_position += direction * speed * delta
	velocity = Vector3.ZERO
	RenderingServer.global_shader_parameter_set(
		GameConstants.SHADER_PARAM_PLAYER_POS,
		global_transform.origin
	)

func _check_fall_logic() -> void:
	if global_position.y < absolute_fall_limit:
		_handle_fall_respawn()
		return

	if velocity.y < 0 and not is_on_floor():
		var dist_below_safe = last_safe_global_position.y - global_position.y
		if dist_below_safe > safe_fall_distance:
			if not _check_ground_below(void_check_distance):
				_handle_fall_respawn()

func _check_ground_below(check_distance: float) -> bool:
	var space_state = get_world_3d().direct_space_state
	var from = global_position
	var to = from + Vector3.DOWN * check_distance
	
	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [self] 
	
	var result = space_state.intersect_ray(query)
	return not result.is_empty()

func _check_and_update_safe_position() -> void:
	var space_state = get_world_3d().direct_space_state
	var offset_y = 0.5 
	var check_dist = 2.0 
	
	var from_center = global_position + Vector3(0, offset_y, 0)
	var to_center = from_center + Vector3(0, -check_dist, 0)
	var query_center = PhysicsRayQueryParameters3D.create(from_center, to_center)
	query_center.exclude = [self]
	
	var center_result = space_state.intersect_ray(query_center)
	if not center_result: return
		
	var collider = center_result.collider
	
	# Платформы и ящики не запоминаем: упавший возвращается на остров, с которого прыгал
	if collider is AnimatableBody3D or collider is RigidBody3D or (collider is Node3D and "current_velocity" in collider):
		return
		
	# Иначе проверяем края
	var checks = [
		Vector3(safe_ground_margin, 0, 0),
		Vector3(-safe_ground_margin, 0, 0),
		Vector3(0, 0, safe_ground_margin),
		Vector3(0, 0, -safe_ground_margin)
	]
	
	for offset in checks:
		var from = global_position + offset + Vector3(0, offset_y, 0)
		var to = from + Vector3(0, -check_dist, 0)
		var query = PhysicsRayQueryParameters3D.create(from, to)
		query.exclude = [self] 
		var result = space_state.intersect_ray(query)
		if not result: return
	
	_save_safe_state(collider)

func _save_safe_state(collider: Object) -> void:
	last_safe_global_position = global_position
	if is_instance_valid(collider) and collider is Node3D:
		last_safe_platform = collider
		last_safe_local_position = collider.to_local(global_position)
	else:
		last_safe_platform = null

func _handle_wall_pushback(delta: float) -> void:
	if not is_attacking or not wall_detector:
		current_wall_push_velocity = current_wall_push_velocity.move_toward(Vector3.ZERO, delta * 10.0)
		velocity += current_wall_push_velocity
		return
	
	wall_detector.force_shapecast_update()
	
	if wall_detector.is_colliding():
		var wall_normal = wall_detector.get_collision_normal(0)
		wall_normal.y = 0 
		if wall_normal.length_squared() > 0.01:
			wall_normal = wall_normal.normalized()
			if velocity.dot(wall_normal) < 0:
				velocity = velocity.slide(wall_normal)
		
		var push_dir = -global_transform.basis.z.normalized()
		push_dir.y = 0 
		var target_push = push_dir * wall_pushback_force
		current_wall_push_velocity = current_wall_push_velocity.move_toward(target_push, delta * 5.0)
	else:
		current_wall_push_velocity = current_wall_push_velocity.move_toward(Vector3.ZERO, delta * 5.0)
	
	velocity += current_wall_push_velocity

# Барахтается на поверхности в позе падения, пока его кусают, затем обычный возврат на остров
func fall_into_water(surface_y: float, duration: float) -> void:
	if is_respawning or is_in_water: return
	state_machine.change_state(GameConstants.STATE_AIR)
	state_machine.set_physics_process(false)
	state_machine.set_process(false)
	is_in_water = true
	_water_y = surface_y
	_water_time = 0.0
	velocity = Vector3.ZERO
	anim_controller.set_state("alive")
	anim_controller.set_air_state("air")
	anim_controller.set_jump_state("Mid")

	var bites := 3
	for i in bites:
		await get_tree().create_timer(duration / bites * (0.6 if i == 0 else 1.0)).timeout
		if i == 0:
			_take_fall_damage()
			is_invincible = true
		$HitFlash.flash()
		sfx_hurt.play_random()
		GameEvents.camera_shake_requested.emit(0.25, 0.12)
	_handle_fall_respawn(false)

func _float_in_water(delta: float) -> void:
	_water_time += delta
	var target_y := _water_y - 0.75 + sin(_water_time * 9.0) * 0.12
	global_position.y = lerpf(global_position.y, target_y, 1.0 - exp(-9.0 * delta))
	rotation.y += sin(_water_time * 6.0) * 1.6 * delta

# Падение отнимает сердце, но последнее оставляет: к точке сохранения отбрасывает только смерть в бою
func _take_fall_damage() -> void:
	var damage := minf(fall_damage, health_component.current_health - 1.0)
	if damage > 0.0:
		take_damage(damage, Vector3.ZERO, false, true)

## Вернуть в точку через затемнение, как после падения, но без потери сердец
func return_to(point: Vector3) -> void:
	last_safe_platform = null
	last_safe_global_position = point
	await _handle_fall_respawn(false)

func _handle_fall_respawn(with_damage: bool = true) -> void:
	if is_respawning: return
	is_respawning = true
	
	if SceneManager:
		SceneManager.fade_screen_to_black(respawn_fade_duration)
		await get_tree().create_timer(respawn_fade_duration * 0.8).timeout
	
	if with_damage:
		_take_fall_damage()
	is_in_water = false
	state_machine.set_physics_process(true)
	state_machine.set_process(true)

	if ground_slam_ability:
		ground_slam_ability.reset_state()
	if air_dash_ability:
		air_dash_ability.reset_ability_completely()

	# Устанавливаем начальную позицию
	var respawn_pos = last_safe_global_position
	if is_instance_valid(last_safe_platform):
		respawn_pos = last_safe_platform.to_global(last_safe_local_position)
		respawn_pos.y += 0.5
	
	global_position = respawn_pos
	
	velocity = Vector3.ZERO
	current_rm_velocity = Vector3.ZERO
	
	state_machine.change_state(GameConstants.STATE_MOVE)
	anim_controller.set_state("alive")
	anim_controller.set_air_state("ground")
	anim_controller.set_jump_state("End")
	anim_controller.set_locomotion_blend(0.0)
	
	# Небольшая гравитация, чтобы приземлиться
	velocity = Vector3.DOWN * 10.0
	move_and_slide() 
	velocity = Vector3.ZERO 
	
	# Ждем, пока пройдет затемнение (позиция обновляется в _physics_process)
	await get_tree().create_timer(respawn_hold_time).timeout
	
	if SceneManager:
		await SceneManager.fade_screen_from_black(respawn_fade_duration)
	
	is_invincible = false
	is_respawning = false

func apply_movement_velocity(delta: float, input_dir: Vector2, target_speed: float) -> void:
	movement_component.move(delta, input_dir, target_speed, state_machine.current_state.is_root_motion)

func handle_move_animation(delta: float, current_input: Vector2) -> void:
	var has_input = current_input.length() > 0.01
	var target_time_scale_rm = 1.0 
	
	if has_input:
		if is_auto_running or is_trying_to_run:
			target_movement_blend = blend_value_run
			target_time_scale_rm = rm_run_anim_speed 
		else:
			target_movement_blend = blend_value_walk
			target_time_scale_rm = rm_walk_anim_speed 
	else:
		target_movement_blend = 0.0
		target_time_scale_rm = 1.0
	
	if has_input and is_on_wall():
		var real_vel = get_real_velocity()
		var real_speed_h = Vector2(real_vel.x, real_vel.z).length()
		var wall_factor = clamp(real_speed_h / movement_component.run_speed, 0.0, 1.0)
		target_movement_blend = min(target_movement_blend, wall_factor)
	
	var change_rate = 0.0
	if target_movement_blend > current_movement_blend:
		change_rate = movement_component.acceleration / max(movement_component.run_speed, 0.1)
	else:
		change_rate = movement_component.friction / max(movement_component.run_speed, 0.1)
	
	current_movement_blend = move_toward(current_movement_blend, target_movement_blend, change_rate * delta)
	
	if current_movement_blend < 0.01: current_movement_blend = 0.0
	
	set_locomotion_blend(current_movement_blend)
	
	if state_machine.current_state.is_root_motion:
		current_time_scale = lerp(current_time_scale, target_time_scale_rm, 5.0 * delta)
		anim_controller.set_locomotion_speed_scale(current_time_scale) 
	else:
		var speed_2d = Vector2(velocity.x, velocity.z).length()
		var target_scale = 1.0
		if speed_2d > 0.1:
			target_scale = clamp(speed_2d / movement_component.walk_speed, 0.5, 3.0)
		anim_controller.set_locomotion_speed_scale(target_scale) 
	
	if not has_input and current_movement_blend > stopping_threshold:
		if not is_stopping:
			is_stopping = true
			trigger_stopping()
	else:
		is_stopping = false

func set_life_state(state_name: String) -> void:
	anim_controller.set_state(state_name)

func set_air_state(state_name: String) -> void:
	anim_controller.set_air_state(state_name)

func set_locomotion_blend(value: float) -> void:
	anim_controller.set_locomotion_blend(value)

func trigger_stopping() -> void:
	anim_controller.trigger_stopping()

func set_jump_state(state_name: String) -> void:
	anim_controller.set_jump_state(state_name)

func trigger_attack(combo_index: int) -> void:
	anim_controller.trigger_attack(combo_index)

func set_tree_attack_speed(value: float) -> void:
	anim_controller.set_attack_speed(value)

func trigger_roll() -> void:
	anim_controller.trigger_roll()

func trigger_air_dash() -> void:
	anim_controller.trigger_dash()

func set_slam_state(state_name: String) -> void:
	anim_controller.set_slam_state(state_name)

func trigger_hit() -> void:
	anim_controller.trigger_hit()
	
## Поскользнулся и шлёпнулся на спину; push — куда ехал. Во время кувырка, удара и прыжка не действует
func slip(push: Vector3) -> void:
	var state := state_machine.states["slip"] as State
	if state_machine.current_state.name != &"Move" or not state.can_slip() or in_cutscene or is_knockbacked:
		return
	velocity = Vector3(push.x, velocity.y, push.z)
	rotation.y = atan2(push.x, push.z)
	state_machine.change_state("slip")

## Жест вместе с эмоцией (список — EMOTIONS в hero_reactions.gd). Длина в секундах; 0 — не сыграл
func react(id: StringName) -> float:
	return reactions.play(id)

## Когда в жесте бьёт кулак, с от начала
func react_hit_time(id: StringName) -> float:
	return reactions.hit_time(id)

## На сколько автокамера ушла от курса героя: стик вбок не водит его по кругу (camera_input.gd)
var steer_yaw := 0.0

func get_movement_vector() -> Vector2:
	if not input_handler: return Vector2.ZERO
	var raw_input = input_handler.move_vector
	if raw_input.length_squared() < 0.01: return Vector2.ZERO
	if not is_instance_valid(cached_camera):
		cached_camera = get_viewport().get_camera_3d()
	if not cached_camera:
		cached_camera = get_tree().get_first_node_in_group("main_camera")
	if not cached_camera:
		return raw_input
	var cam_basis = cached_camera.global_transform.basis
	var forward = -cam_basis.z
	var right = cam_basis.x
	forward.y = 0
	right.y = 0
	forward = forward.normalized()
	right = right.normalized()
	if forward.is_zero_approx() or right.is_zero_approx():
		return raw_input
	var direction_3d = (forward * -raw_input.y) + (right * raw_input.x)
	direction_3d = direction_3d.rotated(Vector3.UP, -steer_yaw)
	return Vector2(direction_3d.x, direction_3d.z)

func play_footstep_event() -> void:
	if is_on_floor() and velocity.length() > 0.1:
		if sfx_footsteps:
			sfx_footsteps.volume_db = _footstep_volume + (crouch_footstep_db if is_crouching else 0.0)
			sfx_footsteps.play_random()
			
func apply_gravity(delta: float) -> void:
	if air_dash_ability.is_dashing or ground_slam_ability.is_slamming: return
	movement_component.apply_gravity(delta)

func perform_jump() -> void:
	var bonus_jump = false
	if current_jump_count == 2 and air_dash_ability.bonus_jump_granted:
		bonus_jump = true
	var is_first_jump := current_jump_count == 0
	if movement_component.jump(bonus_jump):
		if is_first_jump:
			movement_component.begin_air(get_movement_vector(), true)
		else:
			movement_component.redirect_air(get_movement_vector())
		sfx_jump.play_random()

func reset_air_abilities() -> void:
	air_dash_ability.reset_air_state()

func rot_char(delta: float) -> void:
	if is_knockback_stun: return
	var speed_mod = 1.0
	if is_attacking: speed_mod = attack_rotation_influence
	var move_dir = get_movement_vector()
	movement_component.rotate_towards(delta, move_dir, speed_mod)

func tilt_character(delta: float) -> void:
	movement_component.tilt_character(delta, _mesh, is_running)

func apply_attack_impulse() -> Node3D:
	var target = _find_soft_lock_target()
	if target:
		var dir_to_enemy = (target.global_position - global_position).normalized()
		var target_angle = atan2(dir_to_enemy.x, dir_to_enemy.z)
		rotation.y = target_angle
	else:
		face_input_direction()
	
	if state_machine.current_state and not state_machine.current_state.is_root_motion:
		var attack_dir = global_transform.basis.z.normalized()
		var impulse = walking_attack_impulse
		if is_trying_to_run: impulse = running_attack_impulse
		velocity += attack_dir * impulse
	return target

# Мгновенный разворот по вводу: удар и перекат идут туда, куда нажал игрок
func face_input_direction() -> void:
	var input_dir := get_movement_vector()
	if input_dir.length_squared() > 0.04:
		rotation.y = atan2(input_dir.x, input_dir.y)

func play_attack_feedback(step: int) -> void:
	var is_finisher := step == 2
	if is_finisher:
		sfx_attack_heavy.play_random()
	else:
		sfx_attack.play_random()
	
	stop_punch_trails()
	if _punch_trails.size() == 2:
		# Второй удар серии — левой рукой, остальные правой
		var trail := _punch_trails[1 if step == 1 else 0]
		trail.width = 0.45 if is_finisher else 0.3
		trail.lifetime = 0.2 if is_finisher else 0.14
		trail.color = Color(1.5, 0.63, 0.09, 0.9) if is_finisher else Color(1.3, 1.05, 0.5, 0.85)
		trail.start()

func stop_punch_trails() -> void:
	for trail in _punch_trails:
		trail.stop()

func play_land_feedback() -> void:
	sfx_land.play_random()

func _setup_punch_trails() -> void:
	for bone_name: String in ["hand_r", "hand_l"]:
		var hand := get_node_or_null("character/root/Skeleton3D/" + bone_name)
		if not hand:
			push_warning("Punch trail: hand not found: " + bone_name)
			continue
		var trail := Node3D.new()
		trail.set_script(PUNCH_TRAIL_SCRIPT)
		hand.add_child(trail)
		_punch_trails.append(trail)

func _on_hit_landed(contact: Vector3, is_heavy: bool, is_prop: bool) -> void:
	VfxPool.spawn_effect(7 if is_heavy else 6, contact, Vector3(0, global_rotation.y, 0))
	if is_prop:
		sfx_prop_hit.play_random()

func _find_soft_lock_target() -> Node3D:
	var enemies = get_tree().get_nodes_in_group(GameConstants.GROUP_ENEMIES)
	var best_target: Node3D = null
	var min_dist: float = soft_lock_range
	var search_dir = Vector3.ZERO
	if input_handler.move_vector.length() > 0.1:
		var input_vec = get_movement_vector() # с учётом поворота камеры
		search_dir = Vector3(input_vec.x, 0, input_vec.y).normalized()
	else:
		search_dir = global_transform.basis.z.normalized()
	for enemy in enemies:
		if not is_instance_valid(enemy): continue
		if enemy.has_method("is_dead") and enemy.is_dead(): continue
		var dir_to_enemy = (enemy.global_position - global_position).normalized()
		var dist = global_position.distance_to(enemy.global_position)
		if dist > soft_lock_range: continue
		var angle_to = rad_to_deg(search_dir.angle_to(dir_to_enemy))
		var current_fov = soft_lock_angle
		if dist < 2.5: current_fov = 160.0
		if angle_to > (current_fov / 2.0): continue
		if dist < min_dist:
			min_dist = dist
			best_target = enemy
	return best_target

func start_combo_cooldown() -> void:
	combat_component.combo_count = 0
	combat_component.can_attack = false
	combat_component.combo_cooldown_timer.start(combat_component.combo_cooldown_after_combo)

func start_attack_cooldown() -> void:
	combat_component.can_attack = false
	combat_component.attack_interval_timer.start(combat_component.attack_cooldown)

func can_roll() -> bool:
	return roll_ability.can_roll()

func try_cancel_attack_for_roll(progress_ratio: float) -> bool:
	if attack_roll_cancel_threshold >= 1.0: return true
	if attack_roll_cancel_threshold <= 0.0: return false
	return progress_ratio >= (1.0 - attack_roll_cancel_threshold)

func start_hitbox_monitoring() -> void:
	combat_component.start_hitbox_monitoring()

func stop_hitbox_monitoring() -> void:
	combat_component._stop_hitbox_monitoring()

func _check_attack_hit() -> void:
	combat_component.activate_hitbox_check(0.1)

func take_damage(amount: float, knockback_force: Vector3, _is_heavy_attack: bool = false, silent: bool = false) -> void:
	if in_cutscene: return
	if is_rolling and not silent:
		_try_perfect_dodge()
	if ground_slam_ability.is_slamming or is_invincible: return
	# DEBUG HOOK (F10-панель): режим бога / HP не опускается ниже 1
	if DebugTools.god_mode: return
	if DebugTools.infinite_health and health_component:
		amount = minf(amount, health_component.current_health - 1.0)
	
	if health_component: health_component.take_damage(amount)
	
	if silent: return

	show_pain()
	
	if has_hyper_armor: return
	
	trigger_hit()
	
	velocity += knockback_force
	velocity.y = max(velocity.y, 2.0)
	is_knockback_stun = true
	is_knockbacked = true
	current_knockback_timer = knockback_duration

## Вспышка, искры и вскрик, как от удара, но без урона и отбрасывания
func show_pain() -> void:
	VfxPool.spawn_effect(0, global_position + Vector3(0, 1.5, 0))
	$HitFlash.flash()
	face.show_emotion(&"annoyed", 0.7, 0.05)
	sfx_hurt.play_random()

func _on_health_changed(val: float, max_hp: float) -> void:
	GameEvents.player_health_changed.emit(val, max_hp)

func _on_died() -> void:
	face.show_emotion(&"blink")
	GameEvents.player_died.emit()
	if is_in_group(GameConstants.GROUP_PLAYER):
		remove_from_group(GameConstants.GROUP_PLAYER)
	state_machine.change_state(GameConstants.STATE_DEAD)
	
	await get_tree().create_timer(2.0).timeout
	SceneManager.open_game_over()
func _update_stun_timer(delta: float) -> void:
	if current_knockback_timer > 0:
		current_knockback_timer -= delta
		if current_knockback_timer <= 0:
			is_knockback_stun = false
			is_knockbacked = false

func _update_roll_timers(_delta: float) -> void:
	pass

func push_obj():
	pass

func get_closest_nav_point() -> Vector3:
	var map = get_world_3d().navigation_map
	return NavigationServer3D.map_get_closest_point(map, global_position)

func apply_safety_nudge(direction: Vector3, force: float = 5.0):
	velocity = direction * force
	move_and_slide()

func shrink_collider() -> void:
	if not collision_shape: return
	if not collision_shape.shape is CapsuleShape3D: return
	
	collision_shape.shape.height = roll_col_height
	collision_shape.position.y = roll_col_y

func restore_collider() -> void:
	if not collision_shape: return
	if not collision_shape.shape is CapsuleShape3D: return
	
	collision_shape.shape.height = default_col_height
	collision_shape.position.y = default_col_y

func can_restore_collider() -> bool:
	if not shape_cast: return true
	shape_cast.force_shapecast_update()
	return not shape_cast.is_colliding()


# --- PERFECT DODGE ---
# Удар врага попал в игрока в начале Roll (i-frames) — идеальное уклонение.
func _try_perfect_dodge() -> void:
	if perfect_dodge_used:
		return
	if (Time.get_ticks_msec() - roll_start_msec) / 1000.0 > perfect_dodge_window:
		return
	perfect_dodge_used = true
	GameManager.hit_stop_smooth(perfect_dodge_slowmo_scale, perfect_dodge_slowmo_time, 0.0, 0.25)
	GameEvents.camera_shake_requested.emit(0.35, 0.2)
	VfxPool.spawn_effect(10, global_position + Vector3(0, 1.0, 0))
	sfx_perfect_dodge.play_random()
	roll_ability.restore_charge()
	_set_perfect_charge(true)


func consume_perfect_charge() -> bool:
	if not has_perfect_charge:
		return false
	_set_perfect_charge(false)
	return true


func _set_perfect_charge(value: bool) -> void:
	has_perfect_charge = value
	for light in _charge_lights:
		if is_instance_valid(light):
			light.queue_free()
	_charge_lights.clear()
	if not value:
		return
	for hand: Area3D in [combat_component.punch_hand_r, combat_component.punch_hand_l]:
		if not hand:
			continue
		var light := OmniLight3D.new()
		light.light_color = perfect_charge_color
		light.light_energy = 3.0
		light.omni_range = 1.2
		hand.add_child(light)
		_charge_lights.append(light)
		var pulse := light.create_tween().set_loops()
		pulse.tween_property(light, "light_energy", 1.5, 0.25)
		pulse.tween_property(light, "light_energy", 3.0, 0.25)
	var timer := get_tree().create_timer(perfect_charge_lifetime)
	_charge_expire_timer = timer
	timer.timeout.connect(_on_perfect_charge_expired.bind(timer))


func _on_perfect_charge_expired(timer: SceneTreeTimer) -> void:
	if _charge_expire_timer == timer:
		_set_perfect_charge(false)
