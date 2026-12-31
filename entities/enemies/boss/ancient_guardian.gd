extends Enemy

## Древний Страж — босс уровня 1. Три фазы, у каждой свои числа и удары: phases/phase_*.tres.
## Без щита его можно бить всегда. Со щитом: увернись от удара о землю, пока кулаки застряли — щит
## треснул, и его разобьёт третий удар серии или удар с неба. Дальше короткая оглушка, рёв, и щит возвращается.

signal fight_started
signal phase_changed(phase: int)
signal guard_changed(guard: Guard)

enum Guard { UP, CRACKED, DOWN } ## Щит держит / третий удар его сломает / щита нет, идёт урон

@export_group("Boss")
@export var auto_wake: bool = true ## Сам просыпается, когда игрок рядом; иначе ждёт start_fight()
@export var wake_radius: float = 11.0
@export var phases: Array[Resource] ## guardian_phase.gd
@export_range(1, 3) var start_phase: int = 1 ## Для полигона: начать сразу с этой фазы
@export var hit_cooldown: float = 1.5 ## Удар и кольцо не снимают здоровье дважды подряд
@export var walk_animation_speed: float = 1.2 ## Скорость, при которой стопы Monstr_walk не скользят
@export var core_colors: Array[Color] = [Color(1.0, 0.62, 0.15), Color(1.0, 0.4, 0.08), Color(1.0, 0.14, 0.05)]
@export var core_energy: float = 2.2
@export var core_energy_exposed: float = 6.0

@export_group("Shield")
@export var health_per_echo: float = 0.5 ## На столько больше здоровья за каждую ступень Эха
@export var shield_patience: int = 2 ## Столько ударов по целому щиту Страж терпит, потом отмахивается
@export var shield_calm_time: float = 2.5 ## Не бьют столько — забывает
@export var shield_break_scale: float = 0.13 ## Скорость времени, когда щит разлетается
@export var shield_break_hold: float = 0.42 ## Реальных секунд
@export var shield_break_return: float = 0.35
@export var self_break_delay: float = 0.5 ## Герою нечем сбить щит: треснувший спадает сам
@export var roar_radius: float = 7.0 ## Рёв отбрасывает героя с такого расстояния
@export var roar_push: float = 11.0

@export_group("Minions")
@export var minion_scene: PackedScene
@export var portal_scene: PackedScene
@export var max_minions: int = 3
@export var minions_per_call: int = 2
@export var total_minions: int = 4 ## Больше за бой не зовёт: Жакамчи не бездонный мешок Вабо
@export var call_cooldown: float = 20.0

@export_group("Turn")
@export var turn_acceleration: float = 380.0 ## Разгон и торможение корпуса, град/с²

const RING_SCENE := preload("res://entities/enemies/boss/shockwave_ring.tscn")
const SLAM_SCENE := preload("res://vfx/guardian_slam/guardian_slam.tscn")
const MOVES := preload("res://entities/enemies/boss/guardian_moves.glb")
const RING_POOL := 4 # Два кольца удара и ещё не погасшие от прошлого
const PREWARM_FRAMES := 3
const STEP_DUST := 5
const LUNGE_DUST := 8
const BURN_TAIL := 1.1
const FLOOR_MASK := 72
const STATE_STAGGER := "stagger"
const STATE_ROAR := "roar"
const STEP_LENGTH := 0.52
const SHIELD_BREAK_STEP := 2 # Третий удар серии в player_attack.gd
const SCRIPTED_DAMAGE := 90.0 # Такой урон бывает только от кнопок отладки и сценариев
const MINION_DISTANCE := Vector2(3.0, 5.5)

var phase: int = 1
var tuning: Resource: ## Числа текущей фазы
	get: return phases[clampi(phase, 1, phases.size()) - 1]
var fighting: bool = false
var core_exposed: bool = false ## Окно уязвимости: ядро горит ярче
var guard: Guard = Guard.UP
var provoked: bool = false ## Щит долбили не вовремя: следующим будет отмах
var window_spent: bool = false ## Оглушка отдала весь свой урон

