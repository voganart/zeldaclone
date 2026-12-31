extends CharacterBody3D

## Расплавленный Титан, босс уровня 4. Числа фаз — titan_phases/phase_1..3.tres, вид — узел View (titan_view.gd).
## 1 — стоит в чаше: кулак, ладонь, плевки. 2 — пол под лавой, кулак топит островки, лезут угольки. 3 — вылез и идёт за героем.
## Горячего не ранить. Вода из бака (titan_tank.gd) остужает: корку колют, под ней ядро. Рычаги, лаву и островки ведёт titan_arena.gd.
## Убить нельзя: в конце остывает в статую.

signal fight_started
signal phase_changed(phase: int)
signal froze ## Вода попала: лава под ногами застыла
signal crust_broken ## Корка слетела, открылось ядро
signal warming(time: float) ## Разогревается, через time снова горяч
signal died ## Бой выигран: гаснет полоса здоровья
signal defeated ## Остыл, управление у игрока

enum Mode { ASLEEP, WAIT, ROAR, FIST, SWEEP, SPIT, CALL, WAVE, FROZEN, CORE, THAW, FINALE, CALM }
enum Guard { UP, CRACKED, DOWN } ## Для полосы здоровья: горячий / корка / ядро открыто

@export var phases: Array[Resource] ## titan_phase.gd
@export_range(1, 3) var start_phase := 1 ## Для проверки: начать сразу с этой фазы
@export var damage := 1.0 ## Любой его удар
@export var hit_cooldown := 1.2 ## Не снимает здоровье дважды подряд
@export var health_per_echo := 0.5 ## На столько больше здоровья за каждую ступень Эха

@export_group("Crust") # Корка застывшего: прочность в ударах кулаком
@export var crust := 12.0
@export var hammer_power := 4.0 ## Три удара молотом
@export var slam_power := 3.0 ## Четыре удара сверху
@export var blow_power := 1.0 ## Двенадцать ударов кулаком, мечом

const VIEW := preload("res://entities/enemies/boss/titan/titan_view.gd")
const GLOB := preload("res://entities/enemies/boss/titan/titan_glob.gd")
const EMBER := preload("res://entities/enemies/boss/titan/titan_ember.gd")
const PLUNGE := preload("res://entities/player/abilities/plunge_ability.gd")
const RING := preload("res://entities/enemies/boss/shockwave_ring.tscn")
const SCRIPTED_DAMAGE := 90.0 # Такой урон бывает только от кнопок отладки
const ENEMY_LAYER := 4
const LIFT := 6.0 ## Кулак над меткой перед ударом
const FALL_TIME := 0.16
const REACH := Vector2(5.0, 14.4) ## Куда достаёт кулак из чаши, м от середины
const WALK_REACH := Vector2(2.4, 8.0) ## ...и в третьей фазе, от самого Титана
const WALK_RADIUS := 11.0
const SWEEP_REACH := Vector2(3.0, 17.3) ## От тела до самой стены: укрыться негде, только перепрыгнуть
const SWEEP_ARC := PI * 1.2 ## Чуть больше половины круга
const SWEEP_HALF := 0.75 ## Полуширина ладони, м
const SWEEP_HIGH := 0.85 ## Ступни выше — ладонь прошла под ногами
const ROAR_TIME := 2.6
const FINALE_TIME := 3.0

const SND_WINDUP: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/titan/windup_01.wav"), preload("res://assets/audio/sfx/monsters/titan/windup_02.wav"), preload("res://assets/audio/sfx/monsters/titan/windup_03.wav")]
const SND_HEAVE: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/titan/windup_01.wav"), preload("res://assets/audio/sfx/monsters/titan/windup_02.wav"), preload("res://assets/audio/sfx/monsters/titan/windup_03.wav")]
const SND_ROAR: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/titan/taunt_01.wav"), preload("res://assets/audio/sfx/monsters/titan/taunt_02.wav"), preload("res://assets/audio/sfx/monsters/titan/taunt_03.wav")]
const SND_SLAM: Array[AudioStream] = [preload("res://assets/audio/sfx/combat/slam_impact_02.wav"), preload("res://assets/audio/sfx/combat/slam_impact_03.wav")]
const SND_SWEEP: Array[AudioStream] = [preload("res://assets/audio/sfx/combat/sword_whoosh_heavy_03.wav")]
const SND_SPIT: Array[AudioStream] = [preload("res://assets/audio/sfx/movement/dash_03.wav")]
const SND_HURT: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/titan/hurt_01.wav"), preload("res://assets/audio/sfx/monsters/titan/hurt_02.wav"), preload("res://assets/audio/sfx/monsters/titan/hurt_03.wav")]
const SND_HIT: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/guardian/hit_heavy_01.wav"), preload("res://assets/audio/sfx/monsters/guardian/hit_heavy_02.wav")]
const SND_CRUST: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/guardian/hit_01.wav"), preload("res://assets/audio/sfx/monsters/guardian/hit_02.wav")]
const SND_BREAK: Array[AudioStream] = [preload("res://assets/audio/sfx/water/stone_crumble.wav")]
const SND_HOT: Array[AudioStream] = [preload("res://assets/audio/sfx/combat/punch_hit_prop_02.wav")]
const SND_CALM: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/titan/death_01.wav"), preload("res://assets/audio/sfx/monsters/titan/death_02.wav")]

