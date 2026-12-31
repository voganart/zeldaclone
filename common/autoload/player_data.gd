extends Node

const LEVELS := preload("res://common/data/levels.gd")
const FINDS := preload("res://common/data/finds.gd")
const MAX_ECHO := 3 ## Обычный проход — 0, дальше Эхо I–III
const ECHO_ID := "echo:" ## События одного захода: при новом заходе забываются

## Что считается в книге: узлы с get_placed_vabo() и узлы с find_id
const GROUP_PLACED_VABO := &"placed_vabo"
const GROUP_FINDS := &"level_finds"

const DEFAULT_MAX_HEALTH := 3.0
const DEFAULT_ABILITIES: Dictionary = {
	"punch": false, # Учит Вабита у первых ящиков; на других уровнях Тико уже умеет
	"roll_ability": false,
	"double_jump": false,
	"ground_slam": false,
	"air_dash": false,
	"glide": false, # Планирование под плащом, уровень 3
	"3_hit_combo": false,
	"lantern": false, # Даёт Хранитель перед первой ночью
	"sword": false, # Камень на Level_02
	"yarn": false, # Клубок Вабиты, уровень 3. Пока только на полигоне
	"hammer": false, # Молот каменного великана, зал печатей под уровнем 1
}
## В каком порядке способности раздаёт путь игрока
const ABILITY_ORDER: Array[StringName] = [&"roll_ability", &"double_jump", &"3_hit_combo", &"ground_slam", &"air_dash"]
# Улучшения Лавки памяти: цена каждого уровня и во сколько раз он меняет исходное значение героя.
# ability — без этой способности улучшение не продаётся
const UPGRADES: Dictionary[StringName, Dictionary] = {
	&"heart": {"prices": [40, 80, 120]}, # +1 к max_health за уровень
	&"power": {"prices": [60, 120], "factors": [1.5, 2.0]},
	&"roll": {"prices": [50, 100], "factors": [2.0, 3.0], "ability": &"roll_ability"}, # Зарядов в запасе
	# Ступени удара о землю II и III: растёт всё сразу
	&"slam": {"prices": [90, 180], "ability": &"ground_slam", "parts": {
		&"slam_radius": [1.25, 1.5], &"slam_cooldown": [0.75, 0.5], &"slam_damage": [1.5, 2.0]}},
	# Ступени рывка в воздухе II и III; на третьей — второй рывок до приземления
	&"dash_distance": {"prices": [90, 180], "ability": &"air_dash", "parts": {
		&"dash_distance": [1.5, 1.7], &"dash_cooldown": [0.75, 0.5], &"dash_charges": [1.0, 2.0]}},
	# Удар мечом с воздуха: здесь и первую ступень покупают. Кого убивает каждая — plunge_ability.gd
	&"plunge": {"prices": [60, 120, 200], "ability": &"sword", "parts": {
		&"plunge_damage": [1.0, 1.5, 2.0], &"plunge_reach": [1.0, 1.25, 1.5], &"plunge_cooldown": [1.0, 0.8, 0.6]}},
}
# Из чего раньше состоял удар о землю: цены нужны, чтобы вернуть переплату старым сохранениям
const OLD_SLAM_PRICES: Dictionary[String, Array] = {
	"slam_radius": [40, 80], "slam_cooldown": [40, 80], "slam_damage": [60, 120],
}
# Каждую следующую ступень любого товара Хранитель открывает за новый пройденный уровень:
# сколько ни повторяй первый, всю лавку на нём не выкупить

## Оружие и умение, которое его открывает. Порядок — как листает кнопка swap_weapon
const WEAPONS: Dictionary[StringName, StringName] = {
	&"fists": &"punch", &"sword": &"sword", &"hammer": &"hammer", &"yarn": &"yarn"}

var current_vabo: int = 0
var max_health: float = DEFAULT_MAX_HEALTH
var abilities: Dictionary = DEFAULT_ABILITIES.duplicate(true)
var _lent_abilities: Array[String] = [] # Одолжены на заход: в игре работают, в сохранение не попадают
var weapon := &"fists" # Что в руках, см. WEAPONS
var sword_equipped: bool:
	get: return weapon == &"sword"
	set(value): weapon = &"sword" if value else &"fists"
