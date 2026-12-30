extends Node3D

## Алый плащ в руках Вабиты: полотнище висит между кистями и отстаёт от них, потом перелетает на плечи Тико.

const COLS := 8
const ROWS := 6
const LENGTH := 0.72
const FLARE := 1.35 ## Низ шире верха
const COLOR := Color(1.0, 0.16, 0.10)
const TRIM := Color(1.0, 0.72, 0.22)
const BACK := Vector3(0.19, 1.05, -0.13) ## Плечи Тико, левое; правое зеркально

@export var skeleton: Skeleton3D

var _tiko: Node3D
var _given := 0.0 # 0 — в руках, 1 — на плечах
var _lag := Vector3.ZERO
var _last := Vector3.ZERO
var _mesh := ImmediateMesh.new()

@onready var _cloth: MeshInstance3D = $Cloth


func _ready() -> void:
	_cloth.mesh = _mesh
	_cloth.top_level = true
	_cloth.global_transform = Transform3D.IDENTITY
	hide()
	set_process(false)


func take() -> void:
	_given = 0.0
	_tiko = null
	_last = _hand("l")
	show()
	set_process(true)
	_cloth.transparency = 1.0
	create_tween().tween_property(_cloth, "transparency", 0.0, 0.4)


func give(tiko: Node3D, time: float) -> void:
	_tiko = tiko
	var tween := create_tween()
	tween.tween_property(self, "_given", 1.0, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void:
		hide()
		set_process(false))


func _hand(side: String) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("middle1." + side)).origin


func _process(delta: float) -> void:
	var left := _hand("l")
	var right := _hand("r")
	if _tiko:
		var over := Vector3.UP * 0.5 * sin(_given * PI) # Через голову
		left = left.lerp(_tiko.global_transform * BACK, _given) + over
		right = right.lerp(_tiko.global_transform * (BACK * Vector3(-1, 1, 1)), _given) + over
	_lag = _lag.lerp((left - _last) / maxf(delta, 0.001), 1.0 - exp(-9.0 * delta))
	_last = left
	var down := (Vector3.DOWN * 3.0 - _lag).normalized()
	var across := right - left
	var normal := across.cross(down).normalized()
	var time := Time.get_ticks_msec() * 0.001

	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in ROWS - 1:
		for col in COLS - 1:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var u := float(col + corner.x) / (COLS - 1)
				var v := float(row + corner.y) / (ROWS - 1)
				var wave := sin(u * 9.0 + time * 7.0 - v * 4.0) * 0.045 * v + sin(u * PI) * 0.05
				var point := left + across * (0.5 + (u - 0.5) * lerpf(1.0, FLARE, v))
				point += Vector3.DOWN * sin(u * PI) * 0.05 + down * LENGTH * v + normal * wave
				var fold := 0.72 + 0.28 * sin(u * 9.0 + time * 7.0 - v * 4.0 + 1.2)
				_mesh.surface_set_color((TRIM if row == ROWS - 2 else COLOR) * Color(fold, fold, fold, 1.0))
				_mesh.surface_add_vertex(point)
	_mesh.surface_end()
