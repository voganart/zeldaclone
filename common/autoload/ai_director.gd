extends Node

const MAX_ATTACKERS = 2
const CROWD_ATTACKERS = 3 ## Толпа грызёт сразу втроём: по одному её не перебить
const CROWD_SIZE = 5
const FRONT_LINE_SIZE = 6 ## Столько ближайших бойцов анимируются на полной частоте
const CROWD_ANIMATION_SKIP = 2
const CROWD_REFRESH_TICKS = 10
const SLOT_COUNT = 8
const SLOT_DISTANCE = 4.5 ## Кольцо ожидания вокруг игрока
const SLOT_MIN_DISTANCE = 2.0
const SLOT_MAX_NAV_OFFSET = 1.0
const SLOT_WALL_PADDING = 0.8
const SLOT_REFRESH_TIME = 0.2
const RING_ROTATION_SPEED = 0.25 ## рад/с — медленное окружение
const FLANK_WEIGHT = 0.6
const ATTACK_HANDOFF_DELAY = 0.2
const CALM_HANDOFF_DELAY = 0.8 ## На спокойной сложности удары идут реже

# --- Ритм боя: весь баланс напора здесь ---
const BREATHER = 0.75 ## Попали по игроку — столько никто новый не бьёт
const UNSEEN_PATIENCE = 4.0 ## Кто за спиной или вне кадра, ждёт очереди столько
const VIEW_ANGLE = 110.0 ## Дальше от взгляда героя — уже спина
const PRESSURE_TIME = 7.0 ## За столько бездействия игрока враги разойдутся в полную силу
const PRESSURE_RELIEF = 2.0
const PRESSED_TEMPO = 0.6 ## Множитель пауз между атаками при полном напоре
const ROLL_CATCH_TIME = 0.5 ## Сразу после кувырка паузы такие же короткие
const PRESS_DISTANCE = 2.7 ## Тот, кто давит спереди, стоит ближе кольца
const PRESS_TIME = 4.0 ## Как часто роль может перейти к другому
const FLANK_ANGLE = 60.0 ## Остальные держатся от него не ближе этого угла

# --- Парная атака: один спереди, второй с фланга чуть позже ---
const PAIR_CHANCE = 0.45
const PAIR_CHANCE_PER_ECHO = 0.2 ## Эхо I и дальше: парами чаще
const PAIR_DELAY = Vector2(0.35, 0.5) ## На сколько второй удар позже первого, с
const PAIR_ANGLE = 45.0 ## Второй заходит не ближе этого угла к первому
const PAIR_REACH = 2.2 ## Столько второй успевает пройти до своего замаха, м
const PAIR_TIMEOUT = 2.5

# --- Вожак (Эхо III): пока он жив, остальные смелее ---
const LEADER_RANK = 3
const LEADER_RADIUS = 12.0
const LEADER_TEMPO = 0.65
const RALLY_PERIOD = 6.0
const LEADER_LOST_PAUSE = 2.0 ## Вожак пал — столько никто не решается напасть

var pressure := 0.0 ## 0 — игрок дерётся, 1 — давно стоит без дела
var _breather_until := 0.0
var _rolled_at := -INF
var _waiting_since: Dictionary[int, float] = {} # id врага -> с какого времени ждёт удара
var _presser: Enemy
var _presser_time := 0.0
var _bluffer: Enemy
var _bluff_until := 0.0
var _last_health := 0.0
var _partner: Enemy ## Кого позвали бить вторым
var _partner_hit_at := 0.0
var _partner_until := 0.0
var _leader: Enemy
var _rally_in := 0.0

var current_attackers: Array[Enemy] = []
var next_attack_time_msec: int = 0
# Очередь на удар: кто дольше ждёт, тот и бьёт следующим
const ATTACK_REQUEST_FRESH_MSEC := 250 ## Просил давно — уже не претендует
var _attack_requests: Dictionary[int, int] = {} # id врага -> когда последний раз просил
var _last_turns: Dictionary[int, int] = {} # id врага -> когда последний раз получал право
# Словарь: { slot_index: Enemy_ref }
var occupied_slots: Dictionary = {}
var ring_angle: float = 0.0
var _slot_positions: Array[Vector3] = []
var _slot_valid: Array[bool] = []
var _slot_refresh_timer: float = 0.0

