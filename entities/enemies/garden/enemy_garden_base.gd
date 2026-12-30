extends Enemy

## Общее для чудовищ Садов. Ум, зрение, очередь ударов и счётчики — от Enemy, а ролики модели
## (idle, move, attack, hit, stun, death) включаются прямо в её AnimationPlayer: дерево анимаций
## в сцене пустое и нужно только общему коду врагов.

const TELEGRAPH := preload("res://vfx/attack_telegraph/attack_telegraph.gd")
const WALLS := 8 | 64 | 128 | 256 ## Окружение, стены, деревья, препятствия
const GROUND := 8 | 64
const LETHAL_FACTOR := 5.0 ## Урон во столько раз больше здоровья — вода или пропасть, броня не спасает
const VFX_DUST := 8
const VFX_CRUMBLE := 12
const VFX_SPLASH := 13

@export_group("Garden Body")
@export var move_anim_speed: float = 1.6 ## При какой скорости (м/с) ролик ходьбы идёт без ускорения
@export var hop_pulse: float = 0.0 ## Ползёт рывками: во сколько раз скорость на рывке больше средней. 0 — ровно
@export var leap_up: float = 0.0 ## Подскок в броске, м/с
@export var attack_anim_hit: float = 0.8 ## На какой секунде ролика attack приходится удар
@export var corpse_time: float = 1.2 ## Сколько лежит после ролика смерти
@export var drops_vabo: bool = true ## Роняет осколок

var body_model: Node3D
var attack_clip := &"attack"
var anim: AnimationPlayer
var _hold := 0.0 # Столько ещё играет разовый ролик: ходьба его не перебивает
var _strike_in := -1.0 # Замах растянут до удара, после него ролик идёт с обычной скоростью
var _wish := Vector3.ZERO
var _lunge := Vector3.ZERO
var _lunge_time := 0.0
var _lean: Tween


func _enter_tree() -> void:
	if body_model:
		return
	body_model = $Monstr/Body
	anim = body_model.find_child("AnimationPlayer", true, false)
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	# Вспышка от удара — по всем частям модели, кроме обводки
	var flash := $HitFlash
	var meshes: Array[NodePath] = []
	for mesh: MeshInstance3D in body_model.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = 2
		if not _is_outline(mesh):
			meshes.append(flash.get_path_to(mesh))
	flash.mesh_path = meshes.pop_front()
	flash.extra_meshes = meshes


func _physics_process(delta: float) -> void:
	_hold = maxf(_hold - delta, 0.0)
	_update_strike(delta)
	if _lunge_time > 0.0:
		_update_lunge(delta)
	super(delta)


# ============================================================================
# РОЛИКИ
# ============================================================================
## Зацикленная поза. Разовый ролик доигрывает до конца
func pose(id: StringName, speed: float = 1.0, blend: float = 0.15) -> void:
	if _hold > 0.0:
		return
	if anim.current_animation != id:
		anim.play(id, blend)
	anim.speed_scale = speed


func play_once(id: StringName, speed: float = 1.0, blend: float = 0.08) -> void:
	anim.play(id, blend)
	anim.seek(0.0)
	anim.speed_scale = speed
	_hold = anim.get_animation(id).length / speed


## Замах, который придёт к удару ровно через in_time секунд
func play_strike(in_time: float, anim_hit: float = attack_anim_hit) -> void:
	play_once(attack_clip, anim_hit / maxf(in_time, 0.05))
	_strike_in = in_time
	_hold = 99.0 # Отпустит выход из удара


func _update_strike(delta: float) -> void:
	if _hold > 90.0 and not is_dead() and not pending_death and state_machine.current_state.name != &"Attack":
		_hold = 0.0
		_strike_in = -1.0
	if _strike_in > 0.0:
		_strike_in -= delta
		if _strike_in <= 0.0:
			anim.speed_scale = _speed_after_strike()


func _speed_after_strike() -> float:
	return 1.0