var bestiary_id := &"titan" ## Страница в дневнике
var arena: Node3D ## titan_arena.gd ставит себя сам
var state := Mode.ASLEEP
var phase := 1
var tuning: Resource: ## Числа текущей фазы
	get: return phases[phase - 1]
var guard := Guard.UP
var fighting := false
var crust_left := 0.0
var finisher_breaks := 0 ## Молот на время удара пишет сюда число больше нуля (hammer.gd)
var footprint_kind := -1
var footprint_scale := 1.0

var _player: Player
var _time := 0.0
var _pause := 0.0
var _hit_lock := 0.0
var _hot_lock := 0.0
var _turn := 0 # Какой удар из pattern следующий
var _left := 0 # Сколько ударов или плевков осталось в серии
var _combo := false
var _acted := false
var _hand := 0
var _target := Vector3.ZERO
var _sweep_from := 0.0
var _sweep_way := 1.0
var _lean_to := Vector3.BACK
var _window_floor := 0.0
var _ring: Node3D
var _music := false

@onready var health_component: Node = $Components/HealthComponent
@onready var _view: Node3D = $View
@onready var _marker: MeshInstance3D = $Marker
@onready var _fist: StaticBody3D = $Fist
@onready var _fist_shape: CollisionShape3D = $Fist/Shape
@onready var _wide: CollisionShape3D = $Wide
@onready var _narrow: CollisionShape3D = $Narrow
@onready var _chest: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	phase = maxi(start_phase, DebugTools.boss_phase)
	health_component.max_health = _health_after(0) * GameSettings.enemy_health_factor() * (1.0 + PlayerData.echo_rank * health_per_echo)
	health_component.current_health = health_component.max_health * health_share_after(phase - 1)
	crust_left = crust
	_marker.top_level = true
	_marker.visible = false
	_fist.top_level = true
	_fist.struck.connect(_on_fist_struck)
	_ring = RING.instantiate()
	add_child(_ring)
	_ring.boss = self
	for i in 2:
		_view.hands[i] = _rest_hand(i)
	_update_shapes()
	GameEvents.player_died.connect(stop_fight)


func _exit_tree() -> void:
	_set_music(false)


# ----------------------------------------------------------------------------
# Бой
# ----------------------------------------------------------------------------
func start_fight() -> void:
	if fighting or is_dead():
		return
	fighting = true
	add_to_group(GameConstants.GROUP_ENEMIES)
	add_to_group(&"bestiary")
	_set_music(true)
	fight_started.emit()
	_begin_phase()


## Герой погиб: всё убрать и замереть. Заново бой начинается с перезагрузкой уровня
func stop_fight() -> void:
	if not fighting:
		return
	fighting = false
	_set_music(false)
	_clear_arena()
	_go(Mode.ASLEEP)


## Уже побеждён раньше: стоит остывшая статуя
func set_calm() -> void:
	state = Mode.CALM
	guard = Guard.DOWN
	_view.lean = 0.25
	_view.set_heat(VIEW.Heat.CALM)
	_view.hands[0] = global_transform * Vector3(2.2, 2.2, 3.6)
	_view.hands[1] = global_transform * Vector3(-3.4, 1.6, 2.2)
	_update_shapes()


func is_dead() -> bool:
	return state >= Mode.FINALE


func is_in_combat() -> bool:
	return fighting


