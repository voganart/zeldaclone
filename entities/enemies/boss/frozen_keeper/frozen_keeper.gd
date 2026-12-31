extends CharacterBody3D

## Замёрзший Хранитель, босс уровня 5 (docs/design/BOSSES.md, раздел 5). Числа фаз — keeper_phases/phase_1..3.tres, вид — View.
## 1 — щит держит всё спереди: заходи за спину или замани под сосульку. 2 — вьюга, сосульки с неба, ледышки.
## 3 — без щита, скользит через арену: встань за зубец, он врежется. Лёд на спине — три пластины, широкий удар задевает все.
## Зубцы, ветер, след и концовку ведёт keeper_arena.gd.

signal fight_started
signal phase_changed(phase: int)
signal died ## Бой выигран: гаснет полоса здоровья

var bestiary_id := &"frozen_keeper" ## Страница в дневнике

enum Mode { ASLEEP, RISE, WALK, STAFF, SHOVE, CALL, SLIDE, STUNNED, RECOVER, CALM }
enum Guard { UP, CRACKED, DOWN } ## Для полосы здоровья: щит цел / треснул / открыт

const PLUNGE := preload("res://entities/player/abilities/plunge_ability.gd")
const SCRIPTED_DAMAGE := 90.0 ## Такой урон бывает только от кнопок отладки
const FRONT := 0.3 ## Косинус угла, который закрывает щит
const REACH := 1.7 ## Посох бьёт в пол на столько впереди
const NEAR := 2.9 ## Подходит на столько и бьёт
const LANE_WIDE := 1.0 ## Полуширина дорожки шипов
const LANE_LONG := 15.0
const BASH_REACH := 3.3
const BASH_HALF := 0.7
const STEP_TIME := 0.42
const SLIDE_WIDE := 1.3
const VOICE := "res://assets/audio/sfx/monsters/frozen_keeper/"
const SND_WINDUP: Array[AudioStream] = [preload(VOICE + "windup_01.wav"), preload(VOICE + "windup_02.wav"), preload(VOICE + "windup_03.wav")]
const SND_HURT: Array[AudioStream] = [preload(VOICE + "hurt_01.wav"), preload(VOICE + "hurt_02.wav"), preload(VOICE + "hurt_03.wav")]
const SND_TAUNT: Array[AudioStream] = [preload(VOICE + "taunt_01.wav"), preload(VOICE + "taunt_02.wav")]
const SND_END: Array[AudioStream] = [preload(VOICE + "death_01.wav")]
const SND_SLAM: Array[AudioStream] = [preload("res://assets/audio/sfx/combat/slam_impact_02.wav"), preload("res://assets/audio/sfx/combat/slam_impact_03.wav")]
const SND_STEP: Array[AudioStream] = [preload("res://assets/audio/sfx/combat/slam_impact_01.wav")]
const SND_BASH: Array[AudioStream] = [preload("res://assets/audio/sfx/combat/sword_whoosh_heavy_03.wav")]
const SND_SLIDE: Array[AudioStream] = [preload("res://assets/audio/sfx/movement/dash_03.wav")]
const SND_CLANG: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/guardian/hit_01.wav"), preload("res://assets/audio/sfx/monsters/guardian/hit_02.wav")]
const SND_HIT: Array[AudioStream] = [preload("res://assets/audio/sfx/glass/glass_break_02.wav")]
const SND_BREAK: Array[AudioStream] = [preload("res://assets/audio/sfx/water/stone_crumble.wav")]

static var _reached := 1 ## Погиб — бой продолжится с этой фазы
static var _visit := &"" ## ...но только в этом же заходе на уровень

@export var phases: Array[Resource] ## keeper_phase.gd
@export var damage := 1.0
@export var hit_cooldown := 1.2 ## Не снимает здоровье дважды подряд
@export var health_per_echo := 0.5 ## На столько больше здоровья за каждую ступень Эха
@export var shield_strength := 4.0 ## Ударов молотом спереди
@export var open_share := 0.5 ## Третья фаза, ещё не застрял: урон слабее

var arena: Node3D ## keeper_arena.gd ставит себя сам
var state := Mode.ASLEEP
var phase := 1
var tuning: Resource: ## Числа текущей фазы
	get: return phases[phase - 1]
var guard := Guard.UP
var fighting := false
var shield_up := true
var shield_left := 0.0
var finisher_breaks := 0 ## Молот на время удара пишет сюда число больше нуля (hammer.gd)
var footprint_kind := -1
var footprint_scale := 1.0

