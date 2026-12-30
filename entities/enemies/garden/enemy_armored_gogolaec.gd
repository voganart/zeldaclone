extends "enemy_garden_base.gd"

## Гоголаец в горшках. Пока на нём есть горшки, здоровье не убывает: обычный удар раскалывает горшок,
## следующий сбивает; завершающий удар серии сбивает сразу, удар с неба — два.
## Наплечники и наручи слетают парами: на всю броню уходит 6–8 ударов.

const LOOK := preload("res://entities/enemies/garden/garden_look.gd")
const SETS: Array = [["ShoulderL", "ShoulderR"], ["Helmet"], ["BracerL", "BracerR"], ["Chest"]] ## В таком порядке бьются
enum { GONE, CRACKED, WHOLE }

@export_group("Armor")
@export var finisher_breaks: int = 1 ## Сколько частей сбивает завершающий удар серии
@export var slam_breaks: int = 2 ## ...и удар с неба
@export var crash_breaks: int = 1 ## ...и стена, в которую он врезался
@export var crash_stun: float = 2.2 ## Сколько оглушён после стены, с

@export_group("Rage")
@export var rage_speed: float = 1.4 ## Без брони: во сколько раз быстрее бегает
@export var rage_cooldown: float = 0.65 ## Множитель пауз между ударами
@export var rage_tempo: float = 0.8 ## Множитель длины замаха

var tempo := 1.0
var _sets: Array[int] = [WHOLE, WHOLE, WHOLE, WHOLE]

@onready var sfx_pot: RandomAudioPlayer3D = $SoundBank/SfxPot ## Горшок треснул или разбился


func armor_left() -> int:
	return _sets.reduce(func(sum: int, state: int) -> int: return sum + int(state != GONE), 0)


func take_damage(amount: float, knockback_force: Vector3, is_heavy_attack: bool = false) -> void:
	if armor_left() == 0 or is_fatal_fall(amount):
		super(amount, knockback_force, is_heavy_attack)
		return
	if is_dead():
		return
	frustrated_cooldown = 0.0
	_cry_for_help()
	$HitFlash.flash()
	var away := knockback_force.slide(Vector3.UP).normalized()
	if is_heavy_attack:
		_break_sets(slam_breaks if is_slam_hit(true) else finisher_breaks, away)
		sfx_heavy_hit.play_random()
	else:
		_crack(away)

	var state: StringName = state_machine.current_state.name
	if is_heavy_attack:
		if state != &"Stunned":
			trigger_knockdown_oneshot()
			hurt_lock_timer = maxf(hurt_lock_timer, 0.45)
			_plan_break_free(hurt_lock_timer)
		velocity = away * 4.0 + Vector3.UP * 1.5
		is_knocked_back = true
		knockback_timer = 0.2
	elif state != &"Attack" and state != &"Stunned":
		trigger_hit_oneshot()
		_count_hit()
		hurt_lock_timer = maxf(hurt_lock_timer, 0.15)
	state_machine.current_state.on_damage_taken(is_heavy_attack)
	if armor_left() == 0:
		_lose_temper()
	elif is_unaware():
		state_machine.change_state(GameConstants.STATE_CHASE)
	if hurt_lock_timer > 0.0 or is_knocked_back:
		_set_ai_locked(true)


## Влетел в стену: сам себе разбил горшок
func crash(direction: Vector3) -> void:
	GameEvents.camera_shake_requested.emit(0.5, 0.25)
	sfx_heavy_hit.play_random()
	VfxPool.spawn_effect(VFX_CRUMBLE, global_position + direction * 0.6 + Vector3.UP * 0.6)
	var had_armor := armor_left() > 0
	_break_sets(crash_breaks, -direction)
	if had_armor and armor_left() == 0:
		_lose_temper()
	else:
		stun(crash_stun)


func _crack(away: Vector3) -> void:
	var index := _sets.find(CRACKED)
	if index >= 0:
		_break_set(index, away)
		return
	index = _sets.find(WHOLE)
	_sets[index] = CRACKED
	sfx_pot.play_random()
	for part: String in SETS[index]:
		_part(part, "whole").visible = false
		_part(part, "cracked").visible = true


func _break_sets(count: int, away: Vector3) -> void:
	for i in count:
		var index := _sets.find(CRACKED)
		if index < 0:
			index = _sets.find(WHOLE)
		if index < 0:
			return
		_break_set(index, away)


func _break_set(index: int, away: Vector3) -> void:
	_sets[index] = GONE
	sfx_pot.play_random()
	for part: String in SETS[index]:
		_part(part, "whole").visible = false
		var shell := _part(part, "cracked")
		shell.visible = true
		var side := (shell.global_position - global_position).slide(Vector3.UP).normalized()
		var push := (away + side * 0.8).normalized() * randf_range(3.0, 4.5) + Vector3.UP * randf_range(4.0, 6.0)
		LOOK.throw_piece(get_parent(), shell, shell.get_aabb().size * 0.8, push)
	VfxPool.spawn_effect(VFX_CRUMBLE, global_position + Vector3.UP)


func _part(part: String, look: String) -> MeshInstance3D:
	return body_model.find_child("%s_%s" % [part, look], true, false)


func _lose_temper() -> void:
	tempo = rage_tempo
	movement_component.run_speed *= rage_speed
	movement_component.walk_speed *= rage_speed
	attack_component.attack_cooldown *= rage_cooldown
	AIDirector.return_attack_token(self)
	say(sfx_taunt, true)
	state_machine.change_state("rage")
