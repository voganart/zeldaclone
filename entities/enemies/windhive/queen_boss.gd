extends CharacterBody3D

## Королева жужулайцев, босс уровня 3. Числа каждой фазы — queen_phases/phase_1..3.tres.
## 1 — ходит, бьёт лапами, зовёт жужулайцев. 2 — ещё взлетает и падает в красный круг, потом сидит в полу.
## 3 — только в воздухе: облетает три шишки и всё время стреляет. Ранит её лишь шишка и удары, пока лежит оглушённая.
## Арене нужны Zone1..3/ConeTrap (cone_trap.gd). Убить нельзя: в конце маска слетает, и она остаётся жива.

signal fight_started
signal phase_changed(phase: int)
signal cone_struck(count: int) ## Шишка попала; 1, 2, 3
signal died ## Бой выигран: гаснет полоса здоровья
signal defeated ## Ролик победы кончился, Королева спокойна, управление у игрока

enum Mode { ASLEEP, WALK, SWIPE, CALL, SPIT, RISE, AIM, DIVE, STUCK, FLY, HOVER, STRUCK, FALL, STUNNED, GET_UP, FINALE, CALM }
enum Guard { UP, CRACKED, DOWN } ## Для полосы здоровья: в воздухе не ранить / висит под шишкой / можно бить

@export var arena: Node3D ## WindArena. Пусто — ищет на уровне узел с таким именем
@export var auto_wake := true ## Сама просыпается, когда герой рядом; иначе ждёт start_fight()
@export var wake_radius := 10.0
@export var phases: Array[Resource] ## queen_phase.gd
@export_range(1, 3) var start_phase := 1 ## Для проверки: начать сразу с этой фазы
@export var damage := 1.0 ## Любой её удар
@export var hit_cooldown := 1.5 ## Лапа, прыжок и пыльца не снимают здоровье дважды подряд
@export var health_per_echo := 0.5 ## На столько больше здоровья за каждую ступень Эха
@export var walk_radius := 10.0 ## Дальше от центра арены не ходит и не прыгает
@export var leap_height := 2.4 ## На сколько взлетает перед прыжком, м
@export var spit_delay := 2.5 ## Герой столько отсиживается наверху в фазах 1–2 — плюёт в него пыльцой
@export var minion_scene: PackedScene

const POLLEN := preload("res://entities/enemies/windhive/queen_pollen.tscn")
const FINALE := preload("res://entities/enemies/windhive/queen_boss_finale.tscn")
const POLLEN_POOL := 4
const FLOOR_MASK := 72
const ENEMY_LAYER := 4
const SCRIPTED_DAMAGE := 90.0 # Такой урон бывает только от кнопок отладки
const SHELLS: Array[String] = ["L1", "R1", "L2", "R2", "L3", "R3"] # В этом порядке трескаются и отлетают

# Секунды в анимациях
const SWIPE_HIT := 0.8
const SWIPE_LINK := 1.2 # Отсюда начинается следующий удар серии
const SWIPE_END := 1.6
const SWIPE_HALF_ANGLE := 1.15
const DIVE_HIT := 0.43
const DIVE_END := 0.8
const SHOOT_HIT := 0.8
const SHOOT_END := 1.4
const CALL_TIME := 2.4
const CALL_MOMENT := 0.9
const TAKEOFF_TIME := 1.45
const TAKEOFF_SPEED := 1.4
const FALL_HIT := 0.3
const FALL_END := 1.1
const GET_UP_TIME := 1.75
const FLY_LIFT := 1.25 # На столько тело поднято внутри полётных анимаций
const WALK_ANIM_SPEED := 1.26

const CONE_STOP := 5.4 # Высота панциря, на которой останавливается попавшая шишка
const CONE_LATE := 0.25 # Сбили, когда до шишки осталось лететь столько, — тоже попал
const CONE_REST := 0.6 # Промах: полежит на полу и уедет вверх
const HERO_IS_HIGH := 3.0
const AIM_FLY_SPEED := 11.0 # Подлёт к кругу издалека, м/с
const LEAD_MAX_SPEED := 5.0 # Рывок в упреждение не считается: это уже уворот
const LEAD_EASE := 6.0
const LAST_CONE_LAP := 1.5 # Полный круг к последней шишке дольше обычного перелёта