func hear_alert(_who: Node3D) -> void:
	pass


func receive_push(_push: Vector3) -> void:
	pass


func _begin_phase() -> void:
	_clear_arena()
	guard = Guard.UP
	crust_left = crust
	_turn = 0
	_view.legs = phase == 3
	_view.set_heat(VIEW.Heat.HOT)
	_view.gape(1.6)
	_go(Mode.ROAR)
	_sound(SND_ROAR, 4.0)
	GameEvents.camera_shake_requested.emit(0.5, 0.8)
	phase_changed.emit(phase)


func _health_after(passed: int) -> float:
	var sum := 0.0
	for i in range(passed, phases.size()):
		sum += phases[i].health
	return sum


## Доля здоровья, которая остаётся, когда пройдено столько фаз
func health_share_after(passed: int) -> float:
	return _health_after(passed) / _health_after(0)


# ----------------------------------------------------------------------------
# Вода, корка, ядро
# ----------------------------------------------------------------------------
## Арена зовёт, пока бак льёт. Остужен, если под водой кулак, а в третьей фазе — он сам
func soak(point: Vector3, radius: float) -> bool:
	if not is_under(point, radius):
		return false
	_freeze()
	return true


## Под баком кулак (в третьей фазе — он сам): пора дёргать рычаг
func is_under(point: Vector3, radius: float) -> bool:
	if not fighting or state >= Mode.FROZEN or state == Mode.ROAR:
		return false
	if phase < 3 and (state != Mode.FIST or not _acted):
		return false
	return _flat((global_position if phase == 3 else _target) - point).length() <= radius


func _freeze() -> void:
	var to := (_player.global_position if phase == 3 else _target) - global_position
	_lean_to = _flat(to).normalized()
	_clear_arena()
	_go(Mode.FROZEN)
	guard = Guard.CRACKED
	if phase < 3:
		_view.hands[_hand] = _target + Vector3.UP * 0.85
	_view.set_heat(VIEW.Heat.FROZEN)
	_view.set_crust(crust_left / crust)
	_sound(SND_HURT, 3.0)
	_sound(SND_BREAK, 0.0)
	GameEvents.camera_shake_requested.emit(0.5, 0.4)
	froze.emit()


func armor_left() -> int:
	return ceili(crust_left) if state == Mode.FROZEN else 0


func take_damage(amount: float, _knockback: Vector3, is_heavy: bool = false) -> void:
	_struck(amount, is_heavy, finisher_breaks > 0, false)


func _on_fist_struck(amount: float, is_heavy: bool, by_hammer: bool) -> void:
	_struck(amount, is_heavy, by_hammer, true)


func _struck(amount: float, is_heavy: bool, by_hammer: bool, on_fist: bool) -> void:
	if is_dead() or not fighting:
		return
	if amount >= SCRIPTED_DAMAGE:
		_win()
		return
	if state == Mode.FROZEN:
		_hit_crust(is_heavy, by_hammer)
	elif state == Mode.CORE and not on_fist:
		_hit_core(amount, is_heavy)
	elif state != Mode.ROAR and state != Mode.THAW:
		_scorch()


func _hit_crust(is_heavy: bool, by_hammer: bool) -> void:
	var power := blow_power
	if by_hammer:
		power = hammer_power
	elif is_heavy and _from_above():
		power = slam_power
	crust_left -= power
	_view.flash()
	_sound(SND_CRUST, 2.0 if power > blow_power else -2.0)
	if crust_left > 0.01:
		_view.set_crust(crust_left / crust)
		return
	_view.set_crust(0.0)
	crust_left = crust
	_sound(SND_BREAK, 4.0)
	GameEvents.camera_shake_requested.emit(0.7, 0.35)
	_go(Mode.CORE)
	guard = Guard.DOWN
	_view.set_heat(VIEW.Heat.CORE)
	crust_broken.emit()
	var whole: float = health_component.max_health * tuning.health / _health_after(0)
	_window_floor = maxf(health_component.current_health - whole * tuning.window_share, _phase_floor())


## Удар о землю или мечом с воздуха
func _from_above() -> bool:
	return is_instance_valid(_player) and (_player.ground_slam_ability.is_recovering or _player.plunge_ability.phase == PLUNGE.Phase.DIVE)


func _phase_floor() -> float:
	return health_component.max_health * health_share_after(phase)