var turn_rate: float = 0.0 ## Текущая скорость поворота, рад/с
var look_error: float = 0.0 ## Сколько ещё доворачиваться до цели, рад

var _rings: Array[Node3D] = []
var _slam_effect: Node3D
var _turned: bool = false
var _core_flare: float = 0.0
var _burn_tween: Tween
var _hit_lock: float = 0.0
var _shield_hits: int = 0
var _calm_time: float = 0.0
var _cracked_time: float = 0.0
var _window_damage: float = 0.0
var _minions: Array[Node] = []
var _minions_called: int = 0
var _call_timer: float = 0.0
var _walked: float = 0.0
var _walk_mix: float = 0.0
var _core_material: StandardMaterial3D

@onready var body_mesh: MeshInstance3D = $Monstr/root/Skeleton3D/Monstr
@onready var body: SkeletonModifier3D = $Monstr/root/Skeleton3D/GuardianBody
@onready var slam_marker: MeshInstance3D = $SlamMarker
@onready var jab_marker: MeshInstance3D = $JabMarker
@onready var shield: Node3D = $Shield
@onready var core_light: OmniLight3D = $CoreLight
@onready var sfx_slam: RandomAudioPlayer3D = $SoundBank/SfxSlam
@onready var sfx_step: RandomAudioPlayer3D = $SoundBank/SfxStep
@onready var sfx_roar: RandomAudioPlayer3D = $SoundBank/SfxRoar
@onready var sfx_windup: RandomAudioPlayer3D = $SoundBank/SfxWindup
@onready var sfx_swing: RandomAudioPlayer3D = $SoundBank/SfxSwing

func _ready() -> void:
	footprint_scale = 2.0
	_core_material = body_mesh.get_surface_override_material(1).duplicate()
	body_mesh.set_surface_override_material(1, _core_material)
	slam_marker.top_level = true
	slam_marker.visible = false
	jab_marker.top_level = true
	jab_marker.visible = false
	anim_player.add_animation_library(&"moves", MOVES)
	body.setup(self)
	body.foot_landed.connect(_on_foot_landed)
	shield.setup(body_mesh)
	phase = maxi(start_phase, DebugTools.boss_phase)
	health_component.max_health = _health_after(0) * GameSettings.enemy_health_factor() * (1.0 + PlayerData.echo_rank * health_per_echo)
	health_component.current_health = health_component.max_health * health_share_after(phase - 1)
	_fill_effect_pool()
	await super()
	if fighting: # бой начали раньше, чем проснулось дерево анимаций
		set_tree_state(state_machine.current_state.name.to_lower())

func _physics_process(delta: float) -> void:
	super(delta)
	_hit_lock -= delta
	_update_core(delta)
	_update_guard(delta)
	if not _turned: # никто не ведёт корпус - инерция гаснет
		turn_rate = move_toward(turn_rate, 0.0, deg_to_rad(turn_acceleration) * 2.0 * delta)
		look_error = 0.0
		if not is_dead():
			rotation.y += turn_rate * delta
	_turned = false

# Эффекты ударов лежат наготове: создаются по одному за кадр, пока Страж встаёт. Первые кадры
# рисуются невидимыми, чтобы первый удар не дёрнул картинку
func _fill_effect_pool() -> void:
	await get_tree().process_frame
	var camera := get_viewport().get_camera_3d()
	var spot := camera.global_position - camera.global_basis.z * 4.0 if camera else global_position
	_slam_effect = SLAM_SCENE.instantiate()
	_slam_effect.top_level = true
	add_child(_slam_effect)
	_slam_effect.prewarm(spot)
	for i in RING_POOL:
		await get_tree().process_frame
		var ring := RING_SCENE.instantiate() as Node3D
		ring.boss = self
		add_child(ring)
		_rings.append(ring)
		if i == 0:
			ring.prewarm(spot)
	for i in PREWARM_FRAMES:
		await get_tree().process_frame
	if not _slam_effect.is_playing():
		_slam_effect.visible = false
	if not _rings[0].running:
		_rings[0].stop()

