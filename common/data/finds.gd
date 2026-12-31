extends RefCounted

## Находки: вещи людей и Вабиты. id — это и запись в сохранении, и ключ текста, и имя файлов.
## Новая находка: строка здесь, рисунок (tools/comfyui/gen_bestiary.py), модель (tools/blender/gen_finds.py),
## тексты <id> и <id>_about. На уровне — сцена entities/interactive/Find или поле find_id у сундука.

## По уровням, в порядке уровней: так листается вкладка книжки
const BY_LEVEL: Array[Array] = [
	[&"find_key", &"find_hairpin", &"find_yarn", &"find_rolling_pin", &"find_spoon", &"find_todo", &"find_clothespin"],
	[&"find_bottle_letter", &"find_watering_can", &"find_rubber_boot"],
	[&"find_feather_pen", &"find_whistle", &"find_egg_cup"],
	[&"find_broken_tongs", &"find_amulet_mold", &"find_burnt_glove"],
	[&"find_mitten", &"find_neighbour_book", &"find_frozen_teapot"],
	[&"find_mushroom_basket", &"find_firefly_jar", &"find_slipper"],
	[&"find_child_drawing", &"find_miner_lamp", &"find_miner_diary"],
	[&"find_toy_horse", &"find_newspaper", &"find_wall_clock"],
	[&"find_music_box", &"find_spring_key", &"find_glasses"],
]
## Ступень Эха, с которой вещь лежит на уровне. Нет записи — лежит всегда
const RANKS: Dictionary[StringName, int] = {
	&"find_clothespin": 3,
}
## Цвет ступени: обычная, Эхо I, II, III
const COLORS: Array[Color] = [Color(0.62, 0.65, 0.7), Color(0.33, 0.78, 0.36), Color(0.64, 0.36, 0.95), Color(1.0, 0.7, 0.08)]
## Собраны все эти вещи — первую можно носить вместо меча
const SWORD_SKIN := &"find_rolling_pin"
const SWORD_SKIN_SET: Array[StringName] = [
	&"find_rolling_pin", &"find_key", &"find_hairpin", &"find_yarn", &"find_spoon", &"find_todo", &"find_clothespin",
]
const PALETTE_TEXTURE := preload("res://assets/_master/MasterTexture_v2.png")
const MODELS := "res://assets/models/environment/finds/%s.glb"
const PORTRAITS: Dictionary[StringName, Texture2D] = {
	&"find_key": preload("res://assets/ui/finds/find_key.png"),
	&"find_hairpin": preload("res://assets/ui/finds/find_hairpin.png"),
	&"find_yarn": preload("res://assets/ui/finds/find_yarn.png"),
	&"find_rolling_pin": preload("res://assets/ui/finds/find_rolling_pin.png"),
	&"find_spoon": preload("res://assets/ui/finds/find_spoon.png"),
	&"find_todo": preload("res://assets/ui/finds/find_todo.png"),
	&"find_clothespin": preload("res://assets/ui/finds/find_clothespin.png"),
	&"find_bottle_letter": preload("res://assets/ui/finds/find_bottle_letter.png"),
	&"find_watering_can": preload("res://assets/ui/finds/find_watering_can.png"),
	&"find_rubber_boot": preload("res://assets/ui/finds/find_rubber_boot.png"),
	&"find_feather_pen": preload("res://assets/ui/finds/find_feather_pen.png"),
	&"find_whistle": preload("res://assets/ui/finds/find_whistle.png"),
	&"find_egg_cup": preload("res://assets/ui/finds/find_egg_cup.png"),
	&"find_broken_tongs": preload("res://assets/ui/finds/find_broken_tongs.png"),
	&"find_amulet_mold": preload("res://assets/ui/finds/find_amulet_mold.png"),
	&"find_burnt_glove": preload("res://assets/ui/finds/find_burnt_glove.png"),
	&"find_mitten": preload("res://assets/ui/finds/find_mitten.png"),
	&"find_neighbour_book": preload("res://assets/ui/finds/find_neighbour_book.png"),
	&"find_frozen_teapot": preload("res://assets/ui/finds/find_frozen_teapot.png"),
	&"find_mushroom_basket": preload("res://assets/ui/finds/find_mushroom_basket.png"),
	&"find_firefly_jar": preload("res://assets/ui/finds/find_firefly_jar.png"),
	&"find_slipper": preload("res://assets/ui/finds/find_slipper.png"),
	&"find_child_drawing": preload("res://assets/ui/finds/find_child_drawing.png"),
	&"find_miner_lamp": preload("res://assets/ui/finds/find_miner_lamp.png"),
	&"find_miner_diary": preload("res://assets/ui/finds/find_miner_diary.png"),
	&"find_toy_horse": preload("res://assets/ui/finds/find_toy_horse.png"),
	&"find_newspaper": preload("res://assets/ui/finds/find_newspaper.png"),
	&"find_wall_clock": preload("res://assets/ui/finds/find_wall_clock.png"),
	&"find_music_box": preload("res://assets/ui/finds/find_music_box.png"),
	&"find_spring_key": preload("res://assets/ui/finds/find_spring_key.png"),
	&"find_glasses": preload("res://assets/ui/finds/find_glasses.png"),
}


static func rank_of(id: StringName) -> int:
	return RANKS.get(id, 0)


static func color_of(id: StringName) -> Color:
	return COLORS[rank_of(id)]


## Та же палитра, но вещь сама мягко светится: золотые находки и облик оружия
static func make_glow_material(tint: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = PALETTE_TEXTURE
	material.roughness = 0.8
	material.emission_enabled = true
	material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	material.emission = tint
	material.emission_texture = PALETTE_TEXTURE
	material.emission_energy_multiplier = energy
	return material


static func name_key(id: StringName) -> String:
	return id


static func about_key(id: StringName) -> String:
	return "%s_about" % id
