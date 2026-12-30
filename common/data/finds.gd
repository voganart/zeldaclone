extends RefCounted

## Находки: вещи людей и Вабиты. id — это и запись в сохранении, и ключ текста, и имя файлов.
## Новая находка: строка здесь, рисунок (tools/comfyui/gen_bestiary.py), модель (tools/blender/gen_finds.py),
## тексты <id> и <id>_about. На уровне — сцена entities/interactive/Find или поле find_id у сундука.

const MODELS := "res://assets/models/environment/finds/%s.glb"
const PORTRAITS: Dictionary[StringName, Texture2D] = {
	&"find_key": preload("res://assets/ui/finds/find_key.png"),
	&"find_hairpin": preload("res://assets/ui/finds/find_hairpin.png"),
	&"find_yarn": preload("res://assets/ui/finds/find_yarn.png"),
	&"find_rolling_pin": preload("res://assets/ui/finds/find_rolling_pin.png"),
	&"find_spoon": preload("res://assets/ui/finds/find_spoon.png"),
	&"find_todo": preload("res://assets/ui/finds/find_todo.png"),
}


static func name_key(id: StringName) -> String:
	return id


static func about_key(id: StringName) -> String:
	return "%s_about" % id