const SND_CALL: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/queen/taunt_01.wav"), preload("res://assets/audio/sfx/monsters/queen/taunt_02.wav"), preload("res://assets/audio/sfx/monsters/queen/taunt_03.wav")]
const SND_WINDUP: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/queen/windup_01.wav"), preload("res://assets/audio/sfx/monsters/queen/windup_02.wav"), preload("res://assets/audio/sfx/monsters/queen/windup_03.wav")]
const SND_SWING: Array[AudioStream] = [preload("res://assets/audio/sfx/combat/punch_whoosh_heavy_01.wav"), preload("res://assets/audio/sfx/combat/punch_whoosh_heavy_02.wav")]
const SND_HURT: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/queen/hurt_01.wav"), preload("res://assets/audio/sfx/monsters/queen/hurt_02.wav"), preload("res://assets/audio/sfx/monsters/queen/hurt_03.wav")]
const SND_BYE: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/queen/death_01.wav"), preload("res://assets/audio/sfx/monsters/queen/death_02.wav")]
const SND_HIT: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/zhuzhulaec/hit_01.wav"), preload("res://assets/audio/sfx/monsters/zhuzhulaec/hit_02.wav"), preload("res://assets/audio/sfx/monsters/zhuzhulaec/hit_03.wav")]
const SND_SLAM: Array[AudioStream] = [preload("res://assets/audio/sfx/combat/slam_impact_02.wav"), preload("res://assets/audio/sfx/combat/slam_impact_03.wav")]
const SND_SHELL: Array[AudioStream] = [preload("res://assets/audio/sfx/crate/crate_break_01.wav"), preload("res://assets/audio/sfx/crate/crate_break_02.wav"), preload("res://assets/audio/sfx/crate/crate_break_03.wav")]
const SND_AIR: Array[AudioStream] = [preload("res://assets/audio/sfx/movement/dash_01.wav"), preload("res://assets/audio/sfx/movement/dash_02.wav")]
const SND_SPIT: Array[AudioStream] = [preload("res://assets/audio/sfx/movement/dash_03.wav")]

var bestiary_id := &"queen_boss" ## Страница в дневнике
var state := Mode.ASLEEP
var phase := 1
var tuning: Resource: ## Числа текущей фазы
	get: return phases[phase - 1]
var guard := Guard.DOWN
var fighting := false
var cones_hit := 0
var zone := -1 ## Под какой шишкой висит или к какой летит, с нуля
var footprint_kind := -1
var footprint_scale := 1.0

var _time := 0.0 # Сколько длится состояние
var _player: Player
var _center := Vector3.ZERO
var _floor := 0.0
var _traps: Array[Node3D] = []
var _spent: Array[bool] = []
var _pollen: Array[Node3D] = []
var _shot: Node3D # Метка лежит, ком ещё не вылетел
var _shot_time := 0.0
var _shot_timer := 0.0
var _minions: Array[Node] = []
var _hit_lock := 0.0
var _pause := 0.0
var _call_timer := 0.0
var _leap_timer := 0.0
var _high_time := 0.0
var _swipes := 0
var _acted := false # Удар, зов или падение этого состояния уже случились
var _from := Vector3.ZERO
var _target := Vector3.ZERO
var _fly_progress := 0.0
var _fly_duration := 1.0
var _leap_ahead := Vector3.ZERO
var _step := 0 # Шаг финала
var _shell_state: Array[int] = [0, 0, 0, 0, 0, 0] # 0 целая, 1 треснула, 2 отлетела
var _music := false
var _camera_busy := false

@onready var health_component: Node = $Components/HealthComponent
@onready var _anim: AnimationPlayer = $Model/AnimationPlayer
@onready var _skeleton: Skeleton3D = $Model/Queen/Skeleton3D
@onready var _muzzle: Marker3D = $Model/Queen/Skeleton3D/MuzzleBone/Muzzle
@onready var _marker: MeshInstance3D = $Marker


func _ready() -> void:
	_marker.top_level = true
	_marker.visible = false
	phase = maxi(start_phase, DebugTools.boss_phase)
	health_component.max_health = _health_after(0) * GameSettings.enemy_health_factor() * (1.0 + PlayerData.echo_rank * health_per_echo)
	health_component.current_health = health_component.max_health * health_share_after(phase - 1)
	for i in POLLEN_POOL:
		var pollen := POLLEN.instantiate()
		add_child(pollen)
		pollen.burst.connect(_on_pollen_burst)
		_pollen.append(pollen)
	GameEvents.player_died.connect(stop_fight)
	_anim.play("idle")
	if phase > 1: # Сразу с поздней фазы: панцирь уже побит
		for i in SHELLS.size():
			_shell_state[i] = 1 if phase == 2 or i > 1 else 2
			_shell(i, false).visible = false
			_shell(i, true).visible = _shell_state[i] == 1
	_find_arena.call_deferred()
	_prewarm()


# Шейдеры меток и пыльцы собираются заранее, крошечными перед камерой: иначе первая метка опоздает
func _prewarm() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var camera := get_viewport().get_camera_3d()
	if not camera or fighting:
		return
	var spot := camera.global_position - camera.global_basis.z * 4.0
	_marker.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.01), spot)
	_marker.visible = true
	_pollen[0].prewarm(spot)
	for i in 10:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if not fighting:
		_marker.visible = false
	if not _pollen[0].busy:
		_pollen[0].clear()


func _find_arena() -> void:
	if not arena:
		arena = get_tree().current_scene.find_child("WindArena", true, false) as Node3D
	_center = arena.global_position if arena else global_position
	_floor = _center.y
	if not arena:
		push_warning("Королева: нет арены с шишками, третьей фазы не будет")
		return
	for i in 3:
		var trap: Node3D = arena.get_node("Zone%d/ConeTrap" % (i + 1))
		_traps.append(trap)
		_spent.append(false)
		trap.hit_latch.connect(_on_latch_hit.bind(i))
		trap.landed.connect(_on_cone_landed.bind(i))


