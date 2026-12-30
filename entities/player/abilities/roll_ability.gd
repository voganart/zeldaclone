class_name RollAbility
extends Node

# --- НАСТРОЙКИ ---
@export_group("Roll Settings")
@export var roll_min_speed: float = 1.0 
@export var roll_max_speed: float = 1.4
@export var roll_control: float = 0.5 
@export_range(0.0, 1.0) var roll_jump_cancel_threshold: float = 0.75 
@export var roll_max_charges: int = 1 ## На старте; остальные продаёт Хранитель
@export var roll_cooldown: float = 1.8 ## За столько возвращается один заряд

# !!! НОВОЕ: Флаг доступности способности !!!
@export var is_unlocked: bool = false 

# --- СОСТОЯНИЕ ---
var current_roll_charges: int = 1
var roll_regen_timer: float = 0.0
var roll_interval_timer: float = 0.0

# Сигнал для UI (если понадобится реактивный интерфейс)
signal roll_charges_changed(current: int, max_val: int)

func _ready() -> void:
	current_roll_charges = roll_max_charges

func _process(delta: float) -> void:
	_update_roll_timers(delta)

func can_roll() -> bool:
	# !!! НОВОЕ: Проверка на то, открыта ли способность !!!
	if not is_unlocked: return false
	
	if current_roll_charges <= 0: return false
	if roll_interval_timer > 0: return false
	return true

func consume_charge() -> void:
	if current_roll_charges == roll_max_charges:
		roll_regen_timer = roll_cooldown
	current_roll_charges -= 1
	roll_charges_changed.emit(current_roll_charges, roll_max_charges)

func restore_charge() -> void:
	if current_roll_charges >= roll_max_charges: return
	current_roll_charges += 1
	roll_regen_timer = roll_cooldown
	roll_charges_changed.emit(current_roll_charges, roll_max_charges)

## Лавка: купленный заряд сразу готов
func set_max_charges(value: int) -> void:
	if value == roll_max_charges: return
	current_roll_charges = clampi(current_roll_charges + value - roll_max_charges, 0, value)
	roll_max_charges = value
	roll_charges_changed.emit(current_roll_charges, roll_max_charges)

func _update_roll_timers(delta: float) -> void:
	if current_roll_charges < roll_max_charges:
		roll_regen_timer -= delta
		if roll_regen_timer <= 0:
			restore_charge()

	# Логика интервала между перекатами (спам-фильтр)
	if roll_interval_timer > 0:
		roll_interval_timer -= delta
