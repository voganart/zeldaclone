extends Node

## Удар с воздуха клубком: нить обматывает Тико, он падает мотком, и от удара нити оплетают всех врагов,
## которых видно на экране. Урона нет, катушки тоже заводятся. Нужен удар о землю и второй прыжок, как у кулаков.

enum Phase { OFF, WIND, FALL, REST }

const LOOK := preload("res://entities/player/yarn/yarn_look.gd")
const WRAP := preload("res://entities/player/yarn/yarn_wrap.gd")
const YARN := preload("res://entities/player/abilities/yarn_ability.gd")
const RING := preload("res://vfx/shared/burst_ring.gdshader")
const SND_WIND: AudioStream = preload("res://assets/audio/sfx/vabita/yarn_roll.wav")
const SND_THROW: AudioStream = preload("res://assets/audio/sfx/combat/punch_whoosh_02.wav")
const WALLS := 8 | 64 | 256
const RADIUS := 0.8 ## Моток вокруг Тико
const WIND_TIME := 0.32
const REST_TIME := 0.4
const THREAD_TIME := 0.16 ## Нить долетает до врага
const THREAD_LIFE := 0.55
const THREAD_STEPS := 16
const DUST_VFX := 5

@export var reach := 20.0 ## Дальность, м
@export var near := 4.0 ## Ближе этого опутывает и тех, кто за кадром
@export var hold_time := 2.5 ## Сколько враги опутаны, с
@export var cooldown := 7.0
@export var fall_speed := 30.0

var phase := Phase.OFF

var _wait := 0.0
var _time := 0.0
var _ball: Node3D
var _home := Node3D.new() # Нити висят здесь
var _threads: Array[Dictionary] = [] # mesh, target, point, age

@onready var _player := get_node("../..") as Player
@onready var _body: Node3D = _player.get_node(^"character")


func _ready() -> void:
	add_child(_home)
	_ball = Node3D.new()
	_ball.visible = false
	add_child(_ball)
	LOOK.add_mesh(_ball, LOOK.make_ball(RADIUS)).name = "Wool"
	var core := SphereMesh.new()
	core.radius = RADIUS * 0.93
	core.height = RADIUS * 1.86
	core.radial_segments = 20
	core.rings = 10
	LOOK.add_mesh(_ball, core)


func get_wait() -> float:
	return _wait


func can_storm() -> bool:
	return PlayerData.held_weapon() == &"yarn" and _player.ground_slam_ability.is_unlocked and phase == Phase.OFF and _wait <= 0.0 \
		and not _player.is_on_floor() and _player.current_jump_count >= 2


func start() -> void:
	phase = Phase.WIND
	_time = 0.0
	_wait = cooldown
	_player.velocity = Vector3.ZERO
	_player.is_invincible = true
	_player.set_collision_mask_value(3, false)
	_ball.visible = true
	_ball.scale = Vector3.ONE * 0.01
	AudioManager.play_sfx_3d(SND_WIND, _player.global_position, true, 0.0)


func physics_step(delta: float) -> void:
	_time += delta
	match phase:
		Phase.WIND:
			_player.velocity = Vector3.UP * 2.0 * (1.0 - _time / WIND_TIME)
			if _time >= WIND_TIME:
				phase = Phase.FALL
				_time = 0.0
				_body.visible = false
		Phase.FALL:
			_player.ground_slam_ability._break_objects_below()
			_player.velocity = Vector3.DOWN * fall_speed
			if _player.is_on_floor():
				_burst()
			elif _player.is_respawning or _time > 2.5:
				stop()
		Phase.REST:
			_player.velocity = Vector3.DOWN
			if _time >= REST_TIME:
				stop()


func stop() -> void:
	if phase == Phase.OFF:
		return
	phase = Phase.OFF
	_body.visible = true
	_ball.visible = false
	_player.is_invincible = false
	_player.set_collision_mask_value(3, true)


func _exit_tree() -> void:
	stop()


func _process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	_draw_ball(delta)
	for i in range(_threads.size() - 1, -1, -1):
		var thread := _threads[i]
		thread["age"] += delta
		if is_instance_valid(thread["target"]):
			thread["point"] = YARN.point_of(thread["target"])
		if thread["age"] >= THREAD_TIME and not thread["done"]:
			thread["done"] = true
			_catch(thread["target"])
		if thread["age"] >= THREAD_LIFE:
			thread["mesh"].queue_free()
			_threads.remove_at(i)
		else:
			_draw_thread(thread)