var sword_skin := false # Скалка вместо меча: только вид
var sword_skin_preview := false # Из чит-панели: облик без находок, в сохранение не попадает
var upgrades: Dictionary[StringName, int] = {} # Купленный уровень, без записи — 0
var completed_persistent_ids: Array[String] = []
var collected_pickup_ids: Array[String] = []
var trial_times: Dictionary = {} # Лучшее время испытаний, в секундах
var seen_monsters: Array[String] = [] # Открытые страницы бестиария
var current_level_path: String = ""
var active_checkpoint_id: String = ""
var sublevel_path := "" # Сейчас в подуровне (колодец); для книги, наград и сохранения это тот же уровень
var left_sublevel := "" # Из какого подуровня только что вышли
var echo_rank := 0 # Эхо текущего захода
var level_clears: Dictionary[String, int] = {} # Путь уровня — сколько ступеней пройдено: 1 — обычная, 2 — Эхо I…

# Счёт для книги. Путь уровня — {"finds": id находок уровня, "last": Вабо за последнее прохождение, "last_rank": его Эхо,
# "ranks": {номер Эха: {"vabo": собрано, "total": всего}}}. Считаются Вабо, которые лежат на уровне и в сундуках
var level_stats: Dictionary[String, Dictionary] = {}
var visit_vabo := 0 # Добыто за этот заход, украденное вычитается
var _placed_vabo: Dictionary[String, int] = {} # Что лежит на текущем уровне: id — сколько Вабо

signal vabo_changed(new_amount: int)
signal level_cleared(level_path: String) ## Пройден впервые
signal upgrade_changed(id: StringName, level: int) ## Куплено или подарено
signal ability_unlocked(ability_name: StringName)
signal weapon_changed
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
	visit_vabo += normalized_amount - current_vabo
	current_vabo = normalized_amount
	vabo_changed.emit(current_vabo)
	return true


func reset_progress() -> void:
	current_vabo = 0
	max_health = DEFAULT_MAX_HEALTH
	abilities = DEFAULT_ABILITIES.duplicate(true)
	_lent_abilities.clear()
	sword_equipped = false
	sword_skin = false
	sword_skin_preview = false
	upgrades.clear()
	completed_persistent_ids.clear()
	collected_pickup_ids.clear()
	trial_times.clear()
	seen_monsters.clear()
	current_level_path = ""
	active_checkpoint_id = ""
	echo_rank = 0
	level_clears.clear()
	level_stats.clear()
	_placed_vabo.clear()
	visit_vabo = 0
	vabo_changed.emit(current_vabo)


func set_sword_equipped(value: bool) -> void:
	sword_equipped = value
	weapon_changed.emit()


func set_weapon(id: StringName) -> void:
	weapon = id
	weapon_changed.emit()


## Чем герой бьёт сейчас: выбранное, если оно ещё открыто
func held_weapon() -> StringName:
	return weapon if is_ability_unlocked(WEAPONS[weapon]) else &"fists"


func next_weapon() -> void:
	var ids := WEAPONS.keys()
	var from := ids.find(held_weapon())
	for i in range(1, ids.size()):
		var id: StringName = ids[(from + i) % ids.size()]
		if is_ability_unlocked(WEAPONS[id]):
			set_weapon(id)
			return


func set_sword_skin(value: bool) -> void:
	sword_skin = value
	weapon_changed.emit()


func set_sword_skin_preview(value: bool) -> void:
	sword_skin_preview = value
	weapon_changed.emit()


func is_sword_skin_open() -> bool:
	return FINDS.SWORD_SKIN_SET.all(is_persistent_id_complete)


func is_sword_skin_on() -> bool:
	return sword_skin_preview or (sword_skin and is_sword_skin_open())


## Вещь этой ступени уже лежит на уровне
func is_find_out(id: StringName) -> bool:
	return FINDS.rank_of(id) <= echo_rank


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
	if not abilities.has(key) or (bool(abilities[key]) == unlocked and not _lent_abilities.has(key)):
		return false
	_lent_abilities.erase(key) # Одолженное умение нашли по-настоящему — теперь оно своё
	abilities[key] = unlocked
	ability_state_changed.emit(ability_name, unlocked)
	return true


## Одолжить умение на время захода на уровень. Своё умение не трогает
func lend_ability(ability_name: StringName) -> void:
	if not is_ability_unlocked(ability_name) and set_ability_unlocked(ability_name, true):
		_lent_abilities.append(String(ability_name))


func return_lent_abilities() -> void:
	for key: String in _lent_abilities.duplicate():
		set_ability_unlocked(StringName(key), false)


func is_ability_unlocked(ability_name: StringName) -> bool:
	var key := String(ability_name)
	return abilities.has(key) and bool(abilities[key])


