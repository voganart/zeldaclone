extends StaticBody3D

## Заросли: загораживают проход, срезает только меч (группа cuttable, см. sword.gd).

const LEAVES := preload("res://assets/audio/sfx/combat/sword_whoosh_02.wav")

@export var cut_time := 0.45


## force — куда летят срезанные кусты
func cut(force: Vector3) -> void:
	remove_from_group(&"cuttable")
	collision_layer = 0
	AudioManager.play_sfx_3d(LEAVES, global_position, true, -6.0)
	var push := Vector3(force.x, 0.0, force.z).normalized()
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_QUAD)
	for bush: Node3D in $Bushes.get_children():
		VfxPool.spawn_effect(6, bush.global_position + Vector3.UP * 0.6)
		var side := push * randf_range(0.5, 1.1)
		tween.tween_property(bush, "global_position", bush.global_position + side, cut_time).set_ease(Tween.EASE_OUT)
		tween.tween_property(bush, "scale", Vector3.ONE * 0.02, cut_time).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(queue_free)
