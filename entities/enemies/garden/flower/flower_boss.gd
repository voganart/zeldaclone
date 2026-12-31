extends StaticBody3D

## Цветок, босс уровня 2. Стоит в середине зала, поворачивается только стебель с бутоном.
## 1 — шипы во все стороны и укус. 2 — ещё корни секторами. 3 — корни чаще, ранит его только вода трёх кранов.
## Сердцевину закрывает ряд корней у стебля: срубил все — она открыта для ударов.
## Числа фаз — flower_phases/phase_1..3.tres. Зал с кранами — levels/components/FlowerHall.
## Убить нельзя: напоенный, он зацветает и остаётся живым.

signal fight_started
signal phase_changed(phase: int)
signal died ## Бой выигран: гаснет полоса здоровья
signal defeated ## Зацвёл, управление у игрока

enum Mode { ASLEEP, FILM, WAIT, THORNS, BITE, SECTORS, STUNNED, DRINK, FINALE, CALM }
enum Guard { UP, CRACKED, DOWN } ## Для полосы здоровья

const LOOK := preload("res://entities/enemies/garden/flower/flower_look.gd")
const THORN := preload("res://entities/enemies/garden/flower/flower_thorn.gd")
const SECTOR := preload("res://entities/enemies/garden/flower/flower_sector.gd")
const ROOT := preload("res://entities/enemies/garden/flower/flower_root.tscn")
const LOOK_GARDEN := preload("res://entities/enemies/garden/garden_look.gd")
const SECTORS := 6
const SCRIPTED_DAMAGE := 90.0 # Такой урон бывает только от кнопок отладки
const FPS := 30.0

# Кадры анимаций из tools/blender/gen_flower.py
const THORNS_HIT := 27 / FPS
const THORNS_END := 54 / FPS
const THORNS_AGAIN := 14 / FPS # Отсюда начинается следующий залп
const BITE_HIT := 31 / FPS
const BITE_END := 78 / FPS
const SLAM_HIT := 25 / FPS
const BITE_RANGE := 3.8 ## Куда падает голова, м от стебля
const GUARD_AWAY := 2.7 ## Ряд корней стоит так далеко от стебля
const GUARD_GAP := 0.85

const SND_WINDUP: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/flower/windup_01.wav"), preload("res://assets/audio/sfx/monsters/flower/windup_02.wav")]
const SND_ROAR: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/flower/taunt_01.wav"), preload("res://assets/audio/sfx/monsters/flower/taunt_02.wav"), preload("res://assets/audio/sfx/monsters/flower/taunt_03.wav")]
const SND_SHOOT: Array[AudioStream] = [preload("res://assets/audio/sfx/movement/dash_01.wav"), preload("res://assets/audio/sfx/movement/dash_02.wav")]
const SND_CHOMP: Array[AudioStream] = [preload("res://assets/audio/sfx/water/chomp_01.wav"), preload("res://assets/audio/sfx/water/chomp_02.wav"), preload("res://assets/audio/sfx/water/chomp_03.wav")]
const SND_ROOTS: Array[AudioStream] = [preload("res://assets/audio/sfx/combat/slam_impact_02.wav"), preload("res://assets/audio/sfx/combat/slam_impact_03.wav")]
const SND_HURT: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/flower/hurt_01.wav"), preload("res://assets/audio/sfx/monsters/flower/hurt_02.wav"), preload("res://assets/audio/sfx/monsters/flower/hurt_03.wav")]
const SND_BYE: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/flower/death_01.wav"), preload("res://assets/audio/sfx/monsters/flower/death_02.wav")]
const SND_HIT: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/flower/hit_01.wav"), preload("res://assets/audio/sfx/monsters/flower/hit_02.wav"), preload("res://assets/audio/sfx/monsters/flower/hit_03.wav")]
const SND_BLOCK: Array[AudioStream] = [preload("res://assets/audio/sfx/combat/punch_hit_prop_01.wav"), preload("res://assets/audio/sfx/combat/punch_hit_prop_02.wav")]
const SND_BLOOM := preload("res://assets/audio/sfx/vabita/memory_appear.wav")

@export var phases: Array[Resource] ## flower_phase.gd
@export_range(1, 3) var start_phase := 1 ## Для проверки: начать сразу с этой фазы
@export var arena_radius := 13.4 ## До стены зала
@export var damage := 1.0 ## Любой его удар
@export var hit_cooldown := 1.3 ## Не снимает здоровье дважды подряд
@export var health_per_echo := 0.5 ## На столько больше здоровья за каждую ступень Эха

