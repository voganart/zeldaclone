extends Node

## Призрачный клубок — оружие: выбран кнопкой swap_weapon, бросается кнопкой удара. Цель выбирается сама: кто ближе к середине экрана и ничем не закрыт.
## Врага опутывает и держит без урона, катушку (группа yarn_target) заводит. Бросать можно и в прыжке.

const ABILITY := &"yarn"
const TARGETS := &"yarn_target"
const LOOK := preload("res://entities/player/yarn/yarn_look.gd")
const BALL := preload("res://entities/player/yarn/yarn_ball.gd")
const WRAP := preload("res://entities/player/yarn/yarn_wrap.gd")
const ARM := preload("res://entities/player/yarn/yarn_arm.gd")
const RING := preload("res://entities/player/yarn/yarn_mark.gd")
const SND_THROW: AudioStream = preload("res://assets/audio/sfx/combat/punch_whoosh_02.wav")
const SND_WRAP: AudioStream = preload("res://assets/audio/sfx/vabita/yarn_roll.wav")
const RELEASE := 0.11 ## От нажатия до вылета, с
const WALLS := 8 | 64 | 256 ## Окружение, стены, препятствия
const FREE_STATES: Array[StringName] = [&"Move", &"Air", &"Crouch"]

@export_group("Yarn")
@export var reach := 15.0 ## Дальность, м
@export var speed := 24.0 ## Скорость клубка, м/с
@export var hold_time := 2.0 ## Сколько враг опутан, с
@export var enemy_cooldown := 3.5 ## Пауза после врага: одного без конца не удержать
@export var free_cooldown := 0.4 ## ...после катушки и промаха
@export_range(0.1, 1.0) var screen_reach := 0.55 ## Насколько далеко от середины экрана ещё целимся: 1 — до края

var target: Node3D

var _wait := 0.0
var _release := 0.0 # Замахнулся: через столько отпустит клубок
var _enemy_wait := 0.0 # Катушкам не мешает: после врага по ним можно сразу
var _ball: Node3D
var _arm: SkeletonModifier3D
var _mark: Node3D
var _held: MeshInstance3D # Клубок в ладони, пока он выбран

@onready var _player := get_node("../..") as Player


func _ready() -> void:
	_arm = ARM.new()
	_arm.active = false
	_player.get_node(^"character/root/Skeleton3D").add_child.call_deferred(_arm)
	_mark = RING.new()
	add_child(_mark)
	var holder := Node3D.new()
	add_child(holder)
	_held = LOOK.add_mesh(holder, LOOK.make_ball(BALL.RADIUS * 0.75))
	_held.visible = false
	(_player.get_node(^"character/root/Skeleton3D") as Skeleton3D).skeleton_updated.connect(_place_held)
	PlayerData.ability_unlocked.connect(func(id: StringName) -> void: if id == ABILITY: PlayerData.set_weapon(ABILITY))


func is_equipped() -> bool:
	return PlayerData.held_weapon() == ABILITY


func _place_held() -> void:
	_arm.remember()
	_held.visible = is_equipped() and not is_instance_valid(_ball) and _player.visible \
		and (not _player.yarn_storm or _player.yarn_storm.phase == 0) # Герой ещё собирается: узла может не быть
	if _held.visible:
		_held.global_position = _arm.hand()


func _physics_process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	_enemy_wait = maxf(_enemy_wait - delta, 0.0)
	var free: bool = is_equipped() and _player.input_handler.input_enabled \
		and not DebugTools.is_gameplay_input_blocked() and _player.health_component.current_health > 0.0
	target = _find_target() if free else null
	_mark.follow(point_of(target) if target else Vector3.INF, _is_ready() and not is_instance_valid(_ball))
	if _release > 0.0:
		_release -= delta
		if _release <= 0.0:
			_let_go()
	if free and _player.input_handler.is_attack_pressed and _player.yarn_storm.can_storm() and _player.state_machine.current_state.name == &"Air":
		_player.input_handler.check_attack()
		_player.state_machine.change_state(GameConstants.STATE_STORM)
	elif free and _player.input_handler.is_attack_pressed and _can_throw():
		_player.input_handler.check_attack()
		_throw()


## Для значка: сколько ещё ждать броска во врага и сколько ждали всего
func get_wait() -> Vector2:
	return Vector2(_enemy_wait, enemy_cooldown) if _enemy_wait > 0.0 else Vector2(_wait, free_cooldown)


func _is_ready() -> bool:
	return _wait <= 0.0 and (_enemy_wait <= 0.0 or not target or target.is_in_group(TARGETS))


static func point_of(node: Node3D) -> Vector3:
	return node.aim_point() if node.has_method(&"aim_point") else WRAP.middle(node)


func _can_throw() -> bool:
	return _is_ready() and not is_instance_valid(_ball) and _player.state_machine.current_state.name in FREE_STATES


# Сначала замах, клубок вылетает из кулака, когда рука уже впереди
func _throw() -> void:
	_arm.throw(0.4)
	_wait = free_cooldown + RELEASE
	_release = RELEASE
	if target:
		var way := (point_of(target) - _player.global_position).slide(Vector3.UP)
		if way.length() > 0.2:
			_player.rotation.y = atan2(way.x, way.z)


func _let_go() -> void:
	var from: Vector3 = _arm.hand()
	_ball = BALL.new()
	_ball.speed = speed
	_ball.hand = _arm.hand
	_ball.aim = point_of
	_ball.target = target
	_ball.goal = _far_point()
	_ball.reached.connect(_on_reached)
	_player.get_parent().add_child(_ball)
	_ball.global_position = from
	AudioManager.play_sfx_3d(SND_THROW, from, true, -4.0)


func _on_reached(node: Node3D) -> void:
	AudioManager.play_sfx_3d(SND_WRAP, point_of(node), true, 0.0)
	if node.is_in_group(TARGETS):
		node.wind()
	elif WRAP.can_hold(node):
		WRAP.tangle(node, hold_time)
		_enemy_wait = enemy_cooldown


# Без цели — вперёд от Тико, до первой стены
func _far_point() -> Vector3:
	var from := _chest()
	var to := from + _player.global_basis.z.normalized() * reach * 0.6
	var wall := _ray(from, to)
	return to if wall.is_empty() else wall.position


func _chest() -> Vector3:
	return _player.global_position + Vector3.UP * 1.0


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return _player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WALLS))


# Край уступа прячет ноги врага, но не голову
func _is_open(node: Node3D, point: Vector3) -> bool:
	return _ray(_chest(), point).is_empty() \
		or (not node.is_in_group(TARGETS) and _ray(_chest(), point + Vector3.UP * 0.5).is_empty())


func _find_target() -> Node3D:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return null
	var half := get_viewport().get_visible_rect().size * 0.5
	var best: Node3D = null
	var best_score := INF
	var nodes := get_tree().get_nodes_in_group(TARGETS).filter(func(node: Node) -> bool: return node.can_wind())
	nodes.append_array(get_tree().get_nodes_in_group(GameConstants.GROUP_ENEMIES).filter(WRAP.can_hold))
	for node: Node3D in nodes:
		var point := point_of(node)
		var distance := _chest().distance_to(point)
		if distance > reach or camera.is_position_behind(point):
			continue
		var off := ((camera.unproject_position(point) - half) / half.y).length()
		if off > screen_reach * half.x / half.y:
			continue
		# Нынешняя цель держится чуть крепче, чтобы метка не прыгала
		var score := off + distance / reach * 0.35 - (0.15 if node == target else 0.0)
		if score < best_score and _is_open(node, point):
			best = node
			best_score = score
	return best
