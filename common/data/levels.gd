extends RefCounted

## Уровни по порядку. Новый уровень — одна строка здесь: портал в хабе, полки лавки и «Эхо» возьмут его сами.
## prizes — Вабо за первое прохождение: обычное, Эхо I, II, III
## needs — какие ступени (купленный уровень в PlayerData.UPGRADES) просит обычный проход, Эхо I, II, III; план — docs/design/PROGRESS.md
## picture — рисунок для книги (tools/comfyui/gen_bestiary.py)

## Черновик для уровней 3–10, как и их награды: автор ещё не решал
const DRAFT_NEEDS: Array[Dictionary] = [{}, {&"dash_distance": 1}, {&"dash_distance": 2, &"slam": 1}, {&"dash_distance": 2, &"slam": 2, &"roll": 2}]

const LEVELS: Array[Dictionary] = [
	{
		"path": "res://levels/Level_01.tscn",
		"name": "level_name_level_01",
		"complete_id": "level_01_complete",
		"prizes": [15, 30, 50, 70],
		"needs": [{}, {&"slam": 1}, {&"slam": 2, &"dash_distance": 1}, {&"slam": 2, &"dash_distance": 2}],
		"picture": preload("res://assets/ui/levels/level_01.png"),
	},
	{
		"path": "res://levels/Level_02_SunkenGardens.tscn",
		"name": "level_name_level_02_sunkengardens",
		"complete_id": "level_02_complete",
		"prizes": [25, 50, 80, 110],
		"needs": [{}, {&"dash_distance": 1}, {&"dash_distance": 2, &"roll": 1}, {&"dash_distance": 2, &"slam": 2, &"roll": 2}],
		"picture": preload("res://assets/ui/levels/level_02.png"),
	},
	{
		"path": "res://levels/Level_03_Windhive.tscn",
		"name": "level_name_level_03_windhive",
		"complete_id": "level_03_complete",
		"prizes": [35, 70, 105, 140],
		"needs": DRAFT_NEEDS,
		"picture": preload("res://assets/ui/levels/level_03.png"),
	},
	{
		"path": "res://levels/Level_04_AshForge.tscn",
		"name": "level_name_level_04_ashforge",
		"complete_id": "level_04_complete",
		"prizes": [45, 90, 135, 180],
		"needs": DRAFT_NEEDS,
		"picture": preload("res://assets/ui/levels/level_04.png"),
	},
	{
		"path": "res://levels/Level_05_FrozenSpires.tscn",
		"name": "level_name_level_05_frozenspires",
		"complete_id": "level_05_complete",
		"prizes": [55, 110, 165, 220],
		"needs": DRAFT_NEEDS,
		"picture": preload("res://assets/ui/levels/level_05.png"),
	},
	{
		"path": "res://levels/Level_06_MushroomForest.tscn",
		"name": "level_name_level_06_mushroomforest",
		"complete_id": "level_06_complete",
		"prizes": [65, 130, 195, 260],
		"needs": DRAFT_NEEDS,
		"picture": preload("res://assets/ui/levels/level_06.png"),
	},
	{
		"path": "res://levels/Level_07_CrystalCaves.tscn",
		"name": "level_name_level_07_crystalcaves",
		"complete_id": "level_07_complete",
		"prizes": [75, 150, 225, 300],
		"needs": DRAFT_NEEDS,
		"picture": preload("res://assets/ui/levels/level_07.png"),
	},
	{
		"path": "res://levels/Level_08_GhostTown.tscn",
		"name": "level_name_level_08_ghosttown",
		"complete_id": "level_08_complete",
		"prizes": [85, 170, 255, 340],
		"needs": DRAFT_NEEDS,
		"picture": preload("res://assets/ui/levels/level_08.png"),
	},
	{
		"path": "res://levels/Level_09_ClockworkGraveyard.tscn",
		"name": "level_name_level_09_clockworkgraveyard",
		"complete_id": "level_09_complete",
		"prizes": [95, 190, 285, 380],
		"needs": DRAFT_NEEDS,
		"picture": preload("res://assets/ui/levels/level_09.png"),
	},
	{
		"path": "res://levels/Level_10_Core.tscn",
		"name": "level_name_level_10_core",
		"complete_id": "level_10_complete",
		"prizes": [105, 210, 315, 420],
		"needs": DRAFT_NEEDS,
		"picture": preload("res://assets/ui/levels/level_10.png"),
	},
]


static func index_of(path: String) -> int:
	return LEVELS.find_custom(func(level: Dictionary) -> bool: return level["path"] == path)