# --- Последнее место, где враги видели игрока ---
const SEEN_MEMORY = 0.5 ## Потеряв из виду, ещё столько следят за ним: видно, куда он прыгнул или свернул
const GROUND_MASK = 8 | 64 ## Окружение и стены
const GHOST = preload("res://vfx/last_seen_ghost/last_seen_ghost.gd")

var last_seen_position := Vector3.ZERO ## Всегда на навмеше: туда можно дойти
var last_seen_direction := Vector3.ZERO ## Куда игрок двигался
var _last_seen_time := -INF
var _last_sight_time := -INF
var _ghost: MeshInstance3D
var _ghost_ready := false

# --- Система Animation LOD ---
var registered_enemies: Array[Enemy] = []
var player_ref: Player = null

# --- ИЗМЕНЕНИЕ: Заменяем const на var и задаем значения по умолчанию (HIGH) ---
var anim_lod_dists_sq: Array[float] = [8.0*8.0, 15.0*15.0, 20.0*20.0]
var anim_lod_skips: Array[int] = [2, 3, 6]
# --------------------------------------------------------------------------

var frame_count: int = 0 # Счетчик тактов для распределения нагрузки
var _front_line: Array = []
var _fighting := 0 # Сколько врагов сейчас в бою

func _ready():
	for i in range(SLOT_COUNT):
		occupied_slots[i] = null
	
	# --- НОВОЕ: Подписываемся на сигнал от GraphicsManager ---
	GraphicsManager.quality_changed.connect(_on_quality_changed)
	GameEvents.player_health_changed.connect(_on_player_health_changed)
	_ghost = MeshInstance3D.new()
	_ghost.set_script(GHOST)
	add_child(_ghost)

# --- НОВАЯ ФУНКЦИЯ: Обработчик сигнала ---
func _on_quality_changed(settings: Dictionary):
	# Обновляем наши переменные из словаря настроек
	if settings.has("ai_anim_lod_dists_sq"):
		anim_lod_dists_sq = settings["ai_anim_lod_dists_sq"]
	if settings.has("ai_anim_lod_skips"):
		anim_lod_skips = settings["ai_anim_lod_skips"]
	print("AI Director: Animation LODs updated to new quality preset.")

func _process(_delta: float) -> void:
	if not is_instance_valid(player_ref) or not player_ref.is_inside_tree():
		player_ref = get_tree().get_first_node_in_group("player")

# Анимация врагов считается в такте физики: пропуски не зависят от частоты кадров
func _animate_enemies(delta: float) -> void:
	if not is_instance_valid(player_ref) or not player_ref.is_inside_tree():
		return
	frame_count += 1
	var player_pos := player_ref.global_position
	if frame_count % CROWD_REFRESH_TICKS == 0:
		_refresh_front_line(player_pos)

	for enemy in registered_enemies:
		if not is_instance_valid(enemy) or not enemy.anim_tree.active or not enemy.can_process():
			continue
		var skip := _get_animation_skip(enemy, enemy.global_position.distance_squared_to(player_pos))
		enemy.set_animation_process_mode(skip > 1)
		if skip > 1 and (enemy.get_instance_id() + frame_count) % skip == 0:
			enemy.manual_animation_advance(delta * skip)

func _get_animation_skip(enemy: Enemy, dist_sq: float) -> int:
	# В бою плавно двигаются бьющие, раненые и ближайшие; остальной толпе хватает половины кадров
	if enemy.is_in_combat():
		var full := _front_line.has(enemy) or enemy in current_attackers or enemy.needs_smooth_animation()
		return 1 if full else CROWD_ANIMATION_SKIP
	for i in anim_lod_dists_sq.size():
		if dist_sq < anim_lod_dists_sq[i]:
			return 1 if i == 0 else anim_lod_skips[i - 1]
	return anim_lod_skips.back()

func _refresh_front_line(player_pos: Vector3) -> void:
	var fighting := registered_enemies.filter(func(enemy): return is_instance_valid(enemy) and enemy.is_in_combat())
	_fighting = fighting.size()
	if fighting.size() > FRONT_LINE_SIZE:
		fighting.sort_custom(func(a, b):
			return a.global_position.distance_squared_to(player_pos) < b.global_position.distance_squared_to(player_pos))
		fighting.resize(FRONT_LINE_SIZE)
	_front_line = fighting

func register_enemy(enemy: Enemy):
	if not enemy in registered_enemies:
		registered_enemies.append(enemy)