## Что игрок должен был получить раньше этой способности, но пропустил
func skipped_before(ability_name: StringName) -> Array[StringName]:
	return ABILITY_ORDER.slice(0, maxi(ABILITY_ORDER.find(ability_name), 0)).filter(
		func(id: StringName) -> bool: return not is_ability_unlocked(id)
	)


func get_upgrade_level(id: StringName) -> int:
	return upgrades.get(id, 0)


func is_upgrade_maxed(id: StringName) -> bool:
	return get_upgrade_level(id) >= UPGRADES[id]["prices"].size()


func is_upgrade_locked(id: StringName) -> bool:
	return UPGRADES[id].has("ability") and not is_ability_unlocked(UPGRADES[id]["ability"])


## Сколько уровней надо пройти, чтобы Хранитель продал следующую ступень; 0 — уже продаёт
func get_upgrade_needs(id: StringName) -> int:
	if is_upgrade_maxed(id) or DebugTools.is_everything_open():
		return 0
	var needs := mini(get_upgrade_level(id) + 1, LEVELS.LEVELS.size())
	return 0 if level_clears.size() >= needs else needs


## Цена следующего уровня, 0 — куплено всё
func get_upgrade_price(id: StringName) -> int:
	return 0 if is_upgrade_maxed(id) else UPGRADES[id]["prices"][get_upgrade_level(id)]


func get_upgrade_factor(id: StringName, level: int, part: StringName = id) -> float:
	if level <= 0:
		return 1.0
	var factors: Array = UPGRADES[id]["parts"][part] if UPGRADES[id].has("parts") else UPGRADES[id]["factors"]
	return factors[level - 1]


func buy_upgrade(id: StringName) -> bool:
	var price := get_upgrade_price(id)
	if is_upgrade_maxed(id) or is_upgrade_locked(id) or get_upgrade_needs(id) > 0 or current_vabo < price:
		return false
	var earned := visit_vabo
	set_vabo(current_vabo - price)
	visit_vabo = earned # Покупка — не потеря
	return grant_upgrade(id)


## Бесплатно поднять улучшение на уровень (подарок). false — такого нет или уже предел
func grant_upgrade(id: StringName) -> bool:
	if not UPGRADES.has(id) or is_upgrade_maxed(id):
		return false
	upgrades[id] = get_upgrade_level(id) + 1
	if id == &"heart":
		max_health += 1.0
	upgrade_changed.emit(id, upgrades[id])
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


## Новый заход на уровень с выбранным Эхом: арены и алтари захода возвращаются.
## Подобранные Вабо — нет, пока ступень не пройдена: иначе их можно собирать без конца, выходя из уровня.
func start_visit(level_path: String, rank: int = 0) -> void:
	echo_rank = clampi(rank, 0, get_open_rank(level_path))
	visit_vabo = 0
	completed_persistent_ids.assign(completed_persistent_ids.filter(
		func(id: String) -> bool: return not id.begins_with(ECHO_ID)))


## Каких ступеней не хватает для этого Эха: id улучшения — сколько нужно
func get_missing_upgrades(level_path: String, rank: int) -> Dictionary:
	var missing := {}
	# Пройденная ступень больше ничего не просит
	if DebugTools.is_everything_open() or level_clears.get(level_path, 0) > rank:
		return missing
	var needs: Dictionary = LEVELS.LEVELS[LEVELS.index_of(level_path)]["needs"][rank]
	for id: StringName in needs:
		if get_upgrade_level(id) < needs[id]:
			missing[id] = needs[id]
	return missing


## Самое сильное Эхо, до которого дошла очередь. Ступени способностей — отдельно, get_missing_upgrades()
func get_open_rank(level_path: String) -> int:
	return clampi(level_clears.get(level_path, 0), 0, MAX_ECHO)


func is_level_open(level_path: String) -> bool:
	var index := LEVELS.index_of(level_path)
	return index <= 0 or level_clears.has(LEVELS.LEVELS[index - 1]["path"])


## Повтор уже пройденной ступени: расставленных Вабо и награды в нём нет, только добыча с врагов
func is_visit_spent() -> bool:
	return level_clears.get(current_level_path, 0) > echo_rank