var bestiary_id := &"flower_boss" ## Страница в дневнике
var state := Mode.ASLEEP
var phase := 1
var tuning: Resource: ## Числа текущей фазы
	get: return phases[phase - 1]
var guard := Guard.UP
var fighting := false
var open_valves := 0
var look: RefCounted = LOOK.new()

var _player: Player
var _time := 0.0
var _pause := 0.0
var _hit_lock := 0.0
var _acted := false
var _left := 0 # Сколько залпов или шагов секторов осталось
var _aim := 0.0 # Куда смотрит бутон
var _spin := 0.0 # Сдвиг веера шипов
var _turn := 0 # Чередует шипы и корни
var _guard_timer := 0.0
var _roots: Array[Node3D] = []
var _sectors: Array[Node3D] = []
var _bite_point := Vector3.ZERO
var _music := false
var _tint: Tween

@onready var health_component: Node = $Components/HealthComponent
@onready var _anim: AnimationPlayer = $Model/AnimationPlayer
@onready var _turner: SkeletonModifier3D = $Model/root/Skeleton3D/Turn
@onready var _marker: MeshInstance3D = $Marker
@onready var _rays: MultiMeshInstance3D = $Rays


func _ready() -> void:
	look.dress($Model)
	phase = maxi(start_phase, DebugTools.boss_phase)
	health_component.max_health = _health_after(0) * GameSettings.enemy_health_factor() * (1.0 + PlayerData.echo_rank * health_per_echo)
	health_component.current_health = health_component.max_health * health_share_after(phase - 1)
	_marker.visible = false
	_rays.visible = false
	for i in SECTORS:
		var sector := SECTOR.new()
		add_child(sector)
		sector.rotation.y = TAU * i / SECTORS
		sector.setup(look.get_paint(), arena_radius)
		sector.struck.connect(_on_sector_struck)
		_sectors.append(sector)
	GameEvents.player_died.connect(stop_fight)
	_anim.play("sleep")


func _exit_tree() -> void:
	_set_music(false)


# ----------------------------------------------------------------------------
# Бой
# ----------------------------------------------------------------------------
## Ролик: проснулся и уставился на героя
func wake(target: Vector3) -> void:
	state = Mode.FILM
	_aim_at(target)
	_anim.play("wake", 0.3)
	_anim.queue("idle")


func roar() -> void:
	_play("roar", 0.15)
	_anim.queue("idle")
	_sound(SND_ROAR, 4.0)
	GameEvents.camera_shake_requested.emit(0.5, 0.8)


func start_fight() -> void:
	if fighting or is_dead():
		return
	fighting = true
	add_to_group(GameConstants.GROUP_ENEMIES)
	_set_music(true)
	fight_started.emit()
	_begin_phase()


## Герой погиб: всё убрать и замереть
func stop_fight() -> void:
	if not fighting:
		return
	fighting = false
	_set_music(false)
	_clear_arena()
	_go(Mode.WAIT, "idle", 0.4)


## Уже напоен раньше: стоит цветущий
func set_calm() -> void:
	state = Mode.CALM
	guard = Guard.DOWN
	look.amount = 1.0
	_anim.play("calm")


func is_dead() -> bool:
	return state >= Mode.FINALE


func is_in_combat() -> bool:
	return fighting


func hear_alert(_target: Node3D) -> void:
	pass


func receive_push(_push: Vector3) -> void:
	pass


func _begin_phase() -> void:
	_go(Mode.WAIT, "roar", 0.2)
	_anim.queue("idle")
	_sound(SND_ROAR, 3.0)
	GameEvents.camera_shake_requested.emit(0.4, 0.5)
	_pause = 2.4
	_turn = 0
	guard = Guard.UP
	_guard_timer = 1.0
	phase_changed.emit(phase)


func _health_after(passed: int) -> float:
	var sum := 0.0
	for i in range(passed, phases.size()):
		sum += phases[i].health
	return sum


## Доля здоровья, которая остаётся, когда пройдено столько фаз
func health_share_after(passed: int) -> float:
	return _health_after(passed) / _health_after(0)


