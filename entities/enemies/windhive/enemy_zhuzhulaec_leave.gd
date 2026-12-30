extends State

## Вместо смерти: маска слетает, мирный малыш улетает. Двигается сам — машина состояний и враг стоят.

const DEBRIS := preload("res://entities/enemies/garden/garden_debris.gd")
const UNMASK_TIME := 1.35
const LEAVE_TIME := 2.2

var enemy: Enemy
var _time := 0.0
var _unmasked := false


func _ready() -> void:
	set_physics_process(false)


func enter() -> void:
	enemy = entity as Enemy
	AIDirector.return_attack_token(enemy)
	enemy.set_physics_process(false)
	enemy.velocity = enemy.flat(enemy.velocity).limit_length(5.0)
	enemy.play_action(&"mask_off")
	var up := Vector3.UP * 3.5
	DEBRIS.tear_off(enemy.mask, &"mask", enemy.velocity * 0.5 + enemy.global_basis.z * 2.2 + up, Vector3(randf_range(5, 9), randf_range(-3, 3), randf_range(-6, 6)))
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_time += delta
	if _time < UNMASK_TIME:
		enemy.velocity = enemy.velocity.lerp(Vector3.ZERO, minf(6.0 * delta, 1.0))
	else:
		if not _unmasked:
			_unmasked = true
			enemy.play_loop(&"flee")
		var away: Vector3 = -enemy.global_basis.z
		if is_instance_valid(enemy.player):
			away = enemy.flat(enemy.global_position - enemy.player.global_position).normalized()
		enemy.velocity = enemy.velocity.lerp(away * 6.0 + Vector3.UP * 4.5, minf(3.0 * delta, 1.0))
		enemy.handle_rotation(delta, enemy.global_position + away, 8.0)
	enemy.move_and_slide()
	if _time > UNMASK_TIME + LEAVE_TIME:
		enemy.queue_free()