var _player: Player
var _time := 0.0
var _pause := 0.0
var _hit_lock := 0.0
var _turn := 0 # Какой удар из pattern следующий
var _left := 0 # Сколько ударов посохом осталось подряд
var _acted := false
var _is_storm := false
var _steps := 0
var _aim := Vector3.BACK
var _stun_left := 0.0
var _window_floor := 0.0
var _slide_from := Vector3.ZERO
var _slide_to := Vector3.ZERO
var _slide_tooth: Node3D
var _body_hit := 0.0
var _body_heavy := false
var _body_hammer := false
var _plate_frame := -1
var _music := false

@onready var health_component: Node = $Components/HealthComponent
@onready var _view: Node3D = $View
@onready var _marker: MeshInstance3D = $Marker
@onready var _lane: MeshInstance3D = $Lane
@onready var _plates: Array[Node] = $Plates.get_children()


func _ready() -> void:
	add_to_group(&"bestiary")
	var visit := PlayerData.visit_id(&"frozen_keeper")
	if _visit != visit:
		_visit = visit
		_reached = 1
	phase = DebugTools.boss_phase if DebugTools.is_testing else _reached
	health_component.max_health = _health_after(0) * GameSettings.enemy_health_factor() * (1.0 + PlayerData.echo_rank * health_per_echo)
	health_component.current_health = health_component.max_health * health_share_after(phase - 1)
	shield_left = shield_strength
	for sign_node: MeshInstance3D in [_marker, _lane]:
		sign_node.top_level = true
		sign_node.visible = false
	for plate in _plates:
		plate.struck.connect(_on_plate_struck)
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
	_set_music(true)
	fight_started.emit()
	health_component.health_changed.emit(health_component.current_health, health_component.max_health)
	_begin_phase()


## Герой погиб: всё убрать и замереть. Заново бой начнётся с перезагрузкой уровня
func stop_fight() -> void:
	if not fighting:
		return
	fighting = false
	_set_music(false)
	arena.calm_down()
	_go(Mode.ASLEEP, &"stand")


func is_dead() -> bool:
	return state == Mode.CALM


func is_in_combat() -> bool:
	return fighting


func hear_alert(_who: Node3D) -> void:
	pass


func receive_push(_push: Vector3) -> void:
	pass


func _begin_phase() -> void:
	_reached = phase
	_turn = 0
	arena.calm_down()
	if phase == 3:
		_view.break_shield()
		_sound(SND_BREAK, 2.0)
	_set_shield(phase < 3)
	_view.set_plates(3)
	_go(Mode.RISE, &"raise")
	_sound(SND_TAUNT, 4.0)
	GameEvents.camera_shake_requested.emit(0.4, 0.6)
	phase_changed.emit(phase)


func _set_shield(on: bool) -> void:
	shield_up = on
	shield_left = shield_strength
	guard = Guard.UP if on else Guard.DOWN
	if on and not _view.shield:
		_view.grow_shield()


func _health_after(passed: int) -> float:
	var sum := 0.0
	for i in range(passed, phases.size()):
		sum += phases[i].health
	return sum


## Доля здоровья, которая остаётся, когда пройдено столько фаз
func health_share_after(passed: int) -> float:
	return _health_after(passed) / _health_after(0)


# ----------------------------------------------------------------------------
# Урон ему
# ----------------------------------------------------------------------------
func armor_left() -> int:
	return ceili(shield_left) if shield_up and _is_front() else 0


func _is_front() -> bool:
	return is_instance_valid(_player) and _to_player().normalized().dot(global_basis.z) > FRONT


## Один взмах может задеть и тело, и пластины: решаем в конце кадра, пластины важнее
func take_damage(amount: float, _knockback: Vector3, is_heavy: bool = false) -> void:
	if not fighting:
		return
	if amount >= SCRIPTED_DAMAGE:
		_win()
		return
	_body_hit = maxf(_body_hit, amount)
	_body_heavy = is_heavy
	_body_hammer = finisher_breaks > 0
	_settle_hit.call_deferred()


func _on_plate_struck(amount: float, _is_heavy: bool, _by_hammer: bool) -> void:
	if not fighting or _is_front() or state == Mode.RISE or state == Mode.RECOVER:
		return
	var frame := Engine.get_physics_frames()
	if state != Mode.STUNNED and _plate_frame == frame: # Вне окна широкий удар считается за один
		return
	_plate_frame = frame
	_hurt(minf(amount, 6.0))


