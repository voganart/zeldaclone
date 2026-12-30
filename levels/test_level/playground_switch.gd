class_name PlaygroundSwitch
extends Node3D

## Столбик полигона: по нажатию меняет время суток, останавливает часы, зовёт врагов или переносит в пробное место.

enum Action { DAY_NIGHT, PAUSE_TIME, SPAWN, CLEAR, TRAVEL }

@export var action := Action.DAY_NIGHT
@export var title_key := ""
@export var glow_color := Color(1.0, 0.8, 0.35)

@export_group("Spawn")
@export var enemy_scenes: Array[PackedScene] = []
@export var enemy_count := 3
@export var spawn_points: Node3D ## Дочерние Marker3D, враги встают по кругу
@export var only_one := false ## Новый вызов убирает прошлого (босс)

@export_group("Travel")
@export_file("*.tscn") var travel_path := ""
@export var travel_node := "" ## Путь к узлу уровня, у которого встать; пусто — обычное начало
@export var travel_offset := Vector3.ZERO

@onready var interaction_area: InteractionArea = $InteractionArea
@onready var title: Label3D = $Title
@onready var gem: MeshInstance3D = $Gem

var _tween: Tween
var _last_enemy: Node3D


func _ready() -> void:
	title.text = title_key
	var material := gem.get_active_material(0).duplicate() as StandardMaterial3D
	material.albedo_color = glow_color
	material.emission = glow_color
	gem.material_override = material
	interaction_area.interact_callable = _on_interact


func _process(delta: float) -> void:
	gem.rotate_y(delta * 1.2)


func _on_interact() -> void:
	var day_night := get_tree().get_first_node_in_group("day_night")
	match action:
		Action.DAY_NIGHT:
			_turn_time(day_night)
		Action.PAUSE_TIME:
			day_night.is_playing = not day_night.is_playing
			GameEvents.save_feedback_requested.emit(
				&"playground_time_runs" if day_night.is_playing else &"playground_time_stopped"
			)
		Action.SPAWN:
			_spawn()
		Action.CLEAR:
			DebugTools.kill_all_enemies()
		Action.TRAVEL:
			DebugTools.visit_level(travel_path, travel_node, travel_offset)


# Небо прокручивается вперёд до вечера или до утра
func _turn_time(day_night: Node) -> void:
	if _tween and _tween.is_running():
		return
	var from: float = day_night.time_of_day
	var target := 8.0 if day_night.is_night() else 19.2
	_tween = create_tween()
	_tween.tween_method(
		func(hour: float) -> void: day_night.time_of_day = fposmod(hour, 24.0),
		from, from + fposmod(target - from, 24.0), 1.6
	).set_trans(Tween.TRANS_SINE)


func _spawn() -> void:
	if only_one and is_instance_valid(_last_enemy) and not _last_enemy.is_dead():
		VfxPool.spawn_effect(12, _last_enemy.global_position)
		_last_enemy.queue_free()
	var points := spawn_points.get_children()
	for i in enemy_count:
		var enemy: Node3D = enemy_scenes[i % enemy_scenes.size()].instantiate()
		get_tree().current_scene.add_child(enemy)
		var ring := Vector3(1.4, 0.0, 0.0).rotated(Vector3.UP, i * 2.4) if i >= points.size() else Vector3.ZERO
		enemy.global_position = points[i % points.size()].global_position + ring + Vector3.UP * 0.4
		enemy.hear_alert(get_tree().get_first_node_in_group("player"))
		_last_enemy = enemy
