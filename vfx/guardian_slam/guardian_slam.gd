extends "res://vfx/VfxGroundSlam/vfx_ground_slam.gd"
## Удар кулаков Стража о землю: раскладка и ход времени - как у удара героя, камень и огонь свои.
## Живёт у босса, а не в VfxPool: play() перезапускает.

@onready var _player: AnimationPlayer = $AnimationPlayer

func _ready() -> void:
	super()
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false
	_player.animation_finished.connect(func(_name: StringName) -> void: visible = false)

## Все части видны, но время вышло - рисовать нечего, а шейдеры собираются
func prewarm(spot: Vector3) -> void:
	global_position = spot
	time = 5.0
	visible = true
	for part: Node3D in [_crest, _dust, _light]:
		part.visible = true

func is_playing() -> bool:
	return _player.is_playing()

func play(center: Vector3) -> void:
	global_position = center
	visible = true
	_sparks.restart()
	_player.stop(true)
	_player.play("play")
	_player.seek(0.0, true)
	time = 0.0
	radius = default_radius
