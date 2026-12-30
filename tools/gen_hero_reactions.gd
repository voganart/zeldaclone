extends "res://tools/gen_vabita_anims.gd"

## Собирает жесты Тико в entities/player/animations/hero_reactions.tres. Проигрывает их hero_reactions.gd.
## Поза описана словами, как у Вабиты, но отсчёт идёт от первого кадра Boy_idle: чего нет в ключе, то стоит как в стойке.
## Ключи только в позах, между ними Easing. Готовые жесты не трогает: пересобрать — назвать их после --.
##   godot --headless --path . --script tools/gen_hero_reactions.gd -- slip

const HERO := "res://assets/models/characters/character.glb"
const IDLE := &"Boy_idle"
const HERO_OUT := "res://entities/player/animations/hero_reactions.tres"
const HIT := &"hit" ## Метка удара в клипе
const ARMS: Array[String] = ["arm_stretch", "forearm_stretch", "forearm_twist", "hand"]
const TWIST := 0.7 ## Доля поворота кисти, которую берёт предплечье: иначе запястье перекручивается в нитку

## Углы — в градусах (наклон вперёд, поворот к его левой руке, крен к его правой), правая сторона зеркальна.
## hand_* — запястье в осях груди (forward_* — в осях модели), foot_* — сдвиг лодыжки, foot_turn_* — поворот стопы,
## heel_* — насколько поднята пятка, когда носок стоит на земле; knee_* — куда смотрит колено.
const BASE := {
	"drop": Vector3.ZERO, "hips": Vector3.ZERO, "spine": Vector3.ZERO, "chest": Vector3.ZERO, "neck": Vector3.ZERO, "head": Vector3.ZERO,
	"shoulder_l": Vector3.ZERO, "shoulder_r": Vector3.ZERO, "fist_l": 0.0, "fist_r": 0.0,
	"forward_l": false, "forward_r": false, "stretch_l": 1.0, "stretch_r": 1.0,
	"foot_l": Vector3.ZERO, "foot_r": Vector3.ZERO, "foot_turn_l": Vector3.ZERO, "foot_turn_r": Vector3.ZERO,
	"heel_l": 0.0, "heel_r": 0.0, "knee_l": Vector3(0.25, 0, 1), "knee_r": Vector3(0.25, 0, 1),
}

