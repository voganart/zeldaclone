extends "res://tools/gen_hero_reactions.gd"

## Собирает укол из переката в entities/player/animations/sword_moves.tres (позы словами, как у жестов).
## Правую руку и клинок ведёт slash_4 в Sword.tscn, здесь тело, ноги и рывок вперёд (c_traj).
##   godot --headless --path . --script tools/gen_sword_thrust.gd

const SWORD_OUT := "res://entities/player/animations/sword_moves.tres"
const LENGTH := 0.55
const TRAVEL := {0.0: 0.0, 0.07: 0.15, 0.17: 1.9, 0.27: 2.15, 0.55: 2.15} ## Рывок, м

## Сжался после переката, меч отведён к бедру
const COIL := {
	"drop": Vector3(0, -0.21, -0.06), "hips": Vector3(14, -22, 0), "spine": Vector3(10, -10, 0), "chest": Vector3(8, -14, 0), "neck": Vector3(-8, 14, 0), "head": Vector3(-16, 26, 0),
	"foot_l": Vector3(0.03, 0, 0.16), "foot_r": Vector3(0.04, 0, -0.16), "heel_r": 38.0, "knee_l": Vector3(0.35, 0.3, 1), "knee_r": Vector3(0.45, -0.2, 1),
	"shoulder_l": Vector3(0, -10, 8), "fist_l": 0.7, "fist_r": 0.9,
}
## Выпад: правая нога далеко впереди, корпус стелется за клинком
const STAB := {
	"drop": Vector3(0, -0.24, 0.13), "hips": Vector3(22, 24, 0), "spine": Vector3(10, 10, 0), "chest": Vector3(6, 14, 0), "neck": Vector3(-14, -16, 0), "head": Vector3(-22, -26, 0),
	"foot_l": Vector3(0.03, 0, -0.30), "foot_r": Vector3(0.0, 0, 0.36), "heel_l": 58.0, "knee_l": Vector3(0.3, -0.5, 1), "knee_r": Vector3(0.2, 0.3, 1),
	"shoulder_r": Vector3(0, -24, 0), "shoulder_l": Vector3(0, 16, 6), "fist_l": 0.7, "fist_r": 0.9,
}
const HOLD := {
	"drop": Vector3(0, -0.22, 0.11), "hips": Vector3(19, 21, 0), "spine": Vector3(9, 9, 0), "chest": Vector3(5, 12, 0), "neck": Vector3(-12, -14, 0), "head": Vector3(-19, -24, 0),
	"foot_l": Vector3(0.03, 0, -0.29), "foot_r": Vector3(0.0, 0, 0.35), "heel_l": 54.0, "knee_l": Vector3(0.3, -0.5, 1), "knee_r": Vector3(0.2, 0.3, 1),
	"shoulder_r": Vector3(0, -20, 0), "shoulder_l": Vector3(0, 12, 6), "fist_l": 0.7, "fist_r": 0.9,
}


func _initialize() -> void:
	var model: Node = load(HERO).instantiate()
	_skeleton = model.get_node("root/Skeleton3D")
	_make_fist()
	_read_idle((model.get_node("AnimationPlayer") as AnimationPlayer).get_animation(IDLE))
	var clip := _build(&"thrust", [LENGTH, [[0.0, COIL], [0.07, COIL, SNAP], [0.17, STAB], [0.30, HOLD], [LENGTH, {}]]])
	var track := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(track, TRACK + "c_traj")
	for time: float in TRAVEL:
		clip.track_insert_key(track, time, Vector3(0, 0, TRAVEL[time]))
	var library := AnimationLibrary.new()
	library.add_animation(&"thrust", clip)
	print("THRUST ", clip.get_track_count(), " ", error_string(ResourceSaver.save(library, SWORD_OUT)))
	model.free()
	quit()
