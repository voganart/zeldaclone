extends "res://tools/gen_hero_reactions.gd"

## Собирает движения с молотом: hammer_moves.tres — тело (три удара и сжатый кулак), hammer_swings.tres — сам молот
## (удары, стойка, бег, удар сверху; поля группы Pose в hammer.gd). Ключи только по краям и на пиках, между ними Easing.
## Готовые клипы не трогает: пересобрать — назвать их после --, всё разом — all.
##   godot --headless --path . --script tools/gen_hammer_moves.gd -- strike_1

const MOVES := "res://entities/player/animations/hammer_moves.tres"
const SWINGS := "res://entities/player/animations/hammer_swings.tres"
const SWING_FIELDS: Array[String] = ["grip", "shaft", "flat", "spread", "twist"]
const THROUGH := 1.0 ## Молот проходит середину дуги не тормозя

const GRIPS := {"fist_l": 1.0, "fist_r": 1.0}
## Молот отведён вправо, вес на правой ноге
const WIND_R := {
	"drop": Vector3(-0.03, -0.07, -0.07), "hips": Vector3(-2, -22, 2), "spine": Vector3(-3, -12, 0), "chest": Vector3(-5, -14, 0), "neck": Vector3(4, 16, 0), "head": Vector3(4, 28, 0),
	"foot_l": Vector3(0.03, 0, 0.12), "foot_r": Vector3(0.06, 0, -0.17), "heel_l": 14.0,
}
const HIT_R := {
	"drop": Vector3(0.02, -0.21, 0.12), "hips": Vector3(24, 14, 0), "spine": Vector3(14, 8, 0), "chest": Vector3(10, 8, 0), "neck": Vector3(-14, -10, 0), "head": Vector3(-20, -14, 0),
	"foot_l": Vector3(0.05, 0, -0.26), "foot_r": Vector3(0.05, 0, 0.27), "heel_l": 48.0, "knee_l": Vector3(0.35, -0.4, 1), "knee_r": Vector3(0.35, 0.3, 1),
}
const REST_R := {
	"drop": Vector3(0.02, -0.18, 0.10), "hips": Vector3(20, 12, 0), "spine": Vector3(12, 6, 0), "chest": Vector3(8, 6, 0), "neck": Vector3(-12, -8, 0), "head": Vector3(-18, -12, 0),
	"foot_l": Vector3(0.05, 0, -0.26), "foot_r": Vector3(0.05, 0, 0.27), "heel_l": 44.0, "knee_l": Vector3(0.35, -0.4, 1), "knee_r": Vector3(0.35, 0.3, 1),
}
## То же слева
const WIND_L := {
	"drop": Vector3(0.03, -0.08, -0.05), "hips": Vector3(-2, 20, -2), "spine": Vector3(-3, 10, 0), "chest": Vector3(-4, 10, 0), "neck": Vector3(4, -14, 0), "head": Vector3(4, -24, 0),
	"foot_r": Vector3(0.03, 0, 0.14), "foot_l": Vector3(0.06, 0, -0.17), "heel_r": 14.0,
}
const HIT_L := {
	"drop": Vector3(-0.02, -0.21, 0.12), "hips": Vector3(24, -10, 0), "spine": Vector3(14, -6, 0), "chest": Vector3(10, -6, 0), "neck": Vector3(-14, 8, 0), "head": Vector3(-20, 10, 0),
	"foot_r": Vector3(0.05, 0, -0.26), "foot_l": Vector3(0.05, 0, 0.27), "heel_r": 48.0, "knee_r": Vector3(0.35, -0.4, 1), "knee_l": Vector3(0.35, 0.3, 1),
}
const REST_L := {
	"drop": Vector3(-0.02, -0.18, 0.10), "hips": Vector3(20, -8, 0), "spine": Vector3(12, -5, 0), "chest": Vector3(8, -5, 0), "neck": Vector3(-12, 6, 0), "head": Vector3(-18, 8, 0),
	"foot_r": Vector3(0.05, 0, -0.26), "foot_l": Vector3(0.05, 0, 0.27), "heel_r": 44.0, "knee_r": Vector3(0.35, -0.4, 1), "knee_l": Vector3(0.35, 0.3, 1),
}
## Третий: присел с молотом за плечом, взлетел, обрушил
const CROUCH_3 := {
	"drop": Vector3(-0.02, -0.17, -0.08), "hips": Vector3(4, -26, 0), "spine": Vector3(-2, -14, 0), "chest": Vector3(-6, -16, 0), "neck": Vector3(2, 18, 0), "head": Vector3(-4, 34, 0),
	"foot_l": Vector3(0.06, 0, 0.16), "foot_r": Vector3(0.08, 0, -0.18), "knee_l": Vector3(0.45, 0, 1), "knee_r": Vector3(0.5, 0, 1),
}
const HOP_3 := {
	"drop": Vector3(0, 0.24, 0.02), "hips": Vector3(-8, -6, 0), "spine": Vector3(-8, -4, 0), "chest": Vector3(-8, -4, 0), "neck": Vector3(4, 4, 0), "head": Vector3(8, 6, 0),
	"foot_l": Vector3(0.04, 0.28, -0.10), "foot_r": Vector3(0.04, 0.34, -0.22), "knee_l": Vector3(0.35, 0, 1), "knee_r": Vector3(0.35, 0, 1),
}
const HIT_3 := {
	"drop": Vector3(0, -0.26, 0.10), "hips": Vector3(30, 0, 0), "spine": Vector3(16, 0, 0), "chest": Vector3(10, 0, 0), "neck": Vector3(-18, 0, 0), "head": Vector3(-26, 0, 0),
	"foot_l": Vector3(0.10, 0, 0.14), "foot_r": Vector3(0.10, 0, -0.10), "knee_l": Vector3(0.7, 0, 1), "knee_r": Vector3(0.7, 0, 1),
}
const REST_3 := {
	"drop": Vector3(0, -0.22, 0.09), "hips": Vector3(26, 0, 0), "spine": Vector3(14, 0, 0), "chest": Vector3(8, 0, 0), "neck": Vector3(-14, 0, 0), "head": Vector3(-22, 0, 0),
	"foot_l": Vector3(0.10, 0, 0.14), "foot_r": Vector3(0.10, 0, -0.10), "knee_l": Vector3(0.7, 0, 1), "knee_r": Vector3(0.7, 0, 1),
}