func _hit_core(amount: float, is_heavy: bool) -> void:
	_view.flash()
	_sound(SND_HIT, 0.0 if is_heavy else -3.0)
	health_component.take_damage(minf(amount, health_component.current_health - _window_floor))
	if health_component.current_health > _window_floor + 0.01:
		return
	_sound(SND_HURT, 3.0)
	if health_component.current_health > _phase_floor() + 0.01:
		_thaw()
	elif phase == phases.size():
		_win()
	else:
		phase += 1
		_begin_phase()


# Горячего бить нельзя: огонь отбрасывает, но не ранит
func _scorch() -> void:
	if _hot_lock > 0.0 or not is_instance_valid(_player):
		return
	_hot_lock = 0.6
	_sound(SND_HOT)
	var away := _flat(_player.global_position - global_position).normalized()
	_player.take_damage(0.0, away * 8.0 + Vector3.UP * 3.0)


func _thaw() -> void:
	_go(Mode.THAW)
	guard = Guard.UP
	_view.set_heat(VIEW.Heat.THAW)
	_sound(SND_HEAVE, 2.0)
	warming.emit(tuning.thaw_time)


func _win() -> void:
	fighting = false
	health_component.current_health = 0.0
	_clear_arena()
	_set_music(false)
	remove_from_group(GameConstants.GROUP_ENEMIES)
	_go(Mode.FINALE)
	guard = Guard.DOWN
	_view.set_heat(VIEW.Heat.THAW)
	_view.gape(1.0)
	_sound(SND_CALM, 4.0)
	GameManager.hit_stop_smooth(0.15, 0.2, 0.0, 0.3)
	GameEvents.camera_shake_requested.emit(0.8, 0.6)
	died.emit()


# ----------------------------------------------------------------------------
# Урон герою
# ----------------------------------------------------------------------------
## Общая пауза между попаданиями; кольцо огня спрашивает здесь же
func claim_hit() -> bool:
	if _hit_lock > 0.0 or not fighting:
		return false
	_hit_lock = hit_cooldown
	return true


func _hurt_player(from: Vector3, push: float) -> void:
	if not claim_hit():
		return
	var away := _flat(_player.global_position - from).normalized()
	_player.take_damage(damage, away * push + Vector3.UP * 4.0, true)


## Огонь из трещин арены
func burn_player(from: Vector3) -> void:
	if is_instance_valid(_player):
		_hurt_player(from, 6.0)


func _on_glob_touched(center: Vector3) -> void:
	if is_instance_valid(_player):
		_hurt_player(center, 6.0)


# ----------------------------------------------------------------------------
# Состояния
# ----------------------------------------------------------------------------
func _go(next: Mode) -> void:
	state = next
	_time = 0.0
	_acted = false
	_marker.visible = false
	_view.palm[0] = false
	_view.palm[1] = false
	_view.lean = 0.0
	_update_shapes()


# В чаше тело широкое, на ногах узкое. Грудь и кулак — отдельные места для ударов
func _update_shapes() -> void:
	var fist_down := phase < 3 and (state == Mode.FROZEN or state == Mode.FIST and _acted)
	_wide.set_deferred(&"disabled", phase == 3)
	_narrow.set_deferred(&"disabled", phase < 3)
	_chest.set_deferred(&"disabled", state not in [Mode.FROZEN, Mode.CORE])
	_fist_shape.set_deferred(&"disabled", not fist_down)
	_fist.armored = state == Mode.FROZEN
	if fist_down:
		_fist.global_position = _target


func _physics_process(delta: float) -> void:
	if state == Mode.FINALE:
		_update_finale(delta)
		return
	_player = get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not fighting or not _player:
		return
	_time += delta
	_hit_lock -= delta
	_hot_lock -= delta
	match state:
		Mode.WAIT: _update_wait(delta)
		Mode.ROAR:
			_rest_hands(delta)
			_turn_to(_to_player(), delta, tuning.turn_speed)
			if _time >= ROAR_TIME:
				_rest()
		Mode.FIST: _update_fist(delta)
		Mode.SWEEP: _update_sweep(delta)
		Mode.SPIT: _update_spit(delta)
		Mode.CALL: _update_call(delta)
		Mode.WAVE: _update_wave(delta)
		Mode.FROZEN:
			_view.lean = 0.45
			_turn_to(_lean_to, delta, 200.0)
			if phase == 3:
				_hang_hands(delta)
			if _time >= tuning.frozen_time:
				_thaw()
		Mode.CORE:
			_view.lean = 1.0
			_turn_to(_lean_to, delta, 200.0)
			_hang_hands(delta)
			if _time >= tuning.core_time:
				_thaw()
		Mode.THAW:
			_rest_hands(delta)
			if _time >= tuning.thaw_time:
				_view.set_heat(VIEW.Heat.HOT)
				_sound(SND_ROAR, 2.0)
				_rest()


