class_name AirDashAbility
extends Node

@export_group("Air Dash")
@export var air_dash_speed: float = 15.0
@export var air_dash_distance: float = 3.0
@export var air_dash_cooldown: float = 1.0
@export var air_dash_charges: int = 1 ## Рывков до приземления
@export var gathers_small_fry: bool = false ## Ступень II: ветер под рывком сгоняет мелочь в кучу

const DASH_GUST := preload("res://entities/player/abilities/dash_gust.gd")
const LOCK_TIME := 0.08 ## Сам толчок: только эти мгновения рулить нельзя
const TURN := 120.0 ## Как быстро полёт после толчка разворачивается за стиком, м/с²

var is_dashing: bool = false ## Идёт толчок
var is_carrying: bool: ## Толчок кончился, герой ещё летит с его скоростью, но уже слушается
	get: return not is_dashing and _time_left > 0.0
var dashes_used := 0
var dash_used_in_air: bool: ## Рывков до приземления больше нет
	get: return dashes_used >= air_dash_charges
	set(value): dashes_used = air_dash_charges if value else 0
var bonus_jump_granted: bool = false
var cooldown_timer: float = 0.0

var _lock_left := 0.0
var _time_left := 0.0
var _dash_direction: Vector3 = Vector3.ZERO
var is_unlocked: bool = false

var actor: CharacterBody3D

func _ready() -> void:
	var parent = get_parent()
	if parent is CharacterBody3D:
		actor = parent
	elif parent.get_parent() is CharacterBody3D:
		actor = parent.get_parent()
	else:
		push_error("AirDashAbility: Could not find CharacterBody3D parent!")

func _process(delta: float) -> void:
	if cooldown_timer > 0:
		cooldown_timer -= delta

func _physics_process(delta: float) -> void:
	if is_dashing:
		_handle_dash_physics()
		_time_left -= delta
		_lock_left -= delta
		if _lock_left <= 0.0:
			is_dashing = false

# Это старый метод для приземления
func reset_air_state() -> void:
	dash_used_in_air = false
	bonus_jump_granted = false
	if is_dashing:
		stop_dash()

# === НОВЫЙ МЕТОД ДЛЯ ПОЛНОГО СБРОСА (при смерти/респавне) ===
func reset_ability_completely() -> void:
	is_dashing = false
	_time_left = 0.0
	dash_used_in_air = false
	bonus_jump_granted = false
	cooldown_timer = 0.0
# ==========================================================

## Сколько ждать: следующий рывок того же прыжка перезарядки не ждёт
func get_wait() -> float:
	return 0.0 if dashes_used > 0 and not dash_used_in_air else maxf(cooldown_timer, 0.0)

func can_dash() -> bool:
	if not is_unlocked: return false
	if is_dashing: return false
	if actor.is_on_floor(): return false
	if dash_used_in_air: return false
	if get_wait() > 0: return false
	if "current_jump_count" in actor and actor.current_jump_count < 2:
		return false
	return true

func perform_dash() -> void:
	if not can_dash(): return
	
	is_dashing = true
	dashes_used += 1
	bonus_jump_granted = true
	cooldown_timer = air_dash_cooldown
	_lock_left = LOCK_TIME
	_time_left = air_dash_distance / air_dash_speed
	
	var move_dir = Vector3.ZERO
	if actor.has_method("get_movement_vector"):
		var vec2 = actor.get_movement_vector()
		move_dir = Vector3(vec2.x, 0, vec2.y).normalized()
	
	if move_dir.length_squared() > 0.01:
		_dash_direction = move_dir
		var target_angle = atan2(_dash_direction.x, _dash_direction.z)
		actor.rotation.y = target_angle
	else:
		var forward = actor.global_transform.basis.z.normalized()
		_dash_direction = Vector3(forward.x, 0, forward.z).normalized()
	
	if actor.has_method("trigger_air_dash"):
		actor.trigger_air_dash()
	
	if gathers_small_fry:
		var gust := DASH_GUST.new()
		gust.ability = self
		actor.get_parent().add_child(gust)
	
	print("Air Dash Ability Started!")

func stop_dash() -> void:
	is_dashing = false
	_time_left = 0.0
	actor.velocity.y = -0.1

## Полёт после толчка: летит дальше сам, а куда — уже решает игрок
func carry(delta: float, input: Vector2) -> void:
	var flat := Vector2(actor.velocity.x, actor.velocity.z)
	var direction := input if input.length() > 0.2 else flat
	flat = flat.move_toward(direction.normalized() * air_dash_speed, TURN * delta)
	actor.velocity = Vector3(flat.x, 0.0, flat.y)
	_time_left -= delta
	var collision := actor.get_last_slide_collision()
	if _time_left <= 0.0 or collision and collision.get_normal().y < 0.7:
		stop_dash()

func _handle_dash_physics() -> void:
	actor.velocity.x = _dash_direction.x * air_dash_speed
	actor.velocity.z = _dash_direction.z * air_dash_speed
	actor.velocity.y = 0
	
	var collision = actor.get_last_slide_collision()
	if collision:
		if collision.get_normal().dot(Vector3.UP) < 0.7:
			stop_dash()
