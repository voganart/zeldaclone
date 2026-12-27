extends "res://levels/level_01.gd"

## Затопленные Сады: общая логика уровня из level_01.gd плюс вода.
## Упавшего в воду игрока кусают пираньи, затем тот же возврат, что и при падении в пустоту.

@export var water_area: Area3D
@export var splash: GPUParticles3D
@export var piranhas: PiranhaWater


func _ready() -> void:
	super()
	if water_area:
		water_area.body_entered.connect(_on_water_entered)


func _on_water_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		if not body.is_respawning and not body.is_in_water:
			_play_splash(body.global_position)
			piranhas.devour(body)
			body.fall_into_water(piranhas.global_position.y, piranhas.bite_time)
	elif body.is_in_group("enemies") and not body.is_dead():
		_play_splash(body.global_position)
		_drown(body)


func _drown(enemy: Node3D) -> void:
	# В воздухе враг откладывает смерть до приземления, а приземляться ему некуда
	enemy.is_knocked_back = false
	enemy.take_damage(enemy.health_component.get_max_health() * 10.0, Vector3.ZERO)
	await get_tree().create_timer(1.0).timeout
	if is_instance_valid(enemy):
		enemy.queue_free()


func _play_splash(at: Vector3) -> void:
	if not splash:
		return
	splash.global_position = Vector3(at.x, 0.05, at.z)
	splash.restart()