# ----------------------------------------------------------------------------
# Поворот
# ----------------------------------------------------------------------------
func turn_speed_max() -> float:
	return deg_to_rad(tuning.turn_speed)

## Ведёт корпус к точке с разгоном и торможением; скорость в градусах в секунду
func turn_toward(point: Vector3, delta: float, speed: float, acceleration_deg: float = turn_acceleration) -> void:
	_turned = true
	var to_point := point - global_position
	if Vector2(to_point.x, to_point.z).length() < 0.05:
		return
	look_error = angle_difference(rotation.y, atan2(to_point.x, to_point.z))
	var accel := deg_to_rad(acceleration_deg)
	var wanted := minf(deg_to_rad(speed), sqrt(2.0 * accel * absf(look_error)) * 0.85)
	wanted = minf(wanted, absf(look_error) / delta)
	turn_rate = move_toward(turn_rate, signf(look_error) * wanted, accel * delta)
	rotation.y += turn_rate * delta

func handle_rotation(delta: float, target_override: Vector3 = Vector3.ZERO, _speed_override: float = -1.0) -> void:
	if target_override != Vector3.ZERO:
		turn_toward(target_override, delta, tuning.turn_speed)

func lock_turn() -> void:
	turn_rate = 0.0
	look_error = 0.0

func _on_foot_landed(point: Vector3) -> void:
	sfx_step.play_random()
	VfxPool.spawn_effect(STEP_DUST, point)

## Рывок вперёд за кулаком. У края площадки Страж бьёт с места
func lunge(speed: float) -> void:
	var forward := global_basis.z.normalized()
	var ahead := global_position + forward * 1.6
	var query := PhysicsRayQueryParameters3D.create(ahead + Vector3.UP, ahead + Vector3.DOWN * 1.2, FLOOR_MASK)
	if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		speed = 0.0
	velocity.x = forward.x * speed
	velocity.z = forward.z * speed

# ----------------------------------------------------------------------------
# Бой
# ----------------------------------------------------------------------------
func start_fight() -> void:
	if fighting or is_dead():
		return
	fighting = true
	set_combat_music(true)
	fight_started.emit()
	_call_timer = 0.0
	state_machine.change_state(STATE_ROAR)

func stop_fight() -> void:
	fighting = false
	guard = Guard.UP
	shield.lower()
	set_combat_music(false)

func _health_after(passed: int) -> float:
	var sum := 0.0
	for i in range(passed, phases.size()):
		sum += phases[i].health
	return sum

## Доля здоровья, которая остаётся, когда пройдено столько фаз
func health_share_after(passed: int) -> float:
	return _health_after(passed) / _health_after(0)

# Без отбрасывания и прерываний. Со щитом здоровье снимается только в оглушке, и не больше отмеренного
func take_damage(amount: float, knockback_force: Vector3, is_heavy_attack: bool = false) -> void:
	if is_dead():
		return
	if amount >= SCRIPTED_DAMAGE:
		health_component.take_damage(amount)
		return
	if not fighting:
		start_fight()
	if guard == Guard.CRACKED and is_heavy_attack and _can_break_shield():
		break_shield(knockback_force)
		return
	if guard != Guard.DOWN:
		_block_hit()
		return

	$HitFlash.flash()
	if is_heavy_attack:
		sfx_heavy_hit.play_random()
	else:
		sfx_flesh_hit.play_random()
	var floor_health: float = health_component.max_health * health_share_after(phase)
	var dealt := minf(amount, health_component.current_health - floor_health)
	if tuning.shield:
		dealt = minf(dealt, _window_damage)
		_window_damage -= dealt
	health_component.take_damage(dealt)
	if is_dead():
		return
	if health_component.current_health <= floor_health + 0.01:
		phase += 1
		phase_changed.emit(phase)
		if state_machine.current_state.name == &"Stagger":
			_end_window()
		else:
			state_machine.change_state(STATE_ROAR) # Новая фаза всегда начинается с рёва
	elif tuning.shield and _window_damage <= 0.01:
		_end_window()