func _rest() -> void:
	_pause = tuning.pause * GameSettings.enemy_pause_factor()
	_go(Mode.WAIT)


func _update_wait(delta: float) -> void:
	_rest_hands(delta)
	var to := _to_player()
	var angle := _turn_to(to, delta, tuning.turn_speed)
	if tuning.walk_speed > 0.0 and to.length() > 4.0:
		var place: Vector3 = global_position + global_basis.z * tuning.walk_speed * clampf(1.3 - absf(angle), 0.0, 1.0) * delta
		var center := arena.global_position
		global_position = center + _flat(place - center).limit_length(WALK_RADIUS)
	_pause -= delta
	if _pause > 0.0 or _player.is_respawning:
		return
	var next: String = tuning.pattern[_turn % tuning.pattern.size()]
	_turn += 1
	match next:
		"fist":
			_left = tuning.fist_count
			_combo = false
			_begin_fist()
		"sweep": _begin_sweep()
		"spit":
			_left = tuning.spit_count
			_go(Mode.SPIT)
			_sound(SND_HEAVE)
		"call":
			if tuning.embers_max > 0:
				_go(Mode.CALL)
				_sound(SND_ROAR, 0.0)
		"wave":
			_go(Mode.WAVE)
			_sound(SND_HEAVE, 2.0)


# --- Кулак ---
func _begin_fist() -> void:
	_left -= 1
	_go(Mode.FIST)
	_hand = 1 - _hand if _combo else int(_flat(_player.global_position - global_position).dot(global_basis.x) < 0.0)
	_sound(SND_WINDUP)


func _update_fist(delta: float) -> void:
	var raise: float = tuning.fist_raise * (0.5 if _combo else 1.0)
	var left: float = raise + tuning.fist_mark - _time
	_rest_hand_to(1 - _hand, delta)
	if _time < raise: # Рука идёт вверх и целится, метки ещё нет
		_turn_to(_to_player(), delta, tuning.turn_speed * 1.3)
		_target = _fist_point()
		_reach(_hand, _target + Vector3.UP * LIFT, delta, 7.0)
	elif left > 0.0: # Метка лежит и больше не двигается
		_show_marker(_target, tuning.fist_radius, 1.0 - left / tuning.fist_mark)
		if left > FALL_TIME:
			_reach(_hand, _target + Vector3.UP * (LIFT + 0.8), delta, 7.0)
		else:
			_view.hands[_hand] = _target + Vector3.UP * lerpf(0.85, LIFT, left / FALL_TIME)
	elif not _acted:
		_acted = true
		_marker.visible = false
		_view.hands[_hand] = _target + Vector3.UP * 0.85
		_update_shapes()
		_land_heavy(_target, tuning.fist_radius)
		var gap := _player.global_position - _target
		if _flat(gap).length() < tuning.fist_radius + 0.15 and gap.y < 1.6:
			_hurt_player(_target, 9.0)
		if phase == 2:
			arena.sink_island(_target)
	elif _left > 0 and -left > 0.3:
		_combo = true
		_begin_fist()
	elif -left > tuning.fist_hold:
		_rest()


# Туда, где герой, но не дальше руки. Во второй фазе — в ближайший островок
func _fist_point() -> Vector3:
	var limits := WALK_REACH if phase == 3 else REACH
	var way := _to_player()
	var point := global_position + way.normalized() * clampf(way.length(), limits.x, limits.y)
	if phase == 2:
		point = arena.nearest_island(_player.global_position)
	point.y = arena.global_position.y
	return point


func _land_heavy(place: Vector3, radius: float) -> void:
	AudioManager.play_sfx_3d(SND_SLAM.pick_random(), place, true, 4.0)
	GameEvents.camera_shake_requested.emit(0.6, 0.3)
	var effect := VfxPool.spawn_effect(2, place)
	if effect: # Экземпляр общий с ударом героя: размер задаём каждый раз
		effect.radius = radius
		effect.tier = 1