## Наклон и сжатие модели поверх ролика
func lean(angles: Vector3, size: Vector3, time: float, trans := Tween.TRANS_QUAD) -> void:
	if _lean:
		_lean.kill()
	_lean = create_tween().set_parallel().set_trans(trans).set_ease(Tween.EASE_OUT)
	_lean.tween_property(body_model, "rotation", angles, time)
	_lean.tween_property(body_model, "scale", size, time)


func straighten(time: float = 0.25) -> void:
	lean(Vector3.ZERO, Vector3.ONE, time)


func update_movement_animation(_delta: float, _is_turning_in_place: bool = false) -> void:
	if is_knocked_back or _lunge_time > 0.0:
		return
	var speed := _wish.length()
	if speed > 0.2:
		pose(&"move", clampf(speed / move_anim_speed, 0.6, 2.4))
	else:
		pose(&"idle")


func trigger_attack_oneshot(_attack_name: String) -> void:
	play_strike(state_machine.states[GameConstants.STATE_ATTACK].hit_time)


func trigger_hit_oneshot() -> void:
	play_once(&"hit", 1.4, 0.03)


func trigger_knockdown_oneshot() -> void:
	play_once(&"hit", 0.9, 0.03)


# Общая экономия на анимации толпы (AIDirector) — для ролика модели, а не для дерева
func set_animation_process_mode(is_manual: bool) -> void:
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if is_manual \
			else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS


func manual_animation_advance(delta: float) -> void:
	if anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
		anim.advance(delta)


func needs_smooth_animation() -> bool:
	return super() or state_machine.current_state.name in [&"Stunned", &"Rage"]


# ============================================================================
# ДВИЖЕНИЕ
# ============================================================================
func _on_velocity_computed(safe_velocity: Vector3) -> void:
	_wish = Vector3(safe_velocity.x, 0.0, safe_velocity.z)
	if _lunge_time > 0.0 or is_knocked_back:
		return
	if hop_pulse <= 0.0:
		super(safe_velocity)
		return
	var planar := _wish * _hop_factor()
	velocity.x = move_toward(velocity.x, planar.x, 40.0 * get_physics_process_delta_time())
	velocity.z = move_toward(velocity.z, planar.z, 40.0 * get_physics_process_delta_time())


# В ролике move тело летит вперёд с 5-го по 15-й кадр из 24, остальное время сжимается на месте
func _hop_factor() -> float:
	if not anim.active or anim.current_animation != &"move":
		return 1.0
	var phase := anim.current_animation_position / anim.current_animation_length
	return hop_pulse if phase > 0.2 and phase < 0.65 else 0.2


func leap(push: Vector3, time: float) -> void:
	_lunge = push
	_lunge_time = time
	velocity.y = leap_up


## Ровный бег по прямой: звать каждый кадр
func drive(planar: Vector3) -> void:
	_lunge = planar
	_lunge_time = 0.1


func _update_lunge(delta: float) -> void:
	if is_knocked_back or hurt_lock_timer > 0.0:
		_lunge_time = 0.0
		return
	_lunge_time -= delta
	var planar := _lunge if _lunge_time > 0.0 else _lunge * 0.15
	velocity.x = planar.x
	velocity.z = planar.z


func flat_distance_to_player() -> float:
	return (player.global_position - global_position).slide(Vector3.UP).length()


# ============================================================================
# УДАРЫ
# ============================================================================
func new_telegraph(state: Node) -> TELEGRAPH:
	var mark := TELEGRAPH.new()
	state.add_child(mark)
	return mark


## Круглая метка на земле. Бьёт ровно там, где нарисована
static func aim_circle(mark: TELEGRAPH, center: Vector3, radius: float) -> void:
	mark.aim(Transform3D(Basis.IDENTITY, center), -radius, radius, radius)
	mark.appear()


