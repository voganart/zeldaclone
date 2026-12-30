extends RefCounted

## Уровни по порядку. Новый уровень — одна строка здесь: портал в хабе, полки лавки и «Эхо» возьмут его сами.
## prizes — Вабо за первое прохождение: обычное, Эхо I, II, III

const LEVELS: Array[Dictionary] = [
	{
		"path": "res://levels/Level_01.tscn",
		"name": "level_name_level_01",
		"complete_id": "level_01_complete",
		"prizes": [15, 30, 50, 70],
	},
	{
		"path": "res://levels/Level_02_SunkenGardens.tscn",
		"name": "level_name_level_02_sunkengardens",
		"complete_id": "level_02_complete",
		"prizes": [25, 50, 80, 110],
	},
]


static func index_of(path: String) -> int:
	return LEVELS.find_custom(func(level: Dictionary) -> bool: return level["path"] == path)