# --- Ладонь ---
func _begin_sweep() -> void:
	_go(Mode.SWEEP)
	_sweep_way = 1.0 if randf() < 0.5 else -1.0
	var way := _to_player()
	_sweep_from = atan2(way.x, way.z) - _sweep_way * SWEEP_ARC * 0.5
	_hand = 0 if _sweep_way < 0.0 else 1
	_sound(SND_HEAVE, 2.0)


func _update_sweep(delta: float) -> void:
	_rest_hand_to(1 - _hand, delta)
	var middle := _sweep_from + _sweep_way * SWEEP_ARC * 0.5
	_turn_to(Vector3(sin(middle), 0.0, cos(middle)), delta, 240.0)
	var windup: float = tuning.sweep_windup
	var share := clampf((_time - windup) / (tuning.sweep_time * SWEEP_ARC / PI), 0.0, 1.0)
	var angle := _sweep_from + _sweep_way * SWEEP_ARC * share
	var spot := global_position + Vector3(sin(angle), 0.0, cos(angle)) * (SWEEP_REACH.y - 1.6) + Vector3.UP * 0.55
	if _time < windup:
		_show_marker(global_position, SWEEP_REACH.y, _time / windup, middle, SWEEP_ARC * 0.5)
		_view.palm[_hand] = _time > 0.45
		_reach(_hand, spot, delta, 8.0)
		return
	if not _acted:
		_acted = true
		_sound(SND_SWEEP, 5.0)
	_view.hands[_hand] = spot
	_show_marker(global_position, SWEEP_REACH.y, 1.0, middle, SWEEP_ARC * 0.5)
	if share >= 1.0:
		_rest()
		return
	var gap := _player.global_position - global_position
	var away := _flat(gap).length()
	var side := away * sin(angle_difference(angle, atan2(gap.x, gap.z)))
	var ahead := _flat(gap).dot(Vector3(sin(angle), 0.0, cos(angle)))
	if absf(side) < SWEEP_HALF and ahead > SWEEP_REACH.x and ahead < SWEEP_REACH.y and gap.y < SWEEP_HIGH:
		_hurt_player(_player.global_position - Vector3(cos(angle), 0.0, -sin(angle)) * _sweep_way, 8.0)


# --- Плевок ---
func _update_spit(delta: float) -> void:
	_rest_hands(delta)
	_turn_to(_to_player(), delta, tuning.turn_speed)
	_view.lean = -0.25
	var fired: int = tuning.spit_count - _left
	if _left > 0 and _time >= 0.7 + fired * tuning.spit_gap:
		_left -= 1
		_spit()
	elif _left <= 0 and _time >= 1.1 + fired * tuning.spit_gap:
		_rest()


func _spit() -> void:
	var glob := GLOB.new()
	arena.add_child(glob)
	glob.add_to_group(&"titan_globs")
	glob.touched.connect(_on_glob_touched)
	var center := arena.global_position
	var to := center + _flat(_player.global_position - center).limit_length(15.0)
	var marker := _marker.duplicate() as MeshInstance3D
	marker.set_instance_shader_parameter("half_angle", 4.0)
	marker.set_instance_shader_parameter("cross_on", 0.0)
	glob.launch(_view.mouth, to, tuning.spit_flight, tuning.spit_radius, tuning.puddle_time, marker)
	_view.gape(0.3)
	_sound(SND_SPIT, 3.0)


# --- Угольки ---
func _update_call(delta: float) -> void:
	_rest_hands(delta)
	_turn_to(_to_player(), delta, tuning.turn_speed)
	_view.gape(0.1)
	if not _acted and _time >= 0.8:
		_acted = true
		var alive := get_tree().get_nodes_in_group(&"titan_embers").filter(func(ember: Node) -> bool: return not ember.is_dead()).size()
		var home: Vector3 = arena.nearest_island(_player.global_position)
		for i in mini(tuning.embers_per_call, tuning.embers_max - alive):
			var way := Vector3.BACK.rotated(Vector3.UP, TAU * i / tuning.embers_per_call + randf() * 0.6)
			var ember := EMBER.new()
			arena.add_child(ember)
			ember.add_to_group(&"titan_embers")
			ember.home = home
			ember.jump_in(home + way * 5.0 + Vector3.DOWN * 0.5, home + way * 2.4)
	if _time >= 1.5:
		_rest()