## Дорожка вперёд от ног. Возвращает, сколько метров можно пробежать и упрётся ли она в стену
func aim_lane(mark: TELEGRAPH, reach: float, body_reach: float, half_width: float) -> Dictionary:
	var forward := global_basis.z.slide(Vector3.UP).normalized()
	var origin := global_position
	var wall := raycast(origin + Vector3.UP * 0.6, origin + Vector3.UP * 0.6 + forward * reach, WALLS)
	var hits_wall: bool = not wall.is_empty() and wall.normal.y < 0.6
	if hits_wall:
		reach = maxf((wall.position - origin).slide(Vector3.UP).length(), body_reach)
	var map := nav_agent.get_navigation_map()
	var distance := 0.0
	var end := origin
	while distance < reach - body_reach:
		var step := minf(distance + 0.5, reach - body_reach)
		var place := origin + forward * step
		place.y = end.y
		var ground := raycast(place + Vector3.UP, place + Vector3.DOWN * 1.2, GROUND)
		var on_mesh := NavigationServer3D.map_get_closest_point(map, place)
		# Навмеш кончается за полметра до стены — там бежать ещё можно, у обрыва нельзя
		var off_mesh := Vector2(on_mesh.x - place.x, on_mesh.z - place.z).length()
		if ground.is_empty() or off_mesh > (0.9 if hits_wall else 0.4):
			hits_wall = false
			break
		distance = step
		end = ground.position
	var along := (end - origin).normalized() if distance > 0.3 else forward
	var right := Vector3.UP.cross(along).normalized()
	mark.aim(Transform3D(Basis(right, along.cross(right), along), origin), 0.4, distance + body_reach, half_width)
	mark.appear()
	return {"distance": distance, "wall": hits_wall, "direction": forward}


## Удар телом: перекат и стена спасают, как у остальных врагов
func strike_player(damage: float, contact: Vector3) -> void:
	if not is_instance_valid(player) or not combat_component._has_line_of_sight(player, WALLS):
		return
	combat_component.configure_attack_parameters(damage, false, false)
	combat_component._apply_hit(player, false, contact)


func raycast(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask))


# ============================================================================
# ПОЛУЧЕНИЕ УРОНА
# ============================================================================
## Герой только что приземлился ударом с неба
func is_slam_hit(is_heavy: bool) -> bool:
	return is_heavy and is_instance_valid(player) and player.ground_slam_ability.is_recovering


func is_fatal_fall(amount: float) -> bool:
	return amount >= health_component.get_max_health() * LETHAL_FACTOR


func stun(duration: float) -> void:
	if is_dead() or pending_death:
		return
	AIDirector.return_attack_token(self)
	state_machine.states["stunned"].duration = duration
	state_machine.change_state("stunned")


## Чужая тревога не выводит из оглушения
func hear_alert(target: Node3D) -> void:
	if state_machine.current_state.name in [&"Stunned", &"Rage"]:
		return
	super(target)


# ============================================================================
# СМЕРТЬ
# ============================================================================
func _finalize_death() -> void:
	pending_death = false
	AIDirector.return_attack_token(self)
	AIDirector.release_slot(self)
	set_combat_music(false)
	_announce_death()
	if health_bar:
		health_bar.visible = false
	if drops_vabo:
		for i in (elite_vabo_drop if is_elite else 1):
			var pickup = ItemPool.spawn_item(1, global_position + Vector3(0, 0.5, 0))
			if pickup:
				pickup.apply_impulse(Vector3(randf_range(-1, 1), 5.0, randf_range(-1, 1)).normalized() * 5.0)
	state_machine.change_state(GameConstants.STATE_DEAD)


func _announce_death() -> void:
	died.emit()


func activate_ragdoll(_force_vector: Vector3) -> void:
	$CollisionShape3D.set_deferred("disabled", true)
	nav_agent.avoidance_enabled = false
	straighten(0.15)
	play_once(&"death")
	_hold = INF


func wait_ragdoll_settle() -> void:
	await get_tree().create_timer(anim.get_animation(&"death").length + corpse_time).timeout
	_hide_outline()


# Обводка — отдельная модель, растворяться не умеет
func _hide_outline() -> void:
	for mesh: MeshInstance3D in body_model.find_children("*", "MeshInstance3D", true, false):
		if _is_outline(mesh):
			mesh.visible = false


static func _is_outline(mesh: Node) -> bool:
	return String(mesh.name).to_lower().ends_with("outline")