## Удар сверху: сжался в кувырке, прогнулся с молотом за спиной, вбил его в землю с колена
const TUCK_S := {
	"drop": Vector3(0, 0.12, 0.0), "hips": Vector3(16, 0, 0), "spine": Vector3(20, 0, 0), "chest": Vector3(14, 0, 0), "neck": Vector3(12, 0, 0), "head": Vector3(14, 0, 0),
	"foot_l": Vector3(0.04, 0.42, 0.16), "foot_r": Vector3(0.04, 0.42, 0.10), "knee_l": Vector3(0.3, 0, 1), "knee_r": Vector3(0.3, 0, 1),
}
const ARCH_S := {
	"drop": Vector3(0, 0.16, 0.04), "hips": Vector3(12, 0, 0), "spine": Vector3(-20, 0, 0), "chest": Vector3(-18, 0, 0), "neck": Vector3(10, 0, 0), "head": Vector3(14, 0, 0),
	"foot_l": Vector3(0.08, 0.34, -0.30), "foot_r": Vector3(0.08, 0.24, -0.36), "knee_l": Vector3(0.35, 0, 1), "knee_r": Vector3(0.35, 0, 1),
}
const HIT_S := {
	"drop": Vector3(0, -0.32, 0.06), "hips": Vector3(36, 0, 0), "spine": Vector3(20, 0, 0), "chest": Vector3(14, 0, 0), "neck": Vector3(-20, 0, 0), "head": Vector3(-30, 0, 0),
	"foot_l": Vector3(0.10, 0, 0.26), "foot_r": Vector3(0.08, 0, -0.32), "heel_r": 50.0, "knee_l": Vector3(0.5, 0.3, 1), "knee_r": Vector3(0.5, -0.4, 1),
}
const REST_S := {
	"drop": Vector3(0, -0.27, 0.05), "hips": Vector3(30, 0, 0), "spine": Vector3(16, 0, 0), "chest": Vector3(10, 0, 0), "neck": Vector3(-16, 0, 0), "head": Vector3(-24, 0, 0),
	"foot_l": Vector3(0.10, 0, 0.26), "foot_r": Vector3(0.08, 0, -0.32), "heel_r": 46.0, "knee_l": Vector3(0.5, 0.3, 1), "knee_r": Vector3(0.5, -0.4, 1),
}

## Длина, ключи [время, поза, easing], шаг вперёд {время: метры}
var moves := {
	&"strike_1": [0.95, [[0.0, {}], [0.28, WIND_R, SNAP], [0.42, HIT_R], [0.56, REST_R], [0.95, {}]], {0.0: 0.0, 0.26: 0.0, 0.42: 0.9, 0.95: 0.9}],
	&"strike_2": [0.95, [[0.0, REST_R], [0.30, WIND_L, SNAP], [0.44, HIT_L], [0.58, REST_L], [0.95, {}]], {0.0: 0.0, 0.28: 0.0, 0.44: 1.0, 0.95: 1.0}],
	&"strike_3": [1.3, [[0.0, REST_L], [0.36, CROUCH_3], [0.54, HOP_3, SNAP], [0.64, HIT_3], [0.86, REST_3], [1.3, {}]], {0.0: 0.0, 0.38: 0.0, 0.64: 1.5, 1.3: 1.5}],
	&"slam_air": [3.0, [[0.0, TUCK_S], [0.2, TUCK_S], [0.36, ARCH_S], [3.0, ARCH_S]], {0.0: 0.0}],
	&"slam_land": [0.75, [[0.0, HIT_S], [0.34, REST_S], [0.75, {}]], {0.0: 0.0}],
}