func take_damage(amount: float, _knockback: Vector3, is_heavy: bool = false) -> void:
	if is_dead() or not fighting:
		return
	if amount >= SCRIPTED_DAMAGE:
		_win()
		return
	if guard != Guard.DOWN:
		_sound(SND_BLOCK) # Сердцевина закрыта
		return
	$HitFlash.flash()
	_sound(SND_HIT, 0.0 if is_heavy else -3.0)
	var lowest: float = health_component.max_health * health_share_after(phase)
	health_component.take_damage(minf(amount, health_component.current_health - lowest))
	if health_component.current_health <= lowest + 0.01:
		phase += 1
		_sound(SND_HURT, 2.0)
		_begin_phase()


# ----------------------------------------------------------------------------
# Поливалки: кран открыт — здоровье убывает на треть фазы, закрылся — возвращается
# ----------------------------------------------------------------------------
func set_open_valves(count: int, total: int) -> void:
	if not fighting or phase < 3 or count == open_valves:
		return
	var more := count > open_valves
	open_valves = count
	health_component.current_health = maxf(health_component.max_health * health_share_after(2) * (1.0 - float(count) / total), 0.01)
	health_component.health_changed.emit(health_component.current_health, health_component.max_health)
	_fade_look(0.42 * count / total, 1.2)
	if count >= total:
		_win()
	elif more:
		_cancel_attack()
		_sound(SND_HURT, 1.0)
		guard = Guard.CRACKED
		_go(Mode.DRINK, "drink", 0.15)
		_anim.queue("stun")


func _win() -> void:
	fighting = false
	guard = Guard.DOWN
	health_component.current_health = 0.0
	_clear_arena()
	_set_music(false)
	remove_from_group(GameConstants.GROUP_ENEMIES)
	died.emit()
	_sound(SND_BYE, 3.0)
	_go(Mode.FINALE, "drink", 0.2)
	_anim.queue("stun")


## Зовёт ролик финала, когда камера уже на месте
func bloom() -> void:
	_play("bloom", 0.3)
	_anim.queue("calm")
	_fade_look(1.0, 3.0)
	AudioManager.play_sfx_3d(SND_BLOOM, global_position, false, 4.0)


func finish() -> void:
	if _tint:
		_tint.kill()
	set_calm()
	defeated.emit()


# ----------------------------------------------------------------------------
# Состояния
# ----------------------------------------------------------------------------
func _go(next: Mode, animation: StringName, blend := 0.2, speed := 1.0) -> void:
	state = next
	_time = 0.0
	_acted = false
	_play(animation, blend, speed)


func _play(animation: StringName, blend := 0.2, speed := 1.0) -> void:
	_anim.clear_queue()
	if _anim.current_animation == animation and not _anim.get_animation(animation).loop_mode:
		_anim.stop(true)
	_anim.play(animation, blend, speed)


func _physics_process(delta: float) -> void:
	if not fighting:
		return
	_player = get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not _player:
		return
	_time += delta
	_hit_lock -= delta
	_pause -= delta
	_update_guard(delta)
	_touch_sectors()
	match state:
		Mode.WAIT:
			_turn_to_player(delta, tuning.turn_speed)
			if _pause <= 0.0:
				_attack()
		Mode.THORNS: _update_thorns(delta)
		Mode.BITE: _update_bite(delta)
		Mode.SECTORS: _update_sectors(delta)
		Mode.STUNNED:
			if _time >= tuning.open_time:
				guard = Guard.UP
				_guard_timer = tuning.guard_delay
				_rest()
		Mode.DRINK:
			if _time >= tuning.drink_time:
				guard = Guard.UP
				_rest()


func _attack() -> void:
	var away := _flat(_player.global_position - global_position).length()
	if away < BITE_RANGE + tuning.bite_radius - 0.4 and _turn % 3 != 2:
		_turn += 1
		_go(Mode.BITE, "bite", 0.15, tuning.bite_haste)
		_sound(SND_WINDUP)
		return
	_turn += 1
	if tuning.sector_steps > 0 and _turn % 2 == 1:
		_left = tuning.sector_steps
		_begin_sectors()
	else:
		_left = tuning.thorn_volleys
		_spin = 0.0
		_begin_thorns()


func _rest() -> void:
	_pause = tuning.pause * GameSettings.enemy_pause_factor()
	_go(Mode.WAIT, "idle", 0.35)


func _cancel_attack() -> void:
	_marker.visible = false
	_rays.visible = false
	for sector in _sectors:
		sector.cancel()


# --- Шипы ---
func _begin_thorns() -> void:
	_left -= 1
	_go(Mode.THORNS, "thorns", 0.12, tuning.thorn_haste)
	_sound(SND_WINDUP)