const FISTS := {"fist_l": 0.8, "fist_r": 0.8}
## Руки перед собой ладонями наружу
const GUARD := {
	"shoulder_l": Vector3(0, -8, 24), "shoulder_r": Vector3(0, -8, 24),
	"hand_l": Vector3(0.400, 0.980, 0.270), "fingers_l": Vector3(0.20, 0.95, 0.10), "palm_l": Vector3(-0.15, 0.10, 1.0), "elbow_l": Vector3(0.8, -0.6, -0.3),
	"hand_r": Vector3(0.370, 0.900, 0.310), "fingers_r": Vector3(0.25, 0.95, 0.15), "palm_r": Vector3(-0.15, 0.10, 1.0), "elbow_r": Vector3(0.8, -0.6, -0.3),
}
## Руки скрещены на груди, правая поверх левой
const CROSSED := {
	"shoulder_l": Vector3(0, -26, 6), "shoulder_r": Vector3(0, -30, 6), "stretch_l": 1.12, "stretch_r": 1.15, "fist_l": 0.5, "fist_r": 0.5,
	"hand_l": Vector3(-0.010, 0.800, 0.260), "fingers_l": Vector3(-1.0, 0.15, -0.10), "palm_l": Vector3(0.0, -0.1, -1.0), "elbow_l": Vector3(0.9, -0.5, 0.1),
	"hand_r": Vector3(-0.010, 0.860, 0.310), "fingers_r": Vector3(-1.0, 0.10, -0.20), "palm_r": Vector3(0.0, -0.1, -1.0), "elbow_r": Vector3(0.9, -0.5, 0.1),
}
## Правый кулачок у груди, левый отведён назад
const CHEST_FIST := {
	"shoulder_r": Vector3(0, -20, 10), "hand_r": Vector3(0.170, 0.860, 0.310), "fingers_r": Vector3(-0.45, 0.85, 0.05), "palm_r": Vector3(-0.50, 0.0, -0.85), "elbow_r": Vector3(0.8, -0.6, -0.1), "fist_r": 1.0,
	"shoulder_l": Vector3(0, 6, 4), "hand_l": Vector3(0.390, 0.640, 0.030), "fingers_l": Vector3(0.0, -0.20, 1.0), "palm_l": Vector3(-1.0, 0.0, 0.0), "elbow_l": Vector3(0.6, 0.0, -0.8), "fist_l": 1.0,
}
const BECKON_OUT := {
	"hips": Vector3(3, 8, 0), "chest": Vector3(6, 12, 0), "head": Vector3(-4, -10, -6), "shoulder_r": Vector3(0, -26, 6), "drop": Vector3(0, -0.01, 0.04),
	"stretch_r": 1.12, "hand_r": Vector3(0.420, 1.130, 0.370), "fingers_r": Vector3(0.05, 0.55, 0.85), "palm_r": Vector3(-0.65, 0.45, -0.55), "elbow_r": Vector3(0.6, -0.8, 0.0),
}
const BECKON_IN := {
	"hips": Vector3(0, 2, 0), "chest": Vector3(-2, -2, 0), "head": Vector3(-6, -4, -8), "shoulder_r": Vector3(0, -10, 10), "drop": Vector3(0, -0.01, -0.01),
	"stretch_r": 1.12, "hand_r": Vector3(0.440, 1.130, 0.190), "fingers_r": Vector3(-0.15, 0.98, 0.0), "palm_r": Vector3(-0.60, -0.15, -0.80), "elbow_r": Vector3(0.6, -0.8, 0.0), "fist_r": 0.7,
}
## Правый кулак держит край накидки у груди
const GRIP := {
	"shoulder_l": Vector3(0, -12, 14), "shoulder_r": Vector3(0, -28, 14), "stretch_r": 1.12, "hand_r": Vector3(-0.030, 0.915, 0.275), "fingers_r": Vector3(-0.80, 0.55, -0.15), "palm_r": Vector3(-0.25, 0.0, -0.95), "elbow_r": Vector3(0.8, -0.6, 0.0), "fist_r": 1.0,
}
## На правом колене, левая ступня впереди
const KNEEL := {
	"drop": Vector3(0, -0.225, -0.02), "foot_l": Vector3(0.02, 0, 0.21), "foot_r": Vector3(0, 0.0, -0.20), "heel_r": 62.0, "knee_r": Vector3(0.15, -0.6, 1), "knee_l": Vector3(0.3, 0.4, 1),
}

const LIE := -0.30 ## Насколько таз ниже стойки, когда лежит
## Руки врозь и вверх, ладони вперёд
const FLAIL := {
	"hand_l": Vector3(0.520, 1.100, 0.120), "fingers_l": Vector3(0.75, 0.65, 0.1), "palm_l": Vector3(0.1, -0.2, 1.0), "elbow_l": Vector3(0.5, -0.8, -0.2), "hand_r": Vector3(0.520, 1.050, 0.160), "fingers_r": Vector3(0.75, 0.6, 0.2), "palm_r": Vector3(0.1, -0.2, 1.0), "elbow_r": Vector3(0.5, -0.8, -0.2),
}