func unregister_enemy(enemy: Enemy):
	if enemy in registered_enemies:
		enemy.set_animation_process_mode(false)
		registered_enemies.erase(enemy)
	_attack_requests.erase(enemy.get_instance_id())
	_last_turns.erase(enemy.get_instance_id())
	_waiting_since.erase(enemy.get_instance_id())

## Запрос слота вокруг игрока. Слоты — кольцо, которое медленно вращается,
## поэтому стоящие в ожидании враги сами обходят игрока по кругу.
func request_position_slot(enemy: Enemy) -> int:
	for i in occupied_slots:
		if occupied_slots[i] == enemy and _is_slot_valid(i):
			return i
	release_slot(enemy)

	var best_slot = -1
	var best_score = INF
	for i in range(SLOT_COUNT):
		if occupied_slots[i] != null or not _is_slot_valid(i):
			continue
		var score = enemy.global_position.distance_to(_slot_positions[i])
		# Фланкирование: чем дальше от соседей, тем лучше
		score -= _distance_to_nearest_occupied(i) * FLANK_WEIGHT
		# Спереди уже давят — заходим сбоку
		if is_instance_valid(_presser) and _presser != enemy and _angle_from_presser(_slot_positions[i]) < FLANK_ANGLE:
			score += SLOT_DISTANCE
		if score < best_score:
			best_score = score
			best_slot = i

	if best_slot != -1:
		occupied_slots[best_slot] = enemy
	return best_slot

## Сменить слот (обход с фланга). Возвращает новый индекс или текущий.
func shift_position_slot(enemy: Enemy) -> int:
	var current := -1
	for i in occupied_slots:
		if occupied_slots[i] == enemy:
			current = i
	var candidates: Array[int] = []
	for i in range(SLOT_COUNT):
		if occupied_slots[i] == null and _is_slot_valid(i) and i != current:
			candidates.append(i)
	if candidates.is_empty():
		return current
	# Соседние слоты (±1..2) — короткий обход, а не перебежка через игрока
	candidates.sort_custom(func(a, b): return _ring_distance(a, current) < _ring_distance(b, current))
	var pick = candidates[randi() % mini(2, candidates.size())]
	release_slot(enemy)
	occupied_slots[pick] = enemy
	return pick

func release_slot(enemy: Enemy):
	for i in occupied_slots:
		if occupied_slots[i] == enemy:
			occupied_slots[i] = null

## Вычисление мировой позиции слота (кэшируется раз в SLOT_REFRESH_TIME)
func get_slot_world_pos(index: int, player: Node3D) -> Vector3:
	if index >= 0 and index < _slot_positions.size():
		return _slot_positions[index]
	var angle = ring_angle + (TAU / SLOT_COUNT) * index
	return player.global_position + Vector3(cos(angle), 0, sin(angle)) * SLOT_DISTANCE

func _is_slot_valid(index: int) -> bool:
	return index >= 0 and index < _slot_valid.size() and _slot_valid[index]

func _ring_distance(a: int, b: int) -> int:
	if b < 0: return 0
	var d = abs(a - b)
	return mini(d, SLOT_COUNT - d)

func _distance_to_nearest_occupied(index: int) -> float:
	var best = SLOT_DISTANCE * 2.0
	for i in occupied_slots:
		if i != index and occupied_slots[i] != null and i < _slot_positions.size():
			best = minf(best, _slot_positions[i].distance_to(_slot_positions[index]))
	return best

