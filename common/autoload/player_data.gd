extends Node

const DEFAULT_MAX_HEALTH := 3.0
const DEFAULT_ABILITIES: Dictionary = {
	"punch": false, # Учит Вабита у первых ящиков; на других уровнях Тико уже умеет
	"roll_ability": false,
	"double_jump": false,
	"ground_slam": false,
	"air_dash": false,
	"3_hit_combo": false,
}
# Улучшения Лавки памяти: цена каждого уровня и во сколько раз он меняет исходное значение героя.
# ability — без этой способности улучшение не продаётся
const UPGRADES: Dictionary[StringName, Dictionary] = {
	&"heart": {"prices": [40, 80, 120]}, # +1 к max_health за уровень
	&"power": {"prices": [60, 120], "factors": [1.5, 2.0]},
	&"slam_radius": {"prices": [40, 80], "factors": [1.25, 1.5], "ability": &"ground_slam"},
	&"slam_cooldown": {"prices": [40, 80], "factors": [0.75, 0.5], "ability": &"ground_slam"},
	&"slam_damage": {"prices": [60, 120], "factors": [2.0, 3.0], "ability": &"ground_slam"},
	&"dash_distance": {"prices": [80], "factors": [1.3], "ability": &"air_dash"},
}

var current_vabo: int = 0
var max_health: float = DEFAULT_MAX_HEALTH
var abilities: Dictionary = DEFAULT_ABILITIES.duplicate(true)
var upgrades: Dictionary[StringName, int] = {} # Купленный уровень, без записи — 0
var completed_persistent_ids: Array[String] = []
var collected_pickup_ids: Array[String] = []
var seen_monsters: Array[String] = [] # Открытые страницы бестиария
var current_level_path: String = ""
var active_checkpoint_id: String = ""

signal vabo_changed(new_amount: int)
signal ability_unlocked(ability_name: StringName)
signal ability_state_changed(
	ability_name: StringName,
	unlocked: bool
)
signal persistent_id_completed(id: StringName)
signal monster_seen(id: StringName)


func add_vabo(amount: int) -> void:
	if amount <= 0:
		return
	set_vabo(current_vabo + amount)


func set_vabo(amount: int) -> bool:
	var normalized_amount := maxi(amount, 0)
	if normalized_amount == current_vabo:
		return false
	current_vabo = normalized_amount
	vabo_changed.emit(current_vabo)
	return true


func reset_progress() -> void:
	current_vabo = 0
	max_health = DEFAULT_MAX_HEALTH
	abilities = DEFAULT_ABILITIES.duplicate(true)
	upgrades.clear()
	completed_persistent_ids.clear()
	collected_pickup_ids.clear()
	seen_monsters.clear()
	current_level_path = ""
	active_checkpoint_id = ""
	vabo_changed.emit(current_vabo)


func unlock_ability(ability_name: StringName) -> bool:
	if not set_ability_unlocked(ability_name, true):
		return false
	# Только находка игрока: чит-панель и тестовая арена обходятся без оповещения
	ability_unlocked.emit(ability_name)
	return true


func set_ability_unlocked(
	ability_name: StringName,
	unlocked: bool
) -> bool:
	var key := String(ability_name)
	if not abilities.has(key) or bool(abilities[key]) == unlocked:
		return false
	abilities[key] = unlocked
	ability_state_changed.emit(ability_name, unlocked)
	return true


func is_ability_unlocked(ability_name: StringName) -> bool:
	var key := String(ability_name)
	return abilities.has(key) and bool(abilities[key])


func get_upgrade_level(id: StringName) -> int:
	return upgrades.get(id, 0)


func is_upgrade_maxed(id: StringName) -> bool:
	return get_upgrade_level(id) >= UPGRADES[id]["prices"].size()


func is_upgrade_locked(id: StringName) -> bool:
	return UPGRADES[id].has("ability") and not is_ability_unlocked(UPGRADES[id]["ability"])


## Цена следующего уровня, 0 — куплено всё
func get_upgrade_price(id: StringName) -> int:
	return 0 if is_upgrade_maxed(id) else UPGRADES[id]["prices"][get_upgrade_level(id)]


