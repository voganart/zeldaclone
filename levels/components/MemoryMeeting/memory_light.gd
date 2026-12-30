extends Node3D

## Огонёк из Амулета: выпорхнул, покружил у груди и по дуге полетел к месту следующей встречи. Там растаял.

const HOVER := 0.7 ## Столько кружит у груди, чтобы его заметили
const SPEED := 13.0 ## м/с, пока время полёта в границах FLIGHT
const FLIGHT := Vector2(2.0, 3.0) ## Полёт не короче и не длиннее, с
const ARRIVE_HEIGHT := 1.2
const SOUND := preload("res://assets/audio/sfx/vabita/light_fly.wav")

@onready var _sparks: GPUParticles3D = $Sparks
@onready var _trail: GPUParticles3D = $Trail
@onready var _glow: Node3D = $Glow


func fly(amulet: AmuletGlow, target: Vector3) -> void:
	global_position = amulet.gem()
	_glow.scale = Vector3.ONE * 0.01
	var goal := target + Vector3.UP * ARRIVE_HEIGHT
	var forward := (goal - global_position).slide(Vector3.UP).normalized()
	var side := forward.cross(Vector3.UP)
	AudioManager.play_ui_sound(SOUND, -8.0)

	var tween := create_tween()
	tween.tween_property(_glow, ^"scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Герой в это время может бежать: первый круг огонёк делает вокруг него
	tween.parallel().tween_method(func(weight: float) -> void:
		if is_instance_valid(amulet):
			var angle := weight * TAU * 0.75
			var orbit := (forward * cos(angle) + side * sin(angle)) * 0.75 * weight
			global_position = amulet.gem() + orbit + Vector3.UP * 1.1 * weight,
		0.0, 1.0, HOVER).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	await tween.finished

	var from := global_position
	var distance := from.distance_to(goal)
	var lift := clampf(distance * 0.28, 1.5, 7.0)
	var near := from + forward * distance * 0.15 + Vector3.UP * lift + side * distance * 0.06
	var far := goal - forward * distance * 0.25 + Vector3.UP * lift
	tween = create_tween()
	tween.tween_method(func(weight: float) -> void:
		global_position = from.bezier_interpolate(near, far, goal, weight),
		0.0, 1.0, clampf(distance / SPEED, FLIGHT.x, FLIGHT.y)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void:
		_sparks.restart()
		_trail.emitting = false)
	tween.tween_property(_glow, ^"scale", Vector3.ONE * 1.7, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(_glow, ^"scale", Vector3.ONE * 0.01, 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property($Glow/Light, ^"light_energy", 0.0, 0.75)
	tween.tween_interval(0.8)
	tween.tween_callback(queue_free)