func _refresh_slots() -> void:
	_slot_positions.resize(SLOT_COUNT)
	_slot_valid.resize(SLOT_COUNT)
	if not is_instance_valid(player_ref) or not player_ref.is_inside_tree():
		_slot_valid.fill(false)
		return
	var world := player_ref.get_world_3d()
	var map := world.navigation_map
	var space := world.direct_space_state
	var center := player_ref.global_position
	var eye := center + Vector3(0, 1.0, 0)
	for i in range(SLOT_COUNT):
		var angle = ring_angle + (TAU / SLOT_COUNT) * i
		var wanted := center + Vector3(cos(angle), 0, sin(angle)) * SLOT_DISTANCE
		# Стены и барьеры: подтягиваем слот к игроку, если между ними препятствие
		var query := PhysicsRayQueryParameters3D.create(eye, wanted + Vector3(0, 1.0, 0))
		query.exclude = [player_ref.get_rid()]
		for _attempt in 3:
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				break
			if hit.collider is StaticBody3D or hit.collider is CSGShape3D:
				var hit_pos: Vector3 = hit.position
				var back: Vector3 = (hit_pos - eye).normalized() * SLOT_WALL_PADDING
				wanted = hit_pos - back
				wanted.y = center.y
				break
			var ex: Array[RID] = query.exclude
			ex.append(hit.rid)
			query.exclude = ex
		# Слот должен стоять на навмеше (не в пропасти и не в стене)
		var on_mesh := NavigationServer3D.map_get_closest_point(map, wanted)
		var flat_offset := Vector2(on_mesh.x - wanted.x, on_mesh.z - wanted.z).length()
		_slot_positions[i] = on_mesh
		_slot_valid[i] = flat_offset < SLOT_MAX_NAV_OFFSET and absf(on_mesh.y - center.y) < 2.0 and on_mesh.distance_to(center) > SLOT_MIN_DISTANCE

func _handoff_delay() -> float:
	return CALM_HANDOFF_DELAY if GameSettings.is_calm() else ATTACK_HANDOFF_DELAY

func _max_attackers() -> int:
	var limit := CROWD_ATTACKERS if _fighting >= CROWD_SIZE else MAX_ATTACKERS
	return limit - 1 if GameSettings.is_calm() else limit

func request_attack_token(enemy: Enemy) -> bool:
	if enemy in current_attackers:
		return true

	var time_now = Time.get_ticks_msec()
	if not _may_attack(enemy):
		return false
	_attack_requests[enemy.get_instance_id()] = time_now
	if time_now < next_attack_time_msec:
		return false
		
	if current_attackers.size() < _max_attackers() and _is_next_in_line(enemy, time_now):
		current_attackers.append(enemy)
		_last_turns[enemy.get_instance_id()] = time_now
		_waiting_since.erase(enemy.get_instance_id())
		next_attack_time_msec = time_now + int(_handoff_delay() * 1000.0)
		return true
		
	return false

# Передышка, кувырок и очередь для тех, кого игрок не видит
func _may_attack(enemy: Enemy) -> bool:
	# Босс берёт право без очереди: оно лишь сдерживает свиту
	if not is_instance_valid(player_ref) or not enemy.state_machine.states.has("combatstance"):
		return true
	var id := enemy.get_instance_id()
	var waiting: float = _waiting_since.get_or_add(id, _seconds())
	if _seconds() < _breather_until or player_ref.is_rolling:
		return false
	if is_in_player_view(enemy):
		return true
	return current_attackers.is_empty() and _seconds() - waiting > UNSEEN_PATIENCE

## Начался удар: зовём второго, если есть кому зайти с фланга. Только того, кого игрок видит
func on_attack_started(enemy: Enemy, hit_in: float) -> void:
	if enemy == _partner or not is_instance_valid(player_ref) or GameSettings.is_calm():
		return
	if is_instance_valid(_partner) or current_attackers.size() >= _max_attackers():
		return
	if randf() > PAIR_CHANCE + PlayerData.echo_rank * PAIR_CHANCE_PER_ECHO:
		return
	var center := player_ref.global_position
	var front := (enemy.global_position - center).slide(Vector3.UP)
	var best := INF
	for other in registered_enemies:
		if other == enemy or not is_instance_valid(other) or other in current_attackers or not _is_waiting(other):
			continue
		var side := (other.global_position - center).slide(Vector3.UP)
		var gap: float = side.length() - other.attack_component.attack_range
		if gap > PAIR_REACH or gap > best or rad_to_deg(front.angle_to(side)) < PAIR_ANGLE or not is_in_player_view(other):
			continue
		best = gap
		_partner = other
	if best == INF:
		return
	_partner_hit_at = _seconds() + hit_in + randf_range(PAIR_DELAY.x, PAIR_DELAY.y)
	_partner_until = _seconds() + PAIR_TIMEOUT
	current_attackers.append(_partner)
	_last_turns[_partner.get_instance_id()] = Time.get_ticks_msec()

## Этого врага позвали бить вторым: право на удар у него уже есть
func is_partner(enemy: Enemy) -> bool:
	return enemy == _partner

## Через сколько секунд должен попасть второй удар
func get_partner_hit_in() -> float:
	return _partner_hit_at - _seconds()

