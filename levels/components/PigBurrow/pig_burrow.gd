extends Node3D

## Норка в хабе: вход в бонус со свинками (docs/design/GUINEA_PIGS.md). Рядом сидят те, кого уже нашли.
## Без первой свинки норки нет вовсе. need_level вместо свинок: норка появляется, когда этот уровень пройден.

const PIG := preload("res://entities/npc/guinea_pig/guinea_pig.tscn")
const LOOK := preload("res://levels/components/Blockout/common710/look.gd")
const EARTH := Color("#7a5238")
const EARTH_DARK := Color("#2b1b16")
const GRASS := Color("#6f9a45")

@export_file("*.tscn") var sublevel: String
@export var prompt := &"burrow_feed"
@export var pigs: Array[StringName] ## Клады нюхачей: сколько выкопано, столько свинок у норки
@export var coats: Array[int] = [0, 3, 4] ## Окраски по порядку, см. guinea_pig.gd
@export_file("*.tscn") var need_level: String
@export var pig_scale := 1.0

var _leaving := false

@onready var _area: InteractionArea = $InteractionArea


func _ready() -> void:
	var found: Array[int] = []
	for i in pigs.size():
		if PlayerData.is_persistent_id_complete(pigs[i]):
			found.append(coats[i])
	if not need_level.is_empty() and PlayerData.level_clears.has(need_level):
		found.append(coats[0])
	if found.is_empty():
		queue_free()
		return
	_build()
	for i in found.size():
		var pig := PIG.instantiate()
		pig.coat = found[i]
		pig.scale = Vector3.ONE * pig_scale
		add_child(pig)
		var turn := deg_to_rad(-62.0 + 62.0 * i) if pigs.size() > 1 else deg_to_rad(-58.0)
		pig.position = Vector3(sin(turn), 0, cos(turn)) * (1.75 + 0.5 * (pig_scale - 1.0))
		pig.rotation.y = turn * 0.6
	_area.interact_callable = _use
	if found.size() >= pigs.size():
		_area.set_prompt("interact", prompt)
	else:
		_area.set_prompt("", tr("burrow_count") % [found.size(), pigs.size()])
		_area.interact_callable = Callable()


func _use() -> void:
	if _leaving or SceneManager.is_transitioning():
		return
	_leaving = true
	SceneManager.change_scene_with_loading(sublevel)


func _build() -> void:
	var heap := SphereMesh.new()
	heap.radius = 1.25
	heap.height = 1.7
	heap.radial_segments = 14
	heap.rings = 6
	LOOK.add(self, heap, Vector3(0, 0.05, -0.5), LOOK.paint(EARTH))
	var turf := SphereMesh.new()
	turf.radius = 1.1
	turf.height = 1.1
	turf.radial_segments = 12
	turf.rings = 5
	LOOK.add(self, turf, Vector3(0, 0.46, -0.62), LOOK.paint(GRASS))
	var hole := SphereMesh.new()
	hole.radius = 0.62
	hole.height = 1.24
	hole.radial_segments = 14
	hole.rings = 8
	var dark := LOOK.add(self, hole, Vector3(0, 0.2, 0.32), LOOK.paint(EARTH_DARK))
	dark.scale = Vector3(1, 1, 0.6)
