extends State

enum AttackPhase { WINDUP, ACTIVE, RECOVERY }

const TELEGRAPH := preload("res://vfx/attack_telegraph/attack_telegraph.gd")
const BODY_RADIUS := 0.4 ## Дорожка начинается у края тела
const WALL_MASK := 8 | 64 | 128 | 256 ## Окружение, стены, деревья, препятствия
const GROUND_MASK := 8 | 64

var enemy: Enemy
var is_performing_attack_anim: bool = false
var attack_timer: float = 0.0
var attack_elapsed: float = 0.0
var hit_time: float = 0.0
var active_end_time: float = 0.0
var direction_lock_time: float = 0.0
var recovery_timer: float = 0.0
var attack_phase: AttackPhase = AttackPhase.WINDUP

var _is_leap := false
var _leaped := false
var _bitten := false
var _marked := false
var _leap_distance := 0.0
var _telegraph: TELEGRAPH

# НАСТРОЙКА: За сколько секунд до удара показать "!"
# 0.4 - оптимально для реакции.
# Если поставить 0.0, знак появится ровно в момент удара.
# Если поставить отрицательное число (не надо), логика сломается.
@export var warning_lead_time: float = 0.4 
@export var direction_lock_lead_time: float = 0.15
@export var recovery_duration: float = 0.5
@export var unseen_windup: float = 1.35 ## Бьёт со спины или из-за кадра — замахивается дольше
@export var lunge_lead_time: float = 0.2 ## Рывок за столько секунд до удара
@export var partner_windup_max: float = 2.0 ## Вторым в паре замахивается дольше, чтобы попасть чуть позже первого

func enter() -> void:
	enemy = entity as Enemy
	is_performing_attack_anim = false
	attack_timer = 0.0
	attack_elapsed = 0.0
	recovery_timer = recovery_duration
	attack_phase = AttackPhase.WINDUP
	
	# Полная остановка и подготовка
	enemy.nav_agent.set_velocity(Vector3.ZERO)
	enemy.set_move_mode("chase")
	
	# Включаем "радар" хитбоксов (урон нанесется только при вызове из анимации)
	if enemy.combat_component:
		enemy.combat_component.start_hitbox_monitoring()
		
	# Запускаем атаку сразу
	_perform_attack()

func physics_update(delta: float) -> void:
	enemy.update_movement_animation(delta) 

	attack_elapsed += delta
	attack_timer = max(attack_timer - delta, 0.0)

	if attack_phase == AttackPhase.WINDUP:
		if is_instance_valid(enemy.player) and attack_elapsed < direction_lock_time:
			enemy.handle_rotation(delta, enemy.player.global_position, enemy.attack_rotation_speed)
		if _is_leap:
			_update_leap()
		if attack_elapsed >= hit_time:
			attack_phase = AttackPhase.ACTIVE
			enemy.anim_controller.set_attack_speed(enemy.attack_component.attack_speed)
			if _is_leap:
				_telegraph.strike()
				enemy.say(enemy.sfx_strike, true)

	if attack_phase == AttackPhase.ACTIVE:
		if _is_leap:
			_bite()
		if attack_elapsed >= active_end_time:
			attack_phase = AttackPhase.RECOVERY
			# Удар прошёл — пусть замахивается следующий, пока этот приходит в себя
			AIDirector.return_attack_token(enemy)

	if attack_phase == AttackPhase.RECOVERY and attack_timer <= 0:
		is_performing_attack_anim = false
		enemy.nav_agent.set_velocity(Vector3.ZERO)
		if is_instance_valid(enemy.player): # Проскочил мимо — оборачивается, а не теряет из виду
			enemy.handle_rotation(delta, enemy.player.global_position, enemy.combat_rotation_speed * 0.4)
		recovery_timer -= delta
		if recovery_timer <= 0:
			_finish_attack()

