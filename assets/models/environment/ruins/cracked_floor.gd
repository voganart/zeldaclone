extends StaticBody3D

## Треснувшая плита: проламывается ударом о землю и открывает то, что под ней.

const DUST_VFX := 12

@export var radius := 3.0 ## Удар не дальше этого расстояния от центра засчитывается
@export var treasure: Node3D ## Спрятан, пока плита цела: иначе Вабо притянутся сквозь неё


func _ready() -> void:
	_set_treasure(false)


func on_ground_slam() -> void:
	remove_from_group("slam_seals")
	$CollisionShape3D.set_deferred("disabled", true)
	$Mesh.hide()
	VfxPool.spawn_effect(DUST_VFX, global_position)
	_set_treasure(true)


func _set_treasure(value: bool) -> void:
	if not treasure:
		return
	treasure.visible = value
	treasure.process_mode = Node.PROCESS_MODE_INHERIT if value else Node.PROCESS_MODE_DISABLED