func _exit_tree() -> void:
	_set_music(false)


# ----------------------------------------------------------------------------
# Бой
# ----------------------------------------------------------------------------
func start_fight() -> void:
	if fighting or is_dead():
		return
	fighting = true
	_set_music(true)
	fight_started.emit()
	_begin_phase()


## Герой погиб: всё убрать и замереть. Заново бой начинается с перезагрузкой уровня, как у Стража
func stop_fight() -> void:
	if not fighting:
		return
	fighting = false
	_set_music(false)
	_clear_arena()
	for trap in _traps:
		trap.swing(false)
		trap.reset()
	for minion in _alive_minions():
		minion.leave()
	_go(Mode.ASLEEP, "fly_idle" if _in_air() else "idle")


func is_dead() -> bool:
	return state >= Mode.FINALE


func is_in_combat() -> bool:
	return fighting


func hear_alert(_target_node: Node3D) -> void:
	start_fight()


func _begin_phase() -> void:
	_pause = 0.6
	_leap_timer = 2.5
	_call_timer = 0.0
	var extra := _alive_minions().slice(tuning.minions_max)
	for minion in extra: # В третьей фазе жужулайцев мало: лишние улетают
		minion.leave()
	if phase < 3:
		_go(Mode.CALL, "call", 0.3)
	else:
		_go(Mode.RISE, "takeoff", 0.3, TAKEOFF_SPEED)
		_set_airborne(true)
	phase_changed.emit(phase)


func _health_after(passed: int) -> float:
	var sum := 0.0
	for i in range(passed, phases.size()):
		sum += phases[i].health
	return sum


## Доля здоровья, которая остаётся, когда пройдено столько фаз
func health_share_after(passed: int) -> float:
	return _health_after(passed) / _health_after(0)


# Ниже этого здоровье сейчас не опустить: в третьей фазе каждая треть открывается своей шишкой
func _lowest_health() -> float:
	var share := health_share_after(phase)
	if phase == 3:
		share = health_share_after(2) * (3 - cones_hit) / 3.0
	return health_component.max_health * share


func take_damage(amount: float, _knockback: Vector3, is_heavy: bool = false) -> void:
	if is_dead():
		return
	if amount >= SCRIPTED_DAMAGE:
		_win()
		return
	if not fighting:
		start_fight()
	if _in_air():
		return
	$HitFlash.flash()
	_sound(SND_HIT, 0.0 if is_heavy else -3.0)
	var lowest := _lowest_health()
	health_component.take_damage(minf(amount, health_component.current_health - lowest))
	if phase == 3:
		return
	_update_shell()
	if health_component.current_health <= lowest + 0.01:
		phase += 1
		_marker.visible = false
		_sound(SND_HURT, 2.0)
		_begin_phase()


func receive_push(_push: Vector3) -> void:
	pass


func _claim_hit() -> bool:
	if _hit_lock > 0.0:
		return false
	_hit_lock = hit_cooldown
	return true


func _hurt_player(from: Vector3, push: float) -> void:
	if not _claim_hit():
		return
	var away := _flat(_player.global_position - from).normalized()
	_player.take_damage(damage, away * push + Vector3.UP * 4.0, true)


func _set_music(on: bool) -> void:
	if _music != on:
		_music = on
		MusicBrain.set_combat_state(on)


func _in_air() -> bool:
	return collision_layer == 0


## В воздухе её не достать: ни ударом, ни прыжком на голову
func _set_airborne(on: bool) -> void:
	collision_layer = 0 if on else ENEMY_LAYER
	if phase == 3:
		guard = Guard.UP if on else Guard.DOWN


# ----------------------------------------------------------------------------
# Состояния
# ----------------------------------------------------------------------------
func _go(next: Mode, animation: StringName, blend := 0.2, speed := 1.0) -> void:
	state = next
	_time = 0.0
	_acted = false
	velocity = Vector3.ZERO
	_play(animation, blend, speed)


func _play(animation: StringName, blend := 0.2, speed := 1.0) -> void:
	if _anim.current_animation == animation and not _anim.get_animation(animation).loop_mode:
		_anim.stop(true) # Тот же удар с начала
	_anim.play(animation, blend, speed)


