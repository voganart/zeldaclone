extends RefCounted

## Точки проверки для панели F10: уровень → место. Новый уровень — ещё один словарь в LEVELS.
## Уровень: name, path, echo — есть ли у него Эхо, before — что Тико умеет до уровня,
## learn — чему учится на нём по порядку. Ступени для Эха берутся из needs в levels.gd.
## Место: name; checkpoint — точка сохранения, где появиться; learned — сколько из learn уже умеет на обычном проходе;
## node и offset — встать у узла, а не у точки; done — что уже пройдено (id арен и дверей); phase — фаза босса;
## path — отдельная сцена вместо уровня; sublevel — подуровень этого уровня; min_rank — с какого Эха место есть; clears — сколько уровней пройдено (для хаба).
## group: 0 — точка сохранения, 1 — босс, 2 — отдельное место.

const LEVEL_01 := "res://levels/Level_01.tscn"
const LEVEL_02 := "res://levels/Level_02_SunkenGardens.tscn"
const LEVEL_03 := "res://levels/Level_03_Windhive.tscn"
const LEVEL_04 := "res://levels/Level_04_AshForge.tscn"
const LEVEL_05 := "res://levels/Level_05_FrozenSpires.tscn"
const LEVEL_06 := "res://levels/Level_06_MushroomForest.tscn"
const LEVEL_07 := "res://levels/Level_07_CrystalCaves.tscn"
const LEVEL_08 := "res://levels/Level_08_GhostTown.tscn"
const LEVEL_09 := "res://levels/Level_09_ClockworkGraveyard.tscn"
const LEVEL_10 := "res://levels/Level_10_Core.tscn"
const HUB := "res://levels/Hub.tscn"
const QUEEN_ARENA := "res://levels/test_level/QueenArenaTest.tscn"
const BASIC: Array[StringName] = [&"punch", &"roll_ability", &"double_jump", &"3_hit_combo", &"air_dash", &"ground_slam"]
const AFTER_HOME: Array[StringName] = BASIC + [&"lantern"] ## Фонарь даёт Хранитель при первой встрече
const AFTER_NEST: Array[StringName] = AFTER_HOME + [&"sword", &"hammer", &"glide", &"yarn"] ## Уровни 4–10: пока блокинг
const ARENA_01 := "Island8_Arena/BattleArena"

