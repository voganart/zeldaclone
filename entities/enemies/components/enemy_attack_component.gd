class_name EnemyAttackComponent
extends Node

@export_group("Combat")
@export var attack_damage: float = 1.0 # Базовый урон атаки
@export var attack_range: float = 2.0
@export var attack_cooldown: float = 1.5
@export var attack_speed: float = 1.0
@export var attack_impulse: float = 2.0

@export_range(1.0, 2.0) var windup_stretch: float = 1.0 ## Во сколько раз замах бывает длиннее: ломает ритм уклонений

@export_group("Leap") # Удар броском по дорожке на земле. Длина 0 — обычный удар руками
@export var leap_length: float = 0.0 ## Докуда достаёт укус, м от врага. Это и есть зона урона
@export var leap_half_width: float = 0.6
@export var leap_reach: float = 1.0 ## На сколько пасть достаёт дальше тела
@export var leap_time: float = 0.28 ## Сколько летит
@export var leap_lock: float = 0.45 ## За столько до удара направление больше не меняется

@export_group("Pressure")
@export_enum("Hop In", "Fake Swing") var bluff_kind: int = 0 ## Чем пугает, пока ждёт очереди
@export_range(0.0, 1.0) var bluff_chance: float = 0.5
@export var press_weight: float = 0.0 ## Чем больше, тем охотнее давит спереди, а не заходит сбоку

@export_group("Tactical Retreat") # Укусил — отскочил и зашёл с другого бока, см. enemy_evade.gd
@export_range(0.0, 1.0) var tactical_retreat_chance: float = 0.3
@export var tactical_retreat_distance: float = 3.5 ## На таком расстоянии от игрока останавливается

@export_group("Dodge") # Герой замахнулся рядом — шустрый успевает отпрыгнуть
@export_range(0.0, 1.0) var dodge_chance: float = 0.0
@export var dodge_cooldown: float = 1.2

@export_group("Guard") # Блок, см. enemy_guard.gd
@export_range(0.0, 1.0) var guard_chance: float = 0.0 ## Раз в guard_think, пока игрок близко
@export var guard_think: float = 0.8
@export var guard_cooldown: float = 3.5

# Данные об атаках
var monster_attacks = [GameConstants.ANIM_ENEMY_ATTACK_1, GameConstants.ANIM_ENEMY_ATTACK_2]
var last_attack_index = -1
var last_attack_time: float = -999.0
var _cooldown_jitter: float = 1.0

var rush_next: bool = false ## Следующий выпад: ложный замах, за ним сразу рывок
var _guard_ready_at: float = 0.0
var _dodge_ready_at: float = 0.0

@onready var actor = _find_actor()

func _find_actor():
	var p = get_parent()
	if p is Enemy: return p
	if p and p.get_parent() is Enemy: return p.get_parent()
	return null

## tempo < 1 — враги торопятся (см. AIDirector.get_tempo)
func is_attack_ready(tempo: float = 1.0) -> bool:
	var time_now = Time.get_ticks_msec() / 1000.0
	return (time_now - last_attack_time) >= attack_cooldown * _cooldown_jitter * tempo

## Паузу не выжидает: следующий удар готов сейчас
func hurry() -> void:
	last_attack_time = -999.0

func wants_guard() -> bool:
	var time_now := Time.get_ticks_msec() / 1000.0
	if time_now < _guard_ready_at:
		return false
	_guard_ready_at = time_now + guard_think
	return randf() < guard_chance / GameSettings.enemy_pause_factor()

func wants_dodge() -> bool:
	var time_now := Time.get_ticks_msec() / 1000.0
	if time_now < _dodge_ready_at or randf() >= dodge_chance / GameSettings.enemy_pause_factor():
		return false
	_dodge_ready_at = time_now + dodge_cooldown
	return true

func on_guard_ended() -> void:
	_guard_ready_at = Time.get_ticks_msec() / 1000.0 + guard_cooldown

func get_next_attack_animation() -> String:
	last_attack_index = (last_attack_index + 1) % monster_attacks.size()
	# Не повторяем один и тот же удар больше двух раз подряд, но иногда ломаем ритм
	if monster_attacks.size() > 1 and randf() < 0.35:
		last_attack_index = randi() % monster_attacks.size()
	return monster_attacks[last_attack_index]

# Вызывается из EnemyAttack State перед началом удара
func register_attack() -> float:
	last_attack_time = Time.get_ticks_msec() / 1000.0
	_cooldown_jitter = randf_range(0.8, 1.25)
	
	# === ИНТЕГРАЦИЯ С COMBAT COMPONENT ===
	if actor and actor.has_node("Components/CombatComponent"):
		var combat_comp = actor.get_node("Components/CombatComponent")
		# 1. Сбрасываем старые данные
		combat_comp.start_attack_sequence()
		# 2. Настраиваем урон
		combat_comp.configure_attack_parameters(attack_damage, false, false)
		
		# !!! ВАЖНО: МЫ УБРАЛИ activate_hitbox_check() ОТСЮДА !!!
		# Теперь мы полностью полагаемся на вызов из AnimationPlayer (как у игрока).
	# =====================================
	
	return attack_impulse
