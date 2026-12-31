@tool
extends StaticBody3D

## Свая: вбивает её только молот — им самим или ударом о землю с ним. Верный ли порядок, решает pile_puzzle.gd (родитель).

signal driven(pile: Node3D)

const KIT := preload("res://levels/components/Blockout/level_04/forge_kit.gd")
const HEIGHT := 1.8
const SUNK := 1.5
const COLD := Color(0.42, 0.44, 0.52)
const HOT := Color(1.0, 0.5, 0.12)

@export_range(1, 5) var mark := 1 ## Сколько зарубок на свае
@export var radius := 2.6 ## Удар не дальше этого засчитывается

var is_down := false

var _paint := StandardMaterial3D.new()
var _body := Node3D.new()
var _shape := CollisionShape3D.new()


func _ready() -> void:
	collision_layer = 8 | 16
	collision_mask = 0
	add_child(_body)
	var post := CylinderMesh.new()
	post.top_radius = 0.75
	post.bottom_radius = 0.75
	post.height = HEIGHT
	post.material = _paint
	_paint.albedo_color = COLD
	_paint.emission = HOT
	_add_mesh(post, Vector3.UP * HEIGHT * 0.5)
	var notch := BoxMesh.new()
	notch.size = Vector3(0.18, 0.7, 0.12)
	notch.material = StandardMaterial3D.new()
	notch.material.albedo_color = HOT
	for i in mark:
		var x := (i - (mark - 1) * 0.5) * 0.36
		_add_mesh(notch, Vector3(x, 1.15, 0.75))
		_add_mesh(notch, Vector3(x, HEIGHT, 0.0)).rotation.x = PI * 0.5
	var tube := CylinderShape3D.new()
	tube.radius = 0.75
	tube.height = HEIGHT
	_shape.shape = tube
	_shape.position.y = HEIGHT * 0.5
	add_child(_shape)
	if not Engine.is_editor_hint():
		add_to_group(&"slam_seals")


func _add_mesh(shape: Mesh, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.position = at
	_body.add_child(part)
	return part


func on_ground_slam() -> void:
	if is_down:
		return
	if not PlayerData.is_ability_unlocked(&"hammer"): # Кулаком не вбить: дрогнула и встала
		AudioManager.play_sfx_3d(KIT.CLANG.pick_random(), global_position)
		var shiver := create_tween()
		shiver.tween_property(_body, "position:y", -0.15, 0.06)
		shiver.tween_property(_body, "position:y", 0.0, 0.2)
		return
	AudioManager.play_sfx_3d(KIT.THUD, global_position)
	_move(true)
	driven.emit(self)


func take_damage(_amount: float, _knockback: Vector3 = Vector3.ZERO, _is_heavy: bool = false) -> void:
	if PlayerData.held_weapon() == &"hammer":
		on_ground_slam()
	else:
		AudioManager.play_sfx_3d(KIT.CLANG.pick_random(), global_position)


## Уже вбита в прошлый заход
func set_down() -> void:
	_move(true)


func rise() -> void:
	_move(false)


func _move(down: bool) -> void:
	is_down = down
	_paint.emission_enabled = down
	_shape.set_deferred(&"disabled", down)
	create_tween().tween_property(_body, "position:y", -SUNK if down else 0.0, 0.15 if down else 0.6).set_trans(Tween.TRANS_BACK)