# --- Огненное кольцо ---
func _update_wave(delta: float) -> void:
	var windup: float = tuning.wave_windup
	if _time < windup: # Обе руки над головой, круг у ног наливается
		for i in 2:
			_reach(i, global_position + global_basis * Vector3(1.6 - i * 3.2, 8.0, 1.0), delta, 7.0)
		_show_marker(global_position, 3.0, _time / windup)
		return
	if not _acted:
		_acted = true
		_marker.visible = false
		for i in 2:
			_view.hands[i] = global_position + global_basis * Vector3(1.6 - i * 3.2, 0.85, 1.8)
		_land_heavy(global_position, 3.0)
		_ring.speed = tuning.wave_speed
		_ring.launch(global_position)
		var gap := _player.global_position - global_position
		if _flat(gap).length() < 3.0 and gap.y < 1.6:
			_hurt_player(global_position, 9.0)
	if _time >= windup + 1.4:
		_rest()


# --- Победа ---
func _update_finale(delta: float) -> void:
	_time += delta
	_hang_hands(delta)
	if _time > 0.9 and not _acted:
		_acted = true
		_sound(SND_BREAK, 2.0)
		VfxPool.spawn_effect(12, global_position + Vector3.UP * 4.0)
		var hands: Array[Vector3] = _view.hands.duplicate()
		set_calm() # Гаснет, а руки доходят до места сами
		state = Mode.FINALE
		for i in 2:
			var goal: Vector3 = _view.hands[i]
			_view.hands[i] = hands[i]
			create_tween().tween_method(func(place: Vector3) -> void: _view.hands[i] = place, hands[i], goal, 1.6).set_trans(Tween.TRANS_SINE)
	if _time >= FINALE_TIME:
		state = Mode.CALM
		defeated.emit()


# ----------------------------------------------------------------------------
# Мелочи
# ----------------------------------------------------------------------------
func _clear_arena() -> void:
	_marker.visible = false
	_ring.stop()
	get_tree().call_group(&"titan_globs", &"queue_free")
	get_tree().call_group(&"titan_embers", &"leave")


func _show_marker(center: Vector3, radius: float, progress: float, yaw := 0.0, half_angle := 4.0) -> void:
	_marker.visible = true
	_marker.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(radius * 2.0, 1.0, radius * 2.0)),
			Vector3(center.x, arena.global_position.y + 0.13, center.z))
	_marker.set_instance_shader_parameter("progress", progress)
	_marker.set_instance_shader_parameter("half_angle", half_angle)
	_marker.set_instance_shader_parameter("cross_on", 0.0)


func _rest_hand(index: int) -> Vector3:
	var side := 1.0 - index * 2.0
	return global_transform * (Vector3(side * 3.4, 2.0, 1.6) if phase == 3 else Vector3(side * 3.9, 1.9, 1.8))


func _rest_hands(delta: float) -> void:
	for i in 2:
		_rest_hand_to(i, delta)


func _rest_hand_to(index: int, delta: float) -> void:
	_reach(index, _rest_hand(index), delta, 5.0)


# Обмяк: руки на полу по бокам от груди
func _hang_hands(delta: float) -> void:
	for i in 2:
		_reach(i, global_transform * Vector3(3.6 - i * 7.2, 0.9, 3.6), delta, 6.0)


func _reach(index: int, goal: Vector3, delta: float, speed: float) -> void:
	_view.hands[index] = _view.hands[index].lerp(goal, 1.0 - exp(-speed * delta))


func _to_player() -> Vector3:
	return _flat(_player.global_position - global_position)


# Поворачивает к направлению, возвращает оставшийся угол
func _turn_to(direction: Vector3, delta: float, degrees: float) -> float:
	if direction.length_squared() < 0.01:
		return 0.0
	var left := angle_difference(global_rotation.y, atan2(direction.x, direction.z))
	var step := deg_to_rad(degrees) * delta
	global_rotation.y += clampf(left, -step, step)
	return left


func _set_music(on: bool) -> void:
	if _music != on:
		_music = on
		MusicBrain.set_combat_state(on)


func _sound(list: Array[AudioStream], volume_db := 0.0) -> void:
	AudioManager.play_sfx_3d(list.pick_random(), global_position + Vector3.UP * 3.0, true, volume_db)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
