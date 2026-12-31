extends "res://levels/components/Blockout/level_09/windup.gd"

## Большой голем: ходит кругами и топчет. Ключ на спине закрыт тремя пластинами: молот сбивает их быстро, остальное дольше.
## Дальше как обычный: побил — заклинило, ключ мигает, удар сзади выключает.

signal fight_started

const BIG := 2.0
const BIG_WINDUP: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/golem_big/windup_01.wav"), preload("res://assets/audio/sfx/monsters/golem_big/windup_02.wav"), preload("res://assets/audio/sfx/monsters/golem_big/windup_03.wav")]
const BIG_STRIKE: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/golem_big/strike_01.wav"), preload("res://assets/audio/sfx/monsters/golem_big/strike_02.wav"), preload("res://assets/audio/sfx/monsters/golem_big/strike_03.wav")]
const BIG_HIT: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/golem_big/hit_01.wav"), preload("res://assets/audio/sfx/monsters/golem_big/hit_02.wav"), preload("res://assets/audio/sfx/monsters/golem_big/hit_03.wav")]
const BIG_JAM: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/golem_big/hurt_01.wav"), preload("res://assets/audio/sfx/monsters/golem_big/hurt_02.wav"), preload("res://assets/audio/sfx/monsters/golem_big/hurt_03.wav")]
const BIG_OFF: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/golem_big/death_01.wav"), preload("res://assets/audio/sfx/monsters/golem_big/death_02.wav")]

@export var circle := 8.0 ## Радиус обхода
@export var wake := 15.0
@export var plate_health := 5.0
@export var hammer_power := 2.5 ## Во столько раз молот сильнее бьёт по пластинам
@export var stomp_radius := 2.7

var is_awake := false

var _plates: Array[MeshInstance3D] = []
var _plate_left := 0.0
var _angle := 0.0
var _side := 1.0


func _ready() -> void:
	super()
	for child in get_children(): # Тот же голем, вдвое больше
		if child is Node3D:
			child.position *= BIG
	for child in get_children():
		if child is CollisionShape3D:
			child.shape.size *= BIG
		elif child is MeshInstance3D:
			child.mesh.size *= BIG
		elif child is Node3D:
			child.scale = Vector3.ONE * BIG
	_plate_left = plate_health
	if is_stopped:
		return
	var steel := LOOK.paint(Color(0.62, 0.66, 0.76))
	for i in 3:
		_plates.append(LOOK.box(self, Vector3(2.5, 0.75, 0.2), Vector3(0.0, 1.1 + i * 0.85, 2.75), steel))


func _physics_process(delta: float) -> void:
	if is_stopped:
		return
	if _jam > 0.0:
		super(delta)
		_key.scale *= BIG
		return
	_key.rotation.z += delta * 3.0
	var player := get_tree().get_first_node_in_group("player") as Player
	if not player:
		return
	var to_hero := (player.global_position - global_position) * Vector3(1.0, 0.0, 1.0)
	if not is_awake:
		if (player.global_position - _home).length() < wake:
			is_awake = true
			fight_started.emit()
		return
	if _busy:
		return
	if to_hero.length() < 5.5 and to_hero.normalized().dot(-global_basis.z) > 0.25:
		_strike(player)
		return
	_angle += _side * speed / circle * delta
	var goal := _home + Vector3(sin(_angle), 0.0, cos(_angle)) * circle
	var way := (goal - global_position) * Vector3(1.0, 0.0, 1.0)
	if way.length() < 0.05:
		return
	rotation.y += clampf(angle_difference(rotation.y, atan2(-way.x, -way.z)), -deg_to_rad(turn) * delta, deg_to_rad(turn) * delta)
	global_position += way.limit_length(speed * 1.15 * delta)


## Подпрыгнул и топнул там, где стоял герой
func _strike(player: Player) -> void:
	_busy = true
	var spot := Vector3(player.global_position.x, _home.y, player.global_position.z)
	var mark := LOOK.ring(self, stomp_radius, spot)
	_sound(_voice()[0], 3.0)
	var from := global_position
	var land := from.move_toward(spot, 3.5)
	var tween := create_tween()
	tween.tween_interval(windup * 0.4)
	tween.tween_method(func(k: float) -> void: global_position = from.lerp(land, k) + Vector3.UP * sin(k * PI) * 1.8, 0.0, 1.0, windup * 0.6)
	await tween.finished
	mark.queue_free()
	_sound(_voice()[1], 4.0)
	VfxPool.spawn_effect(12, spot + Vector3.UP * 0.2)
	GameEvents.camera_shake_requested.emit(0.4, 0.2)
	if not is_stopped and _jam <= 0.0 and is_instance_valid(player):
		var way := player.global_position - spot
		if (way * Vector3(1.0, 0.0, 1.0)).length() < stomp_radius and way.y < 1.2:
			player.take_damage(1.0, way.slide(Vector3.UP).normalized() * 8.0)
	_angle = atan2(global_position.x - _home.x, global_position.z - _home.z)
	await get_tree().create_timer(rest).timeout
	_busy = false


func _voice() -> Array:
	return [BIG_WINDUP, BIG_STRIKE, BIG_HIT, BIG_JAM, BIG_OFF]


func _unjam() -> void:
	super()
	_key.scale = Vector3.ONE * BIG


func take_damage(amount: float, force: Vector3, heavy: bool = false) -> void:
	if is_stopped:
		return
	if _plates.is_empty():
		super(amount, force, heavy)
		return
	_sound(_voice()[2])
	var player := get_tree().get_first_node_in_group("player") as Player
	if to_local(player.global_position).z < 0.4:
		return # Пластины сзади, спереди только звон
	_plate_left -= amount * (hammer_power if player.hammer.is_equipped() else 1.0)
	if _plate_left > 0.0:
		return
	_plate_left = plate_health
	_side = -_side
	_sound(_voice()[3], 2.0)
	var plate: MeshInstance3D = _plates.pop_back()
	plate.top_level = true
	plate.global_position = to_global(Vector3(0.0, 2.0, 3.0))
	var tween := create_tween()
	tween.tween_property(plate, "global_position", to_global(Vector3(1.5 * _side, 0.1, 5.0)), 0.4)
	tween.parallel().tween_property(plate, "rotation:x", PI * 2.5, 0.4)
	GameEvents.camera_shake_requested.emit(0.35, 0.2)