func _settle_hit() -> void:
	var amount := _body_hit
	_body_hit = 0.0
	if amount <= 0.0 or not fighting or _plate_frame == Engine.get_physics_frames():
		return
	if state == Mode.RISE or state == Mode.RECOVER:
		_sound(SND_CLANG, -4.0)
	elif shield_up and _is_front():
		_hit_shield()
	else:
		_hurt(minf(amount, 6.0))


# Щит спереди держит всё, кроме молота и удара сверху
func _hit_shield() -> void:
	var from_above: bool = _body_heavy and (_player.ground_slam_ability.is_recovering or _player.plunge_ability.phase == PLUNGE.Phase.DIVE)
	_sound(SND_CLANG, 2.0 if _body_hammer or from_above else -2.0)
	if not _body_hammer and not from_above:
		return
	shield_left -= 1.0
	guard = Guard.CRACKED
	_view.shiver(0.2)
	if shield_left <= 0.01:
		stun(tuning.stun_time)


func _hurt(amount: float) -> void:
	var floor_now := _phase_floor()
	if state == Mode.STUNNED:
		floor_now = maxf(_window_floor, floor_now)
	elif phase == 3:
		amount *= open_share
	health_component.take_damage(minf(amount, health_component.current_health - floor_now))
	_view.flash()
	_sound(SND_HIT, -4.0)
	var whole: float = health_component.max_health * tuning.health / _health_after(0)
	_view.set_plates(ceili((health_component.current_health - _phase_floor()) / whole * 3.0 - 0.01))
	if health_component.current_health <= _phase_floor() + 0.01:
		_sound(SND_HURT, 4.0)
		if phase == phases.size():
			_win()
		else:
			phase += 1
			_begin_phase()
	elif state == Mode.STUNNED and health_component.current_health <= _window_floor + 0.01:
		_sound(SND_HURT, 3.0)
		_recover()
	elif randf() < 0.35:
		_sound(SND_HURT, -2.0)


func _phase_floor() -> float:
	return health_component.max_health * health_share_after(phase)


## Сосулька на голову, расколотый щит или зубец: стоит открытый
func stun(time: float) -> void:
	if not fighting or state == Mode.STUNNED or state == Mode.RISE:
		return
	if shield_up:
		_view.break_shield()
		_sound(SND_BREAK, 4.0)
	shield_up = false
	guard = Guard.DOWN
	_stun_left = time
	var whole: float = health_component.max_health * tuning.health / _health_after(0)
	_window_floor = maxf(health_component.current_health - whole * tuning.window_share, _phase_floor())
	_go(Mode.STUNNED, &"stun")
	_view.shiver(0.4)
	_sound(SND_HURT, 3.0)
	GameEvents.camera_shake_requested.emit(0.6, 0.4)


func _recover() -> void:
	_go(Mode.RECOVER, &"brace")
	_sound(SND_WINDUP, 0.0)
	if phase < 3 and arena.icicles_left() > 0:
		_set_shield(true)


func _win() -> void:
	fighting = false
	_reached = 1
	health_component.current_health = 0.0
	_set_music(false)
	remove_from_group(GameConstants.GROUP_ENEMIES)
	collision_layer = 0
	for plate: StaticBody3D in _plates:
		plate.collision_layer = 0
	guard = Guard.DOWN
	arena.calm_down()
	_go(Mode.CALM, &"stun")
	_view.melt()
	_sound(SND_END, 5.0)
	GameManager.hit_stop_smooth(0.15, 0.2, 0.0, 0.3)
	GameEvents.camera_shake_requested.emit(0.7, 0.6)
	died.emit()


## Уже побеждён раньше: сидит живой у костра
func set_calm() -> void:
	state = Mode.CALM
	guard = Guard.DOWN
	collision_layer = 0
	for plate: StaticBody3D in _plates:
		plate.collision_layer = 0
	_view.melt(true)
	_view.pose = &"sit"


func set_pose(pose: StringName) -> void:
	_view.pose = pose


# ----------------------------------------------------------------------------
# Урон герою
# ----------------------------------------------------------------------------
## Общая пауза между попаданиями
func claim_hit() -> bool:
	if _hit_lock > 0.0 or not fighting:
		return false
	_hit_lock = hit_cooldown
	return true