# Ключ: [время, поза, easing до следующего ключа]
var reactions := {
	&"nod": [0.9, [
		[0.0, {}],
		[0.16, {"chest": Vector3(-3, 0, 0), "head": Vector3(-9, 0, 0)}],
		[0.36, {"drop": Vector3(0, -0.015, 0), "spine": Vector3(4, 0, 0), "chest": Vector3(7, 0, 0), "neck": Vector3(5, 0, 0), "head": Vector3(14, 0, 0)}],
		[0.50, {"drop": Vector3(0, -0.015, 0), "spine": Vector3(4, 0, 0), "chest": Vector3(6, 0, 0), "neck": Vector3(5, 0, 0), "head": Vector3(12, 0, 0)}],
		[0.9, {}],
	]],
	&"shake_head": [1.25, [
		[0.0, {}],
		[0.14, _with({"head": Vector3(6, -10, 0), "chest": Vector3(3, 2, 0)}, FISTS)],
		[0.34, _with({"head": Vector3(8, 38, -4), "drop": Vector3(-0.020, -0.015, 0), "hips": Vector3(0, -6, -3), "chest": Vector3(6, -12, 0), "shoulder_l": Vector3(0, 0, 12), "shoulder_r": Vector3(0, 0, 12)}, FISTS)],
		[0.54, _with({"head": Vector3(8, -38, 4), "drop": Vector3(0.020, -0.015, 0), "hips": Vector3(0, 6, 3), "chest": Vector3(6, 12, 0), "shoulder_l": Vector3(0, 0, 12), "shoulder_r": Vector3(0, 0, 12)}, FISTS)],
		[0.74, _with({"head": Vector3(8, 32, -4), "drop": Vector3(-0.017, -0.015, 0), "hips": Vector3(0, -5, -3), "chest": Vector3(6, -10, 0), "shoulder_l": Vector3(0, 0, 12), "shoulder_r": Vector3(0, 0, 12)}, FISTS)],
		[0.94, _with({"head": Vector3(8, -20, 4), "drop": Vector3(0.011, -0.015, 0), "hips": Vector3(0, 3, 2), "chest": Vector3(6, 6, 0), "shoulder_l": Vector3(0, 0, 12), "shoulder_r": Vector3(0, 0, 12)}, FISTS)],
		[1.25, {}],
	]],
	&"startle": [1.3, [
		[0.0, {}],
		[0.09, {"drop": Vector3(0, -0.05, 0.02), "chest": Vector3(8, 0, 0), "head": Vector3(8, 0, 0)}, SNAP],
		[0.21, _with(GUARD, {"drop": Vector3(0, 0.10, -0.16), "spine": Vector3(-6, 0, 0), "chest": Vector3(-12, 0, 0), "head": Vector3(0, 0, 0),
			"foot_l": Vector3(0.02, 0.11, -0.10), "foot_r": Vector3(0.02, 0.08, -0.20), "foot_turn_l": Vector3(20, 0, 0), "foot_turn_r": Vector3(25, 0, 0)})],
		[0.33, _with(GUARD, {"drop": Vector3(0, -0.07, -0.27), "spine": Vector3(-12, 0, 0), "chest": Vector3(-14, 0, 0), "neck": Vector3(10, 0, 0), "head": Vector3(6, 0, 0),
			"foot_l": Vector3(0.05, 0, -0.16), "foot_r": Vector3(0.05, 0, -0.34)})],
		[0.80, _with(GUARD, {"drop": Vector3(0, -0.055, -0.28), "spine": Vector3(-11, 0, 0), "chest": Vector3(-12, 0, 0), "neck": Vector3(9, 0, 0), "head": Vector3(5, 0, 5),
			"foot_l": Vector3(0.05, 0, -0.16), "foot_r": Vector3(0.05, 0, -0.34)})],
		[1.05, {"drop": Vector3(0, -0.02, -0.09), "chest": Vector3(2, 0, 0), "foot_l": Vector3(0.03, 0, -0.14), "foot_r": Vector3(0.02, 0.05, -0.10), "foot_turn_r": Vector3(10, 0, 0)}],
		[1.3, {}],
	]],
	&"annoyed": [1.5, [
		[0.0, {}],
		[0.17, _with(FISTS, {"drop": Vector3(0.035, 0.0, 0), "hips": Vector3(0, 0, -5), "chest": Vector3(-6, 0, 0), "head": Vector3(-6, 0, 0),
			"foot_r": Vector3(0, 0.20, 0.10), "foot_turn_r": Vector3(-12, 0, 0), "shoulder_l": Vector3(0, 0, 14), "shoulder_r": Vector3(0, 0, 14)}), SNAP],
		[0.28, _with(FISTS, {"drop": Vector3(0, -0.055, 0.02), "chest": Vector3(12, 0, 0), "head": Vector3(6, 0, 0),
			"foot_r": Vector3(0.03, 0, 0.05), "shoulder_l": Vector3(0, 0, 4), "shoulder_r": Vector3(0, 0, 4)})],
		[0.56, _with(CROSSED, {"drop": Vector3(0, -0.01, -0.01), "hips": Vector3(0, 14, 0), "chest": Vector3(-5, 16, 0), "head": Vector3(-10, 38, -5), "foot_r": Vector3(0.03, 0, 0.05)})],
		[1.12, _with(CROSSED, {"drop": Vector3(0, -0.015, -0.01), "hips": Vector3(0, 16, 0), "chest": Vector3(-3, 18, 0), "head": Vector3(-12, 42, -7), "foot_r": Vector3(0.03, 0, 0.05)})],
		[1.5, {}],
	]],
	&"joy": [1.25, [
		[0.0, {}],
		[0.17, _with(FISTS, {"drop": Vector3(0, -0.075, 0.0), "chest": Vector3(12, 0, 0), "head": Vector3(4, 0, 0)}), SNAP],
		[0.34, _with(CHEST_FIST, {"drop": Vector3(0, 0.036, 0.05), "chest": Vector3(-6, 6, 0), "head": Vector3(-8, -4, 8), "heel_l": 42.0, "heel_r": 42.0})],
		[0.54, _with(CHEST_FIST, {"drop": Vector3(0, 0.012, 0.035), "chest": Vector3(0, 8, 0), "head": Vector3(-4, -6, 10), "heel_l": 24.0, "heel_r": 24.0})],
		[0.82, _with(CHEST_FIST, {"drop": Vector3(0, 0.034, 0.05), "chest": Vector3(-5, 6, 0), "head": Vector3(-8, -4, 9), "heel_l": 35.0, "heel_r": 35.0})],
		[1.25, {}],
	]],
	&"call": [1.5, [
		[0.0, {}],
		[0.30, BECKON_OUT],
		[0.54, BECKON_IN],
		[0.78, BECKON_OUT],
		[1.04, BECKON_IN],
		[1.5, {}],
	]],
	&"reach": [1.5, [
		[0.0, {}],
		[0.14, {"drop": Vector3(0, -0.01, -0.02), "chest": Vector3(0, -6, 0), "head": Vector3(2, 0, 0)}],
		[0.46, {"drop": Vector3(0, -0.015, 0.09), "hips": Vector3(4, 8, 0), "chest": Vector3(6, 16, 0), "head": Vector3(-6, -14, 0), "heel_r": 14.0, "foot_l": Vector3(0, 0, 0.12),
			"forward_r": true, "stretch_r": 1.2, "shoulder_r": Vector3(0, -30, 6), "hand_r": Vector3(0.120, 1.030, 0.680), "fingers_r": Vector3(-0.05, 0.15, 1.0), "palm_r": Vector3(-0.25, -0.95, 0.10), "elbow_r": Vector3(0.7, -0.7, 0.0)}],
		[0.84, {"drop": Vector3(0, -0.015, 0.10), "hips": Vector3(4, 8, 0), "chest": Vector3(8, 16, 0), "head": Vector3(-4, -14, 4), "heel_r": 14.0, "foot_l": Vector3(0, 0, 0.12),
			"forward_r": true, "stretch_r": 1.2, "shoulder_r": Vector3(0, -30, 4), "hand_r": Vector3(0.120, 1.010, 0.690), "fingers_r": Vector3(-0.05, 0.0, 1.0), "palm_r": Vector3(-0.25, -0.95, 0.0), "elbow_r": Vector3(0.7, -0.7, 0.0)}],
		[1.20, {"drop": Vector3(0, -0.015, 0.05), "hips": Vector3(3, 5, 0), "chest": Vector3(9, 9, 0), "neck": Vector3(4, 0, 0), "head": Vector3(6, -8, 4), "heel_r": 8.0, "foot_l": Vector3(0, 0, 0.12),
			"forward_r": true, "stretch_r": 1.05, "shoulder_r": Vector3(0, -14, 0), "hand_r": Vector3(0.240, 0.700, 0.400), "fingers_r": Vector3(0.0, -0.7, 0.7), "palm_r": Vector3(-0.5, -0.6, -0.6), "elbow_r": Vector3(0.7, -0.3, -0.6)}],
		[1.5, {}],
	]],
	&"cape_grip": [1.5, [
		[0.0, {}],
		[0.16, {"drop": Vector3(0, 0.01, -0.02), "chest": Vector3(-4, 0, 0), "head": Vector3(-5, 0, 0), "shoulder_l": Vector3(0, 0, 10), "shoulder_r": Vector3(0, 0, 10)}],
		[0.50, _with(GRIP, {"drop": Vector3(0, -0.02, -0.01), "spine": Vector3(3, 0, 0), "chest": Vector3(6, -6, 0), "neck": Vector3(0, 0, 0), "head": Vector3(0, 4, 0)})],
		[1.10, _with(GRIP, {"drop": Vector3(0, -0.03, -0.01), "spine": Vector3(4, 0, 0), "chest": Vector3(8, -8, 0), "neck": Vector3(2, 0, 0), "head": Vector3(4, 4, 4)})],
		[1.5, {}],
	]],
	&"punch_ground": [1.5, [
		[0.0, {}],
		[0.32, _with(KNEEL, {"spine": Vector3(-4, -8, 0), "chest": Vector3(-8, -14, 0), "head": Vector3(6, 16, 0),
			"shoulder_r": Vector3(0, 6, 26), "hand_r": Vector3(0.490, 1.330, -0.050), "stretch_r": 1.15, "fingers_r": Vector3(-0.15, 0.90, -0.30), "palm_r": Vector3(-0.60, 0.0, 0.80), "elbow_r": Vector3(0.9, 0.0, -0.2), "fist_r": 1.0,
			"hand_l": Vector3(0.330, 0.800, 0.230), "fingers_l": Vector3(-0.3, 0.3, 0.9), "palm_l": Vector3(-0.9, 0.3, -0.2), "elbow_l": Vector3(0.8, -0.5, -0.3), "fist_l": 1.0}), SNAP],
		[0.46, _with(KNEEL, {"drop": Vector3(0, -0.245, 0.02), "hips": Vector3(16, 6, 0), "spine": Vector3(18, 8, 0), "chest": Vector3(20, 12, 0), "head": Vector3(-30, -14, 0),
			"forward_r": true, "stretch_r": 1.1, "shoulder_r": Vector3(0, -20, -6), "hand_r": Vector3(0.080, 0.130, 0.420), "fingers_r": Vector3(0.0, -1.0, 0.15), "palm_r": Vector3(-0.3, -0.1, -0.95), "elbow_r": Vector3(0.9, 0.0, -0.4), "fist_r": 1.0,
			"hand_l": Vector3(0.400, 0.720, -0.060), "fingers_l": Vector3(0.0, -0.3, 0.9), "palm_l": Vector3(-1.0, 0.0, 0.0), "elbow_l": Vector3(0.7, 0.2, -0.8), "fist_l": 1.0})],
		[0.96, _with(KNEEL, {"drop": Vector3(0, -0.235, 0.015), "hips": Vector3(16, 6, 0), "spine": Vector3(18, 8, 0), "chest": Vector3(18, 12, 0), "head": Vector3(-18, -8, 0),
			"forward_r": true, "stretch_r": 1.1, "shoulder_r": Vector3(0, -20, -6), "hand_r": Vector3(0.080, 0.130, 0.420), "fingers_r": Vector3(0.0, -1.0, 0.15), "palm_r": Vector3(-0.3, -0.1, -0.95), "elbow_r": Vector3(0.9, 0.0, -0.4), "fist_r": 1.0,
			"hand_l": Vector3(0.400, 0.720, -0.060), "fingers_l": Vector3(0.0, -0.3, 0.9), "palm_l": Vector3(-1.0, 0.0, 0.0), "elbow_l": Vector3(0.7, 0.2, -0.8), "fist_l": 1.0})],
		[1.5, {}],
	], 0.46],
	# Поскользнулся: ноги вперёд, шлёп на спину (0.3), лежит, рывком садится и вскакивает. Идёт сам по себе, player_slip.gd
	&"slip": [1.4, [
		[0.0, {}],
		[0.13, _with(FLAIL, {"drop": Vector3(0, 0.05, 0.02), "hips": Vector3(-34, 0, 5), "chest": Vector3(-6, 0, 0), "head": Vector3(14, 0, 0),
			"foot_l": Vector3(0.04, 0.24, 0.36), "foot_r": Vector3(0.04, 0.12, 0.28), "foot_turn_l": Vector3(-35, 0, 0), "foot_turn_r": Vector3(-30, 0, 0)}), SNAP],
		[0.30, _with(FLAIL, {"drop": Vector3(0, LIE, -0.08), "hips": Vector3(-86, 0, 0), "chest": Vector3(4, 0, 0), "neck": Vector3(10, 0, 0), "head": Vector3(14, 0, 0),
			"foot_l": Vector3(0.10, 0.46, 0.30), "foot_r": Vector3(0.10, 0.36, 0.34), "foot_turn_l": Vector3(-70, 0, 0), "foot_turn_r": Vector3(-65, 0, 0), "knee_l": Vector3(0.3, 1, 0.2), "knee_r": Vector3(0.3, 1, 0.2)})],
		[0.46, _with(FLAIL, {"drop": Vector3(0, LIE + 0.05, -0.08), "hips": Vector3(-80, 0, 0), "chest": Vector3(12, 0, 0), "neck": Vector3(14, 0, 0), "head": Vector3(22, 0, 0),
			"foot_l": Vector3(0.10, 0.20, 0.36), "foot_r": Vector3(0.10, 0.12, 0.38), "foot_turn_l": Vector3(-50, 0, 0), "foot_turn_r": Vector3(-45, 0, 0), "knee_l": Vector3(0.4, 1, 0.2), "knee_r": Vector3(0.4, 1, 0.2)})],
		[0.80, _with(FLAIL, {"drop": Vector3(0, LIE, -0.08), "hips": Vector3(-84, 0, 0), "chest": Vector3(6, 0, 0), "neck": Vector3(10, 0, 0), "head": Vector3(14, 10, 8),
			"foot_l": Vector3(0.08, 0.06, 0.30), "foot_r": Vector3(0.10, 0.03, 0.36), "foot_turn_l": Vector3(-25, 0, 0), "foot_turn_r": Vector3(-35, 0, 0), "knee_l": Vector3(0.3, 1, 0.2), "knee_r": Vector3(0.4, 1, 0.2)}), SNAP],
		[1.00, {"drop": Vector3(0, LIE + 0.02, -0.02), "hips": Vector3(-22, 0, 0), "spine": Vector3(12, 0, 0), "chest": Vector3(18, 0, 0), "head": Vector3(-4, 0, 0),
			"foot_l": Vector3(0.05, 0, 0.16), "foot_r": Vector3(0.05, 0, 0.12), "knee_l": Vector3(0.3, 1, 0.6), "knee_r": Vector3(0.3, 1, 0.6)}],
		[1.16, _with(FISTS, {"drop": Vector3(0, -0.12, 0.05), "hips": Vector3(18, 0, 0), "chest": Vector3(14, 0, 0), "head": Vector3(-14, 0, 0), "foot_l": Vector3(0.03, 0, 0.06), "foot_r": Vector3(0.03, 0, 0.02)})],
		[1.4, {}],
	]],
}