func _perform_attack() -> void:
	is_performing_attack_anim = true
	
	# 1. Получаем имя анимации (например, "Monstr_attack_1")
	var anim_name_full = enemy.attack_component.get_next_attack_animation()
	
	# 2. === АВТО-РАСЧЕТ ТАЙМИНГА ===
	# Ищем, на какой секунде стоит вызов _check_attack_hit
	var attack_speed = max(enemy.attack_component.attack_speed, 0.01)
	var raw_hit_time = _get_hit_time_from_animation(anim_name_full)
	var needs_scripted_hit = raw_hit_time < 0.0
	if needs_scripted_hit:
		raw_hit_time = enemy.fallback_attack_hit_times.get(anim_name_full, 0.5)
	# Замах разной длины: по одному ритму не увернуться
	var windup := randf_range(1.0, enemy.attack_component.windup_stretch)
	if AIDirector.is_partner(enemy):
		windup = clampf(AIDirector.get_partner_hit_in() * attack_speed / raw_hit_time, 1.0, partner_windup_max)
	if not AIDirector.is_in_player_view(enemy):
		windup = maxf(windup, unseen_windup)
	enemy.anim_controller.set_attack_speed(attack_speed / windup)
	hit_time = raw_hit_time / attack_speed * windup
	_is_leap = enemy.attack_component.leap_length > 0.0
	if _is_leap:
		_start_leap()
	elif needs_scripted_hit:
		_scripted_hit(hit_time)
	active_end_time = hit_time + 0.1
	AIDirector.on_attack_started(enemy, hit_time)
	var lock_lead: float = enemy.attack_component.leap_lock if _is_leap else direction_lock_lead_time
	direction_lock_time = max(hit_time - lock_lead, 0.0)
	
	# Считаем задержку: (Время удара) - (Время на реакцию)
	# Пример: Удар на 0.8с, предупредить за 0.4с -> ждем 0.4с и показываем знак.
	var icon_delay = hit_time - warning_lead_time
	
	# Защита от отрицательных чисел (если удар слишком быстрый)
	if icon_delay < 0: icon_delay = 0.0
	
	# Запускаем показ иконки
	_spawn_warning_icon(icon_delay)
	# ==============================
	
	# 3. Применяем рывок (импульс)
	var impulse = enemy.attack_component.register_attack()
	if not _is_leap:
		_delayed_lunge(max(hit_time - lunge_lead_time, 0.0), impulse)
	
	# 4. Запускаем анимацию в дереве
	var tree_attack_idx = "Attack1"
	if "2" in anim_name_full: tree_attack_idx = "Attack2"
	enemy.trigger_attack_oneshot(tree_attack_idx)
	enemy.say(enemy.sfx_attack_voice, true)
	
	# 5. Считаем длительность всего стейта
	var anim_length = 1.0
	if enemy.anim_player.has_animation(anim_name_full):
		anim_length = enemy.anim_player.get_animation(anim_name_full).length
	
	attack_timer = hit_time + maxf(anim_length - raw_hit_time, 0.0) / attack_speed

## Функция-ищейка: находит время удара внутри анимации
func _get_hit_time_from_animation(anim_name: String) -> float:
	if not enemy.anim_player.has_animation(anim_name):
		return -1.0 # Анимации нет — удар по таблице врага
		
	var anim = enemy.anim_player.get_animation(anim_name)
	
	# Перебираем все треки
	for track_idx in range(anim.get_track_count()):
		# Ищем трек вызова методов (Call Method Track)
		if anim.track_get_type(track_idx) != Animation.TYPE_METHOD:
			continue
			
		# Перебираем ключи в треке
		for key_idx in range(anim.track_get_key_count(track_idx)):
			var key_data = anim.track_get_key_value(track_idx, key_idx)
			# Если нашли функцию удара - возвращаем её время
			if key_data["method"] == "_check_attack_hit":
				return anim.track_get_key_time(track_idx, key_idx)
	
	# Ключа нет — удар нужно вызвать кодом (см. fallback_attack_hit_times)
	return -1.0

## Асинхронный спавн иконки
func _spawn_warning_icon(delay: float) -> void:
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
		# Если враг умер или его ударили во время ожидания - отмена.
		# Без ожидания не проверяем: внутри enter() current_state ещё старый
		if state_machine.current_state != self or enemy.pending_death: return
	
	if enemy.has_node("AlertIndicator"):
		# Показываем красный восклицательный знак на 0.4 сек
		enemy.alert_indicator.play_attack_warning(0.4)

func _finish_attack() -> void:
	if state_machine.current_state != self: return

	is_performing_attack_anim = false
	AIDirector.return_attack_token(enemy) 
	
	# Укусил — отбежал. Если отходить нельзя, продолжает давить
	if state_machine.states.has("evade") and randf() < enemy.attack_component.tactical_retreat_chance \
			and AIDirector.may_withdraw(enemy):
		transitioned.emit(self, "evade")
	else:
		transitioned.emit(self, GameConstants.STATE_CHASE)

