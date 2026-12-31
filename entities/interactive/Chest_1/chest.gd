extends Node3D

signal opened

const VABO_ITEM := 1
const SKILL_ITEM := 2
const CONSOLATION := 3 # Вабо вместо способности, которая у игрока уже есть
const FIND := preload("res://entities/interactive/Find/Find.tscn")
const SOUND_OPEN := preload("res://assets/audio/sfx/chest/chest_open.wav")
const SOUND_RUMMAGE := preload("res://assets/audio/sfx/chest/chest_rummage.wav")

@export_group("Settings")
@export var is_opened: bool = false
@export_range(0.0, 5.0) var open_time: float = 1.4 ## Сколько секунд Тико возится с замком
@export var night_only: bool = false ## Лунный сундук: открывается только ночью
@export var persistent_id: StringName
@export var find_id: StringName ## Вещь для дневника: common/data/finds.gd
@export var beacon: Node3D ## Луч над сундуком, гаснет после открытия

@export_group("Loot Pool")
@export var loot_entries: Array[ChestLootEntry] = [
	ChestLootEntry.new(),
	ChestLootEntry.new(),
	ChestLootEntry.new(),
]

@export_group("Fountain Settings")
@export var up_velocity_min: float = 5.0  # Минимальная высота подлета
@export var up_velocity_max: float = 8.0  # Максимальная высота подлета
@export var spread_velocity: float = 3.0  # Насколько широко разлетаются в стороны
@export var launch_force_min: float = 4.0
@export var launch_force_max: float = 8.0
@export var spawn_interval: float = 0.1
# Ссылки
@onready var anim_player = $Chest_1/AnimationPlayer
@onready var interaction_area = $InteractionArea
@onready var spawn_point = $Chest_1/Chest_1_rig/Skeleton3D/Base/LootSpawnPoint
@onready var persistent_state: PersistentState = $PersistentState

var _restoring_persistent_state := false
var _locks: Dictionary[StringName, String] = {} # Причина запрета -> подсказка игроку


func _ready() -> void:
	persistent_state.persistent_id = persistent_id
	add_to_group(PlayerData.GROUP_FINDS)
	add_to_group(PlayerData.GROUP_PLACED_VABO)
	if (persistent_state.is_completed() or PlayerData.is_visit_spent()) and not _has_unclaimed_skill() and not _has_unclaimed_find():
		_apply_persistent_open_state()
		return
	if interaction_area:
		interaction_area.interact_callable = Callable(self, "_on_interact")
	if night_only:
		_bind_night.call_deferred()

## Вабо внутри, для счёта в книге. Сундук, который на этой ступени уже не открыть, пуст
func get_placed_vabo() -> int:
	if persistent_state.is_completed() and not PlayerData.is_visit_spent() and not PlayerData.is_pickup_collected(str(get_path())):
		return 0
	var count := 0
	for loot_entry in loot_entries:
		if loot_entry and loot_entry.ability_id.is_empty() and loot_entry.item_index == VABO_ITEM:
			count += 1
	return count

func _bind_night() -> void:
	var day_night := get_tree().get_first_node_in_group("day_night")
	if not day_night:
		return
	day_night.night_changed.connect(_on_night_changed)
	_on_night_changed(day_night.is_night())

func _on_night_changed(is_night: bool) -> void:
	set_lock(&"night", "" if is_night else "chest_moon_locked_prompt")

## Пустая подсказка снимает запрет
func set_lock(reason: StringName, prompt_key: String) -> void:
	if prompt_key.is_empty():
		_locks.erase(reason)
	else:
		_locks[reason] = prompt_key
	if is_opened or not is_instance_valid(interaction_area):
		return
	if _locks.is_empty():
		interaction_area.set_prompt("interact", "ui_open")
	else:
		interaction_area.set_prompt("", _locks.values().front())

# Сундук открыли, а способность не подобрали: отдаём её ещё раз, иначе дальше не пройти
func _has_unclaimed_skill() -> bool:
	for loot_entry in loot_entries:
		if (
			loot_entry
			and not loot_entry.ability_id.is_empty()
			and not PlayerData.is_ability_unlocked(loot_entry.ability_id)
		):
			return true
	return false

