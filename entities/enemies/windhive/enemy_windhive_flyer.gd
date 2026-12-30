extends "res://entities/enemies/windhive/enemy_windhive_base.gd"

## Летающий враг: без навмеша и притяжения. Состояния просят fly_to(), здесь — толчки и границы.

@export_group("Flight")
@export var fly_height: float = 1.4 ## На сколько низ тела выше пола, на котором стоит герой
@export var patrol_speed: float = 1.4 ## Скорость, пока спокоен, м/с
@export var chase_speed: float = 3.6 ## Скорость погони, м/с. Герой бежит быстрее
@export var fly_sharpness: float = 4.0 ## Чем больше, тем резче разгон и повороты
@export var bob: float = 0.14 ## Покачивание вверх-вниз, м
@export var leash: float = 26.0 ## Дальше этого от своего места за героем не летит, м
@export var keep_apart: float = 1.7 ## Ближе этого к другим врагам не подлетает, м

const KNOCK_FRICTION := 16.0

var _hero_floor := INF
var _bob_phase := randf() * TAU
var _time := 0.0


func _init() -> void:
	footprint_kind = -1


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER)
	_time += delta
	hurt_lock_timer = maxf(hurt_lock_timer - delta, 0.0)
	frustrated_cooldown = maxf(frustrated_cooldown - delta, 0.0)
	if is_instance_valid(player):
		if player.is_on_floor():
			_hero_floor = player.global_position.y
		if not is_in_combat() and global_position.distance_squared_to(player.global_position) > physics_lod_distance_sq:
			return
	debug_label.visible = show_debug_label
	if show_debug_label:
		_update_debug_info()

	if is_knocked_back:
		knockback_timer -= delta
		velocity = velocity.move_toward(Vector3.ZERO, KNOCK_FRICTION * delta)
		if knockback_timer <= 0.0:
			is_knocked_back = false
			if pending_death:
				_finalize_death()
				return
	elif hurt_lock_timer > 0.0:
		velocity = velocity.move_toward(Vector3.ZERO, KNOCK_FRICTION * delta)
	elif is_ai_locked:
		_set_ai_locked(false)
	move_and_slide()


func take_damage(amount: float, knockback_force: Vector3, is_heavy_attack: bool = false) -> void:
	super(amount, Vector3(knockback_force.x, knockback_force.y * 0.25, knockback_force.z), is_heavy_attack)


# Вспархивает от шагов героя, но не падает
func receive_push(push: Vector3) -> void:
	velocity += flat(push)


## Ведёт к точке; speed — потолок скорости. У цели сам тормозит
func fly_to(goal: Vector3, speed: float, delta: float) -> void:
	var wanted := (goal - global_position).limit_length(1.0) * speed + _push_apart()
	velocity = velocity.lerp(wanted, minf(fly_sharpness * delta, 1.0))


## Высота полёта: height над полом героя в бою, над землёй под собой — в покое
func flight_y(height: float = fly_height) -> float:
	var floor_y := _hero_floor
	if not is_in_combat() or floor_y == INF:
		var ground := ground_below(global_position)
		floor_y = ground.y if ground != Vector3.INF else patrol_origin.y
	return floor_y + height + sin(_time * 2.4 + _bob_phase) * bob


func ground_below(place: Vector3, depth: float = 8.0) -> Vector3:
	var hit := ray(place + Vector3.UP * 0.4, place + Vector3.DOWN * depth, FLOOR_MASK)
	return hit.position if hit else Vector3.INF


func is_too_far() -> bool:
	# Первый кадр после появления: своего места ещё нет
	return patrol_origin != Vector3.ZERO and flat(global_position - patrol_origin).length() > leash


func _push_apart() -> Vector3:
	var push := Vector3.ZERO
	for other: Node3D in get_tree().get_nodes_in_group(GameConstants.GROUP_ENEMIES):
		if other == self:
			continue
		var gap := global_position - other.global_position
		if gap.length() < keep_apart:
			push += flat(gap).normalized() * (keep_apart - gap.length()) * 2.0
	return push.limit_length(2.5)


# Сбит над пропастью: добыча сыплется там, где герой недавно стоял
func _finalize_death() -> void:
	var here := global_position
	if is_instance_valid(player) and ground_below(here) == Vector3.INF:
		global_position = player.last_safe_global_position
	super()
	global_position = here