## Молот. Ключ: [время, grip, shaft, flat, spread, twist, easing]
var swings := {
	&"strike_1": [0.95, false, [
		[0.0, Vector3(0.14, -0.10, 0.34), Vector3(0.55, 0.75, 0.05), Vector3.RIGHT, 0.26, 0.0],
		[0.28, Vector3(0.24, 0.12, 0.22), Vector3(0.72, 0.52, -0.52), Vector3(0.6, 0.0, 0.75), 0.26, 0.0, SNAP],
		[0.37, Vector3(0.14, 0.06, 0.40), Vector3(0.50, 0.72, 0.50), Vector3(0.8, -0.5, 0.0), 0.26, 0.0, THROUGH],
		[0.42, Vector3(0.05, -0.20, 0.36), Vector3(-0.08, -0.43, 0.90), Vector3.RIGHT, 0.26, 0.0],
		[0.56, Vector3(0.05, -0.17, 0.35), Vector3(-0.08, -0.33, 0.94), Vector3.RIGHT, 0.26, 0.0],
		[0.95, Vector3(0.12, -0.16, 0.34), Vector3(0.55, 0.75, 0.05), Vector3.RIGHT, 0.26, 0.0],
	]],
	&"strike_2": [0.95, false, [
		[0.0, Vector3(0.05, -0.17, 0.35), Vector3(-0.08, -0.33, 0.94), Vector3.RIGHT, 0.26, 0.0],
		[0.30, Vector3(-0.16, 0.10, 0.28), Vector3(-0.74, 0.52, -0.50), Vector3(0.6, 0.0, -0.75), 0.17, 0.0, SNAP],
		[0.39, Vector3(-0.06, 0.06, 0.40), Vector3(-0.50, 0.72, 0.50), Vector3(0.8, 0.5, 0.0), 0.2, 0.0, THROUGH],
		[0.44, Vector3(0.04, -0.20, 0.36), Vector3(0.08, -0.43, 0.90), Vector3.RIGHT, 0.26, 0.0],
		[0.58, Vector3(0.04, -0.17, 0.35), Vector3(0.08, -0.33, 0.94), Vector3.RIGHT, 0.26, 0.0],
		[0.95, Vector3(0.12, -0.16, 0.34), Vector3(0.55, 0.75, 0.05), Vector3.RIGHT, 0.26, 0.0],
	]],
	&"strike_3": [1.3, false, [
		[0.0, Vector3(0.04, -0.17, 0.35), Vector3(0.08, -0.33, 0.94), Vector3.RIGHT, 0.26, 0.0],
		[0.36, Vector3(0.26, 0.10, 0.20), Vector3(0.66, 0.30, -0.70), Vector3(0.75, 0.0, 0.6), 0.26, 0.0],
		[0.54, Vector3(0.10, 0.26, 0.42), Vector3(0.34, 0.90, 0.28), Vector3.RIGHT, 0.22, 0.0, SNAP],
		[0.64, Vector3(0.03, -0.18, 0.38), Vector3(0.0, -0.52, 0.86), Vector3.RIGHT, 0.26, 0.0],
		[0.86, Vector3(0.03, -0.16, 0.37), Vector3(0.0, -0.48, 0.88), Vector3.RIGHT, 0.26, 0.0],
		[1.3, Vector3(0.12, -0.16, 0.34), Vector3(0.55, 0.75, 0.05), Vector3.RIGHT, 0.26, 0.0],
	]],
	&"idle": [2.6, true, [
		[0.0, Vector3(0.12, -0.16, 0.34), Vector3(0.55, 0.75, 0.05), Vector3.RIGHT, 0.26, 12.0],
		[1.3, Vector3(0.12, -0.185, 0.335), Vector3(0.59, 0.72, 0.05), Vector3.RIGHT, 0.26, 14.0],
		[2.6, Vector3(0.12, -0.16, 0.34), Vector3(0.55, 0.75, 0.05), Vector3.RIGHT, 0.26, 12.0],
	]],
	# Не по времени, а по ногам: слева левая ступня впереди, справа правая (hammer.gd, _carry)
	&"run": [1.0, false, [
		[0.0, Vector3(0.18, -0.20, 0.30), Vector3(0.78, 0.55, -0.22), Vector3.RIGHT, 0.26, 24.0],
		[0.5, Vector3(0.15, -0.16, 0.32), Vector3(0.70, 0.66, -0.12), Vector3.RIGHT, 0.26, 16.0],
		[1.0, Vector3(0.12, -0.20, 0.33), Vector3(0.66, 0.66, -0.02), Vector3.RIGHT, 0.26, 8.0],
	]],
	&"slam_start": [0.5, false, [
		[0.0, Vector3(0.10, -0.04, 0.38), Vector3(0.20, 0.80, 0.55), Vector3.RIGHT, 0.24, 0.0],
		[0.2, Vector3(0.05, 0.12, 0.40), Vector3(0.06, 0.90, 0.40), Vector3.RIGHT, 0.22, 0.0],
		[0.34, Vector3(0.04, 0.44, 0.12), Vector3(0.04, 0.50, -0.86), Vector3.RIGHT, 0.2, 0.0],
		[0.5, Vector3(0.04, 0.44, 0.12), Vector3(0.04, 0.50, -0.86), Vector3.RIGHT, 0.2, 0.0],
	]],
	&"slam_fall": [0.2, false, [
		[0.0, Vector3(0.04, 0.44, 0.12), Vector3(0.04, 0.50, -0.86), Vector3.RIGHT, 0.2, 0.0],
		[0.2, Vector3(0.04, 0.36, 0.32), Vector3(0.04, 0.98, 0.10), Vector3.RIGHT, 0.22, 0.0],
	]],
	&"slam_hit": [0.45, false, [
		[0.0, Vector3(0.03, -0.22, 0.38), Vector3(0.0, -0.42, 0.90), Vector3.RIGHT, 0.26, 0.0],
		[0.16, Vector3(0.03, -0.20, 0.37), Vector3(0.0, -0.38, 0.92), Vector3.RIGHT, 0.26, 0.0],
		[0.45, Vector3(0.12, -0.16, 0.34), Vector3(0.55, 0.75, 0.05), Vector3.RIGHT, 0.26, 12.0],
	]],
}