func _update_partner() -> void:
	if not is_instance_valid(_partner):
		_partner = null
	elif _seconds() > _partner_until or _partner.state_machine.current_state.name not in [&"CombatStance", &"Attack"]:
		return_attack_token(_partner)

## Отойти после укуса можно, если рядом остаётся кому давить
func may_withdraw(enemy: Enemy) -> bool:
	if is_instance_valid(_leader) and enemy != _leader and randf() < 0.5:
		return false
	var away := 0
	for other in registered_enemies:
		if other != enemy and is_instance_valid(other) and other.state_machine.current_state.name == &"Evade":
			away += 1
	return away <= _fighting / 3

## Вожак рядом: враги реже ждут
func _update_leader(delta: float) -> void:
	if _leader and (not is_instance_valid(_leader) or _leader.is_dead()):
		_leader = null
		_breather_until = _seconds() + LEADER_LOST_PAUSE
	if PlayerData.echo_rank < LEADER_RANK:
		return
	_rally_in -= delta
	if _rally_in > 0.0:
		return
	_rally_in = 0.5
	if not _leader:
		for enemy in registered_enemies:
			if is_instance_valid(enemy) and enemy.is_elite and enemy.is_in_combat() and not enemy.is_dead():
				_leader = enemy
				break
	if not _leader or not _leader.is_in_combat():
		return
	_rally_in = RALLY_PERIOD
	_leader.rally()
	for enemy in registered_enemies:
		if enemy != _leader and is_instance_valid(enemy) and enemy.is_in_combat() and _is_led(enemy):
			enemy.alert_indicator.play_aggro()

func _is_led(enemy: Enemy) -> bool:
	return is_instance_valid(_leader) and enemy.global_position.distance_to(_leader.global_position) < LEADER_RADIUS

## Враг в кадре и не за спиной у героя
func is_in_player_view(enemy: Enemy) -> bool:
	if not is_instance_valid(player_ref):
		return true
	var camera := get_viewport().get_camera_3d()
	if camera and not camera.is_position_in_frustum(enemy.global_position + Vector3.UP * 0.6):
		return false
	var to_enemy := (enemy.global_position - player_ref.global_position).slide(Vector3.UP)
	return player_ref.global_basis.z.angle_to(to_enemy) < deg_to_rad(VIEW_ANGLE)

## Множитель пауз между атаками: меньше единицы — враги торопятся
func get_tempo(enemy: Enemy = null) -> float:
	var tempo := lerpf(1.0, PRESSED_TEMPO, pressure)
	if _seconds() - _rolled_at < ROLL_CATCH_TIME:
		tempo = PRESSED_TEMPO
	if enemy and _is_led(enemy):
		tempo *= LEADER_TEMPO
	return tempo * GameSettings.enemy_pause_factor()

## Один враг давит спереди, остальные заходят с боков. Роль со временем переходит
func is_presser(enemy: Enemy) -> bool:
	return enemy == _presser

func _update_presser(delta: float) -> void:
	_presser_time -= delta
	var fits := is_instance_valid(_presser) and _is_waiting(_presser)
	if fits and _presser_time > 0.0:
		return
	var previous := _presser
	var best := INF
	_presser = null
	for enemy in registered_enemies:
		if not is_instance_valid(enemy) or not _is_waiting(enemy):
			continue
		var score := enemy.global_position.distance_to(player_ref.global_position) - enemy.attack_component.press_weight
		if enemy == previous:
			score += 3.0 # Дать место другому
		if score < best:
			best = score
			_presser = enemy
	if _presser:
		_presser_time = PRESS_TIME * randf_range(0.75, 1.25)

func _is_waiting(enemy: Enemy) -> bool:
	return enemy.state_machine.current_state.name == &"CombatStance"

func _angle_from_presser(place: Vector3) -> float:
	var center := player_ref.global_position
	return rad_to_deg((_presser.global_position - center).slide(Vector3.UP).angle_to((place - center).slide(Vector3.UP)))

## Пугает по одному: иначе ложный выпад не отличить от толкотни
func request_bluff(enemy: Enemy, duration: float) -> bool:
	if _seconds() < _bluff_until and _bluffer != enemy or current_attackers.size() >= MAX_ATTACKERS:
		return false
	_bluffer = enemy
	_bluff_until = _seconds() + duration
	return true

