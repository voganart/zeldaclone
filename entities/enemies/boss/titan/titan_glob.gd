extends Node3D

## Плевок Титана: метка на полу, ком летит дугой, потом лужа лавы. Лужа гаснет сама.

signal touched(center: Vector3) ## Задел героя: ком или лужа. Урон решает Титан

const SHAPES := preload("res://entities/enemies/boss/titan/titan_shapes.gd")
const SND_LAND := preload("res://assets/audio/sfx/water/splash_02.wav")
const ARC := 5.0

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _flight := 1.0
var _radius := 1.7
var _burn := 6.0
var _time := 0.0
var _landed := false
var _marker: MeshInstance3D
var _ball: MeshInstance3D
var _puddle: MeshInstance3D


func launch(from: Vector3, to: Vector3, flight: float, radius: float, burn: float, marker: MeshInstance3D) -> void:
	_from = from
	_to = to
	_flight = flight
	_radius = radius
	_burn = burn
	_marker = marker
	add_child(marker)
	var paint := SHAPES.paint(Color("#ff8a28"), true)
	_ball = SHAPES.ball(self, 0.7, paint)
	_ball.top_level = true
	_puddle = SHAPES.tube(self, radius, radius, 0.06, paint)
	_puddle.top_level = true
	_puddle.global_position = to + Vector3.UP * 0.07
	_puddle.visible = false
	_physics_process(0.0)


func _physics_process(delta: float) -> void:
	_time += delta
	if not _landed:
		var t := minf(_time / _flight, 1.0)
		_marker.global_transform = Transform3D(Basis.from_scale(Vector3(_radius * 2.0, 1.0, _radius * 2.0)), _to + Vector3.UP * 0.13)
		_marker.visible = true
		_marker.set_instance_shader_parameter("progress", t)
		_ball.global_position = _from.lerp(_to, t) + Vector3.UP * sin(t * PI) * ARC
		if t < 1.0:
			return
		_landed = true
		_time = 0.0
		_marker.visible = false
		_ball.visible = false
		_puddle.visible = true
		AudioManager.play_sfx_3d(SND_LAND, _to, true, -2.0)
		_check(1.6)
		return
	# Перед концом съёживается: видно, что скоро погаснет
	var size := clampf((_burn - _time) / 0.8, 0.02, 1.0)
	_puddle.scale = Vector3(size, 1.0, size)
	if _time >= _burn:
		queue_free()
		return
	_check(0.25)


func _check(height: float) -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not player:
		return
	var gap := player.global_position - _to
	if Vector2(gap.x, gap.z).length() < _radius * _puddle.scale.x and gap.y < height and gap.y > -1.0:
		touched.emit(_to)