func _has_unclaimed_find() -> bool:
	return not find_id.is_empty() and not PlayerData.is_persistent_id_complete(find_id) and PlayerData.is_find_out(find_id)

func _on_interact() -> void:
	if is_opened or not _locks.is_empty(): return
	var player := get_tree().get_first_node_in_group("player") as Player
	if not player or open_time <= 0.0:
		open_chest()
		return
	player.interaction_cast.begin(self, open_time, "ui_opening_chest", _on_cast_done, SOUND_RUMMAGE)

func _on_cast_done() -> void:
	if not is_opened and _locks.is_empty():
		open_chest()


func open_chest() -> void:
	is_opened = true
	if beacon:
		create_tween().tween_property(beacon, "strength", 0.0, 1.0)
	opened.emit()
	
	# Запускаем анимацию открытия
	# ВАЖНО: В анимации должен быть Call Method Track, который вызывает spawn_loot()
	anim_player.play("Chest_open")
	AudioManager.play_sfx_3d(SOUND_OPEN, global_position, true, 2.0)
	
	# Удаляем зону взаимодействия
	if is_instance_valid(interaction_area):
		interaction_area.queue_free()

# Эта функция вызывается из AnimationPlayer
func spawn_loot() -> void:
	if _restoring_persistent_state:
		return
	
	if _has_unclaimed_find():
		var find := FIND.instantiate()
		find.find_id = find_id
		get_parent().add_child(find)
		find.global_position = spawn_point.global_position
		find.rise()

	PlayerData.mark_pickup_collected(str(get_path()))
	if loot_entries.is_empty(): return
	
	for loot_entry in _actual_loot():
		var item = ItemPool.spawn_item(loot_entry.item_index, spawn_point.global_position)
		if not item: continue

		if item is SkillPickup:
			item.set_ability_id(loot_entry.ability_id)
			if not loot_entry.ability_id.is_empty():
				persistent_state.mark_completed()
		
		# === КИНЕМАТОГРАФИЧНЫЙ ВЫЛЕТ ===
		
		# 1. Рандомный вектор вылета (Конус вверх)
		var angle = randf() * TAU
		var spread_rad = randf_range(0.2, 1.0)
		var dir = Vector3(cos(angle) * spread_rad, 1.0, sin(angle) * spread_rad).normalized()
		
		# 2. Сила с вариацией
		var force = randf_range(launch_force_min, launch_force_max)
		
		# 3. Вращение (Обязательно для "веса")
		var torque = Vector3(
			randf_range(-1, 1),
			randf_range(-1, 1),
			randf_range(-1, 1)
		) * 10.0 # Сила вращения
		
		item.apply_impulse(dir * force)
		item.apply_torque_impulse(torque)
		
		# Настройка физики самого предмета (если это RigidBody)
		if item.gravity_scale < 2.0:
			item.gravity_scale = 2.5 # Тяжелое падение
			
		await get_tree().create_timer(spawn_interval).timeout


## Обошёл прошлый сундук — способность из него лежит и в этом: без неё дальше не пройти.
## Вернулся к прошлому — там вместо неё Вабо.
func _actual_loot() -> Array[ChestLootEntry]:
	var result: Array[ChestLootEntry] = []
	for loot_entry in loot_entries:
		if not loot_entry:
			continue
		if loot_entry.ability_id.is_empty():
			result.append(loot_entry)
			continue
		for skipped in PlayerData.skipped_before(loot_entry.ability_id):
			result.append(_make_loot(SKILL_ITEM, skipped))
		if PlayerData.is_ability_unlocked(loot_entry.ability_id):
			persistent_state.mark_completed()
			for i in CONSOLATION:
				result.append(_make_loot(VABO_ITEM))
		else:
			result.append(loot_entry)
	return result


func _make_loot(item_index: int, ability_id: StringName = &"") -> ChestLootEntry:
	var loot := ChestLootEntry.new()
	loot.item_index = item_index
	loot.ability_id = ability_id
	return loot


func _apply_persistent_open_state() -> void:
	_restoring_persistent_state = true
	is_opened = true
	if beacon:
		beacon.hide()
	if is_instance_valid(interaction_area):
		interaction_area.queue_free()
	anim_player.play("Chest_open")
	anim_player.seek(anim_player.current_animation_length, true)
	anim_player.pause()
	_restoring_persistent_state = false