func receive_push(_push: Vector3) -> void:
	pass

func hear_alert(_target: Node3D) -> void:
	start_fight()

func _on_health_changed(_new_health: float, _max_hp: float) -> void:
	pass

# ----------------------------------------------------------------------------
# Щит
# ----------------------------------------------------------------------------
func _set_guard(value: Guard) -> void:
	if guard == value:
		return
	guard = value
	guard_changed.emit(guard)

## gather — столько секунд щит собирается на глазах; ударить сквозь него уже нельзя
func raise_shield(gather: float = 0.0) -> void:
	core_exposed = false
	provoked = false
	_shield_hits = 0
	shield.set_heat(0.0)
	if tuning.shield:
		shield.raise(gather)
		_set_guard(Guard.UP)
	else:
		_set_guard(Guard.DOWN)

## Кулаки застряли: щит истончился, третий удар серии его разобьёт. Без щита просто горит ядро: бей
func crack_shield() -> void:
	if not tuning.shield:
		core_exposed = true
		return
	_cracked_time = 0.0
	_shield_hits = 0
	shield.set_heat(0.0)
	shield.set_cracked(true)
	core_exposed = true
	_set_guard(Guard.CRACKED)

func mend_shield() -> void:
	core_exposed = false
	if guard != Guard.CRACKED:
		return
	shield.set_cracked(false)
	_set_guard(Guard.UP)

func break_shield(push: Vector3) -> void:
	window_spent = false
	# Спокойная сложность: здоровья меньше, а доля за оглушку больше, иначе бой не станет короче
	_window_damage = health_component.max_health * tuning.health / _health_after(0) * tuning.stun_share / GameSettings.enemy_health_factor()
	_set_guard(Guard.DOWN)
	push.y = 0.0
	shield.shatter(push.limit_length(5.0))
	sfx_heavy_hit.play_random()
	_break_juice.call_deferred() # после остановки времени от самого удара, иначе она перебьёт нашу
	state_machine.change_state(STATE_STAGGER)

func _break_juice() -> void:
	GameManager.hit_stop_smooth(shield_break_scale, shield_break_hold, 0.0, shield_break_return)
	GameEvents.camera_shake_requested.emit(0.5, 0.3)

func _end_window() -> void:
	window_spent = true
	raise_shield()

func _has_finisher() -> bool:
	return player.combat_component.max_combo_hits > SHIELD_BREAK_STEP

# Треснувший щит разбивает удар с неба или третий удар серии
func _can_break_shield() -> bool:
	if not is_instance_valid(player):
		return false
	if player.ground_slam_ability.is_recovering:
		return true
	return player.is_attacking \
			and player.state_machine.current_state.get(&"step") == SHIELD_BREAK_STEP

func _block_hit() -> void:
	shield.block(_contact_point())
	_calm_time = 0.0
	if guard == Guard.CRACKED or not state_machine.current_state.name in [&"Chase", &"Attack"]:
		return
	_shield_hits += 1
	shield.set_heat(clampf(float(_shield_hits) / shield_patience, 0.0, 1.0))
	if _shield_hits >= shield_patience:
		provoked = true

## forgive — столько лишних ударов простит: отмахнувшись, не машет без конца
func calm_down(forgive: int = 0) -> void:
	provoked = false
	_shield_hits = -forgive
	shield.set_heat(0.0)

func _contact_point() -> Vector3:
	if not is_instance_valid(player):
		return global_position + Vector3.UP * 1.5
	var chest := global_position + Vector3.UP * 1.4
	var hands: Array = [player.combat_component.punch_hand_r, player.combat_component.punch_hand_l]
	var best: Vector3 = player.global_position + Vector3.UP
	for hand: Node3D in hands:
		if hand and hand.global_position.distance_to(chest) < best.distance_to(chest):
			best = hand.global_position
	return best

