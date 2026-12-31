@tool
extends Node3D

## Старый Гриб: экзамен по тишине. Три удара сверху по шляпке. После каждого он чихает, сдувает Тико к краю поляны,
## и участки взгляда сменяются на следующие. Числа фаз (скорость света, паузы) — в узлах Phase1…3 на уровне.

signal calmed

const SMALL := 0.1
const BLOW_TIME := 1.5
const BLOW_HEIGHT := 5.0
const SWAY := 1.4 ## Качание шляпки в последней фазе, м
const SND_INHALE: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/old_mushroom/windup_01.wav"), preload("res://assets/audio/sfx/monsters/old_mushroom/windup_02.wav")]
const SND_SNEEZE: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/old_mushroom/strike_01.wav"), preload("res://assets/audio/sfx/monsters/old_mushroom/strike_02.wav")]
const SND_YAWN := preload("res://assets/audio/sfx/monsters/old_mushroom/death_01.wav")

@export var stem_height := 12.0
@export var stem_radius := 5.0
@export var cap_radius := 11.0
@export var phases: Array[Node3D] = [] ## Участки взгляда каждой фазы лежат внутри
@export var starts: Array[Node3D] = [] ## Куда сдует после первого и второго удара
@export var gazes: Array[Node3D] = []

var radius := 60.0 ## Для удара о землю: точно проверяет _is_on_cap
var is_small := false
var phase := 0
var bestiary_id := &"old_mushroom" ## Страница в дневнике

var _stem := StaticBody3D.new()
var _cap := AnimatableBody3D.new()
var _cloud: MeshInstance3D
var _time := 0.0
var _busy := false


func _ready() -> void:
	_cap.sync_to_physics = false
	_add_part(_stem, stem_radius, stem_radius, stem_height, stem_height * 0.5, Color(0.93, 0.87, 0.75))
	_add_part(_cap, cap_radius * 0.8, cap_radius, 2.4, -1.2, Color(0.72, 0.3, 0.62))
	_cap.position.y = stem_height + 2.4
	for i in 7: # Крапинки: видно, что это шляпка
		var dot := CylinderMesh.new()
		dot.top_radius = 1.1
		dot.bottom_radius = 1.1
		dot.height = 0.08
		dot.material = StandardMaterial3D.new()
		dot.material.albedo_color = Color(1.0, 0.93, 0.8)
		var spot := MeshInstance3D.new()
		spot.mesh = dot
		spot.position = Vector3(sin(TAU * i / 6.0), 0, cos(TAU * i / 6.0)) * (5.5 if i < 6 else 0.0) + Vector3.UP * 0.03
		_cap.add_child(spot)
	var puff := SphereMesh.new()
	puff.material = StandardMaterial3D.new()
	puff.material.albedo_color = Color(1.0, 0.9, 0.5, 0.45)
	puff.material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cloud = MeshInstance3D.new()
	_cloud.mesh = puff
	_cloud.visible = false
	add_child(_cloud)
	if not Engine.is_editor_hint():
		add_to_group(&"slam_seals")
		add_to_group(&"bestiary")
		_open_phase()


func _add_part(body: CollisionObject3D, top: float, bottom: float, height: float, y: float, color: Color) -> void:
	body.collision_layer = 8
	body.collision_mask = 0
	add_child(body)
	var tube := CylinderMesh.new()
	tube.top_radius = top
	tube.bottom_radius = bottom
	tube.height = height
	tube.radial_segments = 24
	tube.material = StandardMaterial3D.new()
	tube.material.albedo_color = color
	var shape := CollisionShape3D.new()
	shape.shape = tube.create_convex_shape()
	shape.position.y = y
	body.add_child(shape)
	var part := MeshInstance3D.new()
	part.mesh = tube
	part.position.y = y
	body.add_child(part)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or is_small or _busy:
		return
	_time += delta
	var sway := SWAY if phase == 2 else 0.0
	_cap.position.x = move_toward(_cap.position.x, sin(_time * 1.3) * sway, delta * 2.0)