func hurt_player(from: Vector3, push: float) -> void:
	if not is_instance_valid(_player) or _player.is_respawning or not claim_hit():
		return
	_player.take_damage(damage, _flat(_player.global_position - from).normalized() * push + Vector3.UP * 4.0, true)


# ----------------------------------------------------------------------------
# Состояния
# ----------------------------------------------------------------------------
func _go(next: Mode, pose: StringName) -> void:
	state = next
	_time = 0.0
	_acted = false
	_marker.visible = false
	_lane.visible = false
	_view.pose = pose


func _physics_process(delta: float) -> void:
	_player = get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not fighting or not _player:
		return
	_time += delta
	_hit_lock -= delta
	match state:
		Mode.RISE:
			_turn_to(_to_player(), delta, 160.0)
			if _time > 0.7:
				_view.pose = &"stand"
			if _time >= 1.8:
				_rest()
		Mode.WALK: _update_walk(delta)
		Mode.STAFF: _update_staff(delta)
		Mode.SHOVE: _update_shove(delta)
		Mode.CALL: _update_call(delta)
		Mode.SLIDE: _update_slide(delta)
		Mode.STUNNED:
			if _time >= _stun_left:
				_recover()
		Mode.RECOVER:
			_turn_to(_to_player(), delta, tuning.turn_speed)
			if _time >= 0.9:
				_rest()


func _rest() -> void:
	_pause = tuning.pause * GameSettings.enemy_pause_factor()
	_go(Mode.WALK, &"walk")


func _update_walk(delta: float) -> void:
	var to := _to_player()
	var angle := _turn_to(to, delta, tuning.turn_speed)
	if to.length() > NEAR:
		_view.pose = &"walk"
		_move(global_basis.z * tuning.walk_speed * clampf(1.3 - absf(angle), 0.0, 1.0) * delta)
	else:
		_view.pose = &"stand"
	if _player.is_respawning or _time < _pause or absf(angle) > 0.6:
		return
	if to.length() > NEAR + 0.3 and _time < _pause + tuning.walk_time:
		return
	var next: String = tuning.pattern[_turn % tuning.pattern.size()]
	_turn += 1
	match next:
		"shove":
			_steps = 0
			_go(Mode.SHOVE, &"brace")
			_sound(SND_WINDUP)
		"call":
			if arena.imps_left() < tuning.imps:
				_go(Mode.CALL, &"raise")
				_sound(SND_TAUNT)
		"slide":
			_go(Mode.SLIDE, &"brace")
			_sound(SND_WINDUP, 2.0)
		_:
			_is_storm = next == "storm"
			_left = 1 if _is_storm else tuning.staff_count
			_begin_staff()


func _move(step: Vector3) -> void:
	global_position = arena.keep_inside(global_position + step)


# --- Посох: дорожка шипов, а во вьюгу ещё и сосульки с неба ---
func _begin_staff() -> void:
	_left -= 1
	_go(Mode.STAFF, &"raise")
	_sound(SND_WINDUP, 1.0)


func _update_staff(delta: float) -> void:
	var raise: float = tuning.staff_raise
	var hit: float = raise + tuning.staff_mark
	if _time < raise:
		_turn_to(_to_player(), delta, tuning.turn_speed * 2.0)
		_aim = global_basis.z
	elif _time < hit:
		var filled: float = (_time - raise) / tuning.staff_mark
		if _is_storm:
			_show_marker(global_position + _aim * REACH, 1.9, filled)
		else:
			_show_lane(global_position + _aim * 0.8, LANE_LONG, LANE_WIDE, filled)
	elif not _acted:
		_acted = true
		_marker.visible = false
		_lane.visible = false
		_view.pose = &"slam"
		var point := global_position + _aim * REACH
		_sound(SND_SLAM, 4.0)
		GameEvents.camera_shake_requested.emit(0.45, 0.25)
		VfxPool.spawn_effect(12, point)
		if _flat(_player.global_position - point).length() < 1.4 and _player.global_position.y - point.y < 1.4:
			hurt_player(global_position, 8.0)
		arena.staff_hit(point)
		if _is_storm:
			arena.storm(tuning.waves, tuning.drops, tuning.drop_mark)
		else:
			arena.raise_spikes(point, _aim, LANE_LONG - 1.0, LANE_WIDE)
	elif _left > 0 and _time > hit + 0.35:
		_begin_staff()
	elif _time > hit + tuning.staff_hold:
		_rest()