func _update_thorns(delta: float) -> void:
	var left: float = THORNS_HIT / tuning.thorn_haste - _time
	if left > 0.45: # Дальше веер замирает: видно, куда полетит
		_turn_to_player(delta, tuning.turn_speed)
	if not _acted:
		_show_rays(1.0 - left * tuning.thorn_haste / THORNS_HIT)
	if left <= 0.0 and not _acted:
		_acted = true
		_rays.visible = false
		_shoot()
	var since := -left
	if _acted and _left > 0 and since >= THORNS_AGAIN:
		_spin = 0.0 if _spin > 0.0 else 0.5
		_begin_thorns()
	elif _acted and _left <= 0 and since >= (THORNS_END - THORNS_HIT) / tuning.thorn_haste:
		_rest()


func _ray_angle(i: int) -> float:
	return _aim + TAU * (i + _spin) / tuning.thorn_count


func _show_rays(progress: float) -> void:
	_rays.visible = true
	_rays.multimesh.visible_instance_count = tuning.thorn_count
	(_rays.material_override as StandardMaterial3D).albedo_color.a = 0.15 + 0.5 * progress
	for i: int in tuning.thorn_count:
		var way := Basis(Vector3.UP, _ray_angle(i))
		var length := lerpf(2.0, arena_radius - 1.6, progress)
		_rays.multimesh.set_instance_transform(i, Transform3D(way.scaled_local(Vector3(0.16, 1.0, length)), way.z * (1.5 + length * 0.5) + Vector3.UP * 0.08))


func _shoot() -> void:
	_sound(SND_SHOOT, 3.0)
	GameEvents.camera_shake_requested.emit(0.25, 0.2)
	for i: int in tuning.thorn_count:
		var way := Vector3(sin(_ray_angle(i)), 0.0, cos(_ray_angle(i)))
		var thorn := THORN.new()
		get_parent().add_child(thorn)
		thorn.add_to_group(&"flower_thorns")
		thorn.global_position = global_position + way * 1.4 + Vector3.UP * THORN.HEIGHT
		thorn.launch(way, tuning.thorn_speed, arena_radius - 1.4, LOOK_GARDEN.paint(Color("33292f")))
		thorn.reached.connect(_hurt_player.bind(5.0))


# --- Укус ---
func _update_bite(delta: float) -> void:
	var left: float = BITE_HIT / tuning.bite_haste - _time
	if left > tuning.bite_lock:
		_turn_to_player(delta, tuning.turn_speed * 1.6)
		_bite_point = global_position + Vector3(sin(_aim), 0.0, cos(_aim)) * BITE_RANGE
	elif left > 0.0:
		_marker.visible = true
		_marker.global_transform = Transform3D(Basis.from_scale(Vector3(tuning.bite_radius * 2.0, 1.0, tuning.bite_radius * 2.0)), _bite_point + Vector3.UP * 0.09)
		_marker.set_instance_shader_parameter("progress", 1.0 - left / tuning.bite_lock)
	elif not _acted:
		_acted = true
		_marker.visible = false
		_sound(SND_CHOMP, 4.0)
		GameEvents.camera_shake_requested.emit(0.45, 0.3)
		VfxPool.spawn_effect(8, _bite_point)
		var offset := _player.global_position - _bite_point
		if _flat(offset).length() < tuning.bite_radius + 0.2 and offset.y < 1.8:
			_hurt_player(global_position, 8.0)
	if _time >= BITE_END / tuning.bite_haste:
		_rest()


# --- Корни секторами ---
func _begin_sectors() -> void:
	_left -= 1
	state = Mode.SECTORS
	_time = 0.0
	_acted = false
	var mine := _sector_of(_player.global_position)
	var chosen: Array[int] = [mine]
	var others := range(1, SECTORS)
	others.shuffle()
	if tuning.sector_count >= 3: # Через один: рядом всегда есть свободный
		others = [2, 4, 1, 3, 5]
	for shift: int in others:
		if chosen.size() >= tuning.sector_count:
			break
		# Хоть один сосед сектора с героем должен остаться свободным
		var next := (mine + shift) % SECTORS
		if shift == 5 and (mine + 1) % SECTORS in chosen or shift == 1 and (mine + 5) % SECTORS in chosen:
			continue
		chosen.append(next)
	for i in chosen:
		_sectors[i].strike(tuning.sector_mark, tuning.sector_stay)
	_sound(SND_WINDUP, -2.0)