func _physics_process(delta: float) -> void:
	_player = get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	_time += delta
	_hit_lock -= delta
	if state == Mode.FINALE:
		_update_finale(delta)
		return
	if state == Mode.CALM:
		return
	if not _player:
		return
	if state == Mode.ASLEEP:
		if auto_wake and _player.health_component.current_health > 0.0 \
				and _flat(global_position - _player.global_position).length() < wake_radius \
				and absf(_player.global_position.y - global_position.y) < HERO_IS_HIGH:
			start_fight()
		return
	_pause -= delta
	_call_timer -= delta
	_leap_timer -= delta
	match state:
		Mode.WALK: _update_walk(delta)
		Mode.SWIPE: _update_swipe(delta)
		Mode.CALL: _update_call(delta)
		Mode.SPIT: _update_spit(delta)
		Mode.RISE: _update_rise(delta)
		Mode.AIM: _update_aim(delta)
		Mode.DIVE: _update_dive()
		Mode.STUCK:
			if _time >= tuning.stuck_time:
				_go(Mode.GET_UP, "get_up", 0.3, 1.2)
		Mode.FLY: _update_fly(delta)
		Mode.HOVER: _update_hover(delta)
		Mode.FALL: _update_fall()
		Mode.STUNNED:
			if _time >= tuning.stun_time:
				_go(Mode.GET_UP, "get_up", 0.3)
		Mode.GET_UP: _update_get_up()
	if state < Mode.RISE:
		_stay_on_floor(delta)


func _stay_on_floor(delta: float) -> void:
	velocity.y = velocity.y - 20.0 * delta if not is_on_floor() else -0.5
	move_and_slide()
	var offset := _flat(global_position - _center)
	if offset.length() > walk_radius:
		var edge := _center + offset.limit_length(walk_radius)
		global_position = Vector3(edge.x, global_position.y, edge.z)


# --- Земля ---
func _update_walk(delta: float) -> void:
	var to_player := _flat(_player.global_position - global_position)
	var distance := to_player.length()
	var angle := _turn_to(to_player, delta, tuning.turn_speed)
	_high_time = _high_time + delta if _player.global_position.y > _floor + HERO_IS_HIGH else 0.0
	if _high_time > spit_delay:
		_high_time = 0.0
		_go(Mode.SPIT, "call")
		return
	if _pause <= 0.0:
		if tuning.leap and _leap_timer <= 0.0:
			_go(Mode.RISE, "takeoff", 0.2, TAKEOFF_SPEED)
			_set_airborne(true)
			_sound(SND_AIR)
			return
		if _wants_minions():
			_go(Mode.CALL, "call")
			return
		if distance < tuning.swipe_reach - 0.5 and absf(angle) < 0.6 and _high_time <= 0.0:
			_swipes = tuning.swipe_count
			_begin_swipe()
			return
	var speed: float = tuning.walk_speed if distance > 3.0 else 0.0
	var wanted := global_basis.z * speed * clampf(1.4 - absf(angle), 0.0, 1.0)
	velocity.x = move_toward(velocity.x, wanted.x, delta * 6.0)
	velocity.z = move_toward(velocity.z, wanted.z, delta * 6.0)
	var pace := _flat(velocity).length() / WALK_ANIM_SPEED
	if pace > 0.25 or absf(angle) > 0.35:
		_anim.play("walk", 0.25, maxf(pace, 0.8))
	else:
		_anim.play("idle", 0.3)


func _begin_swipe() -> void:
	_go(Mode.SWIPE, "swipe", 0.15, tuning.swipe_speed)
	_swipes -= 1
	_sound(SND_WINDUP)


func _update_swipe(delta: float) -> void:
	var t: float = _time * tuning.swipe_speed
	var left: float = (SWIPE_HIT - t) / tuning.swipe_speed
	if left > tuning.swipe_lock:
		_turn_to(_flat(_player.global_position - global_position), delta, tuning.turn_speed * 1.6)
	elif left > 0.0:
		_show_marker(global_position, tuning.swipe_reach, 1.0 - left / tuning.swipe_lock, SWIPE_HALF_ANGLE, false)
	elif not _acted:
		_acted = true
		_marker.visible = false
		_sound(SND_SWING)
	# Лапа идёт поперёк метки 0,12 с: успел выбежать или откувыркнуться — не задела
	if _acted and t < SWIPE_HIT + 0.12:
		var to_player := _player.global_position - global_position
		if _flat(to_player).length() < tuning.swipe_reach + 0.2 and to_player.y < 2.2 \
				and absf(global_basis.z.signed_angle_to(_flat(to_player), Vector3.UP)) < SWIPE_HALF_ANGLE:
			_hurt_player(global_position, 8.0)
	if _swipes > 0 and t >= SWIPE_LINK:
		_begin_swipe()
	elif t >= SWIPE_END:
		_rest()


func _rest() -> void:
	_pause = tuning.pause * GameSettings.enemy_pause_factor()
	_go(Mode.WALK, "idle", 0.25)


func _update_call(delta: float) -> void:
	_turn_to(_flat(_player.global_position - global_position), delta, 60.0)
	if not _acted and _time >= CALL_MOMENT:
		_acted = true
		_sound(SND_CALL, 3.0)
		GameEvents.camera_shake_requested.emit(0.3, 0.4)
		if _wants_minions():
			_call_minions()
	if _time >= CALL_TIME:
		_rest()


