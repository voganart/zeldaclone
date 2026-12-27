extends Enemy

## Древний Страж — босс уровня 1. Три фазы по здоровью, удары считаются по времени анимации.

signal fight_started
signal phase_changed(phase: int)

@export_group("Boss")
@export var auto_wake: bool = true ## Сам просыпается, когда игрок рядом; иначе ждёт start_fight()
@export var wake_radius: float = 11.0
@export var phase_thresholds: Array[float] = [0.66, 0.33]
@export var phase_walk_speed: Array[float] = [1.6, 1.9, 2.2]
@export var phase_attack_speed: Array[float] = [1.0, 1.05, 1.2]
@export var max_hit_damage: float = 4.0 ## Защита от мгновенного убийства скриптовыми ударами
@export var hit_cooldown: float = 1.0 ## Удар и кольцо не снимают здоровье дважды подряд
@export var walk_animation_speed: float = 1.2 ## Скорость, при которой стопы Monstr_walk не скользят
@export var core_colors: Array[Color] = [Color(1.0, 0.62, 0.15), Color(1.0, 0.4, 0.08), Color(1.0, 0.14, 0.05)]
@export var core_energy: float = 2.2
@export var core_energy_exposed: float = 6.0

const RING_SCENE := preload("res://entities/enemies/boss/shockwave_ring.tscn")
const SLAM_VFX := 2
const STATE_STAGGER := "stagger"
const STATE_ROAR := "roar"
const STEP_LENGTH := 0.52

var phase: int = 1
var fighting: bool = false
var core_exposed: bool = false ## Окно уязвимости: ядро горит ярче

var _rings: Array[Node3D] = []
var _hit_lock: float = 0.0
var _walked: float = 0.0
var _walk_mix: float = 0.0
var _core_material: StandardMaterial3D

@onready var body_mesh: MeshInstance3D = $Monstr/root/Skeleton3D/Monstr
@onready var slam_marker: MeshInstance3D = $SlamMarker
@onready var core_light: OmniLight3D = $CoreLight
@onready var sfx_slam: RandomAudioPlayer3D = $SoundBank/SfxSlam
@onready var sfx_step: RandomAudioPlayer3D = $SoundBank/SfxStep
@onready var sfx_roar: RandomAudioPlayer3D = $SoundBank/SfxRoar

func _ready() -> void:
	footprint_scale = 2.0
	_core_material = body_mesh.get_surface_override_material(1).duplicate()
	body_mesh.set_surface_override_material(1, _core_material)
	slam_marker.top_level = true
	slam_marker.visible = false
	super()

func _physics_process(delta: float) -> void:
	super(delta)
	_hit_lock -= delta
	_update_core(delta)

# ----------------------------------------------------------------------------
# Бой
# ----------------------------------------------------------------------------
func start_fight() -> void:
	if fighting or is_dead():
		return
	fighting = true
	set_combat_music(true)
	fight_started.emit()
	state_machine.change_state(STATE_ROAR)

func stop_fight() -> void:
	fighting = false
	set_combat_music(false)

func phase_value(values: Array[float]) -> float:
	return values[clampi(phase - 1, 0, values.size() - 1)]

# Без отбрасывания и прерываний: босс дрогнет только при смене фазы
func take_damage(amount: float, _knockback_force: Vector3, is_heavy_attack: bool = false) -> void:
	if is_dead():
		return
	$HitFlash.flash()
	if is_heavy_attack:
		sfx_heavy_hit.play_random()
	else:
		sfx_flesh_hit.play_random()
	health_component.take_damage(minf(amount, max_hit_damage))
	if is_dead():
		return
	if not fighting:
		start_fight()
	_check_phase()

func receive_push(_push: Vector3) -> void:
	pass

func hear_alert(_target: Node3D) -> void:
	start_fight()

func _on_health_changed(_new_health: float, _max_hp: float) -> void:
	pass