func _update_pressure(delta: float) -> void:
	if player_ref.is_rolling:
		_rolled_at = _seconds()
	var idle: bool = not player_ref.combat_component.is_attacking and not player_ref.is_rolling \
			and Vector2(player_ref.velocity.x, player_ref.velocity.z).length() < 1.0
	pressure = move_toward(pressure, 1.0 if idle else 0.0, delta / (PRESSURE_TIME if idle else PRESSURE_RELIEF))

func _on_player_health_changed(current: float, _max_health: float) -> void:
	if current < _last_health:
		_breather_until = _seconds() + BREATHER * GameSettings.enemy_pause_factor()
		pressure = 0.0
	_last_health = current

func _is_next_in_line(enemy: Enemy, time_now: int) -> bool:
	var own_turn: int = _last_turns.get(enemy.get_instance_id(), 0)
	for id in _attack_requests:
		if time_now - _attack_requests[id] <= ATTACK_REQUEST_FRESH_MSEC and _last_turns.get(id, 0) < own_turn:
			return false
	return true

func return_attack_token(enemy: Enemy) -> void:
	if enemy == _partner:
		_partner = null
	if enemy in current_attackers:
		current_attackers.erase(enemy)
		next_attack_time_msec = Time.get_ticks_msec() + int(_handoff_delay() * 1000.0)

## Враг видит игрока или узнал о нём от товарищей
func report_player(player: Player) -> void:
	_last_sight_time = _seconds()
	_remember_player(player)

## Враги давно не видели игрока: место в памяти устарело
func is_player_trail_cold() -> bool:
	return _seconds() - _last_seen_time > 3.0

func is_player_in_sight() -> bool:
	return _seconds() - _last_sight_time <= SEEN_MEMORY

## Враг пришёл на место, а там никого
func on_last_seen_checked() -> void:
	_ghost_ready = false
	_ghost.vanish()

func _remember_player(player: Player) -> void:
	_last_seen_time = _seconds()
	_ghost_ready = true
	last_seen_position = NavigationServer3D.map_get_closest_point(player.get_world_3d().navigation_map, player.global_position)
	last_seen_direction = Vector3(player.velocity.x, 0.0, player.velocity.z)

func _update_last_seen() -> void:
	if not is_instance_valid(player_ref) or not player_ref.is_inside_tree() or player_ref.health_component.current_health <= 0.0:
		on_last_seen_checked()
		return
	if is_player_in_sight():
		_ghost.vanish()
		_remember_player(player_ref)
		return
	var hunted := registered_enemies.any(func(enemy): return is_instance_valid(enemy) and not enemy.is_dead() and enemy.is_hunting())
	if not hunted:
		_ghost.vanish()
	elif _ghost_ready and not _ghost.is_shown:
		_ghost.capture(player_ref, _ground_below(last_seen_position))
		_ghost.appear()

# Навмеш приподнят над землёй, а силуэт должен стоять на ней
func _ground_below(place: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(place + Vector3.UP * 0.5, place + Vector3.DOWN * 2.0, GROUND_MASK)
	var hit := player_ref.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if hit else place

func _seconds() -> float:
	return Time.get_ticks_msec() / 1000.0

func _physics_process(delta: float) -> void:
	_animate_enemies(delta)
	_update_last_seen()
	if is_instance_valid(player_ref) and player_ref.is_inside_tree():
		_update_pressure(delta)
		_update_presser(delta)
		_update_partner()
		_update_leader(delta)
	ring_angle = wrapf(ring_angle + RING_ROTATION_SPEED * delta, 0.0, TAU)
	for i in occupied_slots:
		if occupied_slots[i] != null and not is_instance_valid(occupied_slots[i]):
			occupied_slots[i] = null
	for i in range(current_attackers.size() - 1, -1, -1):
		if not is_instance_valid(current_attackers[i]):
			current_attackers.remove_at(i)
	_slot_refresh_timer -= delta
	if _slot_refresh_timer <= 0.0:
		_slot_refresh_timer = SLOT_REFRESH_TIME
		_refresh_slots()


## Идёт драка, боссы тоже считаются: подсказкам не время
func is_fight_on() -> bool:
	for enemy in get_tree().get_nodes_in_group(GameConstants.GROUP_ENEMIES):
		if enemy.has_method(&"is_in_combat") and enemy.is_in_combat() and not (enemy.has_method(&"is_dead") and enemy.is_dead()):
			return true
	return false