# Герой отсиживается на верхней площадке: пыльца достанет и там
func _update_spit(delta: float) -> void:
	_turn_to(_flat(_player.global_position - global_position), delta, 120.0)
	if not _acted and _time >= 0.2:
		_acted = true
		_mark_shot()
	_advance_shot(delta)
	if _time >= CALL_TIME:
		_rest()


# --- Прыжок ---
func _update_rise(delta: float) -> void:
	var top := _floor + (leap_height if phase < 3 else _hover_height())
	var time := _time * TAKEOFF_SPEED
	var t := smoothstep(0.25, 1.0, time / TAKEOFF_TIME)
	global_position.y = lerpf(_floor, top, t)
	_turn_to(_flat(_player.global_position - global_position), delta, 90.0)
	if time < TAKEOFF_TIME:
		return
	if phase == 3:
		_shot_timer = 0.4
		_fly_to_next()
	else:
		_go(Mode.AIM, "dive_aim", 0.25)
		_leap_ahead = Vector3.ZERO
		_target = _leap_point()


func _update_aim(delta: float) -> void:
	var lock_at: float = tuning.leap_follow
	if _time < lock_at: # Круг ползёт впереди бегущего, потом замирает до удара
		_leap_ahead = _leap_ahead.lerp(_player_run() * tuning.leap_lead, 1.0 - exp(-LEAD_EASE * delta))
		_target = _leap_point()
	var progress: float = clampf((_time - lock_at) / tuning.leap_mark, 0.0, 1.0)
	_show_marker(_target, tuning.leap_radius, progress, 4.0, true)
	var offset := _flat(_target - global_position)
	_turn_to(offset, delta, 220.0)
	if offset.length() > 5.5: # Издалека подлетает ближе, чтобы прыжок читался
		global_position += offset.normalized() * minf(AIM_FLY_SPEED * delta, offset.length() - 5.5)
	if _time >= lock_at + tuning.leap_mark - DIVE_HIT:
		_from = global_position
		_go(Mode.DIVE, "dive", 0.08)
		_sound(SND_AIR, 3.0)


func _update_dive() -> void:
	var t := minf(_time / DIVE_HIT, 1.0)
	if not _acted:
		var place := _from.lerp(_target, t)
		place.y = lerpf(_from.y, _floor, t * t)
		global_position = place
		_show_marker(_target, tuning.leap_radius, 1.0 - (1.0 - t) * DIVE_HIT / tuning.leap_mark, 4.0, true)
	if not _acted and t >= 1.0:
		_acted = true
		_marker.visible = false
		_land_heavy(tuning.leap_radius)
		_set_airborne(false)
		var gap := _player.global_position - _target
		if _flat(gap).length() < tuning.leap_radius and gap.y < 1.6:
			_hurt_player(_target, 10.0)
	if _time >= DIVE_END:
		_leap_timer = tuning.leap_every
		_go(Mode.STUCK, "stuck", 0.15)


# Не за бортом гнезда и не на троне
func _leap_point() -> Vector3:
	var offset := _flat(_player.global_position + _leap_ahead - _center).limit_length(walk_radius)
	var point := _center + offset
	var throne: Node3D = arena.get_node_or_null("Throne") if arena else null
	if throne:
		var away := _flat(point - throne.global_position)
		if away.length() < 3.6:
			point = throne.global_position + (away.normalized() if away.length() > 0.1 else _flat(_center - throne.global_position).normalized()) * 3.6
	point.y = _floor
	return point


func _land_heavy(radius: float) -> void:
	_sound(SND_SLAM, 4.0)
	GameEvents.camera_shake_requested.emit(0.8, 0.35)
	var effect := VfxPool.spawn_effect(2, Vector3(global_position.x, _floor, global_position.z))
	if effect:
		effect.radius = radius
		effect.tier = 1


func _update_get_up() -> void:
	var speed := 1.0 if phase == 3 else 1.2
	if _time * speed < GET_UP_TIME:
		return
	if phase < 3:
		_rest()
		return
	_go(Mode.RISE, "takeoff", 0.2, TAKEOFF_SPEED)
	_set_airborne(true)
	_sound(SND_AIR)


# --- Три шишки ---
func _hover_height() -> float:
	return _traps[0].hover_point.position.y - FLY_LIFT if not _traps.is_empty() else 1.0


func _hover_place(index: int) -> Vector3:
	return _traps[index].hover_point.global_position + Vector3.DOWN * FLY_LIFT


func _fly_to_next() -> void:
	if _traps.is_empty():
		_win()
		return
	for i in 3:
		zone = (zone + 1) % 3
		if not _spent[zone]:
			break
	guard = Guard.UP
	_from = global_position
	_fly_progress = 0.0
	_fly_duration = tuning.fly_time * (LAST_CONE_LAP if _same_place(zone) else 1.0)
	_traps[zone].swing(true)
	_go(Mode.FLY, "fly_idle", 0.3)
	_sound(SND_AIR)


func _same_place(index: int) -> bool:
	return _flat(_from - _hover_place(index)).length() < 1.0