var _idle := {} ## Кость -> поза стойки в осях скелета
var _idle_local := {}


func _initialize() -> void:
	var model: Node = load(HERO).instantiate()
	_skeleton = model.get_node("root/Skeleton3D")
	_make_fist()
	_read_idle((model.get_node("AnimationPlayer") as AnimationPlayer).get_animation(IDLE))
	var library: AnimationLibrary = load(HERO_OUT) if ResourceLoader.exists(HERO_OUT) else AnimationLibrary.new()
	for clip: StringName in reactions:
		if library.has_animation(clip):
			if not String(clip) in OS.get_cmdline_user_args():
				continue
			library.remove_animation(clip)
		var animation := _build(clip, reactions[clip])
		library.add_animation(clip, animation)
		print("REACTION ", clip, " ", animation.length, " с, дорожек ", animation.get_track_count())
	print("HERO REACTIONS ", error_string(ResourceSaver.save(library, HERO_OUT)))
	model.free()
	quit()


static func _with(a: Dictionary, b: Dictionary) -> Dictionary:
	return a.merged(b, true)


func _read_idle(clip: Animation) -> void:
	for bone in _skeleton.get_bone_count():
		var pose := _skeleton.get_bone_rest(bone).orthonormalized()
		var path := NodePath(TRACK + _skeleton.get_bone_name(bone))
		var track := clip.find_track(path, Animation.TYPE_ROTATION_3D)
		if track >= 0:
			pose.basis = Basis(clip.rotation_track_interpolate(track, 0.0))
		track = clip.find_track(path, Animation.TYPE_POSITION_3D)
		if track >= 0 and _skeleton.get_bone_name(bone) == "root.x":
			pose.origin = clip.position_track_interpolate(track, 0.0)
		var parent := _skeleton.get_bone_parent(bone)
		_idle_local[_skeleton.get_bone_name(bone)] = pose
		_idle[_skeleton.get_bone_name(bone)] = _idle[_skeleton.get_bone_name(parent)] * pose if parent >= 0 else pose


