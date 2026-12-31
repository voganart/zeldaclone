extends Node3D

## Свинка-нюхач (docs/design/GUINEA_PIGS.md): ждёт и нюхает; подошёл — бежит по следу перебежками и ждёт отставшего.
## У последней точки копает, из кучи земли вылетают Вабо. След — дочерние Marker3D по порядку, последний и есть клад.

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")
const VABO_ITEM := 1
const FX_DUST := 5
const SND_DIG := preload("res://assets/audio/sfx/chest/chest_rummage.wav")
const SND_POP := preload("res://assets/audio/sfx/movement/jump_01.wav")
const SND_WHEEK: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/guinea_pig/hurt_wheek_01.wav"), preload("res://assets/audio/sfx/monsters/guinea_pig/hurt_wheek_02.wav"), preload("res://assets/audio/sfx/monsters/guinea_pig/hurt_wheek_03.wav")]
const SND_PURR: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/guinea_pig/taunt_purr_01.wav"), preload("res://assets/audio/sfx/monsters/guinea_pig/taunt_purr_02.wav")]
const EARTH := Color("#7a5238")
const EARTH_DARK := Color("#5e3d2b")
const GROUND_MASK := 8 | 16 | 64

enum { WAIT, CALLED, RUN, PAUSE, SNIFF, DIG, REST }

@export var persistent_id: StringName ## Клад один на всю игру (в Эхе — свой)
@export_range(1, 30) var loot := 8 ## Сколько Вабо в кладе
@export_enum("belt", "choco", "silver", "rose", "gold", "curly") var coat := 0
@export var call_radius := 3.5 ## Подошёл ближе — повела
@export var wait_radius := 5.0 ## Отстал дальше — ждёт
@export var run_speed := 5.2
@export var dash := 4.0 ## Длина одной перебежки, м
@export var pause_time := 0.45
@export var sniff_time := 2.4
@export var dig_time := 2.4

var _state := WAIT
var _time := 0.0
var _trail: Array[Vector3] = []
var _step := 0
var _run_left := 0.0
var _home: Vector3
var _mound: Node3D
var _clods := 0.0

@onready var _pig: Node3D = $Pig
@onready var _anims: AnimationPlayer = $Pig/AnimationPlayer


func _ready() -> void:
	_pig.coat = coat
	_home = global_position
	for child in get_children():
		if child is Marker3D:
			_trail.append(child.global_position)
	add_to_group(PlayerData.GROUP_PLACED_VABO)
	if _trail.is_empty():
		push_warning("Нюхачу нужен след: дочерние Marker3D")
		_state = REST
	elif _is_done() or PlayerData.is_visit_spent():
		_state = REST
		_settle.call_deferred()
	if _state == REST:
		_live()


func get_placed_vabo() -> int:
	return 0 if _is_done() and not PlayerData.is_visit_spent() and not PlayerData.is_pickup_collected(str(get_path())) else loot


func _is_done() -> bool:
	return not persistent_id.is_empty() and PlayerData.is_persistent_id_complete(PlayerData.visit_id(persistent_id))


func _physics_process(delta: float) -> void:
	if _state == REST:
		return
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not player:
		return
	_time += delta
	var far := (player.global_position - global_position).length()
	match _state:
		WAIT:
			_play(&"sniff" if fmod(_time, 6.0) < 3.2 else &"look")
			if far < call_radius:
				_enter(CALLED)
				_hop()
		CALLED: # Заметила: повернулась, подпрыгнула
			_face(player.global_position, delta)
			_play(&"idle")
			if _time > 0.7:
				_start_dash()
		RUN:
			_run(delta)
		PAUSE:
			_face(player.global_position if far > wait_radius else _trail[_step], delta)
			_play(&"look" if far > wait_radius else &"sniff")
			if _time > pause_time and far < wait_radius:
				_start_dash()
		SNIFF:
			_sniff_around(delta)
		DIG:
			_dig(delta)


func _enter(state: int) -> void:
	_state = state
	_time = 0.0


func _start_dash() -> void:
	_run_left = dash
	_enter(RUN)


func _run(delta: float) -> void:
	var way := (_trail[_step] - global_position) * Vector3(1, 0, 1)
	var move := minf(run_speed * delta, way.length())
	_face(_trail[_step], delta)
	global_position += way.normalized() * move
	_stick_to_ground(delta)
	_play(&"run")
	_run_left -= move
	if way.length() < 0.15:
		if _step == _trail.size() - 1:
			_enter(SNIFF)
			return
		_step += 1
	if _run_left <= 0.0:
		_enter(PAUSE)


# Обнюхивает круг около клада
func _sniff_around(delta: float) -> void:
	var turn := _time / sniff_time * TAU
	var spot := _trail[-1] + Vector3(sin(turn), 0, cos(turn) - 1.0) * 0.6
	_face(spot, delta)
	global_position = Vector3(spot.x, global_position.y, spot.z)
	_stick_to_ground(delta)
	_play(&"sniff" if _time > sniff_time * 0.85 else &"walk")
	if _time >= sniff_time:
		_make_mound()
		_enter(DIG)