# Летит по дуге вокруг арены. Осталась одна шишка — делает круг и возвращается к ней же
func _update_fly(delta: float) -> void:
	_shoot(delta)
	_face_player(delta)
	var left: float = (1.0 - _fly_progress) * _fly_duration
	if _traps[zone].is_dropped and left < 0.8: # Шишку сбили зря: ждёт рядом, пока её подтянет
		return
	_fly_progress = minf(_fly_progress + delta / _fly_duration, 1.0)
	var to := _hover_place(zone)
	var a := _flat(_from - _center)
	var b := _flat(to - _center)
	var same := _same_place(zone)
	var s := smoothstep(0.0, 1.0, _fly_progress)
	var turn := TAU if same else a.signed_angle_to(b, Vector3.UP)
	var radius := lerpf(a.length(), b.length(), s) * (1.0 - (0.5 * sin(PI * s) if same else 0.0))
	var place := _center + a.normalized().rotated(Vector3.UP, turn * s) * radius
	place.y = lerpf(_from.y, to.y, s) + sin(PI * s) * 0.8
	global_position = place
	if _fly_progress >= 1.0:
		state = Mode.HOVER
		_time = 0.0
		guard = Guard.CRACKED


func _update_hover(delta: float) -> void:
	_shoot(delta)
	_face_player(delta)
	global_position = _hover_place(zone) + Vector3.UP * 0.12 * sin(_time * 3.0)
	if _time >= tuning.window_time:
		_traps[zone].swing(false)
		_fly_to_next()


func _on_latch_hit(index: int) -> void:
	var trap := _traps[index]
	var under: bool = index == zone and (state == Mode.HOVER \
			or state == Mode.FLY and (1.0 - _fly_progress) * _fly_duration < CONE_LATE)
	if not under:
		trap.drop(0.0)
		return
	_spent[index] = true
	_cancel_shot()
	guard = Guard.UP
	global_position = _hover_place(zone)
	_go(Mode.STRUCK, "fly_idle", 0.1)
	trap.swing(false)
	trap.drop(CONE_STOP)


func _on_cone_landed(index: int) -> void:
	if index != zone or state != Mode.STRUCK:
		await get_tree().create_timer(CONE_REST).timeout
		if is_inside_tree() and not _spent[index]:
			_traps[index].reset()
		return
	cones_hit += 1
	_play("cone_hit", 0.05)
	_sound(SND_HURT, 4.0)
	GameManager.hit_stop_smooth(0.15, 0.12, 0.0, 0.2)
	if cones_hit < 3:
		_shed(1 + cones_hit) # Шишка срывает пластину
	await get_tree().create_timer(0.35).timeout
	if not is_inside_tree() or state != Mode.STRUCK:
		return
	_from = global_position
	_go(Mode.FALL, "fall", 0.1)


func _update_fall() -> void:
	var t := minf(_time / FALL_HIT, 1.0)
	if not _acted:
		global_position.y = lerpf(_from.y, _floor, t * t)
	if not _acted and t >= 1.0:
		_acted = true
		_land_heavy(2.4)
		var third: float = health_component.max_health * health_share_after(2) / 3.0
		var before: float = third * (4 - cones_hit)
		health_component.current_health = minf(health_component.current_health, before - third * tuning.cone_share)
		cone_struck.emit(cones_hit)
		if cones_hit >= 3:
			_win()
			return
		_set_airborne(false)
	if _time >= FALL_END:
		_go(Mode.STUNNED, "stun", 0.2)


# ----------------------------------------------------------------------------
# Пыльца
# ----------------------------------------------------------------------------
func _shoot(delta: float) -> void:
	_shot_timer -= delta
	if _shot_timer <= 0.0 and not _shot:
		_shot_timer = maxf(tuning.shot_every, SHOOT_END + 0.1)
		_mark_shot()
		_play("fly_shoot", 0.12)
		_anim.queue("fly_idle")
	_advance_shot(delta)
	if _wants_minions():
		_call_minions()


## Метка ложится на пол туда, куда герой добежит, и больше не двигается: сверни — и ком упадёт мимо
func _mark_shot() -> void:
	var hit := _floor_under(_player.global_position)
	if hit.is_empty():
		return
	var ahead: Vector3 = _player_run() * (SHOOT_HIT + tuning.shot_flight) * tuning.shot_lead
	for share: float in [1.0, 0.5]: # Впереди обрыв или другая высота — метка ближе к герою
		var there := _floor_under(_player.global_position + ahead * share)
		if not there.is_empty() and absf(there.position.y - hit.position.y) < 1.0:
			hit = there
			break
	for pollen in _pollen:
		if not pollen.busy:
			_shot = pollen
			break
	if _shot:
		_shot_time = 0.0
		_shot.mark(hit.position, tuning.shot_radius, SHOOT_HIT, tuning.shot_flight)


func _floor_under(place: Vector3) -> Dictionary:
	var from := place + Vector3.UP * 0.5
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 30.0, FLOOR_MASK)
	return get_world_3d().direct_space_state.intersect_ray(ray)


func _player_run() -> Vector3:
	return _flat(_player.velocity).limit_length(LEAD_MAX_SPEED)