func _build(clip: StringName, data: Array) -> Animation:
	var animation := Animation.new()
	animation.resource_name = clip
	animation.length = data[0]
	if data.size() > 2:
		animation.add_marker(HIT, data[2])
	var poses: Array[Dictionary] = []
	for key: Array in data[1]:
		poses.append(_solve(_with(BASE, key[1])))
	for bone: String in poses[0]:
		var is_position := bone.begins_with("@")
		if is_position and bone != "@root.x" and poses.all(func(pose: Dictionary) -> bool: return _same(pose[bone], poses[0][bone])):
			continue # Руку здесь не тянут
		var track := animation.add_track(Animation.TYPE_POSITION_3D if is_position else Animation.TYPE_ROTATION_3D)
		animation.track_set_path(track, TRACK + bone.trim_prefix("@"))
		animation.track_set_interpolation_type(track, Animation.INTERPOLATION_LINEAR)
		for i in poses.size():
			var value = poses[i][bone]
			if i > 0 and _same(value, poses[i - 1][bone]) and (i == poses.size() - 1 or _same(value, poses[i + 1][bone])):
				continue
			var key := animation.track_insert_key(track, data[1][i][0], value)
			animation.track_set_key_transition(track, key, data[1][i][2] if data[1][i].size() > 2 else SOFT)
	return animation