func _update_guard(delta: float) -> void:
	_call_timer -= delta
	if guard == Guard.CRACKED:
		_cracked_time += delta
		if _cracked_time >= self_break_delay and is_instance_valid(player) \
				and not _has_finisher() and not player.ground_slam_ability.is_unlocked:
			break_shield(Vector3.ZERO)
	elif _shield_hits != 0 and not provoked:
		_calm_time += delta
		if _calm_time >= shield_calm_time:
			calm_down()

## Рёв: щит встаёт, волна отбрасывает героя. Урона нет; кувырок пронесёт сквозь неё
func roar_wave() -> void:
	shield.pulse(roar_radius)
	if not is_instance_valid(player) or player.is_invincible or player.ground_slam_ability.is_slamming:
		return
	var away := player.global_position - global_position
	away.y = 0.0
	if away.length() > roar_radius:
		return
	player.trigger_hit()
	player.velocity = away.normalized() * roar_push + Vector3.UP * 3.0
	player.is_knockback_stun = true
	player.is_knockbacked = true
	player.current_knockback_timer = player.knockback_duration

# ----------------------------------------------------------------------------
# Свита: в фазах с галочкой minions зовёт Жакамч
# ----------------------------------------------------------------------------
func wants_minions() -> bool:
	return tuning.minions and _call_timer <= 0.0 and _minions_called < total_minions \
			and _count_minions() < max_minions - 1 and minion_scene != null and portal_scene != null

func _count_minions() -> int:
	_minions = _minions.filter(func(minion: Variant) -> bool: return is_instance_valid(minion) and not minion.is_dead())
	return _minions.size()

## Порталы открываются за секунду до появления, не ближе трёх метров от героя
func call_minions() -> void:
	_call_timer = call_cooldown
	var count := mini(mini(minions_per_call, max_minions - _count_minions()), total_minions - _minions_called)
	_minions_called += count
	for i in count:
		var portal := portal_scene.instantiate()
		portal.enemy_scene = minion_scene
		get_parent().add_child(portal)
		portal.global_position = _pick_minion_spot(i)
		portal.enemy_spawned.connect(_on_minion_spawned)
		portal.spawn()

func _pick_minion_spot(index: int) -> Vector3:
	var space := get_world_3d().direct_space_state
	var side := PI * index + randf_range(-0.5, 0.5) + rotation.y + PI * 0.5
	for i in 24:
		var angle := side + i * 0.7
		var spot := global_position + Vector3(sin(angle), 0.0, cos(angle)) * randf_range(MINION_DISTANCE.x, MINION_DISTANCE.y)
		if is_instance_valid(player) and spot.distance_to(player.global_position) < MINION_DISTANCE.x:
			continue
		var down := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 1.5, spot + Vector3.DOWN * 1.5, FLOOR_MASK)
		var hit := space.intersect_ray(down)
		if hit.is_empty() or hit.normal.y < 0.8:
			continue
		var room := PhysicsShapeQueryParameters3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 0.6
		room.shape = ball
		room.collision_mask = 8 | 64 | 128 | 256
		room.transform.origin = hit.position + Vector3.UP * 1.0
		if space.intersect_shape(room, 1).is_empty():
			return hit.position
	return global_position + global_basis.z * 2.0

func _on_minion_spawned(minion: Node) -> void:
	_minions.append(minion)
	if is_dead() or not fighting:
		_dismiss_minions()
	else:
		minion.hear_alert(player)

func _dismiss_minions() -> void:
	for minion in _minions:
		if is_instance_valid(minion) and not minion.is_dead():
			minion.take_damage(999.0, (minion.global_position - global_position).normalized() * 3.0, true)
	_minions.clear()

func _on_player_died() -> void:
	stop_fight()
	super()

