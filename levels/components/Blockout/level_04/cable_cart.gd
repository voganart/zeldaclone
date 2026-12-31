@tool
extends AnimatableBody3D

## Вагонетка на канате — короткий путь назад. Стоит без дела, пока молот не выкован.
## Встал — везёт на другой конец; ждёт там же, а если герой у другого конца — приезжает сама.

const KIT := preload("res://levels/components/Blockout/level_04/forge_kit.gd")
const SIDE := 3.6
const WAIT := 0.8

@export var to := Vector3(0, 20, 40) ## Другой конец, от своего места
@export var speed := 8.0

var current_velocity := Vector3.ZERO ## Читает герой при прыжке

var _home := Vector3.ZERO
var _part := 0.0
var _goal := 0.0
var _stood := 0.0
var _left := true ## Сошёл после поездки: иначе она уехала бы обратно
var _lamp := KIT.paint(KIT.IRON, true)


func _ready() -> void:
	collision_layer = 8
	collision_mask = 0
	var wood := KIT.paint(Color("#a9705c"))
	var iron := KIT.paint(KIT.IRON)
	KIT.box(self, Vector3(SIDE, 0.4, SIDE), wood, Vector3(0, -0.2, 0))
	for x: int in [-1, 1]:
		for z: int in [-1, 1]:
			KIT.box(self, Vector3(0.16, 3.4, 0.16), iron, Vector3(x * SIDE * 0.46, 1.7, z * SIDE * 0.46))
	KIT.box(self, Vector3(SIDE, 0.25, SIDE), iron, Vector3(0, 3.5, 0))
	KIT.box(self, Vector3(0.5, 0.5, 0.5), _lamp, Vector3(0, 3.9, 0))
	KIT.solid(self, Vector3(SIDE, 0.4, SIDE), Vector3(0, -0.2, 0))
	_home = global_position
	var rope := KIT.tube(self, 0.07, 0.07, to.length(), iron)
	rope.top_level = true
	var way := to.normalized()
	var aside := way.cross(Vector3.UP).normalized()
	rope.global_transform = Transform3D(Basis(aside, way, aside.cross(way)), _home + to * 0.5 + Vector3.UP * 4.1)
	set_physics_process(not Engine.is_editor_hint())


func _physics_process(delta: float) -> void:
	var player := KIT.hero(self)
	if not player or not PlayerData.is_ability_unlocked(&"hammer"):
		return
	_lamp.albedo_color = KIT.GOOD
	if _part == _goal:
		_wait(player, delta)
	var before := global_position
	_part = move_toward(_part, _goal, speed * delta / to.length())
	global_position = _home + to * smoothstep(0.0, 1.0, _part)
	current_velocity = (global_position - before) / delta


func _wait(player: Player, delta: float) -> void:
	var at := player.global_position - global_position
	var inside := absf(at.x) < SIDE * 0.5 and absf(at.z) < SIDE * 0.5 and at.y > -0.3 and at.y < 2.5
	if not inside:
		_left = true
		_stood = 0.0
		var here := player.global_position.distance_to(global_position)
		var other := _home + to * (1.0 - _part)
		if here > 20.0 and player.global_position.distance_to(other) < 16.0:
			_goal = 1.0 - _goal
	elif _left and player.is_on_floor():
		_stood += delta
		if _stood > WAIT:
			_stood = 0.0
			_left = false
			_goal = 1.0 - _goal
			AudioManager.play_sfx_3d(KIT.RATTLE, global_position)