const LEVELS: Array[Dictionary] = [
	{
		"name": "level_name_level_01", "path": LEVEL_01, "echo": true, "before": [], "learn": BASIC,
		"places": [
			{"name": "place_start", "learned": 0},
			{"name": "place_01_crates", "checkpoint": "level_01_after_crates", "learned": 1},
			{"name": "place_01_labyrinth", "checkpoint": "level_01_obstacles", "learned": 2},
			{"name": "place_01_split", "checkpoint": "level_01_split", "learned": 3},
			{"name": "place_01_guards", "checkpoint": "level_01_zone04", "learned": 3},
			{"name": "place_01_terrace", "checkpoint": "level_01_terrace", "learned": 4},
			{"name": "place_01_cliff", "checkpoint": "level_01_platforms", "learned": 4},
			{"name": "place_01_ledge", "checkpoint": "level_01_dash_ledge", "learned": 5},
			{"name": "place_arena", "checkpoint": "level_01_arena_gate", "learned": 5},
			{"name": "place_01_after", "checkpoint": "level_01_after_arena", "learned": 6, "done": ["level_01_arena"]},
			{"name": "place_guardian", "phase": 1, "group": 1, "checkpoint": "level_01_arena_gate", "learned": 5,
				"node": ARENA_01, "offset": Vector3(6.0, 0.4, 2.5), "done": ["level_01_arena_boss"]},
			{"name": "place_guardian", "phase": 2, "group": 1, "checkpoint": "level_01_arena_gate", "learned": 5,
				"node": ARENA_01, "offset": Vector3(6.0, 0.4, 2.5), "done": ["level_01_arena_boss"]},
			{"name": "place_guardian", "phase": 3, "group": 1, "checkpoint": "level_01_arena_gate", "learned": 5,
				"node": ARENA_01, "offset": Vector3(6.0, 0.4, 2.5), "done": ["level_01_arena_boss"]},
			{"name": "place_01_well", "group": 2, "min_rank": 1, "checkpoint": "level_01_arena_gate", "learned": 6,
				"node": "Island8_Arena/EchoWell", "offset": Vector3(3.5, 0.4, 2.0), "done": ["level_01_arena"]},
			{"name": "place_01_well_inside", "group": 2, "min_rank": 1, "checkpoint": "level_01_arena_gate", "learned": 6,
				"sublevel": "res://levels/Level_01_Well.tscn", "done": ["level_01_arena"]},
			{"name": "place_01_rings", "group": 2, "min_rank": 2, "checkpoint": "level_01_after_arena", "learned": 6,
				"node": "Island9_Gate/EchoRings", "offset": Vector3(1.5, 0.3, -2.5), "done": ["level_01_arena"]},
			{"name": "place_01_rings_inside", "group": 2, "min_rank": 2, "checkpoint": "level_01_after_arena", "learned": 6,
				"sublevel": "res://levels/Level_01_Rings.tscn", "done": ["level_01_arena"]},
			{"name": "place_01_seals", "group": 2, "checkpoint": "level_01_after_arena", "learned": 6,
				"sublevel": "res://levels/Level_01_Seals.tscn", "done": ["level_01_arena"]},
		],
	},
	{
		"name": "level_name_level_02_sunkengardens", "path": LEVEL_02, "echo": true, "before": AFTER_HOME, "learn": [&"sword"],
		"places": [
			{"name": "place_start", "learned": 0},
			{"name": "place_02_planters", "checkpoint": "level_02_planters", "learned": 0},
			{"name": "place_02_greenhouse", "checkpoint": "level_02_greenhouse", "learned": 0},
			{"name": "place_02_columns", "checkpoint": "level_02_columns", "learned": 1},
			{"name": "place_arena", "checkpoint": "level_02_arena_gate", "learned": 1},
			{"name": "place_flower", "phase": 1, "group": 1, "checkpoint": "level_02_arena_gate", "learned": 1,
				"node": "Zone_Arena/FlowerHall", "offset": Vector3(0.0, 0.5, 11.5), "done": ["level_02_arena"]},
			{"name": "place_flower", "phase": 2, "group": 1, "checkpoint": "level_02_arena_gate", "learned": 1,
				"node": "Zone_Arena/FlowerHall", "offset": Vector3(0.0, 0.5, 11.5), "done": ["level_02_arena", "level_02_flower_met"]},
			{"name": "place_flower", "phase": 3, "group": 1, "checkpoint": "level_02_arena_gate", "learned": 1,
				"node": "Zone_Arena/FlowerHall", "offset": Vector3(0.0, 0.5, 11.5), "done": ["level_02_arena", "level_02_flower_met"]},
			{"name": "place_02_lotus", "group": 2, "checkpoint": "level_02_greenhouse", "learned": 0,
				"node": "LotusPuzzle", "offset": Vector3(-2.6, 0.6, 4.6)},
			{"name": "place_02_sword", "group": 2, "checkpoint": "level_02_greenhouse", "learned": 0,
				"node": "SwordTrial", "offset": Vector3(0.0, 0.6, 1.5)},
		],
	},
	{
		"name": "level_name_level_03_windhive", "path": LEVEL_03, "echo": true, "before": AFTER_HOME + [&"sword"], "learn": [&"glide", &"yarn"],
		"places": [
			{"name": "place_start", "learned": 0},
			{"name": "place_03_halfway", "checkpoint": "level_03_halfway", "learned": 1},
			{"name": "place_03_top", "checkpoint": "level_03_before_arena", "learned": 2},
			{"name": "place_queen", "phase": 1, "group": 1, "path": QUEEN_ARENA, "learned": 2},
			{"name": "place_queen", "phase": 2, "group": 1, "path": QUEEN_ARENA, "learned": 2},
			{"name": "place_queen", "phase": 3, "group": 1, "path": QUEEN_ARENA, "learned": 2},
		],
	},
	{
		"name": "level_name_level_04_ashforge", "path": LEVEL_04, "echo": false, "before": AFTER_HOME + [&"sword", &"glide", &"yarn"], "learn": [&"hammer"],
		"places": [
			{"name": "place_start", "learned": 0},
			{"name": "place_04_names", "checkpoint": "level_04_names", "learned": 0},
			{"name": "place_04_upper", "checkpoint": "level_04_upper", "learned": 0, "done": ["level_04_sluice_1"]},
			{"name": "place_04_forge", "checkpoint": "level_04_forge", "learned": 0, "done": ["level_04_sluice_1", "level_04_sluice_2"]},
			{"name": "place_04_piles", "checkpoint": "level_04_forge", "learned": 1, "done": ["level_04_sluice_1", "level_04_sluice_2"]},
			{"name": "place_04_arena", "checkpoint": "level_04_before_arena", "learned": 1,
				"done": ["level_04_sluice_1", "level_04_sluice_2", "level_04_crust_gate", "level_04_piles"]},
			{"name": "place_titan", "phase": 1, "group": 1, "path": "res://levels/test_level/TitanTest.tscn", "learned": 1},
			{"name": "place_titan", "phase": 2, "group": 1, "path": "res://levels/test_level/TitanTest.tscn", "learned": 1},
			{"name": "place_titan", "phase": 3, "group": 1, "path": "res://levels/test_level/TitanTest.tscn", "learned": 1},
		],
	},
	{
		"name": "level_name_level_05_frozenspires", "path": LEVEL_05, "echo": false, "before": AFTER_NEST, "learn": [],
		"places": [
			{"name": "place_start", "learned": 0},
			{"name": "place_05_village", "checkpoint": "level_05_village", "learned": 0},
			{"name": "place_05_shelf", "checkpoint": "level_05_shelf", "learned": 0},
			{"name": "place_05_turn2", "checkpoint": "level_05_turn2", "learned": 0},
			{"name": "place_05_turn3", "checkpoint": "level_05_turn3", "learned": 0},
			{"name": "place_05_arena", "checkpoint": "level_05_before_arena", "learned": 0},
			{"name": "place_05_keeper", "phase": 1, "group": 1, "checkpoint": "level_05_before_arena", "learned": 0},
			{"name": "place_05_keeper", "phase": 2, "group": 1, "checkpoint": "level_05_before_arena", "learned": 0},
			{"name": "place_05_keeper", "phase": 3, "group": 1, "checkpoint": "level_05_before_arena", "learned": 0},
		],
	},
	{
		"name": "level_name_level_06_mushroomforest", "path": LEVEL_06, "echo": false, "before": AFTER_NEST, "learn": [],
		"places": [
			{"name": "place_start", "learned": 0},
			{"name": "place_06_sleepers", "checkpoint": "level_06_sleepers", "learned": 0},
			{"name": "place_06_log", "checkpoint": "level_06_log", "learned": 0},
			{"name": "place_06_trial", "checkpoint": "level_06_log", "learned": 0, "node": "Trial/LaneRoot", "offset": Vector3(-1.75, 2.3, 24.94)},
			{"name": "place_06_bell", "checkpoint": "level_06_bell", "learned": 0},
			{"name": "place_06_ring2", "checkpoint": "level_06_ring2", "learned": 0},
			{"name": "place_06_summit", "checkpoint": "level_06_summit", "learned": 0},
		],
	},
	{
		"name": "level_name_level_07_crystalcaves", "path": LEVEL_07, "echo": false, "before": AFTER_NEST, "learn": [],
		"places": [
			{"name": "place_start", "learned": 0},
			{"name": "place_07_echo", "checkpoint": "level_07_echo", "learned": 0},
			{"name": "place_07_west", "checkpoint": "level_07_west", "learned": 0},
			{"name": "place_07_song", "checkpoint": "level_07_song", "learned": 0},
			{"name": "place_07_fork", "checkpoint": "level_07_fork", "learned": 0},
			{"name": "place_07_two", "checkpoint": "level_07_two", "learned": 0},
			{"name": "place_07_vein", "checkpoint": "level_07_vein", "learned": 0},
			{"name": "place_07_arena", "checkpoint": "level_07_arena", "learned": 0},
			{"name": "place_07_shadow", "phase": 1, "group": 1, "checkpoint": "level_07_arena", "learned": 0},
			{"name": "place_07_shadow", "phase": 2, "group": 1, "checkpoint": "level_07_arena", "learned": 0},
			{"name": "place_07_shadow", "phase": 3, "group": 1, "checkpoint": "level_07_arena", "learned": 0},
		],
	},
	{
		"name": "level_name_level_08_ghosttown", "path": LEVEL_08, "echo": false, "before": AFTER_NEST, "learn": [],
		"places": [
			{"name": "place_start", "learned": 0},
			{"name": "place_08_street", "checkpoint": "level_08_pier", "learned": 0, "node": "Board", "offset": Vector3(5.0, 0.3, 8.0)},
			{"name": "place_08_west", "checkpoint": "level_08_west", "learned": 0},
			{"name": "place_08_roofs", "checkpoint": "level_08_roofs", "learned": 0},
			{"name": "place_08_east", "checkpoint": "level_08_east", "learned": 0},
			{"name": "place_08_square", "checkpoint": "level_08_square", "learned": 0},
			{"name": "place_08_gate", "checkpoint": "level_08_gate", "learned": 0},
			{"name": "place_08_home", "checkpoint": "level_08_home", "learned": 0},
		],
	},
	{
		"name": "level_name_level_09_clockworkgraveyard", "path": LEVEL_09, "echo": false, "before": AFTER_NEST, "learn": [],
		"places": [
			{"name": "place_start", "learned": 0},
			{"name": "place_09_yard", "checkpoint": "level_09_yard", "learned": 0},
			{"name": "place_09_shop", "checkpoint": "level_09_shop", "learned": 0},
			{"name": "place_09_lift", "checkpoint": "level_09_lift", "learned": 0},
			{"name": "place_09_combo", "checkpoint": "level_09_combo", "learned": 0,
				"done": ["level_09_key_press", "level_09_key_drift", "level_09_key_upper"]},
			{"name": "place_09_court", "checkpoint": "level_09_court", "learned": 0,
				"done": ["level_09_key_press", "level_09_key_drift", "level_09_key_upper"]},
			{"name": "place_09_table", "checkpoint": "level_09_table", "learned": 0,
				"done": ["level_09_key_press", "level_09_key_drift", "level_09_key_upper", "level_09_golem"]},
		],
	},
	{
		"name": "level_name_level_10_core", "path": LEVEL_10, "echo": false, "before": AFTER_NEST, "learn": [],
		"places": [
			{"name": "place_start", "learned": 0},
			{"name": "place_10_dash", "checkpoint": "level_10_dash", "learned": 0},
			{"name": "place_10_sword", "checkpoint": "level_10_sword", "learned": 0},
			{"name": "place_10_hall", "checkpoint": "level_10_hall", "learned": 0},
			{"name": "place_10_echo", "phase": 1, "group": 1, "checkpoint": "level_10_echo", "learned": 0},
			{"name": "place_10_echo", "phase": 2, "group": 1, "checkpoint": "level_10_echo", "learned": 0},
			{"name": "place_10_echo", "phase": 3, "group": 1, "checkpoint": "level_10_echo", "learned": 0},
			{"name": "place_10_heart", "checkpoint": "level_10_heart", "learned": 0},
		],
	},
	{
		"name": "level_name_hub", "path": HUB, "echo": false, "before": BASIC, "learn": [&"lantern", &"sword"],
		"places": [
			{"name": "place_hub_first", "clears": 1, "learned": 0},
			{"name": "place_hub_second", "clears": 2, "learned": 2, "vabo": 300, "done": ["hub_keeper_film", "hub_keeper_present"]},
			{"name": "place_hub_high", "clears": 9, "learned": 2, "vabo": 300, "done": ["hub_keeper_film", "hub_keeper_present"]},
		],
	},
	{
		"name": "place_tests", "path": "", "echo": false, "before": AFTER_HOME, "learn": [&"sword"],
		"places": [
			{"name": "level_name_playground", "path": "res://levels/test_level/playground.tscn", "learned": 1},
			{"name": "place_02_sword", "path": "res://levels/test_level/sword_trial.tscn", "learned": 0},
			{"name": "place_yarn", "path": "res://levels/test_level/YarnTest.tscn", "learned": 1},
			{"name": "place_plunge", "path": "res://levels/test_level/PlungeTest.tscn", "learned": 1},
			{"name": "place_hammer", "path": "res://levels/test_level/HammerTest.tscn", "learned": 1},
			{"name": "place_pigs", "path": "res://levels/Bonus_PigFeeding.tscn", "learned": 1},
			{"name": "place_pig_ride", "path": "res://levels/Bonus_PigRide.tscn", "learned": 1},
			{"name": "place_pig_dig", "path": "res://levels/test_level/PigDigTest.tscn", "learned": 1},
			{"name": "place_traps", "path": "res://levels/test_level/TrapTest.tscn", "learned": 1},
			{"name": "place_ai_arena", "path": "res://levels/test_level/ai_test_arena.tscn", "learned": 1},
		],
	},
]


## Место, которому принадлежит точка сохранения: [номер, ключ названия] или пусто
static func find_checkpoint(level_path: String, checkpoint_id: String) -> Array:
	for level in LEVELS:
		if level["path"] != level_path:
			continue
		for i in level["places"].size():
			var place: Dictionary = level["places"][i]
			if place.get("group", 0) == 0 and place.get("checkpoint", "") == checkpoint_id:
				return [i + 1, place["name"]]
	return []