func _draw_ball(delta: float) -> void:
	if not _ball.visible:
		return
	_ball.global_position = _player.get_global_transform_interpolated().origin + Vector3.UP * RADIUS
	_ball.rotate(Vector3(0.6, 0.35, 0.72).normalized(), delta * (26.0 if phase == Phase.WIND else 9.0))
	match phase:
		Phase.WIND:
			_ball.scale = Vector3.ONE * maxf(ease(_time / WIND_TIME, 0.4), 0.01)
		Phase.FALL:
			_ball.scale = Vector3.ONE
		Phase.REST:
			_body.visible = _time > 0.08
			_ball.scale = Vector3.ONE * maxf(1.0 + 0.35 * sin(minf(_time / 0.1, 1.0) * PI) - smoothstep(0.08, 0.3, _time), 0.01)


# ----------------------------------------------------------------------------
# Удар
# ----------------------------------------------------------------------------
func _burst() -> void:
	phase = Phase.REST
	_time = 0.0
	var place := _player.global_position
	for node in _find_targets():
		var thread := LOOK.add_mesh(_home, ImmediateMesh.new())
		thread.top_level = true
		thread.global_transform = Transform3D.IDENTITY
		thread.custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
		_threads.append({"mesh": thread, "target": node, "from": place + Vector3.UP * RADIUS, "point": YARN.point_of(node), "age": 0.0, "done": false})
	VfxPool.spawn_effect(DUST_VFX, place)
	_ring(place)
	GameEvents.camera_shake_requested.emit(0.5, 0.2)
	AudioManager.play_sfx_3d(SND_THROW, place, true, 0.0)
	for seal in get_tree().get_nodes_in_group("slam_seals"):
		if place.distance_to(seal.global_position) < seal.radius:
			seal.on_ground_slam()


func _find_targets() -> Array[Node3D]:
	var camera := get_viewport().get_camera_3d()
	var chest := _player.global_position + Vector3.UP
	var space := _player.get_world_3d().direct_space_state
	var nodes := get_tree().get_nodes_in_group(YARN.TARGETS).filter(func(node: Node) -> bool: return node.can_wind())
	nodes.append_array(get_tree().get_nodes_in_group(GameConstants.GROUP_ENEMIES).filter(WRAP.can_hold))
	var found: Array[Node3D] = []
	for node: Node3D in nodes:
		var point := YARN.point_of(node)
		var distance := chest.distance_to(point)
		if distance > reach or distance > near and not camera.is_position_in_frustum(point):
			continue
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, point, WALLS)).is_empty() \
				or space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, point + Vector3.UP * 0.5, WALLS)).is_empty():
			found.append(node)
	return found


func _catch(node: Variant) -> void:
	if not is_instance_valid(node):
		return
	if node.is_in_group(YARN.TARGETS):
		node.wind()
	elif WRAP.can_hold(node):
		WRAP.tangle(node, hold_time)


# Дуга от мотка к врагу; потом хвост догоняет голову, и нить уходит в витки
func _draw_thread(thread: Dictionary) -> void:
	var line: ImmediateMesh = thread["mesh"].mesh
	line.clear_surfaces()
	var camera := get_viewport().get_camera_3d()
	var from: Vector3 = thread["from"]
	var way: Vector3 = thread["point"] - from
	var head := minf(thread["age"] / THREAD_TIME, 1.0)
	var tail := smoothstep(THREAD_TIME * 1.5, THREAD_LIFE, thread["age"])
	if not camera or way.length() < 0.2 or tail >= head:
		return
	var side := way.normalized().cross(camera.global_basis.z).normalized()
	line.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in THREAD_STEPS + 1:
		var part := lerpf(tail, head, float(i) / THREAD_STEPS)
		var bow := sin(part * PI)
		var point := from + way * part + Vector3.UP * bow * minf(way.length() * 0.16, 1.6) + side * bow * 0.15 * sin(part * 16.0 - thread["age"] * 30.0)
		for edge: float in [-1.0, 1.0]:
			line.surface_set_uv(Vector2(part, edge * 0.5 + 0.5))
			line.surface_add_vertex(point + side * edge * 0.045)
	line.surface_end()


func _ring(place: Vector3) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 9.0
	var paint := ShaderMaterial.new()
	paint.shader = RING
	paint.set_shader_parameter(&"inner_color", Color(0.3, 0.9, 0.82))
	paint.set_shader_parameter(&"outer_color", Color(0.85, 1.0, 0.96))
	quad.material = paint
	var flow := ParticleProcessMaterial.new()
	flow.gravity = Vector3.ZERO
	var spray := GPUParticles3D.new()
	spray.amount = 1
	spray.lifetime = 0.5
	spray.one_shot = true
	spray.explosiveness = 1.0
	spray.local_coords = true
	spray.draw_pass_1 = quad
	spray.process_material = flow
	_player.get_parent().add_child(spray)
	spray.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), place + Vector3.UP * 0.1)
	spray.emitting = true
	spray.finished.connect(spray.queue_free)
