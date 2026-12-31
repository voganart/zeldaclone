extends Node3D

## Кольцо на уровне, вход на дорогу колец (docs/design/PROGRESS.md): Эхо II и сильнее, нужен рывок II.
## Сама дорога — levels/Level_01_Rings.tscn, road_level.gd. На слабом проходе кольцо видно, но оно молчит.

const COLOR_READY := Color(0.45, 0.95, 1.0, 0.95)
const COLOR_WEAK := Color(1.0, 0.45, 0.3, 0.6)
const COLOR_ASLEEP := Color(0.6, 0.65, 0.8, 0.22)
const MESSAGE_GAP := 2.0

@export_file("*.tscn") var sublevel := "res://levels/Level_01_Rings.tscn"
@export var from_rank := 2
@export var need_level := 1 ## Купленных улучшений рывка: 1 — это рывок II
@export var persistent_id: StringName = &"level_01_rings"

var _busy := false
var _message_at := -INF
var _asleep_line := 0
var _paint: StandardMaterial3D

@onready var _ring: Area3D = $Ring


func _ready() -> void:
	add_to_group("sublevel_doors")
	var mesh: MeshInstance3D = _ring.get_node("Mesh")
	_paint = mesh.material_override.duplicate()
	mesh.material_override = _paint
	_ring.body_entered.connect(_on_entered)
	_refresh()


func get_spawn_transform() -> Transform3D:
	return $Return.global_transform


func _is_done() -> bool:
	return SaveManager.is_persistent_id_complete(PlayerData.visit_id(persistent_id))


func _is_strong() -> bool:
	return PlayerData.get_upgrade_level(&"dash_distance") >= need_level


func _refresh() -> void:
	if PlayerData.echo_rank < from_rank or _is_done():
		_paint.albedo_color = COLOR_ASLEEP
	else:
		_paint.albedo_color = COLOR_READY if _is_strong() else COLOR_WEAK


func _on_entered(body: Node3D) -> void:
	if _busy or not body is Player:
		return
	if PlayerData.echo_rank < from_rank:
		_say_asleep()
	elif _is_done():
		return
	elif not _is_strong():
		_say(&"rings_weak")
	else:
		_busy = true
		body.in_cutscene = true
		VfxPool.spawn_effect(7, _ring.global_position)
		SceneManager.change_scene_with_loading(sublevel)


# Эхо слабое: реплики по кругу, последняя намекает, в чём дело
func _say_asleep() -> void:
	if _say(StringName("rings_sleep_%d" % (_asleep_line % 3 + 1))):
		_asleep_line += 1


func _say(key: StringName) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _message_at < MESSAGE_GAP:
		return false
	_message_at = now
	GameEvents.save_feedback_requested.emit(key)
	return true
