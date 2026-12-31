extends Node3D

## Нить вокруг врага: витки намотались, сверху кружат звёзды, враг стоит. Урона нет.

const LOOK := preload("res://entities/player/yarn/yarn_look.gd")
const SHIELD := preload("res://vfx/guard_shield/guard_shield.gd") ## Звёзды те же, что после разбитого щита
const NODE_NAME := ^"YarnWrap"
const BUSY: Array[StringName] = [&"Attack", &"Guard", &"Evade"]
const STAR_COUNT := 3
const SNAP_TIME := 0.18

var _enemy: Enemy
var _left := 0.0
var _coil: MeshInstance3D
var _stars: Node3D
var _tween: Tween


## Боссов нить не держит
static func can_hold(enemy: Node) -> bool:
	return enemy is Enemy and not "phase" in enemy and not enemy.is_dead() and not enemy.pending_death


## Середина тела: туда летит клубок
static func middle(enemy: Node3D) -> Vector3:
	var shape := enemy.get_node_or_null(^"CollisionShape3D") as Node3D
	return shape.global_position if shape else enemy.global_position + Vector3.UP * 0.8


static func tangle(enemy: Enemy, time: float) -> void:
	var wrap: Node3D = enemy.get_node_or_null(NODE_NAME)
	if not wrap:
		wrap = new()
		wrap.name = String(NODE_NAME)
		enemy.add_child(wrap)
	wrap._hold(enemy, time)


func _hold(enemy: Enemy, time: float) -> void:
	_enemy = enemy
	_left = time
	_freeze(time)
	if not _coil:
		_build()
	if _tween:
		_tween.kill()
	_coil.scale = Vector3.ONE
	_tween = create_tween()
	_tween.tween_method(_grow, 0.0, 1.0, 0.22)
	# Затянулась: тело чуть сдавило
	_tween.tween_property(_coil, "scale", Vector3.ONE, 0.3).from(Vector3(0.86, 1.06, 0.86))\
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _freeze(time: float) -> void:
	if _enemy.has_method(&"stun"): # Чудовища Садов умеют сами
		_enemy.stun(time)
		return
	AIDirector.return_attack_token(_enemy)
	if _enemy.state_machine.current_state.name in BUSY or _enemy.is_unaware():
		_enemy.state_machine.change_state(GameConstants.STATE_CHASE)
	_enemy.hurt_lock_timer = maxf(_enemy.hurt_lock_timer, time)
	_enemy._set_ai_locked(true)


func _build() -> void:
	var radius := 0.5
	var height := 1.5
	var body := _enemy.get_node_or_null(^"CollisionShape3D") as CollisionShape3D
	if body and body.shape:
		var box := body.shape.get_debug_mesh().get_aabb().size * body.scale
		radius = maxf(box.x, box.z) * 0.5
		height = box.y
	position = _enemy.to_local(middle(_enemy))
	_coil = LOOK.add_mesh(self, LOOK.make_coil(radius * 1.2, height * 0.62, 5.0, 0.045))
	if not SHIELD._star:
		SHIELD._build_shared()
	_stars = Node3D.new()
	_stars.position.y = height * 0.5 + 0.4
	add_child(_stars)
	for i in STAR_COUNT:
		var star := MeshInstance3D.new()
		star.mesh = SHIELD._star
		star.material_override = SHIELD._star_material
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		star.position = Vector3(0.45, 0.0, 0.0).rotated(Vector3.UP, TAU * i / STAR_COUNT)
		_stars.add_child(star)


func _physics_process(delta: float) -> void:
	if _left <= 0.0:
		return
	_stars.rotate_y(delta * 5.0)
	_left -= delta
	if _left <= 0.0 or _enemy.is_dead() or _enemy.pending_death:
		_left = 0.0
		_let_go()


func _let_go() -> void:
	name = "YarnWrapGone" # Следующий клубок намотает новую
	_stars.hide()
	_tween.kill()
	_tween = create_tween().set_parallel()
	_tween.tween_property(_coil, "scale", Vector3(1.5, 0.7, 1.5), SNAP_TIME)
	_tween.tween_method(_grow, 1.0, 0.0, SNAP_TIME)
	_tween.chain().tween_callback(queue_free)


func _grow(value: float) -> void:
	_coil.set_instance_shader_parameter(&"grow", value)
