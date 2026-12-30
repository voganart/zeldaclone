extends "enemy_garden_base.gd"

## Вьюколаец: тыква на колонне. С места не сходит, плюётся семечками. Колонну можно сломать:
## рожок отлетает, тыква падает, приходит в себя и дальше скачет и кусает, как Жакамча.
## Пока она наверху, бьют колонну, а не её. Состояния Hop* встают на место обычных после падения.

const LOOK := preload("res://entities/enemies/garden/garden_look.gd")
const COLUMN_HEIGHT := 1.36
const HOP_STATES: Array[StringName] = [&"Idle", &"Patrol", &"Chase", &"Attack", &"CombatStance"]
const BITE_HIT := 0.8 ## Клац в ролике bite, с

@export_group("Column")
@export var column_hits: int = 4 ## Сколько обычных ударов держит. Завершающий удар и отбитое семечко считаются за два
@export var fall_stun: float = 1.6 ## Сколько оглушён после падения, с
@export var returned_stun: float = 1.2 ## ...и после своего же семечка

var grounded := false

@onready var sfx_stone: RandomAudioPlayer3D = $SoundBank/SfxStone


func take_damage(amount: float, knockback_force: Vector3, is_heavy_attack: bool = false) -> void:
	if grounded or is_fatal_fall(amount):
		super(amount, knockback_force * 0.5, is_heavy_attack)
		return
	if is_dead():
		return
	_cry_for_help()
	_hit_column(column_hits if is_slam_hit(is_heavy_attack) else (2 if is_heavy_attack else 1), knockback_force)
	if not grounded and is_unaware():
		state_machine.change_state(GameConstants.STATE_CHASE)


## Отбитое семечко прилетело обратно
func on_shot_returned(direction: Vector3) -> void:
	if grounded:
		take_damage(1.0, direction * 3.0)
	else:
		_hit_column(2, direction)
	if not is_dead() and not pending_death and state_machine.current_state.name != &"Stunned":
		stun(returned_stun)


func _hit_column(power: int, push: Vector3) -> void:
	column_hits -= power
	$HitFlash.flash()
	sfx_stone.play_random()
	VfxPool.spawn_effect(VFX_CRUMBLE, global_position + Vector3.UP * 0.7)
	if column_hits <= 0:
		_collapse(push.slide(Vector3.UP).normalized())
		return
	if state_machine.current_state.name != &"Attack":
		trigger_hit_oneshot()
	# Колонна шатается: видно, что ещё чуть-чуть
	var tilt := create_tween()
	var side := global_basis.inverse() * push.slide(Vector3.UP).normalized() * 0.14
	tilt.tween_property(body_model, "rotation", Vector3(side.z, 0.0, -side.x), 0.06)
	tilt.tween_property(body_model, "rotation", Vector3.ZERO, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _collapse(push: Vector3) -> void:
	grounded = true
	body_model.find_child("Column", true, false).visible = false
	for i in 5:
		var piece := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(randf_range(0.4, 0.7), randf_range(0.25, 0.4), randf_range(0.4, 0.6))
		piece.mesh = box
		piece.material_override = LOOK.paint(LOOK.MARBLE)
		piece.position = global_position + Vector3.UP * (0.2 + 0.26 * i)
		var side := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		LOOK.throw_piece(get_parent(), piece, box.size, (push + side).normalized() * randf_range(2.0, 3.5) + Vector3.UP * randf_range(2.0, 4.0))
	GameEvents.camera_shake_requested.emit(0.4, 0.25)

	var ball := SphereShape3D.new()
	ball.radius = 0.65
	$CollisionShape3D.set_deferred("shape", ball)
	$CollisionShape3D.position.y = 0.65
	for hanging: Node3D in [alert_indicator, health_bar]:
		hanging.position.y -= COLUMN_HEIGHT
	var fall := create_tween()
	fall.tween_property(body_model, "position:y", -COLUMN_HEIGHT, 0.5).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	LOOK.DEBRIS.tear_off(body_model.find_child("Horn", true, false), &"horn", (global_basis.z + push).normalized() * 2.5 + Vector3.UP * 5.0, Vector3(9, 4, 6))
	body_model.find_child("Horn_outline", true, false).visible = false
	_grow_legs()
	stun(fall_stun)


## Дальше это обычный прыгучий враг: общие погоня, стойка и укус с прыжка
func _grow_legs() -> void:
	attack_clip = &"bite"
	attack_anim_hit = BITE_HIT
	var reach := attack_component
	reach.attack_range = 3.0
	reach.attack_cooldown = 1.3
	reach.leap_length = 3.6
	reach.press_weight = 10.0
	for id in HOP_STATES:
		var old := state_machine.get_node(NodePath(id))
		var fresh := state_machine.get_node("Hop" + id)
		old.name = "Column" + id
		fresh.name = id
		state_machine.states[String(id).to_lower()] = fresh
		state_machine.states.erase("hop" + String(id).to_lower())


## Откуда вылетает семечко
func muzzle() -> Vector3:
	var skeleton_node: Skeleton3D = body_model.find_child("Skeleton3D", true, false)
	return skeleton_node.global_transform * skeleton_node.get_bone_global_pose(skeleton_node.find_bone("bell")).origin


# Корни в земле: ни толпа, ни навигация его не двигают
func _on_velocity_computed(safe_velocity: Vector3) -> void:
	if grounded:
		super(safe_velocity)
	elif not is_knocked_back:
		velocity.x = 0.0
		velocity.z = 0.0


func receive_push(push: Vector3) -> void:
	if grounded:
		super(push)


func leap(push: Vector3, time: float) -> void:
	if grounded:
		super(push, time)


func update_movement_animation(delta: float, is_turning_in_place: bool = false) -> void:
	if grounded:
		super(delta, is_turning_in_place)
	else:
		pose(&"idle")


func trigger_attack_oneshot(attack_name: String) -> void:
	super(attack_name)
	if grounded:
		sfx_strike.play_random()