func _advance_shot(delta: float) -> void:
	if not _shot:
		return
	_shot_time += delta
	if _shot_time >= SHOOT_HIT:
		_shot.launch(_muzzle.global_position)
		_sound(SND_SPIT, 2.0)
		_shot = null


func _on_pollen_burst(center: Vector3, radius: float) -> void:
	AudioManager.play_sfx_3d(SND_SHELL[2], center, true, -10.0)
	if not fighting or not is_instance_valid(_player):
		return
	var gap := _player.global_position - center
	if _flat(gap).length() < radius and absf(gap.y) < 1.5:
		_hurt_player(center, 5.0)


func _cancel_shot() -> void:
	if _shot:
		_shot.clear()
		_shot = null


# ----------------------------------------------------------------------------
# Жужулайцы
# ----------------------------------------------------------------------------
func _alive_minions() -> Array[Node]:
	_minions = _minions.filter(func(minion: Variant) -> bool: return is_instance_valid(minion) and not minion.is_dead())
	return _minions


func _wants_minions() -> bool:
	return minion_scene and _call_timer <= 0.0 and _alive_minions().size() < tuning.minions_max


## Вылетают из-под края гнезда, подальше от героя
func _call_minions() -> void:
	_call_timer = tuning.call_every
	var count := mini(tuning.minions_per_call, tuning.minions_max - _alive_minions().size())
	var away := _flat(_center - _player.global_position)
	var angle := atan2(away.x, away.z)
	for i in count:
		_spawn_minion(_center + Vector3(sin(angle + (i - (count - 1) * 0.5) * 0.9), 0.0, cos(angle + (i - (count - 1) * 0.5) * 0.9)) * 13.5 + Vector3.UP * 2.0)


func _spawn_minion(place: Vector3) -> Node:
	var minion := minion_scene.instantiate()
	minion.floor_y = _floor
	get_parent().add_child(minion)
	minion.global_position = place
	minion.reset_physics_interpolation()
	_minions.append(minion)
	return minion


# ----------------------------------------------------------------------------
# Панцирь
# ----------------------------------------------------------------------------
# Первая фаза — все шесть пластин по одной трескаются, вторая — две отлетают
func _update_shell() -> void:
	var top: float = health_component.max_health * health_share_after(phase - 1)
	var done: float = clampf(inverse_lerp(top, _lowest_health(), health_component.current_health), 0.0, 1.0)
	if phase == 1:
		for i in floori(done * 6.0 + 0.01):
			_crack(i)
	elif phase == 2:
		for i in floori(done * 2.0 + 0.01):
			_shed(i)


func _shell(index: int, cracked: bool) -> MeshInstance3D:
	return _skeleton.get_node("Shell_%s%s" % [SHELLS[index], "_cracked" if cracked else ""])


func _crack(index: int) -> void:
	if _shell_state[index] != 0:
		return
	_shell_state[index] = 1
	_shell(index, false).visible = false
	_shell(index, true).visible = true
	_sound(SND_SHELL, -4.0)


## Пластина отлетает и падает рядом
func _shed(index: int) -> void:
	if _shell_state[index] == 2:
		return
	_shell_state[index] = 2
	var source := _shell(index, true)
	_shell(index, false).visible = false
	source.visible = false
	_sound(SND_SHELL)
	var bone := _skeleton.find_bone("shell_" + SHELLS[index])
	var pose := _skeleton.get_bone_global_pose(bone) * _skeleton.get_bone_global_rest(bone).affine_inverse()
	var middle := source.mesh.get_aabb().get_center()
	var piece := Node3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = source.mesh
	mesh.material_override = source.material_override
	for i in source.get_surface_override_material_count():
		mesh.set_surface_override_material(i, source.get_surface_override_material(i))
	mesh.position = -middle
	piece.add_child(mesh)
	get_parent().add_child(piece)
	piece.global_transform = _skeleton.global_transform * pose * Transform3D(Basis.IDENTITY, middle)
	var out := _flat(piece.global_position - global_position).normalized() * randf_range(2.6, 3.6)
	var from := piece.global_position
	var to := Vector3(from.x + out.x, _floor + 0.25, from.z + out.z)
	var spin := Vector3(randf_range(-1.0, 1.0), 0.3, randf_range(-1.0, 1.0)).normalized()
	var start := piece.global_basis
	var fly := piece.create_tween()
	fly.tween_method(func(t: float) -> void:
		piece.global_position = from.lerp(to, t) + Vector3.UP * 5.0 * t * (1.0 - t)
		piece.global_basis = start.rotated(spin, t * 5.0), 0.0, 1.0, 0.8)
	fly.tween_interval(2.5)
	fly.tween_property(piece, "scale", Vector3.ONE * 0.01, 0.4)
	fly.tween_callback(piece.queue_free)


# ----------------------------------------------------------------------------
# Победа
# ----------------------------------------------------------------------------
func _clear_arena() -> void:
	_marker.visible = false
	_shot = null
	for pollen in _pollen:
		pollen.clear()


