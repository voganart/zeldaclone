@tool
extends Node3D

## Морская свинка: окраска выбирает картинку и вид шерсти. Замысел — docs/design/GUINEA_PIGS.md.

enum Coat { BELT, CHOCO, SILVER, ROSE, GOLD, CURLY }

const MATERIALS: Array[Material] = [
	preload("res://entities/npc/guinea_pig/coat_belt.tres"),
	preload("res://entities/npc/guinea_pig/coat_choco.tres"),
	preload("res://entities/npc/guinea_pig/coat_silver.tres"),
	preload("res://entities/npc/guinea_pig/coat_rose.tres"),
	preload("res://entities/npc/guinea_pig/coat_gold.tres"),
	preload("res://entities/npc/guinea_pig/coat_curly.tres"),
]
const SHAPES: Dictionary[Coat, StringName] = {Coat.SILVER: &"Long", Coat.GOLD: &"Tuft", Coat.CURLY: &"Curl"}

const HABITS: Array[StringName] = [&"look", &"wash_paw", &"wash", &"groom"]

@export var coat: Coat = Coat.BELT:
	set(value):
		coat = value
		if is_node_ready():
			_refresh()
@export var habits := true ## Сама стоит, оглядывается и умывается. Выключить, если клипы ставит другой скрипт

@onready var _anims: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	_refresh()
	if habits and not Engine.is_editor_hint():
		_live()


func _live() -> void:
	while habits and is_inside_tree():
		_anims.play(&"idle")
		await get_tree().create_timer(randf_range(2.5, 6.0), false).timeout
		if habits and is_inside_tree():
			_anims.play(HABITS.pick_random())
			await _anims.animation_finished


func _refresh() -> void:
	for part: MeshInstance3D in $Model/Skeleton3D.get_children():
		part.visible = part.name == SHAPES.get(coat, &"Smooth")
		part.material_override = MATERIALS[coat]