func get_upgrade_factor(id: StringName, level: int) -> float:
	return 1.0 if level <= 0 else UPGRADES[id]["factors"][level - 1]


func buy_upgrade(id: StringName) -> bool:
	var price := get_upgrade_price(id)
	if is_upgrade_maxed(id) or is_upgrade_locked(id) or current_vabo < price:
		return false
	upgrades[id] = get_upgrade_level(id) + 1
	if id == &"heart":
		max_health += 1.0
	set_vabo(current_vabo - price)
	return true


func complete_persistent_id(id: StringName) -> bool:
	var key := String(id)
	if key.is_empty() or completed_persistent_ids.has(key):
		return false
	completed_persistent_ids.append(key)
	persistent_id_completed.emit(id)
	return true


func is_persistent_id_complete(id: StringName) -> bool:
	return completed_persistent_ids.has(String(id))


# Подобранные на уровне предметы возвращаются только при новом заходе
# на уровень из другого уровня (не после смерти и не после Continue).
func begin_level_visit(level_path: String) -> void:
	if level_path != current_level_path:
		collected_pickup_ids.clear()


func mark_pickup_collected(id: String) -> void:
	if not id.is_empty() and not collected_pickup_ids.has(id):
		collected_pickup_ids.append(id)


func is_pickup_collected(id: String) -> bool:
	return collected_pickup_ids.has(id)


func mark_monster_seen(id: StringName) -> void:
	if not id.is_empty() and not is_monster_seen(id):
		seen_monsters.append(String(id))
		monster_seen.emit(id)


func is_monster_seen(id: StringName) -> bool:
	return seen_monsters.has(String(id))


func create_snapshot() -> Dictionary:
	return {
		"current_vabo": current_vabo,
		"max_health": max_health,
		"abilities": abilities.duplicate(true),
		"upgrades": upgrades.duplicate(),
		"completed_persistent_ids": completed_persistent_ids.duplicate(),
		"collected_pickup_ids": collected_pickup_ids.duplicate(),
		"seen_monsters": seen_monsters.duplicate(),
		"current_level_path": current_level_path,
		"active_checkpoint_id": active_checkpoint_id,
	}


func apply_snapshot(snapshot: Dictionary) -> void:
	current_vabo = maxi(int(snapshot.get("current_vabo", 0)), 0)
	max_health = maxf(
		float(snapshot.get("max_health", DEFAULT_MAX_HEALTH)),
		1.0
	)

	abilities = DEFAULT_ABILITIES.duplicate(true)
	var saved_abilities: Variant = snapshot.get("abilities", {})
	if saved_abilities is Dictionary:
		for key: String in DEFAULT_ABILITIES:
			if saved_abilities.has(key):
				abilities[key] = bool(saved_abilities[key])
			elif key == "punch":
				abilities[key] = true # Сохранение из времён, когда Тико бил с рождения

	upgrades.clear()
	var saved_upgrades: Variant = snapshot.get("upgrades", {})
	if saved_upgrades is Dictionary:
		for id: StringName in UPGRADES:
			var level := clampi(int(saved_upgrades.get(String(id), 0)), 0, UPGRADES[id]["prices"].size())
			if level > 0:
				upgrades[id] = level

	completed_persistent_ids.clear()
	var saved_ids: Variant = snapshot.get("completed_persistent_ids", [])
	if saved_ids is Array:
		for value: Variant in saved_ids:
			var id := String(value)
			if not id.is_empty() and not completed_persistent_ids.has(id):
				completed_persistent_ids.append(id)

	collected_pickup_ids.clear()
	var saved_pickups: Variant = snapshot.get("collected_pickup_ids", [])
	if saved_pickups is Array:
		for value: Variant in saved_pickups:
			mark_pickup_collected(String(value))

	seen_monsters.clear()
	var saved_monsters: Variant = snapshot.get("seen_monsters", [])
	if saved_monsters is Array:
		for value: Variant in saved_monsters:
			if not seen_monsters.has(String(value)):
				seen_monsters.append(String(value))

	current_level_path = String(snapshot.get("current_level_path", ""))
	active_checkpoint_id = String(snapshot.get("active_checkpoint_id", ""))
	vabo_changed.emit(current_vabo)