func _open_phase() -> void:
	for i in phases.size():
		for zone in phases[i].get_children():
			zone.active = i == phase


## Для дневника: герой вышел на поляну. Ножка толстая и сама закрывает обзор
func is_in_combat() -> bool:
	var way := to_local((get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D).global_position)
	return way.y > -1.0 and Vector2(way.x, way.z).length() < 24.0


func _is_on_cap(player: Node3D) -> bool:
	var way := player.global_position - _cap.global_position
	return absf(way.y) < 1.5 and Vector2(way.x, way.z).length() < cap_radius


func on_ground_slam() -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if is_small or _busy or not _is_on_cap(player):
		return
	phase += 1
	if phase < phases.size():
		_sneeze(player)
	else:
		_calm()


func _puff() -> void:
	AudioManager.play_sfx_3d(SND_SNEEZE.pick_random(), _cap.global_position, true, 4.0)
	GameEvents.camera_shake_requested.emit(0.4, 0.4)
	_cloud.visible = true
	_cloud.position = _cap.position
	_cloud.scale = Vector3.ONE * 2.0
	_cloud.transparency = 0.0
	var tween := create_tween().set_parallel()
	tween.tween_property(_cloud, "scale", Vector3.ONE * cap_radius * 2.4, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(_cloud, "transparency", 1.0, 0.9)
	tween.chain().tween_callback(_cloud.hide)


## Надулся, чихнул, Тико летит дугой к краю поляны
func _sneeze(player: Player) -> void:
	_busy = true
	player.input_handler.input_enabled = false
	player.is_invincible = true
	AudioManager.play_sfx_3d(SND_INHALE.pick_random(), _cap.global_position, true, 4.0)
	var tween := create_tween()
	tween.tween_property(_cap, "scale", Vector3(1.05, 1.35, 1.05), 0.6)
	tween.tween_property(_cap, "scale", Vector3.ONE, 0.12)
	await tween.finished
	_puff()
	_open_phase()
	player.set_physics_process(false)
	var from := player.global_position
	var to := starts[phase - 1].global_position + Vector3.UP * 0.2
	var way := to - from
	player.rotation.y = atan2(-way.x, -way.z)
	var fly := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	fly.tween_method(func(k: float) -> void: player.global_position = from.lerp(to, k) + Vector3.UP * sin(k * PI) * BLOW_HEIGHT, 0.0, 1.0, BLOW_TIME)
	await fly.finished
	player.velocity = Vector3.ZERO
	player.last_safe_platform = null
	player.last_safe_global_position = to
	player.set_physics_process(true)
	player.is_invincible = false
	player.input_handler.input_enabled = true
	_busy = false


## Искажение вылетело облаком спор, шляпка опускается вместе с Тико
func _calm() -> void:
	is_small = true
	for zone: Node in phases[-1].get_children():
		zone.active = false
	for gaze in gazes:
		gaze.sleep_forever()
	_puff()
	_stem.get_child(0).set_deferred(&"disabled", true)
	get_tree().create_timer(1.1, false).timeout.connect(func() -> void: AudioManager.play_sfx_3d(SND_YAWN, _cap.global_position, true, 4.0))
	var tween := create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(_cap, "position", Vector3.UP * 1.0, 2.8)
	tween.tween_property(_stem, "scale", Vector3(1.0, 0.02, 1.0), 2.8)
	tween.chain().tween_callback(func() -> void: _cap.get_child(0).disabled = true)
	tween.chain().tween_property(_cap, "scale", Vector3.ONE * SMALL, 0.5).set_trans(Tween.TRANS_BACK)
	tween.tween_property(_stem, "scale", Vector3(SMALL, 0.08, SMALL), 0.5)
	tween.chain().tween_callback(calmed.emit)