func _win() -> void:
	fighting = false
	guard = Guard.DOWN
	health_component.current_health = 0.0
	_clear_arena()
	_set_music(false)
	for trap in _traps:
		trap.swing(false)
	collision_layer = ENEMY_LAYER # Тело остаётся на месте, но врагом больше не считается
	remove_from_group(GameConstants.GROUP_ENEMIES)
	global_position.y = _floor
	died.emit()
	_step = 0
	state = Mode.FINALE
	if _anim.current_animation == "fall":
		_anim.queue("stun")
	else:
		_play("stun", 0.3)
	_time = 0.0
	_gather_children()
	_play_camera()


# Малыши без масок слетаются ей за спину; кого не хватает до троих, прилетает из-за края
func _gather_children() -> void:
	var children := _alive_minions().duplicate()
	while children.size() < 3 and minion_scene:
		var behind := _flat(global_position - _center).normalized().rotated(Vector3.UP, (children.size() - 1) * 0.5)
		children.append(_spawn_minion(global_position + behind * 7.0 + Vector3.UP * 3.0))
	for i in children.size():
		children[i].join(self, Vector3((i - (children.size() - 1) * 0.5) * 2.3, 1.7 if i % 2 else 0.9, -1.6 if i % 2 else -0.8))


const FINALE_STEPS: Array[Dictionary] = [
	{"anim": &"stun", "time": 1.8, "blend": 0.3},
	{"anim": &"shell_break", "time": 1.45, "blend": 0.4},
	{"anim": &"mask_off", "time": 2.5, "blend": 0.15},
	{"anim": &"protect", "time": 2.6, "blend": 0.25},
]


func _update_finale(delta: float) -> void:
	_turn_to(_flat(_center - global_position), delta, 160.0)
	if _time < FINALE_STEPS[_step].time:
		return
	match _step:
		1: _hide_shells()
		2: _drop_mask()
	_step += 1
	_time = 0.0
	if _step >= FINALE_STEPS.size():
		_become_calm()
		return
	_play(FINALE_STEPS[_step].anim, FINALE_STEPS[_step].blend)
	if _step == 1:
		_sound(SND_SHELL, 3.0)
	elif _step == 2:
		_sound(SND_BYE, 2.0)


func _hide_shells() -> void:
	for i in SHELLS.size():
		_shell(i, false).visible = false
		_shell(i, true).visible = false


func _drop_mask() -> void:
	_skeleton.get_node("Mask").visible = false


func _become_calm() -> void:
	_hide_shells()
	_drop_mask()
	state = Mode.CALM
	_play("calm", 0.5)
	if not _camera_busy:
		defeated.emit()


func _play_camera() -> void:
	var level := get_tree().current_scene
	if not _player or not level.get("hud") or not level.get("phantom_camera"):
		return
	_camera_busy = true
	var finale := FINALE.instantiate()
	level.add_child(finale)
	finale.skipped.connect(_become_calm)
	var inward := _flat(_center - global_position)
	inward = inward.normalized() if inward.length() > 0.5 else global_basis.z
	var side := inward.cross(Vector3.UP)
	var hold := 0.0
	for step in FINALE_STEPS:
		hold += step.time
	await finale.play(_player, level, global_position + Vector3.UP * 2.0,
			global_position + inward * 10.5 + side * 3.0 + Vector3.UP * 3.6,
			global_position + inward * 9.0 + side * 1.8 + Vector3.UP * 3.2, hold)
	_camera_busy = false
	finale.queue_free()
	defeated.emit()


# ----------------------------------------------------------------------------
# Общее
# ----------------------------------------------------------------------------
func _show_marker(center: Vector3, radius: float, progress: float, half_angle: float, cross: bool) -> void:
	_marker.visible = true
	_marker.global_transform = Transform3D(
			(Basis.IDENTITY if cross else Basis(Vector3.UP, rotation.y)) * Basis.from_scale(Vector3(radius * 2.0, 1.0, radius * 2.0)),
			Vector3(center.x, _floor + 0.13, center.z))
	_marker.set_instance_shader_parameter("progress", progress)
	_marker.set_instance_shader_parameter("half_angle", half_angle)
	_marker.set_instance_shader_parameter("cross_on", 1.0 if cross else 0.0)


# Поворачивает к направлению, возвращает оставшийся угол
func _turn_to(direction: Vector3, delta: float, degrees: float) -> float:
	if direction.length_squared() < 0.01:
		return 0.0
	var left := angle_difference(rotation.y, atan2(direction.x, direction.z))
	var step := clampf(left, -deg_to_rad(degrees) * delta, deg_to_rad(degrees) * delta)
	rotation.y += step
	return left - step


func _face_player(delta: float) -> void:
	_turn_to(_flat(_player.global_position - global_position), delta, 160.0)


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _sound(list: Array[AudioStream], volume := 0.0) -> void:
	AudioManager.play_sfx_3d(list.pick_random(), global_position + Vector3.UP * 2.0, true, volume)