func _solve(pose: Dictionary) -> Dictionary:
	var result := {}
	var globals := {}
	var root := _idle["root.x"] as Transform3D
	result["@root.x"] = (_idle["c_traj"] as Transform3D).affine_inverse() * (root.origin + pose.drop)
	var turn := Basis.IDENTITY
	for part: String in TORSO:
		var bone: String = TORSO[part]
		turn = turn * _euler(pose[part])
		var place: Vector3 = root.origin + pose.drop if part == "hips" else _place(bone, globals)
		_put(bone, Transform3D(turn * _idle[bone].basis, place), globals, result)
	var chest: Transform3D = globals["spine_02.x"] * _idle["spine_02.x"].affine_inverse()
	for side: String in ["l", "r"]:
		var mirror := Vector3(1 if side == "l" else -1, 1, 1)
		_solve_arm(side, mirror, chest, pose, globals, result)
		_solve_leg(side, mirror, pose, globals, result)
	return result


func _solve_arm(side: String, mirror: Vector3, chest: Transform3D, pose: Dictionary, globals: Dictionary, result: Dictionary) -> void:
	for finger in FINGERS:
		var bone := "%s.%s" % [finger, side]
		result[bone] = _idle_local[bone].basis.get_rotation_quaternion().slerp(_fist[bone], pose["fist_" + side])
	if pose.has("hand_" + side):
		var fist: float = pose["fist_" + side]
		super(side, mirror, chest, pose, globals, result)
		for finger in FINGERS: # Кулак считаем от стойки, а не от покоя
			var bone := "%s.%s" % [finger, side]
			result[bone] = _idle_local[bone].basis.get_rotation_quaternion().slerp(_fist[bone], fist)
		_twist_forearm(side, globals, result)
		return
	var shoulder := "shoulder." + side
	var angles: Vector3 = pose["shoulder_" + side]
	var lift := _euler(Vector3(angles.x, angles.y * mirror.x, angles.z * mirror.x))
	_put(shoulder, Transform3D(chest.basis * lift * _idle[shoulder].basis, _place(shoulder, globals)), globals, result)
	for bone: String in ARMS:
		result["%s.%s" % [bone, side]] = _idle_local["%s.%s" % [bone, side]].basis.get_rotation_quaternion()
	for bone: String in ["forearm_stretch.", "hand."]:
		result["@" + bone + side] = _skeleton.get_bone_rest(_skeleton.find_bone(bone + side)).origin


