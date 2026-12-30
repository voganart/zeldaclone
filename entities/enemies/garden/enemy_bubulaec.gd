extends "enemy_garden_base.gd"

## Бубулаец: ползёт шлепками, сжимается и бросается всем телом. Приземлился — растёкся и беззащитен.
## От обычных ударов лопается на Бубульков, от удара с неба — просто лопается.
## Числа броска (длина, ширина, пауза) — в EnemyAttackComponent, сколько лежит плоским — recovery_duration в StateMachine/Attack.

const PUDDLE := preload("res://entities/enemies/garden/garden_puddle.gd")
const LOOK := preload("res://entities/enemies/garden/garden_look.gd")
const SPLIT_AT := 34.0 / 30.0 ## Кадр 34 ролика split: капля лопнула

@export_group("Flat")
@export var flat_damage: float = 2.0 ## Во сколько раз больнее, пока он растёкся
@export var flat_size := Vector3(1.35, 0.6, 1.35)

@export_group("Puddle")
@export var puddle_radius: float = 1.5
@export var puddle_time: float = 2.5 ## Сколько секунд лужа держится
@export_range(0.1, 1.0) var puddle_slow: float = 0.45 ## Доля скорости бега в луже

@export_group("Split")
@export var split_scene: PackedScene ## Кто появляется вместо лопнувшего
@export var split_count: int = 3
@export var split_push: float = 4.5 ## С какой скоростью мелкие разлетаются
@export var split_speed: float = 1.5 ## Во сколько раз быстрее идёт ролик split

var is_flat := false
var _by_slam := false
var _swept := false # Утонул или упал в пропасть
var _splits := false
var _brood_left := 0
var _gone := {} # Кто из мелких уже посчитан


func _physics_process(delta: float) -> void:
	super(delta)
	var attack := state_machine.states[GameConstants.STATE_ATTACK] as State
	var landed: bool = state_machine.current_state == attack and attack.attack_phase != attack.AttackPhase.WINDUP
	if landed == is_flat:
		return
	is_flat = landed
	if is_flat:
		lean(Vector3.ZERO, flat_size, 0.12, Tween.TRANS_BACK)
		PUDDLE.spill(get_parent(), global_position, puddle_radius, puddle_time, puddle_slow, LOOK.JELLY)
	elif not is_dead():
		straighten(0.3)


# В самой плоской позе почти замирает
func _speed_after_strike() -> float:
	return 0.18


func take_damage(amount: float, knockback_force: Vector3, is_heavy_attack: bool = false) -> void:
	_by_slam = is_slam_hit(is_heavy_attack)
	_swept = is_fatal_fall(amount)
	super(amount * (flat_damage if is_flat else 1.0), knockback_force, is_heavy_attack)


# Побеждён, только когда добиты и мелкие: иначе арена откроется раньше времени
func _announce_death() -> void:
	_splits = split_scene != null and split_count > 0 and visible and not _by_slam and not _swept
	if not _splits:
		died.emit()


func activate_ragdoll(force_vector: Vector3) -> void:
	super(force_vector)
	play_once(&"split", split_speed if _splits else split_speed * 2.0)
	_hold = INF


func wait_ragdoll_settle() -> void:
	var clip_speed := split_speed if _splits else split_speed * 2.0
	await get_tree().create_timer(SPLIT_AT / clip_speed).timeout
	VfxPool.spawn_effect(VFX_SPLASH, global_position + Vector3.UP * 0.3)
	sfx_strike.play_random()
	if _splits:
		_release_brood()
	await get_tree().create_timer(0.2 / clip_speed + 0.6).timeout
	body_model.visible = false
	while _brood_left > 0:
		await get_tree().create_timer(0.3).timeout
	if _splits:
		died.emit()


func _release_brood() -> void:
	var away := randf() * TAU
	var map := nav_agent.get_navigation_map()
	for i in split_count:
		var side := Vector3.FORWARD.rotated(Vector3.UP, away + TAU * i / split_count)
		var place := global_position + side * 0.5
		# У обрыва мелкие прыгают не в пропасть
		var landing := NavigationServer3D.map_get_closest_point(map, place + side * 1.5)
		var push := (landing - place).slide(Vector3.UP).limit_length(1.0) * split_push
		var child: Enemy = split_scene.instantiate()
		get_parent().add_child(child)
		child.global_position = place + Vector3.UP * 0.3
		child.patrol_zone = patrol_zone
		_brood_left += 1
		child.tree_exited.connect(_on_child_gone.bind(child.get_instance_id()))
		child.died.connect(_on_child_gone.bind(child.get_instance_id()))
		child.pop_out(push)


func _on_child_gone(id: int) -> void:
	if not _gone.has(id):
		_gone[id] = true
		_brood_left -= 1
