extends StaticBody3D

## Корень-стражник: пока стоит, закрывает сердцевину Цветка или кран. Меч срубает с одного удара, кулаком — с двух.

signal cut_down(root: Node3D)

const FISTS := 2
const SOUNDS: Array[AudioStream] = [preload("res://assets/audio/sfx/crate/crate_break_01.wav"), preload("res://assets/audio/sfx/crate/crate_break_02.wav"), preload("res://assets/audio/sfx/crate/crate_break_03.wav")]
const LOOK := preload("res://entities/enemies/garden/garden_look.gd")
const LAYER := 4

var _left := FISTS

@onready var _anim: AnimationPlayer = $Model/AnimationPlayer


func setup(look: RefCounted) -> void:
	look.dress($Model)


func _ready() -> void:
	_anim.play("grow")
	_anim.queue("idle")
	VfxPool.spawn_effect(8, global_position)


func take_damage(amount: float, knockback: Vector3, _is_heavy: bool = false) -> void:
	if _left <= 0:
		return
	_left -= FISTS if PlayerData.sword_equipped or amount >= FISTS else 1
	AudioManager.play_sfx_3d(SOUNDS.pick_random(), global_position)
	if _left > 0:
		$HitFlash.flash()
		_anim.play("hit", 0.05)
		_anim.queue("idle")
		return
	_throw_pieces(knockback)
	cut_down.emit(self)
	queue_free()


## Уходит в пол без боя
func leave() -> void:
	if _left <= 0:
		return
	_left = 0
	collision_layer = 0
	_anim.play("leave", 0.05)
	_anim.animation_finished.connect(func(_name: StringName) -> void: queue_free())


func _throw_pieces(push: Vector3) -> void:
	for i in 3:
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.13 - 0.03 * i
		mesh.bottom_radius = 0.19 - 0.03 * i
		mesh.height = 0.55
		mesh.radial_segments = 7
		var piece := MeshInstance3D.new()
		piece.mesh = mesh
		piece.material_override = LOOK.paint(Color("63635a"))
		piece.position = global_position + Vector3.UP * (0.4 + 0.55 * i)
		LOOK.throw_piece(get_tree().current_scene, piece, Vector3(0.35, 0.55, 0.35), push.limit_length(5.0) + Vector3(randf_range(-2, 2), 3.0 + i, randf_range(-2, 2)))