# --- ИСПРАВЛЕНИЕ ЗДЕСЬ ---
func on_damage_taken(is_heavy: bool = false) -> void:
	# Прерываем атаку, если удар был тяжелым. Прыгуна сбивает любой, пока дорожка не легла: потом он уже летит
	var knocked_off := _is_leap and not _marked and attack_phase == AttackPhase.WINDUP and not enemy.is_dead()
	if knocked_off:
		enemy.trigger_hit_oneshot()
	if is_heavy or knocked_off:
		is_performing_attack_anim = false
		AIDirector.return_attack_token(enemy)
		transitioned.emit(self, GameConstants.STATE_CHASE)
	# В противном случае ничего не делаем, враг продолжает атаку (Hyper Armor)

func exit() -> void:
	is_performing_attack_anim = false
	attack_phase = AttackPhase.RECOVERY
	enemy.anim_controller.abort_attack() # иначе прерванный удар доигрывается впустую
	enemy.anim_controller.set_attack_speed(enemy.attack_component.attack_speed)
	if _telegraph:
		_telegraph.cancel()
	AIDirector.return_attack_token(enemy)
	if enemy.combat_component:
		enemy.combat_component._stop_hitbox_monitoring()

func _delayed_lunge(delay: float, impulse: float) -> void:
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	if state_machine.current_state != self or not is_instance_valid(enemy) or enemy.pending_death:
		return
	var forward = enemy.global_transform.basis.z.normalized()
	enemy.receive_push(forward * impulse)
	enemy.say(enemy.sfx_strike, true) # выдох в файле приходится на миг удара

func _scripted_hit(delay: float) -> void:
	await get_tree().create_timer(delay).timeout
	if state_machine.current_state != self or not is_instance_valid(enemy) or enemy.pending_death:
		return
	enemy._check_attack_hit()

# ============================================================================
# УКУС С РАЗБЕГА: дорожка на земле, бросок по ней и урон ровно в её границах
# ============================================================================
func _start_leap() -> void:
	_leaped = false
	_bitten = false
	if not _telegraph:
		_telegraph = TELEGRAPH.new()
		add_child(_telegraph)
	_marked = false

func _update_leap() -> void:
	var left := hit_time - attack_elapsed
	if attack_elapsed < direction_lock_time:
		return
	if not _marked: # Довернулся: дорожка ложится на землю и больше не двигается
		_marked = true
		_aim_leap()
		_telegraph.appear()
	_telegraph.set_progress((attack_elapsed - direction_lock_time) / maxf(hit_time - direction_lock_time, 0.01))
	var time: float = enemy.attack_component.leap_time
	if not _leaped and left <= time:
		_leaped = true
		enemy.leap(_telegraph.global_basis.z * _leap_distance / time, time)

# Дорожка упирается в стену и кончается у обрыва, на склоне ложится по земле
func _aim_leap() -> void:
	var attack := enemy.attack_component
	var origin := enemy.global_position
	var forward := enemy.global_basis.z.slide(Vector3.UP).normalized()
	var reach := attack.leap_length
	var wall := _raycast(origin + Vector3.UP * 0.6, origin + Vector3.UP * 0.6 + forward * reach, WALL_MASK)
	if wall and wall.normal.y < 0.6:
		reach = maxf(origin.distance_to(wall.position - Vector3.UP * 0.6), attack.leap_reach)

	var map := enemy.nav_agent.get_navigation_map()
	var wanted := reach - attack.leap_reach
	var end := origin
	_leap_distance = 0.0
	while _leap_distance < wanted:
		var step := minf(_leap_distance + 0.5, wanted)
		var place := origin + forward * step
		place.y = end.y
		var ground := _raycast(place + Vector3.UP, place + Vector3.DOWN * 1.2, GROUND_MASK)
		var on_mesh := NavigationServer3D.map_get_closest_point(map, place)
		if not ground or Vector2(on_mesh.x - place.x, on_mesh.z - place.z).length() > 0.4:
			break
		_leap_distance = step
		end = ground.position
	var along := (end - origin).normalized() if _leap_distance > 0.3 else forward
	var right := Vector3.UP.cross(along).normalized()
	var place := Transform3D(Basis(right, along.cross(right), along), origin)
	_telegraph.aim(place, BODY_RADIUS, minf(_leap_distance + attack.leap_reach, reach), attack.leap_half_width)

func _bite() -> void:
	if _bitten or not is_instance_valid(enemy.player) or not _telegraph.contains(enemy.player.global_position):
		return
	if enemy.combat_component._has_line_of_sight(enemy.player):
		_bitten = true
		enemy.combat_component._apply_hit(enemy.player, false, enemy.global_position + Vector3.UP * 0.6)

func _raycast(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	return enemy.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask))
