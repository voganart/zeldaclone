extends "enemy_garden_base.gd"

## Шмякалаец: держится поодаль и кидает ком грязи туда, куда бежит герой. Ком отбивается ударом:
## вернулся в хозяина — тот оглушён и весь в грязи. Вблизи пихается пузом и удирает.

const LOOK := preload("res://entities/enemies/garden/garden_look.gd")

@export_group("Mud")
@export var returned_stun: float = 2.6 ## Сколько оглушён своим же комом, с
@export var returned_damage: float = 1.0

var retreat_time := 0.0 ## Пока больше нуля — удирает от героя
var _dirt: Array[Node3D] = []


func _physics_process(delta: float) -> void:
	retreat_time = maxf(retreat_time - delta, 0.0)
	if not _dirt.is_empty() and state_machine.current_state.name != &"Stunned" and not is_dead():
		_shake_off()
	super(delta)


## Свой же ком прилетел обратно
func on_shot_returned(direction: Vector3) -> void:
	VfxPool.spawn_effect(VFX_SPLASH, global_position + Vector3.UP)
	take_damage(returned_damage, direction * 3.0)
	if is_dead() or pending_death:
		return
	hurt_lock_timer = 0.0
	stun(returned_stun)
	_get_dirty()


func _get_dirty() -> void:
	if not _dirt.is_empty():
		return
	var skeleton_node: Skeleton3D = body_model.find_child("Skeleton3D", true, false)
	for spot: Array in [["head", Vector3(0.0, 0.62, 0.25), 0.34], ["head", Vector3(0.34, 0.3, 0.32), 0.2], ["body", Vector3(-0.3, 0.45, 0.55), 0.3],
			["body", Vector3(0.3, 0.15, 0.6), 0.24], ["body", Vector3(0.0, 0.75, 0.5), 0.2]]:
		var holder := BoneAttachment3D.new()
		holder.bone_name = spot[0]
		skeleton_node.add_child(holder)
		var blot := LOOK.ball(spot[2], LOOK.MUD)
		blot.scale = Vector3(1.0, 0.8, 0.6)
		blot.position = spot[1]
		holder.add_child(blot)
		_dirt.append(holder)


# Очухался — грязь разлетелась
func _shake_off() -> void:
	VfxPool.spawn_effect(VFX_DUST, global_position)
	for holder in _dirt:
		holder.queue_free()
	_dirt.clear()