func _dig(delta: float) -> void:
	_play(&"dig")
	_mound.scale = Vector3.ONE * lerpf(0.15, 1.0, clampf(_time / dig_time, 0.0, 1.0))
	_clods -= delta
	if _clods <= 0.0:
		_clods = 0.14
		_throw_clod()
	if _time >= dig_time:
		_enter(REST)
		_burst()


func _burst() -> void:
	PlayerData.complete_persistent_id(PlayerData.visit_id(persistent_id))
	PlayerData.mark_pickup_collected(str(get_path()))
	_hop()
	for i in loot:
		if not is_inside_tree():
			return
		var gem := ItemPool.spawn_item(VABO_ITEM, _mound.global_position + Vector3.UP * 0.7)
		if gem:
			var turn := TAU * i / loot + randf_range(-0.3, 0.3)
			gem.gravity_scale = 2.5
			gem.apply_impulse(Vector3(sin(turn) * 1.8, randf_range(7.0, 8.5), cos(turn) * 1.8) * gem.mass)
		AudioManager.play_sfx_3d(SND_POP, _mound.global_position, true, -6.0)
		_squash(_mound, 1.12)
		await get_tree().create_timer(0.13, false).timeout
	_live()


# Клад уже выкопан: свинка живёт у своей кучи
func _settle() -> void:
	global_position = _trail[-1]
	_stick_to_ground(1.0)
	_make_mound()


## Дальше сама: умывается, оглядывается
func _live() -> void:
	while is_inside_tree():
		for clip: StringName in [&"wash", &"idle", &"look", &"idle", &"wash_paw", &"idle", &"groom", &"idle"]:
			_play(clip)
			if clip == &"groom":
				AudioManager.play_sfx_3d(SND_PURR.pick_random(), global_position, true, -6.0)
			await get_tree().create_timer(_anims.current_animation_length, false).timeout
			if not is_inside_tree():
				return


func _make_mound() -> void:
	_mound = Node3D.new()
	get_parent().add_child(_mound)
	_mound.global_position = global_position + global_basis.z.normalized() * 1.05
	var heap := _cone(0.75, 0.28, 0.6)
	LOOK.add(_mound, heap, Vector3.UP * 0.26, LOOK.paint(EARTH))
	LOOK.add(_mound, _cone(1.0, 0.7, 0.18), Vector3.UP * 0.08, LOOK.paint(EARTH_DARK))
	for i in 7:
		var turn := TAU * i / 7.0
		var clod := LOOK.box(_mound, Vector3.ONE * (0.14 + 0.05 * (i % 3)), Vector3(sin(turn), 0.06, cos(turn)) * (0.95 + 0.12 * (i % 2)), LOOK.paint(EARTH))
		clod.rotation = Vector3(i, i * 2.0, 0)


func _cone(bottom: float, top: float, tall: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.height = tall
	mesh.radial_segments = 9
	mesh.rings = 1
	return mesh


# Комья летят назад, из-под лап
func _throw_clod() -> void:
	AudioManager.play_sfx_3d(SND_DIG, global_position, true, -10.0)
	var clod := LOOK.box(self, Vector3.ONE * randf_range(0.08, 0.16), Vector3.ZERO, LOOK.paint(EARTH))
	clod.top_level = true
	var from := global_position + global_basis.z * 0.45 + Vector3.UP * 0.1
	var way := global_basis * Vector3(randf_range(-0.7, 0.7), 0, randf_range(-1.6, -0.9))
	clod.global_position = from
	var tween := clod.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_method(func(k: float) -> void:
		clod.global_position = from + way * k + Vector3.UP * sin(k * PI) * 0.8, 0.0, 1.0, 0.45)
	tween.tween_property(clod, "scale", Vector3.ONE * 0.01, 0.2)
	tween.tween_callback(clod.queue_free)


func _face(point: Vector3, delta: float) -> void:
	var way := (point - global_position) * Vector3(1, 0, 1)
	if way.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(way.x, way.z), 1.0 - exp(-10.0 * delta))


func _stick_to_ground(delta: float) -> void:
	var from := global_position + Vector3.UP * 1.5
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 5.0, GROUND_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit:
		global_position.y = lerpf(global_position.y, hit.position.y, 1.0 - exp(-18.0 * delta)) if delta < 1.0 else hit.position.y


# Подпрыгнула от радости
func _hop() -> void:
	AudioManager.play_sfx_3d(SND_WHEEK.pick_random(), global_position)
	VfxPool.spawn_effect(FX_DUST, global_position)
	var tween := create_tween()
	for i in 2:
		tween.tween_property(_pig, "position:y", 0.32, 0.12).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(_pig, "position:y", 0.0, 0.12).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


func _squash(node: Node3D, wide: float) -> void:
	var tween := node.create_tween()
	tween.tween_property(node, "scale", Vector3(wide, 2.0 - wide, wide), 0.05)
	tween.tween_property(node, "scale", Vector3.ONE, 0.08)


func _play(clip: StringName) -> void:
	if _anims.current_animation != clip:
		_anims.play(clip, 0.15)