## Уровень пройден. Возвращает награду, 0 — за эту ступень уже платили
func finish_level() -> int:
	var index := LEVELS.index_of(current_level_path)
	if index < 0:
		return 0
	var stats := _stats_of(current_level_path)
	stats["last"] = maxi(visit_vabo, 0)
	stats["last_rank"] = echo_rank
	if is_visit_spent():
		return 0
	level_clears[current_level_path] = echo_rank + 1
	if echo_rank == 0:
		level_cleared.emit(current_level_path)
	collected_pickup_ids.clear() # На следующей ступени расставленное снова на месте
	var prize: int = LEVELS.LEVELS[index]["prizes"][echo_rank]
	add_vabo(prize)
	return prize


## Уровень загружен: запомнить, сколько на нём Вабо и какие находки
func count_level(level: Node) -> void:
	_placed_vabo.clear()
	if LEVELS.index_of(current_level_path) < 0:
		return
	var stats := _stats_of(current_level_path)
	for node in level.get_tree().get_nodes_in_group(GROUP_FINDS):
		if level.is_ancestor_of(node) and not node.find_id.is_empty() and not stats["finds"].has(String(node.find_id)):
			stats["finds"].append(String(node.find_id))
	for node in level.get_tree().get_nodes_in_group(GROUP_PLACED_VABO):
		if level.is_ancestor_of(node):
			_placed_vabo[str(node.get_path())] = node.get_placed_vabo()
	# Счёт пройденной ступени уже не меняется; в старых сохранениях есть только «всего»
	if not is_visit_spent() or not stats["ranks"].has(str(echo_rank)):
		var total := 0
		for id in _placed_vabo:
			total += _placed_vabo[id]
		stats["ranks"].get_or_add(str(echo_rank), {})["total"] = total
	_recount_vabo()


func _recount_vabo() -> void:
	if _placed_vabo.is_empty() or is_visit_spent():
		return
	var found := 0
	for id in _placed_vabo:
		if is_pickup_collected(id):
			found += _placed_vabo[id]
	_stats_of(current_level_path)["ranks"][str(echo_rank)]["vabo"] = found


func _stats_of(level_path: String) -> Dictionary:
	return level_stats.get_or_add(level_path, {"finds": [], "ranks": {}})


## Арены, печати и алтари в Эхе проходятся заново: у захода свой счёт
func visit_id(id: StringName) -> StringName:
	return id if echo_rank == 0 or id.is_empty() else StringName(ECHO_ID + id)


func mark_pickup_collected(id: String) -> void:
	if not id.is_empty() and not collected_pickup_ids.has(id):
		collected_pickup_ids.append(id)
		_recount_vabo()


func is_pickup_collected(id: String) -> bool:
	return collected_pickup_ids.has(id)


func mark_monster_seen(id: StringName) -> void:
	if not id.is_empty() and not is_monster_seen(id):
		seen_monsters.append(String(id))
		monster_seen.emit(id)


func is_monster_seen(id: StringName) -> bool:
	return seen_monsters.has(String(id))


func create_snapshot() -> Dictionary:
	var own_abilities := abilities.duplicate(true)
	for key: String in _lent_abilities:
		own_abilities[key] = false
	return {
		"current_vabo": current_vabo,
		"max_health": max_health,
		"abilities": own_abilities,
		"sword_equipped": sword_equipped,
		"weapon": String(weapon),
		"sword_skin": sword_skin,
		"upgrades": upgrades.duplicate(),
		"completed_persistent_ids": completed_persistent_ids.duplicate(),
		"collected_pickup_ids": collected_pickup_ids.duplicate(),
		"seen_monsters": seen_monsters.duplicate(),
		"trial_times": trial_times.duplicate(),
		"current_level_path": current_level_path,
		"active_checkpoint_id": active_checkpoint_id,
		"echo_rank": echo_rank,
		"level_clears": level_clears.duplicate(),
		"level_stats": level_stats.duplicate(true),
		"visit_vabo": visit_vabo,
	}