func _check_phase() -> void:
	var ratio: float = health_component.current_health / health_component.max_health
	var target := 1
	for threshold in phase_thresholds:
		if ratio <= threshold:
			target += 1
	if target <= phase:
		return
	phase = target
	phase_changed.emit(phase)
	state_machine.change_state(STATE_STAGGER)

func _on_player_died() -> void:
	stop_fight()
	super()

func _finalize_death() -> void:
	fighting = false
	slam_marker.visible = false
	core_exposed = false
	for ring in _rings:
		if is_instance_valid(ring):
			ring.active = false
	super()

func activate_ragdoll(_force_vector: Vector3) -> void:
	$CollisionShape3D.set_deferred("disabled", true)
	nav_agent.velocity = Vector3.ZERO
	set_tree_state("dead")
	sfx_roar.play_random()
	await get_tree().create_timer(1.0).timeout
	if not is_inside_tree():
		return
	sfx_slam.play_random()
	GameEvents.camera_shake_requested.emit(0.7, 0.35)
	VfxPool.spawn_effect(SLAM_VFX, global_position + global_transform.basis.z * 1.2)

func _on_visible_on_screen_notifier_3d_screen_entered() -> void:
	anim_tree.active = true

# ----------------------------------------------------------------------------
# Удары
# ----------------------------------------------------------------------------
func claim_hit() -> bool:
	if _hit_lock > 0.0:
		return false
	_hit_lock = hit_cooldown
	return true

func hit_player(damage: float, push_strength: float, push_height: float) -> void:
	if not claim_hit():
		return
	var push := player.global_position - global_position
	push.y = 0.0
	push = push.normalized() * push_strength
	push.y = push_height
	player.take_damage(damage, push, true)

func slam_impact(center: Vector3, ring_count: int, ring_interval: float) -> void:
	sfx_slam.play_random()
	GameEvents.camera_shake_requested.emit(0.8, 0.35)
	VfxPool.spawn_effect(SLAM_VFX, center)
	for i in ring_count:
		if i > 0:
			await get_tree().create_timer(ring_interval).timeout
		if not is_inside_tree() or not fighting:
			return
		var ring := RING_SCENE.instantiate() as Node3D
		ring.boss = self
		get_parent().add_child(ring)
		ring.global_position = center + Vector3(0, 0.03, 0)
		_rings = _rings.filter(func(r): return is_instance_valid(r))
		_rings.append(ring)

func show_slam_marker(center: Vector3, radius: float, progress: float) -> void:
	slam_marker.visible = true
	slam_marker.global_transform = Transform3D(Basis.from_scale(Vector3(radius * 2.0, 1.0, radius * 2.0)), center + Vector3(0, 0.05, 0))
	slam_marker.set_instance_shader_parameter("progress", progress)

# ----------------------------------------------------------------------------
# Анимация
# ----------------------------------------------------------------------------
func update_movement_animation(delta: float, _is_turning_in_place: bool = false) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	_walk_mix = move_toward(_walk_mix, clampf(speed / walk_animation_speed, 0.0, 1.0), delta * 5.0)
	anim_tree.set("parameters/WalkMix/blend_amount", _walk_mix)
	anim_tree.set("parameters/WalkSpeed/scale", maxf(speed / walk_animation_speed, 0.4))
	_walked += speed * delta
	if _walked >= STEP_LENGTH:
		_walked = 0.0
		sfx_step.play_random()

func _update_core(delta: float) -> void:
	var color := core_colors[clampi(phase - 1, 0, core_colors.size() - 1)]
	var energy := core_energy_exposed if core_exposed else core_energy
	if not fighting:
		energy = 0.6
	_core_material.emission = _core_material.emission.lerp(color, delta * 4.0)
	_core_material.albedo_color = _core_material.emission
	_core_material.emission_energy_multiplier = lerpf(_core_material.emission_energy_multiplier, energy, delta * 6.0)
	core_light.light_color = color
	core_light.light_energy = _core_material.emission_energy_multiplier * 0.5