func _twist_forearm(side: String, globals: Dictionary, result: Dictionary) -> void:
	var elbow := "forearm_stretch." + side
	var hand := "hand." + side
	var arm: Basis = globals[elbow].basis * _rest(elbow).basis.inverse()
	var axis := (arm * (_rest(hand).origin - _rest(elbow).origin)).normalized()
	var turn: Quaternion = (globals[hand].basis * _rest(hand).basis.inverse() * arm.inverse()).get_rotation_quaternion()
	var angle := wrapf(2.0 * atan2(Vector3(turn.x, turn.y, turn.z).dot(axis), turn.w), -PI, PI)
	if absf(angle) > 2.3:
		print("кисть вывернута: ", hand, " ", roundi(rad_to_deg(angle)))
	var bone := "forearm_twist." + side
	_put(bone, Transform3D(Basis(axis, angle * TWIST) * arm * _rest(bone).basis, _place(bone, globals)), globals, result)


func _solve_leg(side: String, mirror: Vector3, pose: Dictionary, globals: Dictionary, result: Dictionary) -> void:
	var foot := "foot." + side
	var toes := "toes_01." + side
	var ankle: Transform3D = _idle[foot]
	var ball := Vector3(_idle[toes].origin.x, 0.0, _idle[toes].origin.z)
	var angles: Vector3 = pose["foot_turn_" + side]
	var turn := _euler(Vector3(angles.x, angles.y * mirror.x, angles.z * mirror.x))
	var roll := turn * _euler(Vector3(pose["heel_" + side], 0, 0))
	var shift: Vector3 = pose["foot_" + side] * mirror
	var target := shift + ball + roll * (ankle.origin - ball) if pose["heel_" + side] > 0.0 else shift + ankle.origin
	_reach("thigh_stretch." + side, "leg_stretch." + side, foot, target, pose["knee_" + side] * mirror, Vector3(0, 0, 1), globals, result)
	_put(foot, Transform3D(roll * ankle.basis, _place(foot, globals)), globals, result)
	_put(toes, Transform3D(turn * _idle[toes].basis, _place(toes, globals)), globals, result)