func _update_sectors(delta: float) -> void:
	_turn_to_player(delta, tuning.turn_speed)
	if not _acted and _time >= tuning.sector_mark - SLAM_HIT: # Листья бьют об пол ровно с корнями
		_acted = true
		_play("slam", 0.12)
	if _time >= tuning.sector_mark + tuning.sector_stay + SECTOR.LEAVE_TIME and _left > 0: # Прежние корни уже ушли
		_begin_sectors()
	elif _time >= tuning.sector_mark + tuning.sector_stay + SECTOR.LEAVE_TIME:
		_rest()


func _on_sector_struck(sector: Node3D) -> void:
	_sound(SND_ROOTS, 2.0)
	GameEvents.camera_shake_requested.emit(0.35, 0.25)
	for away: float in [5.0, 8.5, 12.0]:
		VfxPool.spawn_effect(8, sector.to_global(Vector3(0.0, 0.1, away)))


func _touch_sectors() -> void:
	for sector in _sectors:
		if sector.catches(_player.global_position):
			_hurt_player(global_position, 6.0)
			return


func _sector_of(point: Vector3) -> int:
	var to := point - global_position
	return posmod(roundi((atan2(to.x, to.z) - global_rotation.y) / (TAU / SECTORS)), SECTORS)


# --- Корни у стебля ---
func _update_guard(delta: float) -> void:
	if phase >= 3 or guard != Guard.UP or not _roots.is_empty():
		return
	_guard_timer -= delta
	if _guard_timer <= 0.0:
		_grow_guard()


## Ряд встаёт сбоку от героя: до него надо добежать
func _grow_guard() -> void:
	var to := _player.global_position - global_position
	var angle := atan2(to.x, to.z) + randf_range(1.3, 2.4) * (1.0 if randf() < 0.5 else -1.0)
	for i: int in tuning.guard_count:
		var root := ROOT.instantiate()
		get_parent().add_child(root)
		var turned: float = angle + (i - (tuning.guard_count - 1) * 0.5) * GUARD_GAP / GUARD_AWAY
		root.global_position = global_position + Vector3(sin(turned), 0.0, cos(turned)) * GUARD_AWAY
		root.global_rotation.y = turned
		root.setup(look)
		root.cut_down.connect(_on_root_cut)
		_roots.append(root)


func _on_root_cut(root: Node3D) -> void:
	_roots.erase(root)
	if not _roots.is_empty() or not fighting:
		return
	_cancel_attack()
	guard = Guard.DOWN
	_sound(SND_HURT, 3.0)
	GameEvents.camera_shake_requested.emit(0.5, 0.3)
	_go(Mode.STUNNED, "stun", 0.2)


# ----------------------------------------------------------------------------
# Мелочи
# ----------------------------------------------------------------------------
func _clear_arena() -> void:
	_cancel_attack()
	for root in _roots:
		if is_instance_valid(root):
			root.leave()
	_roots.clear()
	for thorn in get_tree().get_nodes_in_group(&"flower_thorns"):
		thorn.queue_free()


func _hurt_player(from: Vector3, push: float) -> void:
	if not _player or _hit_lock > 0.0 or not fighting:
		return
	if not _player.is_invincible:
		_hit_lock = hit_cooldown
	var away := _flat(_player.global_position - from).normalized()
	_player.take_damage(damage, away * push + Vector3.UP * 4.0, true)


func _aim_at(point: Vector3) -> void:
	var to := point - global_position
	_aim = atan2(to.x, to.z)
	_turner.yaw = _aim - global_rotation.y


func _turn_to_player(delta: float, degrees: float) -> void:
	var to := _player.global_position - global_position
	var step := deg_to_rad(degrees) * delta
	_aim += clampf(angle_difference(_aim, atan2(to.x, to.z)), -step, step)
	_turner.yaw = _aim - global_rotation.y


func _fade_look(to: float, time: float) -> void:
	if _tint:
		_tint.kill()
	_tint = create_tween()
	_tint.tween_property(look, "amount", to, time)


func _flat(way: Vector3) -> Vector3:
	return Vector3(way.x, 0.0, way.z)


func _sound(sounds: Array[AudioStream], volume := 0.0) -> void:
	AudioManager.play_sfx_3d(sounds.pick_random(), global_position + Vector3.UP * 2.0, true, volume)


func _set_music(on: bool) -> void:
	if _music != on:
		_music = on
		MusicBrain.set_combat_state(on)


func get_aim() -> float:
	return _aim