# --- Три шага и толчок щитом ---
func _update_shove(delta: float) -> void:
	var march := STEP_TIME * 3.0
	if _time < march:
		_turn_to(_to_player(), delta, tuning.turn_speed * 1.4)
		_aim = global_basis.z
		var part := fposmod(_time, STEP_TIME) / STEP_TIME
		if _to_player().length() > 2.0:
			_move(_aim * sin(part * PI) * 3.6 * delta)
		if int(_time / STEP_TIME) >= _steps:
			_steps += 1
			_sound(SND_STEP, -4.0)
	elif _time < march + 0.6:
		_show_marker(global_position, BASH_REACH, (_time - march) / 0.6, atan2(_aim.x, _aim.z), BASH_HALF)
	elif _time < march + 0.78:
		_marker.visible = false
		if not _acted:
			_acted = true
			_view.pose = &"bash"
			_sound(SND_BASH, 4.0)
			var to := _to_player()
			if to.length() < BASH_REACH and absf(_aim.signed_angle_to(to, Vector3.UP)) < BASH_HALF + 0.1 and _player.global_position.y - global_position.y < 2.0:
				hurt_player(global_position, 11.0)
		_move(_aim * 9.0 * delta)
	elif _time > march + 1.7:
		_rest()


# --- Ледышки из снега ---
func _update_call(delta: float) -> void:
	_turn_to(_to_player(), delta, tuning.turn_speed)
	if not _acted and _time >= 0.8:
		_acted = true
		_view.pose = &"slam"
		_sound(SND_SLAM)
		arena.call_imps(tuning.imps - arena.imps_left())
	if _time >= 1.6:
		_rest()


# --- Скольжение через всю арену ---
func _update_slide(delta: float) -> void:
	var windup: float = tuning.slide_windup
	if _time < windup:
		if _time < windup * 0.5:
			_turn_to(_to_player(), delta, 500.0)
			_aim = global_basis.z
			_slide_from = global_position
			_slide_tooth = arena.tooth_ahead(_slide_from, _aim)
			_slide_to = arena.slide_end(_slide_from, _aim, _slide_tooth)
		_show_lane(_slide_from, _slide_from.distance_to(_slide_to), SLIDE_WIDE, _time / windup)
		return
	if not _acted:
		_acted = true
		_lane.visible = false
		_view.pose = &"slide"
		_sound(SND_SLIDE, 5.0)
		arena.lay_ice(self, _slide_from, _aim, tuning.ice_time)
	var left := _flat(_slide_to - global_position).length()
	global_position = global_position.move_toward(_slide_to, tuning.slide_speed * delta)
	var gap := _player.global_position - global_position
	if left > 0.05 and _flat(gap).length() < SLIDE_WIDE + 0.2 and gap.y < 1.8:
		hurt_player(global_position - _aim, 9.0)
	if left > 0.05:
		_stun_left = _time # Отсюда считаем, сколько тормозит
	elif _slide_tooth:
		_sound(SND_SLAM, 5.0)
		_slide_tooth.shake()
		_slide_tooth.drop(global_position)
		stun(tuning.stun_time)
	elif _time > _stun_left + 0.7:
		_rest()


# ----------------------------------------------------------------------------
# Мелочи
# ----------------------------------------------------------------------------
func _show_marker(center: Vector3, radius: float, progress: float, yaw := 0.0, half_angle := 4.0) -> void:
	_marker.visible = true
	_marker.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(radius * 2.0, 1.0, radius * 2.0)),
			Vector3(center.x, arena.global_position.y + 0.09, center.z))
	_marker.set_instance_shader_parameter("progress", progress)
	_marker.set_instance_shader_parameter("half_angle", half_angle)
	_marker.set_instance_shader_parameter("cross_on", 0.0)


# Полоса на полу: светлая вся сразу, яркая доползает до конца к удару
func _show_lane(from: Vector3, long: float, half: float, progress: float) -> void:
	_lane.visible = true
	_lane.global_transform = Transform3D(Basis(Vector3.UP, atan2(_aim.x, _aim.z)) * Basis.from_scale(Vector3(half * 2.0, 1.0, maxf(long, 0.1))),
			Vector3(from.x, arena.global_position.y + 0.07, from.z))
	var fill := _lane.get_child(0) as MeshInstance3D
	fill.scale.z = maxf(progress, 0.01)
	fill.position.z = progress * 0.5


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
	AudioManager.play_sfx_3d(list.pick_random(), global_position + Vector3.UP * 1.6, true, volume_db)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
