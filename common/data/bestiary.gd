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
}


## Чем бить лучше и чем почти без толку. Подписи — bestiary_by_<ключ>.
## Когда появятся меч и булава: гоголайцу и Стражу лучше всего булава, цветку — меч
const STRONG: Dictionary[StringName, Array] = {
	&"gogo_runt": ["fists", "slam"],
	&"gogolaec": ["combo", "slam"],
	&"ancient_guardian": ["combo", "slam"],
	&"night_spirit": ["lantern"],
}
const WEAK: Dictionary[StringName, Array] = {
	&"night_spirit": ["fists"],
}


static func name_key(id: StringName) -> String:
	return "bestiary_%s" % id


static func about_key(id: StringName) -> String:
	return "bestiary_%s_about" % id