func apply_snapshot(snapshot: Dictionary) -> void:
	current_vabo = maxi(int(snapshot.get("current_vabo", 0)), 0)
	max_health = maxf(
		float(snapshot.get("max_health", DEFAULT_MAX_HEALTH)),
		1.0
	)

	abilities = DEFAULT_ABILITIES.duplicate(true)
	_lent_abilities.clear()
	var saved_abilities: Variant = snapshot.get("abilities", {})
	if saved_abilities is Dictionary:
		for key: String in DEFAULT_ABILITIES:
			if saved_abilities.has(key):
				abilities[key] = bool(saved_abilities[key])
			elif key == "punch":
				abilities[key] = true # Сохранение из времён, когда Тико бил с рождения

	sword_equipped = bool(snapshot.get("sword_equipped", false))
	var saved_weapon := StringName(str(snapshot.get("weapon", weapon)))
	if saved_weapon in WEAPONS:
		weapon = saved_weapon
	sword_skin = bool(snapshot.get("sword_skin", false))

	upgrades.clear()
	var saved_upgrades: Variant = snapshot.get("upgrades", {})
	if saved_upgrades is Dictionary:
		for id: StringName in UPGRADES:
			var level := clampi(int(saved_upgrades.get(String(id), 0)), 0, UPGRADES[id]["prices"].size())
			if level > 0:
				upgrades[id] = level
		_convert_old_slam(saved_upgrades)

	completed_persistent_ids.clear()
	var saved_ids: Variant = snapshot.get("completed_persistent_ids", [])
	if saved_ids is Array:
		for value: Variant in saved_ids:
			var id := String(value)
			if not id.is_empty() and not completed_persistent_ids.has(id):
				completed_persistent_ids.append(id)
	if completed_persistent_ids.has("level03_meeting_glide"):
		abilities["glide"] = true # Раньше парение давали только на уровень 3

	collected_pickup_ids.clear()
	var saved_pickups: Variant = snapshot.get("collected_pickup_ids", [])
	if saved_pickups is Array:
		for value: Variant in saved_pickups:
			mark_pickup_collected(String(value))

	trial_times.clear()
	var saved_times: Variant = snapshot.get("trial_times", {})
	if saved_times is Dictionary:
		for id: String in saved_times:
			trial_times[id] = float(saved_times[id])

	seen_monsters.clear()
	var saved_monsters: Variant = snapshot.get("seen_monsters", [])
	if saved_monsters is Array:
		for value: Variant in saved_monsters:
			if not seen_monsters.has(String(value)):
				seen_monsters.append(String(value))

	current_level_path = String(snapshot.get("current_level_path", ""))
	active_checkpoint_id = String(snapshot.get("active_checkpoint_id", ""))
	echo_rank = clampi(int(snapshot.get("echo_rank", 0)), 0, MAX_ECHO)
	level_clears.clear()
	var saved_clears: Variant = snapshot.get("level_clears", {})
	for level in LEVELS.LEVELS:
		var clears := int(saved_clears.get(level["path"], 0)) if saved_clears is Dictionary else 0
		if clears == 0 and completed_persistent_ids.has(level["complete_id"]):
			clears = 1 # Сохранение из времён до Эха
		if clears > 0:
			level_clears[level["path"]] = clampi(clears, 1, MAX_ECHO + 1)
	_apply_level_stats(snapshot.get("level_stats", {}))
	visit_vabo = int(snapshot.get("visit_vabo", 0))
	vabo_changed.emit(current_vabo)


# В старых сохранениях счёта нет, а JSON превращает целые в дробные
func _apply_level_stats(saved: Variant) -> void:
	level_stats.clear()
	_placed_vabo.clear()
	if not saved is Dictionary:
		return
	for path: String in saved:
		if LEVELS.index_of(path) < 0 or not saved[path] is Dictionary:
			continue
		var stats := _stats_of(path)
		for key in ["last", "last_rank"]:
			if saved[path].has(key):
				stats[key] = maxi(int(saved[path][key]), 0)
		var finds: Variant = saved[path].get("finds")
		if finds is Array:
			for id: Variant in finds:
				stats["finds"].append(String(id))
		var ranks: Variant = saved[path].get("ranks")
		if ranks is Dictionary:
			for rank: String in ranks:
				if ranks[rank] is Dictionary:
					stats["ranks"][rank] = {}
					for key in ["vabo", "total"]:
						if ranks[rank].has(key):
							stats["ranks"][rank][key] = maxi(int(ranks[rank][key]), 0)


# Три прежних улучшения удара стали одним: уровень — лучший из трёх, переплата возвращается.
# Считается от файла, а новый снимок прежних записей не содержит: второй раз Вабо не вернутся
func _convert_old_slam(saved_upgrades: Dictionary) -> void:
	if saved_upgrades.has("slam"):
		return
	var level := 0
	var spent := 0
	for id in OLD_SLAM_PRICES:
		var old_level := clampi(int(saved_upgrades.get(id, 0)), 0, OLD_SLAM_PRICES[id].size())
		level = maxi(level, old_level)
		for i in old_level:
			spent += OLD_SLAM_PRICES[id][i]
	if level == 0:
		return
	upgrades[&"slam"] = level
	for i in level:
		spent -= UPGRADES[&"slam"]["prices"][i]
	current_vabo += maxi(spent, 0)
