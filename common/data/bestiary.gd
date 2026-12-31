class_name Bestiary
extends RefCounted

## Чудовища дневника. Новое: строка здесь, рисунок (tools/comfyui/gen_bestiary.py), тексты
## bestiary_<id> и bestiary_<id>_about, а в сцене врага — bestiary_id и группа GROUP.

const GROUP := &"bestiary" ## Кто может открыть страницу: узлы с полем bestiary_id
## id -> рисунок; порядок строк — порядок на странице
const PORTRAITS: Dictionary[StringName, Texture2D] = {
	&"gogo_runt": preload("res://assets/ui/bestiary/gogo_runt.png"),
	&"gogolaec": preload("res://assets/ui/bestiary/gogolaec.png"),
	&"ancient_guardian": preload("res://assets/ui/bestiary/ancient_guardian.png"),
	&"night_spirit": preload("res://assets/ui/bestiary/night_spirit.png"),
	&"piranha": preload("res://assets/ui/bestiary/piranha.png"),
	&"armored_gogolaec": preload("res://assets/ui/bestiary/armored_gogolaec.png"),
	&"bubulaec": preload("res://assets/ui/bestiary/bubulaec.png"),
	&"shmyakalaec": preload("res://assets/ui/bestiary/shmyakalaec.png"),
	&"vyukolaec": preload("res://assets/ui/bestiary/vyukolaec.png"),
	&"flower_boss": preload("res://assets/ui/bestiary/flower_boss.png"),
	&"zhuzhulaec": preload("res://assets/ui/bestiary/zhuzhulaec.png"),
	&"acorn": preload("res://assets/ui/bestiary/acorn.png"),
	&"blower": preload("res://assets/ui/bestiary/blower.png"),
	&"queen_boss": preload("res://assets/ui/bestiary/queen_boss.png"),
	&"titan": preload("res://assets/ui/bestiary/titan.png"),
	&"frozen_keeper": preload("res://assets/ui/bestiary/frozen_keeper.png"),
	&"old_mushroom": preload("res://assets/ui/bestiary/old_mushroom.png"),
	&"echo_shade": preload("res://assets/ui/bestiary/echo_shade.png"),
	&"shadow_tiko": preload("res://assets/ui/bestiary/shadow_tiko.png"),
	&"clockwork_golem": preload("res://assets/ui/bestiary/clockwork_golem.png"),
	&"void_echo": preload("res://assets/ui/bestiary/void_echo.png"),
}


## Значки на странице: красная стрелка вниз — слабость, синяя вверх — стойкость.
## Только то, что правда в бою: обычный удар не прерывает гоголайца, Мраколайца берёт лишь удар после фонаря
const STRONG: Dictionary[StringName, Array] = {
	&"gogo_runt": ["slam"],
	&"gogolaec": ["combo", "slam"],
	&"ancient_guardian": ["combo", "slam"],
	&"night_spirit": ["lantern"],
	&"armored_gogolaec": ["combo", "slam"],
	&"bubulaec": ["slam"],
	&"vyukolaec": ["combo", "slam"],
	&"flower_boss": ["sword"],
	&"acorn": ["slam"],
	&"titan": ["slam", "hammer"],
	&"frozen_keeper": ["sword", "hammer"],
	&"old_mushroom": ["slam"],
	&"shadow_tiko": ["slam"],
	&"clockwork_golem": ["hammer"],
	&"void_echo": ["slam"],
}
const WEAK: Dictionary[StringName, Array] = {
	&"gogolaec": ["fists"],
	&"ancient_guardian": ["fists"],
	&"armored_gogolaec": ["fists"],
	&"night_spirit": ["fists", "sword"],
}
const ICONS: Dictionary[String, Texture2D] = {
	"fists": preload("res://assets/ui/diary/fists.png"),
	"combo": preload("res://assets/ui/diary/fists.png"),
	"slam": preload("res://assets/ui/diary/ground_slam.png"),
	"sword": preload("res://assets/ui/diary/sword.png"),
	"hammer": preload("res://assets/ui/diary/hammer.png"),
	"lantern": preload("res://assets/ui/diary/lantern.png"),
}


static func name_key(id: StringName) -> String:
	return "bestiary_%s" % id


static func about_key(id: StringName) -> String:
	return "bestiary_%s_about" % id