func _initialize() -> void:
	var model: Node = load(HERO).instantiate()
	_skeleton = model.get_node("root/Skeleton3D")
	_make_fist()
	_read_idle((model.get_node("AnimationPlayer") as AnimationPlayer).get_animation(IDLE))
	var bodies: Dictionary[StringName, Animation] = {&"fist": _make_grip()}
	for clip: StringName in moves:
		bodies[clip] = _make_move(clip, moves[clip])
	var weapons: Dictionary[StringName, Animation] = {}
	for clip: StringName in swings:
		weapons[clip] = _make_swing(clip, swings[clip])
	_save(MOVES, bodies)
	_save(SWINGS, weapons)
	model.free()
	quit()


func _save(path: String, clips_made: Dictionary[StringName, Animation]) -> void:
	var asked := OS.get_cmdline_user_args()
	var library: AnimationLibrary = load(path) if ResourceLoader.exists(path) else AnimationLibrary.new()
	for clip in clips_made:
		if library.has_animation(clip):
			if not String(clip) in asked and not "all" in asked:
				continue
			library.remove_animation(clip)
		library.add_animation(clip, clips_made[clip])
		print("HAMMER ", clip)
	print("HAMMER ", path.get_file(), " ", error_string(ResourceSaver.save(library, path)))


func _make_move(clip: StringName, data: Array) -> Animation:
	var keys: Array = data[1].map(func(key: Array) -> Array:
		var full := key.duplicate()
		full[1] = (key[1] as Dictionary).merged(GRIPS)
		return full)
	var animation := _build(clip, [data[0], keys])
	var track := animation.add_track(Animation.TYPE_POSITION_3D)
	animation.track_set_path(track, TRACK + "c_traj")
	for time: float in data[2]:
		animation.track_insert_key(track, time, Vector3(0, 0, data[2][time]))
	return animation


func _make_grip() -> Animation:
	var animation := Animation.new()
	animation.length = 0.1
	for bone: String in _fist:
		var track := animation.add_track(Animation.TYPE_ROTATION_3D)
		animation.track_set_path(track, TRACK + bone)
		animation.track_insert_key(track, 0.0, _fist[bone])
	return animation


func _make_swing(clip: StringName, data: Array) -> Animation:
	var animation := Animation.new()
	animation.resource_name = clip
	animation.length = data[0]
	animation.loop_mode = Animation.LOOP_LINEAR if data[1] else Animation.LOOP_NONE
	for i in SWING_FIELDS.size():
		var track := animation.add_track(Animation.TYPE_VALUE)
		animation.track_set_path(track, ".:" + SWING_FIELDS[i])
		for key: Array in data[2]:
			var value: Variant = key[i + 1].normalized() if SWING_FIELDS[i] in ["shaft", "flat"] else key[i + 1]
			animation.track_insert_key(track, key[0], value, key[6] if key.size() > 6 else SOFT)
	return animation