func _finalize_death() -> void:
	fighting = false
	slam_marker.visible = false
	hide_jab_marker()
	core_exposed = false
	shield.lower()
	_dismiss_minions()
	for ring in _rings:
		ring.active = false
	super()

func activate_ragdoll(_force_vector: Vector3) -> void:
	$CollisionShape3D.set_deferred("disabled", true)
	nav_agent.velocity = Vector3.ZERO
	set_tree_state("dead")
	sfx_death_impact.play_random()
	await get_tree().create_timer(1.0).timeout
	if not is_inside_tree():
		return
	sfx_slam.play_random()
	GameEvents.camera_shake_requested.emit(0.7, 0.35)
	_slam_effect.play(global_position + global_transform.basis.z * 1.2)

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
	sfx_attack_hit.play_random()
	var push := player.global_position - global_position
	push.y = 0.0
	push = push.normalized() * push_strength
	push.y = push_height
	player.take_damage(damage, push, true)

func slam_impact(center: Vector3, ring_count: int, ring_interval: float, returning: bool = false) -> void:
	sfx_slam.play_random()
	GameEvents.camera_shake_requested.emit(0.8, 0.35)
	_slam_effect.play(center)
	for i in ring_count:
		if i > 0:
			await get_tree().create_timer(ring_interval).timeout
		if not is_inside_tree() or not fighting:
			return
		_free_ring().launch(center + Vector3(0, 0.03, 0), returning)

func _free_ring() -> Node3D:
	for ring in _rings:
		if not ring.running:
			return ring
	return _rings[0]

func show_slam_marker(center: Vector3, radius: float, progress: float) -> void:
	slam_marker.visible = true
	slam_marker.global_transform = Transform3D(Basis.from_scale(Vector3(radius * 2.0, 1.0, radius * 2.0)), center + Vector3(0, 0.05, 0))
	slam_marker.set_instance_shader_parameter("progress", progress)

func flare_core(seconds: float) -> void:
	_core_flare = seconds

## Полоса прямого удара перед Стражем; locked — направление больше не меняется
func show_jab_marker(length: float, width: float, progress: float, locked: bool) -> void:
	if _burn_tween:
		_burn_tween.kill()
	jab_marker.visible = true
	var direction := Basis(Vector3.UP, rotation.y)
	jab_marker.global_transform = Transform3D(
		direction * Basis.from_scale(Vector3(width, 1.0, length)),
		global_position + direction.z * length * 0.5 + Vector3(0, 0.06, 0))
	jab_marker.set_instance_shader_parameter("burn", 0.0)
	jab_marker.set_instance_shader_parameter("progress", progress)
	jab_marker.set_instance_shader_parameter("locked", 1.0 if locked else 0.0)

## Огненный след на месте полосы. Плоскость длиннее и шире полосы: пламя гаснет само, а не об её край
func burn_jab_marker() -> void:
	var lane := jab_marker.global_transform
	var start := lane.origin - lane.basis.z * 0.5
	lane.basis.z += lane.basis.z.normalized() * BURN_TAIL
	lane.basis.x *= 1.3
	lane.origin = start + lane.basis.z * 0.5
	jab_marker.global_transform = lane
	_burn_tween = create_tween()
	_burn_tween.tween_method(func(value: float) -> void:
		jab_marker.set_instance_shader_parameter("burn", value), 0.01, 1.0, 0.45)
	_burn_tween.tween_callback(hide_jab_marker)

func hide_jab_marker() -> void:
	if _burn_tween:
		_burn_tween.kill()
	jab_marker.visible = false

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
	_core_flare -= delta
	if _core_flare > 0.0:
		energy = core_energy_exposed * 1.6
	_core_material.emission = _core_material.emission.lerp(color, delta * 4.0)
	_core_material.albedo_color = _core_material.emission
	_core_material.emission_energy_multiplier = lerpf(_core_material.emission_energy_multiplier, energy, delta * (18.0 if _core_flare > 0.0 else 6.0))
	core_light.light_color = color
	core_light.light_energy = _core_material.emission_energy_multiplier * 0.5
