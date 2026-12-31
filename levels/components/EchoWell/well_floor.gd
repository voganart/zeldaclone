extends StaticBody3D

## Плита или пол колодца: сообщает о каждом ударе с неба, ломается только по команде колодца.

signal slammed(tier: int) ## Ступень удара о землю

const DUST_VFX := 12
const SHARDS := 9
const SHARD_TIME := 1.1

@export var radius := 3.0 ## Удар не дальше этого расстояния от центра засчитывается


func _ready() -> void:
	add_to_group("slam_seals")


func on_ground_slam() -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	slammed.emit(player.ground_slam_ability.slam_tier)


func open() -> void:
	remove_from_group("slam_seals")
	$CollisionShape3D.set_deferred("disabled", true)
	$Mesh.hide()
	VfxPool.spawn_effect(DUST_VFX, global_position)
	if is_visible_in_tree() and radius > 5.0:
		_drop_shards()


# Обломки пола летят вниз вместе с героем
func _drop_shards() -> void:
	for i in SHARDS:
		var shard := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(randf_range(1.8, 3.4), 0.6, randf_range(1.8, 3.4))
		shard.mesh = box
		shard.material_override = $Mesh.get_active_material(0)
		add_child(shard)
		var turn := TAU * i / SHARDS
		shard.position = Vector3(sin(turn), 0.0, cos(turn)) * randf_range(3.0, radius * 0.75)
		var tween := shard.create_tween().set_parallel()
		tween.tween_property(shard, "position:y", -12.0, SHARD_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(shard, "rotation", Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3)), SHARD_TIME)
		tween.tween_property(shard, "scale", Vector3.ONE * 0.05, 0.3).set_delay(SHARD_TIME - 0.3)
		tween.chain().tween_callback(shard.queue_free)
