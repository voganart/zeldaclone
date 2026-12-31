extends SceneTree

## Собирает собственные клипы Вабиты в entities/npc/vabita/vabita_anims.tres.
## Поза описана словами: наклоны корпуса, куда тянутся кисти, сжат ли кулак; повороты костей считает скрипт.
## Ключи стоят только в позах, между ними плавный разгон и торможение (Easing ключа, на пиках скорость нулевая),
## поэтому клипы удобно править в редакторе. Готовые клипы не трогает, добавляет только новые;
## пересобрать все и затереть правки аниматора — ключ --force после «--».
##   godot --path . --script tools/gen_vabita_anims.gd

const MODEL := "res://assets/models/characters/vabita/vabita.glb"
const OUT := "res://entities/npc/vabita/vabita_anims.tres"
const TRACK := "root/Skeleton3D:"
const SOFT := -1.9 ## Easing: разгон и торможение
const SNAP := 2.6 ## Easing: копит скорость и бьёт

## Углы в градусах (наклон вперёд, поворот к её левой руке, крен к её правой). Кисти — в осях груди, как будто она стоит прямо:
## hand — запястье, fingers — куда смотрят пальцы, palm — куда смотрит ладонь, elbow — куда отведён локоть. Правая сторона зеркальна.
## forward_r — правая кисть задана не от груди, а прямо в осях модели: удар летит вперёд, как бы ни довернулся корпус.
## stretch — мультяшное вытягивание руки.
const STAND := {
	"drop": Vector3(0, -0.035, -0.03), "hips": Vector3(5, 0, 0), "spine": Vector3(9, 0, 0), "chest": Vector3(12, 0, 0),
	"neck": Vector3(6, 0, 0), "head": Vector3(-22, 0, 0),
	"shoulder_l": Vector3(0, -14, -4), "shoulder_r": Vector3(0, -14, -4),
	"hand_l": Vector3(0.180, 0.655, 0.225), "hand_r": Vector3(0.170, 0.630, 0.245),
	"fingers_l": Vector3(-0.92, -0.25, 0.30), "fingers_r": Vector3(-0.92, -0.20, 0.32),
	"palm_l": Vector3(-0.25, -0.15, -0.95), "palm_r": Vector3(-0.25, -0.15, -0.95),
	"elbow_l": Vector3(0.75, -0.35, -0.55), "elbow_r": Vector3(0.75, -0.35, -0.55),
	"fist_l": 0.25, "fist_r": 0.25, "forward_l": false, "forward_r": false, "stretch_l": 1.0, "stretch_r": 1.0, "foot_l": Vector3.ZERO, "foot_r": Vector3.ZERO,
}

# Ключ: [время, отличия от STAND, easing до следующего ключа]
var clips := {
	&"idle": [4.8, true, [
		[0.0, {}],
		[1.2, {"drop": Vector3(0.012, -0.027, -0.03), "chest": Vector3(9.5, 2, 1), "head": Vector3(-19.5, 3, 3), "hand_l": Vector3(0.183, 0.667, 0.23), "hand_r": Vector3(0.173, 0.642, 0.25)}],
		[2.4, {"drop": Vector3(0, -0.038, -0.03), "head": Vector3(-23, 0, 0)}],
		[3.6, {"drop": Vector3(-0.012, -0.027, -0.03), "chest": Vector3(9.5, -2, -1), "head": Vector3(-19.5, -4, -4), "hand_l": Vector3(0.183, 0.667, 0.23), "hand_r": Vector3(0.173, 0.642, 0.25)}],
		[4.8, {}],
	]],
	&"show_fist": [2.5, false, [
		[0.0, {}],
		# левая берётся за правый рукав
		[0.40, {"chest": Vector3(13, -10, 0), "head": Vector3(-6, -10, -4),
			"hand_r": Vector3(0.235, 0.800, 0.330), "fingers_r": Vector3(-0.45, 0.55, 0.70), "palm_r": Vector3(-0.75, 0.10, -0.60), "elbow_r": Vector3(0.7, -0.7, -0.2), "fist_r": 0.9,
			"hand_l": Vector3(0.020, 0.800, 0.320), "fingers_l": Vector3(-0.95, 0.05, 0.25), "palm_l": Vector3(-0.2, -0.35, -0.9), "fist_l": 0.5}],
		# задрала рукав к локтю
		[0.75, {"chest": Vector3(10, -14, 3), "head": Vector3(-12, -8, -6),
			"hand_r": Vector3(0.200, 0.880, 0.335), "fingers_r": Vector3(-0.30, 0.80, 0.50), "palm_r": Vector3(-0.85, -0.10, -0.50), "elbow_r": Vector3(0.75, -0.65, 0.0), "fist_r": 1.0,
			"hand_l": Vector3(-0.050, 0.785, 0.260), "fingers_l": Vector3(-0.95, -0.10, 0.20), "palm_l": Vector3(-0.2, 0.2, -0.95), "fist_l": 0.7}],
		# кулак вверх, задорно
		[1.10, {"drop": Vector3(0, -0.02, 0.01), "hips": Vector3(3, 6, 0), "chest": Vector3(5, 4, 5), "head": Vector3(-16, -4, 8),
			"shoulder_r": Vector3(0, -8, 20), "hand_r": Vector3(0.585, 1.225, 0.120), "fingers_r": Vector3(-0.05, 0.98, 0.10), "palm_r": Vector3(-0.55, 0.10, -0.80), "elbow_r": Vector3(0.90, -0.45, 0.05), "fist_r": 1.0,
			"hand_l": Vector3(0.265, 0.660, 0.030), "fingers_l": Vector3(-0.70, -0.55, 0.45), "palm_l": Vector3(-0.60, 0.30, -0.70), "elbow_l": Vector3(0.95, 0.10, -0.35), "fist_l": 0.7}],
		[1.38, {"drop": Vector3(0, -0.035, 0.01), "hips": Vector3(5, 6, 0), "chest": Vector3(9, 9, 4), "head": Vector3(-18, -8, 12),
			"shoulder_r": Vector3(0, -14, 14), "hand_r": Vector3(0.560, 1.130, 0.215), "fingers_r": Vector3(-0.05, 0.88, 0.45), "palm_r": Vector3(-0.55, 0.40, -0.72), "elbow_r": Vector3(0.90, -0.45, 0.05), "fist_r": 1.0,
			"hand_l": Vector3(0.265, 0.660, 0.030), "fingers_l": Vector3(-0.70, -0.55, 0.45), "palm_l": Vector3(-0.60, 0.30, -0.70), "elbow_l": Vector3(0.95, 0.10, -0.35), "fist_l": 0.7}],
		[1.66, {"drop": Vector3(0, -0.02, 0.01), "hips": Vector3(3, 6, 0), "chest": Vector3(4, 4, 4), "head": Vector3(-17, -4, 6),
			"shoulder_r": Vector3(0, -8, 20), "hand_r": Vector3(0.590, 1.235, 0.105), "fingers_r": Vector3(-0.05, 0.99, 0.00), "palm_r": Vector3(-0.55, 0.05, -0.82), "elbow_r": Vector3(0.90, -0.45, 0.05), "fist_r": 1.0,
			"hand_l": Vector3(0.265, 0.660, 0.030), "fingers_l": Vector3(-0.70, -0.55, 0.45), "palm_l": Vector3(-0.60, 0.30, -0.70), "elbow_l": Vector3(0.95, 0.10, -0.35), "fist_l": 0.7}],
		[2.5, {}],
	]],
	&"punch": [1.25, false, [
		[0.0, {}],
		[0.30, {"drop": Vector3(0, -0.060, -0.08), "hips": Vector3(4, -18, 0), "spine": Vector3(8, -10, 0), "chest": Vector3(8, -16, 0), "head": Vector3(-8, 38, 0), "foot_l": Vector3(0, 0, 0.05),
			"shoulder_r": Vector3(0, 18, 6), "hand_r": Vector3(0.330, 0.840, 0.080), "fingers_r": Vector3(-0.20, 0.30, 0.95), "palm_r": Vector3(-0.90, 0.35, -0.20), "elbow_r": Vector3(0.45, 0.0, -0.9), "fist_r": 1.0,
			"hand_l": Vector3(0.200, 0.950, 0.330), "fingers_l": Vector3(-0.35, 0.75, 0.55), "palm_l": Vector3(-0.85, -0.10, -0.50), "elbow_l": Vector3(0.7, -0.7, 0.0), "fist_l": 1.0}, SNAP],
		# HIT_TIME в vabita.gd
		[0.42, {"drop": Vector3(0, -0.055, 0.19), "hips": Vector3(6, 24, 0), "spine": Vector3(4, 14, 0), "chest": Vector3(3, 26, 0), "head": Vector3(-6, -54, 0), "foot_l": Vector3(0.02, 0, 0.26), "foot_r": Vector3(0, 0.03, 0.08),
			"shoulder_r": Vector3(0, -30, 4), "forward_r": true, "stretch_r": 1.35, "hand_r": Vector3(0.080, 1.000, 0.930), "fingers_r": Vector3(0.0, 0.05, 1.0), "palm_r": Vector3(-0.30, -0.95, 0.0), "elbow_r": Vector3(0.7, -0.5, 0.0), "fist_r": 1.0,
			"hand_l": Vector3(0.300, 0.790, 0.080), "fingers_l": Vector3(-0.20, 0.30, 0.95), "palm_l": Vector3(-0.90, 0.35, -0.20), "elbow_l": Vector3(0.45, 0.0, -0.9), "fist_l": 1.0}],
		[0.62, {"drop": Vector3(0, -0.042, 0.16), "hips": Vector3(4, 21, 0), "spine": Vector3(4, 12, 0), "chest": Vector3(3, 22, 0), "head": Vector3(-8, -46, 5), "foot_l": Vector3(0.02, 0, 0.26), "foot_r": Vector3(0, 0.03, 0.08),
			"shoulder_r": Vector3(0, -26, 4), "forward_r": true, "stretch_r": 1.12, "hand_r": Vector3(0.090, 1.010, 0.790), "fingers_r": Vector3(0.0, 0.10, 1.0), "palm_r": Vector3(-0.30, -0.95, 0.0), "elbow_r": Vector3(0.7, -0.5, 0.0), "fist_r": 1.0,
			"hand_l": Vector3(0.300, 0.790, 0.080), "fingers_l": Vector3(-0.20, 0.30, 0.95), "palm_l": Vector3(-0.90, 0.35, -0.20), "elbow_l": Vector3(0.45, 0.0, -0.9), "fist_l": 1.0}],
		[1.25, {"drop": Vector3(0, -0.048, 0.165), "hips": Vector3(4, 21, 0), "spine": Vector3(4, 12, 0), "chest": Vector3(4, 22, 0), "head": Vector3(-10, -40, 12), "foot_l": Vector3(0.02, 0, 0.26), "foot_r": Vector3(0, 0.03, 0.08),
			"shoulder_r": Vector3(0, -26, 4), "forward_r": true, "stretch_r": 1.12, "hand_r": Vector3(0.090, 1.000, 0.795), "fingers_r": Vector3(0.0, 0.08, 1.0), "palm_r": Vector3(-0.30, -0.95, 0.0), "elbow_r": Vector3(0.7, -0.5, 0.0), "fist_r": 1.0,
			"hand_l": Vector3(0.300, 0.780, 0.080), "fingers_l": Vector3(-0.20, 0.30, 0.95), "palm_l": Vector3(-0.90, 0.35, -0.20), "elbow_l": Vector3(0.45, 0.0, -0.9), "fist_l": 1.0}],
	]],
	&"laugh": [2.0, false, [
		[0.0, {}],
		[0.35, {"drop": Vector3(0, -0.015, -0.05), "hips": Vector3(-2, 0, 0), "spine": Vector3(5, 0, 0), "chest": Vector3(2, 0, 2), "head": Vector3(-24, 6, 5), "shoulder_l": Vector3(0, -14, 8), "shoulder_r": Vector3(0, -14, 8),
			"hand_l": Vector3(0.190, 0.735, 0.255), "hand_r": Vector3(0.120, 0.960, 0.340), "fingers_r": Vector3(-0.55, 0.80, 0.0), "palm_r": Vector3(-0.30, -0.20, -0.93), "elbow_r": Vector3(0.8, -0.6, 0.0), "fist_r": 0.45}],
		[0.65, {"drop": Vector3(0, -0.055, -0.03), "chest": Vector3(20, 0, 0), "head": Vector3(-10, 4, 0), "shoulder_l": Vector3(0, -16, 0), "shoulder_r": Vector3(0, -16, 0),
			"hand_l": Vector3(0.185, 0.715, 0.260), "hand_r": Vector3(0.120, 0.955, 0.345), "fingers_r": Vector3(-0.55, 0.80, 0.0), "palm_r": Vector3(-0.30, -0.20, -0.93), "elbow_r": Vector3(0.8, -0.6, 0.0), "fist_r": 0.45}],
		[0.92, {"drop": Vector3(0, -0.020, -0.04), "hips": Vector3(0, 0, 0), "spine": Vector3(7, 0, 0), "chest": Vector3(6, 0, -2), "head": Vector3(-22, 2, -5), "shoulder_l": Vector3(0, -14, 8), "shoulder_r": Vector3(0, -14, 8),
			"hand_l": Vector3(0.190, 0.735, 0.255), "hand_r": Vector3(0.120, 0.960, 0.340), "fingers_r": Vector3(-0.55, 0.80, 0.0), "palm_r": Vector3(-0.30, -0.20, -0.93), "elbow_r": Vector3(0.8, -0.6, 0.0), "fist_r": 0.45}],
		[1.22, {"drop": Vector3(0, -0.050, -0.03), "chest": Vector3(18, 0, 0), "head": Vector3(-8, 0, 0), "shoulder_l": Vector3(0, -16, 0), "shoulder_r": Vector3(0, -16, 0),
			"hand_l": Vector3(0.185, 0.715, 0.260), "hand_r": Vector3(0.120, 0.950, 0.345), "fingers_r": Vector3(-0.55, 0.80, 0.0), "palm_r": Vector3(-0.30, -0.20, -0.93), "elbow_r": Vector3(0.8, -0.6, 0.0), "fist_r": 0.45}],
		[2.0, {}],
	]],
	&"nod": [1.2, false, [
		[0.0, {}],
		[0.28, {"chest": Vector3(18, 0, 0), "neck": Vector3(6, 0, 0), "head": Vector3(6, 0, 2)}],
		[0.55, {"chest": Vector3(14, 0, 0), "neck": Vector3(-6, 0, 0), "head": Vector3(-20, 0, 2)}],
		[0.80, {"chest": Vector3(17, 0, 0), "neck": Vector3(4, 0, 0), "head": Vector3(0, 0, 2)}],
		[1.2, {}],
	]],
	&"beckon": [2.1, false, [
		[0.0, {}],
		[0.42, {"hips": Vector3(8, 8, 0), "chest": Vector3(12, 12, 0), "head": Vector3(-14, -12, -7), "shoulder_r": Vector3(0, -26, 4),
			"hand_r": Vector3(0.330, 1.110, 0.370), "fingers_r": Vector3(0.05, 0.45, 0.90), "palm_r": Vector3(-0.10, 0.90, -0.45), "elbow_r": Vector3(0.6, -0.8, 0.0), "fist_r": 0.0}],
		[0.78, {"hips": Vector3(5, 5, 0), "chest": Vector3(10, 6, 0), "head": Vector3(-18, -9, -9), "shoulder_r": Vector3(0, -12, 6),
			"hand_r": Vector3(0.400, 1.120, 0.270), "fingers_r": Vector3(-0.10, 0.98, 0.05), "palm_r": Vector3(-0.10, -0.15, -1.0), "elbow_r": Vector3(0.6, -0.8, 0.0), "fist_r": 0.75}],
		[1.12, {"hips": Vector3(8, 8, 0), "chest": Vector3(12, 12, 0), "head": Vector3(-14, -12, -7), "shoulder_r": Vector3(0, -26, 4),
			"hand_r": Vector3(0.330, 1.110, 0.370), "fingers_r": Vector3(0.05, 0.45, 0.90), "palm_r": Vector3(-0.10, 0.90, -0.45), "elbow_r": Vector3(0.6, -0.8, 0.0), "fist_r": 0.0}],
		[1.48, {"hips": Vector3(5, 5, 0), "chest": Vector3(10, 6, 0), "head": Vector3(-18, -9, -9), "shoulder_r": Vector3(0, -12, 6),
			"hand_r": Vector3(0.400, 1.120, 0.270), "fingers_r": Vector3(-0.10, 0.98, 0.05), "palm_r": Vector3(-0.10, -0.15, -1.0), "elbow_r": Vector3(0.6, -0.8, 0.0), "fist_r": 0.75}],
		[2.1, {}],
	]],
	&"clap": [1.7, false, [
		[0.0, {}],
		[0.32, CLAP_OPEN],
		[0.52, CLAP_SHUT],
		[0.78, CLAP_OPEN],
		[0.98, CLAP_SHUT],
		[1.7, {}],
	]],
	# Бежит, придерживая юбку: частые старушечьи шажки
	&"run": [0.48, true, [
		[0.0, RUN_L],
		[0.12, {"drop": Vector3(0, 0.030, 0.02), "hips": Vector3(16, 0, 0), "spine": Vector3(12, 0, 0), "chest": Vector3(12, 0, 0), "head": Vector3(-34, 0, 0), "foot_l": Vector3(0, 0.01, 0.0), "foot_r": Vector3(0, 0.15, -0.02)}.merged(SKIRT)],
		[0.24, RUN_R],
		[0.36, {"drop": Vector3(0, 0.030, 0.02), "hips": Vector3(16, 0, 0), "spine": Vector3(12, 0, 0), "chest": Vector3(12, 0, 0), "head": Vector3(-34, 0, 0), "foot_l": Vector3(0, 0.15, -0.02), "foot_r": Vector3(0, 0.01, 0.0)}.merged(SKIRT)],
		[0.48, RUN_L],
	]],
	# Ступает по воздуху: присела на одной ноге, взлетела, раскинув руки. Два шага — два прыжка по STEP_TIME
	&"air_step": [1.0, true, [
		[0.0, STEP_L],
		[0.22, {"drop": Vector3(0, 0.02, 0.0), "hips": Vector3(2, 0, 5), "chest": Vector3(2, 0, 4), "head": Vector3(-16, 0, 6), "foot_l": Vector3(0, 0.03, -0.12), "foot_r": Vector3(0, 0.26, 0.20)}.merged(WINGS_UP)],
		[0.5, STEP_R],
		[0.72, {"drop": Vector3(0, 0.02, 0.0), "hips": Vector3(2, 0, -5), "chest": Vector3(2, 0, -4), "head": Vector3(-16, 0, -6), "foot_r": Vector3(0, 0.03, -0.12), "foot_l": Vector3(0, 0.26, 0.20)}.merged(WINGS_UP)],
		[1.0, STEP_L],
	]],
	# Летит на раскрытой шали: корпус вперёд, руки держат края, ноги назад
	&"glide": [1.8, true, [
		[0.0, GLIDE],
		[0.9, GLIDE.merged({"drop": Vector3(0, 0.055, 0.0), "hips": Vector3(27, 0, 5), "head": Vector3(-38, 6, -5), "foot_l": Vector3(0, 0.17, -0.36), "foot_r": Vector3(0, 0.23, -0.44)}, true)],
		[1.8, GLIDE],
	]],
	# Месит тесто: раз, два — и третий от сердца (PRESSES в combo_meeting.gd). Голова вниз и вбок, к маленькому слева
	&"knead": [3.0, true, [
		[0.0, KNEAD_UP],
		[0.35, KNEAD_DOWN, SOFT],
		[0.70, KNEAD_UP],
		[1.05, KNEAD_DOWN, SOFT],
		[1.45, {"drop": Vector3(0, -0.01, -0.03), "hips": Vector3(0, 0, 0), "spine": Vector3(4, 0, 0), "chest": Vector3(2, 6, 0), "head": Vector3(-14, 30, 6), "shoulder_l": Vector3(0, -22, 6), "shoulder_r": Vector3(0, -22, 6),
			"hand_l": Vector3(0.060, 0.985, 0.300), "fingers_l": Vector3(-0.75, 0.65, 0.10), "palm_l": Vector3(-0.10, 0.10, -1.0), "elbow_l": Vector3(0.9, -0.35, -0.2), "fist_l": 0.5,
			"hand_r": Vector3(0.050, 0.940, 0.330), "fingers_r": Vector3(-0.80, 0.55, 0.10), "palm_r": Vector3(-0.10, 0.10, -1.0), "elbow_r": Vector3(0.9, -0.35, -0.2), "fist_r": 0.5}],
		[1.85, {"drop": Vector3(0, -0.005, -0.05), "hips": Vector3(-2, 0, 0), "spine": Vector3(2, 0, 0), "chest": Vector3(-2, 2, 0), "head": Vector3(-6, 12, 2),
			"hand_l": Vector3(0.150, 1.130, 0.330), "fingers_l": Vector3(-0.20, 0.55, 0.80), "palm_l": Vector3(-0.20, -0.85, 0.45), "elbow_l": Vector3(0.9, -0.3, -0.2), "fist_l": 0.35,
			"hand_r": Vector3(0.150, 1.130, 0.330), "fingers_r": Vector3(-0.20, 0.55, 0.80), "palm_r": Vector3(-0.20, -0.85, 0.45), "elbow_r": Vector3(0.9, -0.3, -0.2), "fist_r": 0.35}, SNAP],
		[2.0, KNEAD_HEART],
		[2.35, {"drop": Vector3(0, -0.055, 0.045), "hips": Vector3(12, 0, 0), "spine": Vector3(12, 0, 0), "chest": Vector3(14, 6, 0), "neck": Vector3(6, 6, 0), "head": Vector3(-16, 34, 8)}.merged(DOUGH_HANDS)],
		[3.0, KNEAD_UP],
	]],
	# Накидывает плащ на плечи Тико (он выше): взмах над головой, ткань легла (DRAPE_TIME в dash_meeting.gd), расправила у ворота
	&"drape": [2.2, false, [
		[0.0, HOLD_CLOAK],
		[0.55, {"drop": Vector3(0, -0.01, -0.06), "hips": Vector3(-3, 0, 0), "spine": Vector3(0, 0, 0), "chest": Vector3(-6, 0, 0), "head": Vector3(-20, 0, 0), "shoulder_l": Vector3(0, -8, 22), "shoulder_r": Vector3(0, -8, 22), "stretch_l": 1.12, "stretch_r": 1.12,
			"hand_l": Vector3(0.330, 1.360, 0.210), "fingers_l": Vector3(-0.15, 0.85, 0.45), "palm_l": Vector3(-0.45, -0.35, 0.80), "elbow_l": Vector3(1.0, 0.1, -0.3), "fist_l": 0.8,
			"hand_r": Vector3(0.330, 1.360, 0.210), "fingers_r": Vector3(-0.15, 0.85, 0.45), "palm_r": Vector3(-0.45, -0.35, 0.80), "elbow_r": Vector3(1.0, 0.1, -0.3), "fist_r": 0.8}],
		[0.95, {"drop": Vector3(0, 0.0, 0.10), "hips": Vector3(8, 0, 0), "spine": Vector3(4, 0, 0), "chest": Vector3(4, 0, 0), "head": Vector3(-30, 0, 0), "shoulder_l": Vector3(0, -30, 8), "shoulder_r": Vector3(0, -30, 8), "stretch_l": 1.25, "stretch_r": 1.25,
			"hand_l": Vector3(0.240, 1.080, 0.590), "fingers_l": Vector3(-0.10, 0.15, 1.0), "palm_l": Vector3(-0.30, -0.95, 0.0), "elbow_l": Vector3(0.9, -0.3, 0.0), "fist_l": 0.6,
			"hand_r": Vector3(0.240, 1.080, 0.590), "fingers_r": Vector3(-0.10, 0.15, 1.0), "palm_r": Vector3(-0.30, -0.95, 0.0), "elbow_r": Vector3(0.9, -0.3, 0.0), "fist_r": 0.6}],
		[1.35, {"drop": Vector3(0, -0.02, 0.07), "hips": Vector3(6, 0, 0), "spine": Vector3(5, 0, 0), "chest": Vector3(6, 4, 0), "head": Vector3(-24, 0, 4), "stretch_l": 1.12, "stretch_r": 1.12, "shoulder_l": Vector3(0, -26, 2), "shoulder_r": Vector3(0, -26, 2),
			"hand_l": Vector3(0.085, 0.960, 0.560), "fingers_l": Vector3(-0.35, 0.60, 0.70), "palm_l": Vector3(-0.70, -0.20, 0.65), "elbow_l": Vector3(0.9, -0.6, 0.0), "fist_l": 0.75,
			"hand_r": Vector3(0.085, 0.960, 0.560), "fingers_r": Vector3(-0.35, 0.60, 0.70), "palm_r": Vector3(-0.70, -0.20, 0.65), "elbow_r": Vector3(0.9, -0.6, 0.0), "fist_r": 0.75}],
		[1.65, {"drop": Vector3(0, -0.03, 0.06), "hips": Vector3(6, 0, 0), "spine": Vector3(5, 0, 0), "chest": Vector3(9, -4, 0), "head": Vector3(-26, 0, -4), "stretch_l": 1.12, "stretch_r": 1.12, "shoulder_l": Vector3(0, -24, 0), "shoulder_r": Vector3(0, -24, 0),
			"hand_l": Vector3(0.080, 0.930, 0.545), "fingers_l": Vector3(-0.35, 0.60, 0.70), "palm_l": Vector3(-0.70, -0.20, 0.65), "elbow_l": Vector3(0.9, -0.6, 0.0), "fist_l": 0.75,
			"hand_r": Vector3(0.080, 0.930, 0.545), "fingers_r": Vector3(-0.35, 0.60, 0.70), "palm_r": Vector3(-0.70, -0.20, 0.65), "elbow_r": Vector3(0.9, -0.6, 0.0), "fist_r": 0.75}],
		[2.2, ON_SHOULDERS],
	]],
	# Держит за плечи и смотрит: обнимает взглядом
	&"gaze": [3.6, true, [
		[0.0, ON_SHOULDERS],
		[1.8, {"drop": Vector3(0, -0.012, 0.055), "hips": Vector3(5, 0, 0), "spine": Vector3(5, 0, 0), "chest": Vector3(5, 0, 2), "head": Vector3(-22, 0, 7)}.merged(SHOULDER_HANDS)],
		[3.6, ON_SHOULDERS],
	]],
}

const CLAP_OPEN := {"drop": Vector3(0, -0.015, -0.03), "chest": Vector3(6, 0, 0), "head": Vector3(-14, 0, 6),
	"hand_l": Vector3(0.270, 0.980, 0.330), "fingers_l": Vector3(-0.10, 0.70, 0.70), "palm_l": Vector3(-1.0, 0.0, 0.10), "elbow_l": Vector3(0.8, -0.6, 0.0), "fist_l": 0.0,
	"hand_r": Vector3(0.270, 0.980, 0.330), "fingers_r": Vector3(-0.10, 0.70, 0.70), "palm_r": Vector3(-1.0, 0.0, 0.10), "elbow_r": Vector3(0.8, -0.6, 0.0), "fist_r": 0.0}
const CLAP_SHUT := {"drop": Vector3(0, -0.035, -0.02), "chest": Vector3(11, 0, 0), "head": Vector3(-12, 0, 2),
	"hand_l": Vector3(0.050, 0.960, 0.370), "fingers_l": Vector3(-0.05, 0.70, 0.70), "palm_l": Vector3(-1.0, 0.0, 0.0), "elbow_l": Vector3(0.8, -0.6, 0.0), "fist_l": 0.0,
	"hand_r": Vector3(0.050, 0.960, 0.370), "fingers_r": Vector3(-0.05, 0.70, 0.70), "palm_r": Vector3(-1.0, 0.0, 0.0), "elbow_r": Vector3(0.8, -0.6, 0.0), "fist_r": 0.0}

const SKIRT := {
	"hand_l": Vector3(0.275, 0.600, 0.105), "fingers_l": Vector3(-0.15, -0.75, 0.55), "palm_l": Vector3(-0.90, 0.15, -0.20), "elbow_l": Vector3(0.9, 0.0, -0.6), "fist_l": 0.9,
	"hand_r": Vector3(0.275, 0.600, 0.105), "fingers_r": Vector3(-0.15, -0.75, 0.55), "palm_r": Vector3(-0.90, 0.15, -0.20), "elbow_r": Vector3(0.9, 0.0, -0.6), "fist_r": 0.9}
const RUN_L := {"drop": Vector3(0.015, -0.035, 0.02), "hips": Vector3(18, -8, 5), "spine": Vector3(12, 4, -2), "chest": Vector3(14, 8, -3), "head": Vector3(-36, -4, -3), "foot_l": Vector3(0, 0.02, 0.21), "foot_r": Vector3(0, 0.07, -0.20),
	"hand_l": Vector3(0.285, 0.610, 0.070), "fingers_l": Vector3(-0.15, -0.75, 0.55), "palm_l": Vector3(-0.90, 0.15, -0.20), "elbow_l": Vector3(0.9, 0.0, -0.6), "fist_l": 0.9,
	"hand_r": Vector3(0.270, 0.620, 0.140), "fingers_r": Vector3(-0.15, -0.75, 0.55), "palm_r": Vector3(-0.90, 0.15, -0.20), "elbow_r": Vector3(0.9, 0.0, -0.6), "fist_r": 0.9}
const RUN_R := {"drop": Vector3(-0.015, -0.035, 0.02), "hips": Vector3(18, 8, -5), "spine": Vector3(12, -4, 2), "chest": Vector3(14, -8, 3), "head": Vector3(-36, 4, 3), "foot_r": Vector3(0, 0.02, 0.21), "foot_l": Vector3(0, 0.07, -0.20),
	"hand_l": Vector3(0.270, 0.620, 0.140), "fingers_l": Vector3(-0.15, -0.75, 0.55), "palm_l": Vector3(-0.90, 0.15, -0.20), "elbow_l": Vector3(0.9, 0.0, -0.6), "fist_l": 0.9,
	"hand_r": Vector3(0.285, 0.610, 0.070), "fingers_r": Vector3(-0.15, -0.75, 0.55), "palm_r": Vector3(-0.90, 0.15, -0.20), "elbow_r": Vector3(0.9, 0.0, -0.6), "fist_r": 0.9}

const WINGS_UP := {
	"hand_l": Vector3(0.560, 1.060, 0.060), "fingers_l": Vector3(0.95, 0.25, 0.10), "palm_l": Vector3(0.20, -0.95, 0.10), "elbow_l": Vector3(0.2, -0.6, -0.8), "fist_l": 0.0, "shoulder_l": Vector3(0, -4, 14),
	"hand_r": Vector3(0.560, 1.060, 0.060), "fingers_r": Vector3(0.95, 0.25, 0.10), "palm_r": Vector3(0.20, -0.95, 0.10), "elbow_r": Vector3(0.2, -0.6, -0.8), "fist_r": 0.0, "shoulder_r": Vector3(0, -4, 14)}
const GLIDE := {"drop": Vector3(0, 0.03, 0.0), "hips": Vector3(30, 0, -4), "spine": Vector3(6, 0, 0), "chest": Vector3(2, 0, 0), "head": Vector3(-42, -5, 4), "foot_l": Vector3(0, 0.22, -0.43), "foot_r": Vector3(0, 0.16, -0.35),
	"hand_l": Vector3(0.545, 1.130, 0.080), "fingers_l": Vector3(0.90, 0.35, 0.10), "palm_l": Vector3(0.30, -0.90, 0.20), "elbow_l": Vector3(0.2, -0.6, -0.8), "fist_l": 0.9, "shoulder_l": Vector3(0, -4, 16),
	"hand_r": Vector3(0.545, 1.130, 0.080), "fingers_r": Vector3(0.90, 0.35, 0.10), "palm_r": Vector3(0.30, -0.90, 0.20), "elbow_r": Vector3(0.2, -0.6, -0.8), "fist_r": 0.9, "shoulder_r": Vector3(0, -4, 16)}
const WINGS_DOWN := {
	"hand_l": Vector3(0.500, 0.760, 0.120), "fingers_l": Vector3(0.80, -0.10, 0.45), "palm_l": Vector3(0.0, -1.0, 0.0), "elbow_l": Vector3(0.2, -0.2, -0.9), "fist_l": 0.0,
	"hand_r": Vector3(0.500, 0.760, 0.120), "fingers_r": Vector3(0.80, -0.10, 0.45), "palm_r": Vector3(0.0, -1.0, 0.0), "elbow_r": Vector3(0.2, -0.2, -0.9), "fist_r": 0.0}
const STEP_L := {"drop": Vector3(0.02, -0.085, 0.02), "hips": Vector3(12, 0, -4), "spine": Vector3(10, 0, 0), "chest": Vector3(12, 0, -5), "head": Vector3(-26, 0, -4), "foot_l": Vector3(0, 0.0, 0.06), "foot_r": Vector3(0, 0.12, -0.16),
	"hand_l": WINGS_DOWN.hand_l, "fingers_l": WINGS_DOWN.fingers_l, "palm_l": WINGS_DOWN.palm_l, "elbow_l": WINGS_DOWN.elbow_l, "fist_l": 0.0,
	"hand_r": WINGS_DOWN.hand_r, "fingers_r": WINGS_DOWN.fingers_r, "palm_r": WINGS_DOWN.palm_r, "elbow_r": WINGS_DOWN.elbow_r, "fist_r": 0.0}
const STEP_R := {"drop": Vector3(-0.02, -0.085, 0.02), "hips": Vector3(12, 0, 4), "spine": Vector3(10, 0, 0), "chest": Vector3(12, 0, 5), "head": Vector3(-26, 0, 4), "foot_r": Vector3(0, 0.0, 0.06), "foot_l": Vector3(0, 0.12, -0.16),
	"hand_l": WINGS_DOWN.hand_l, "fingers_l": WINGS_DOWN.fingers_l, "palm_l": WINGS_DOWN.palm_l, "elbow_l": WINGS_DOWN.elbow_l, "fist_l": 0.0,
	"hand_r": WINGS_DOWN.hand_r, "fingers_r": WINGS_DOWN.fingers_r, "palm_r": WINGS_DOWN.palm_r, "elbow_r": WINGS_DOWN.elbow_r, "fist_r": 0.0}

## Кисти на столе заданы в осях модели: стол не качается вместе с корпусом
const DOUGH_HANDS := {
	"forward_l": true, "hand_l": Vector3(0.090, 0.735, 0.480), "fingers_l": Vector3(-0.35, -0.10, 0.95), "palm_l": Vector3(-0.10, -1.0, -0.05), "elbow_l": Vector3(0.9, 0.1, -0.5), "fist_l": 0.35,
	"forward_r": true, "hand_r": Vector3(0.090, 0.735, 0.480), "fingers_r": Vector3(-0.35, -0.10, 0.95), "palm_r": Vector3(-0.10, -1.0, -0.05), "elbow_r": Vector3(0.9, 0.1, -0.5), "fist_r": 0.35}
const KNEAD_UP := {"drop": Vector3(0, -0.025, 0.0), "hips": Vector3(6, 0, 0), "spine": Vector3(9, 0, 0), "chest": Vector3(10, 0, 0), "head": Vector3(-14, 16, 2),
	"hand_l": Vector3(0.105, 0.760, 0.400), "fingers_l": Vector3(-0.35, 0.10, 0.95), "palm_l": Vector3(-0.10, -1.0, 0.10), "elbow_l": Vector3(0.9, 0.0, -0.5), "fist_l": 0.45,
	"hand_r": Vector3(0.105, 0.760, 0.400), "fingers_r": Vector3(-0.35, 0.10, 0.95), "palm_r": Vector3(-0.10, -1.0, 0.10), "elbow_r": Vector3(0.9, 0.0, -0.5), "fist_r": 0.45}
const KNEAD_DOWN := {"drop": Vector3(0, -0.055, 0.04), "hips": Vector3(12, 0, 0), "spine": Vector3(12, 0, 0), "chest": Vector3(15, 0, 0), "head": Vector3(-20, 20, 3),
	"hand_l": Vector3(0.105, 0.700, 0.440), "fingers_l": Vector3(-0.35, 0.10, 0.95), "palm_l": Vector3(-0.10, -1.0, 0.10), "elbow_l": Vector3(0.9, 0.0, -0.5), "fist_l": 0.45,
	"hand_r": Vector3(0.105, 0.700, 0.440), "fingers_r": Vector3(-0.35, 0.10, 0.95), "palm_r": Vector3(-0.10, -1.0, 0.10), "elbow_r": Vector3(0.9, 0.0, -0.5), "fist_r": 0.45}
const KNEAD_HEART := {"drop": Vector3(0, -0.075, 0.065), "hips": Vector3(16, 0, 0), "spine": Vector3(14, 0, 0), "chest": Vector3(20, 0, 0), "head": Vector3(-26, 10, 0),
	"hand_l": Vector3(0.090, 0.690, 0.450), "fingers_l": Vector3(-0.35, 0.10, 0.95), "palm_l": Vector3(-0.10, -1.0, 0.10), "elbow_l": Vector3(0.9, 0.0, -0.5), "fist_l": 0.35,
	"hand_r": Vector3(0.090, 0.690, 0.450), "fingers_r": Vector3(-0.35, 0.10, 0.95), "palm_r": Vector3(-0.10, -1.0, 0.10), "elbow_r": Vector3(0.9, 0.0, -0.5), "fist_r": 0.35}

const HOLD_CLOAK := {"drop": Vector3(0, -0.03, 0.0), "chest": Vector3(12, 0, 0), "head": Vector3(-18, 0, 0),
	"hand_l": Vector3(0.200, 0.830, 0.360), "fingers_l": Vector3(-0.30, 0.20, 0.90), "palm_l": Vector3(-0.60, 0.70, 0.0), "elbow_l": Vector3(0.9, -0.5, -0.2), "fist_l": 0.8,
	"hand_r": Vector3(0.200, 0.830, 0.360), "fingers_r": Vector3(-0.30, 0.20, 0.90), "palm_r": Vector3(-0.60, 0.70, 0.0), "elbow_r": Vector3(0.9, -0.5, -0.2), "fist_r": 0.8}
const SHOULDER_HANDS := {"stretch_l": 1.10, "stretch_r": 1.10, "shoulder_l": Vector3(0, -24, 4), "shoulder_r": Vector3(0, -24, 4),
	"hand_l": Vector3(0.225, 1.020, 0.500), "fingers_l": Vector3(-0.05, 0.20, 0.95), "palm_l": Vector3(-0.55, -0.80, 0.10), "elbow_l": Vector3(0.9, -0.5, 0.0), "fist_l": 0.12,
	"hand_r": Vector3(0.225, 1.020, 0.500), "fingers_r": Vector3(-0.05, 0.20, 0.95), "palm_r": Vector3(-0.55, -0.80, 0.10), "elbow_r": Vector3(0.9, -0.5, 0.0), "fist_r": 0.12}
const ON_SHOULDERS := {"drop": Vector3(0, -0.024, 0.055), "hips": Vector3(5, 0, 0), "spine": Vector3(5, 0, 0), "chest": Vector3(7, 0, 0), "head": Vector3(-24, 0, 2), "stretch_l": 1.10, "stretch_r": 1.10, "shoulder_l": Vector3(0, -24, 4), "shoulder_r": Vector3(0, -24, 4),
	"hand_l": Vector3(0.225, 1.010, 0.500), "fingers_l": Vector3(-0.05, 0.20, 0.95), "palm_l": Vector3(-0.55, -0.80, 0.10), "elbow_l": Vector3(0.9, -0.5, 0.0), "fist_l": 0.12,
	"hand_r": Vector3(0.225, 1.010, 0.500), "fingers_r": Vector3(-0.05, 0.20, 0.95), "palm_r": Vector3(-0.55, -0.80, 0.10), "elbow_r": Vector3(0.9, -0.5, 0.0), "fist_r": 0.12}

const PALM := Vector3(-0.5, -0.86, 0.0) ## Куда смотрит левая ладонь в покое
const TORSO := {"hips": "root.x", "spine": "spine_01.x", "chest": "spine_02.x", "neck": "neck.x", "head": "head.x"}
const FINGERS: Array[String] = ["middle1", "middle2", "middle3", "thumb1", "thumb2", "thumb3"]

var _skeleton: Skeleton3D
var _fist := {} ## Кость -> локальный поворот сжатого кулака


func _initialize() -> void:
	var model: Node = load(MODEL).instantiate()
	_skeleton = model.get_node("root/Skeleton3D")
	_make_fist()
	var library := AnimationLibrary.new()
	if ResourceLoader.exists(OUT) and not "--force" in OS.get_cmdline_user_args():
		library = load(OUT)
	for clip: StringName in clips:
		if library.has_animation(clip):
			continue
		library.add_animation(clip, _build(clip, clips[clip]))
	print("VABITA ANIMS ", error_string(ResourceSaver.save(library, OUT)))
	model.free()
	quit()


## Кулак: пальцы сгибаются к ладони, большой ложится поверх них
func _make_fist() -> void:
	for side: String in ["l", "r"]:
		var mirror := Vector3(1 if side == "l" else -1, 1, 1)
		var palm := (PALM * mirror).normalized()
		var fingers := (_rest("middle1." + side).origin - _rest("hand." + side).origin).normalized()
		var thumb_side := (Vector3.BACK - fingers * fingers.z).normalized()
		for chain: Array in [
				[["middle1", palm + fingers * 0.2], ["middle2", palm * 0.05 - fingers], ["middle3", -palm - fingers * 0.8]],
				[["thumb1", palm + fingers * 0.55], ["thumb2", palm * 0.45 + fingers * 0.35 - thumb_side], ["thumb3", palm * -0.15 - thumb_side]]]:
			var parent := _parent_rest("%s.%s" % [chain[0][0], side])
			for i in 3:
				var bone := "%s.%s" % [chain[i][0], side]
				var rest := _rest(bone).basis.orthonormalized()
				var turn := Basis(Quaternion(rest.y, (chain[i][1] as Vector3).normalized())) * rest
				_fist[bone] = (parent.inverse() * turn).get_rotation_quaternion()
				parent = turn


func _parent_rest(bone: String) -> Basis:
	return _skeleton.get_bone_global_rest(_skeleton.get_bone_parent(_skeleton.find_bone(bone))).basis.orthonormalized()


func _build(clip: StringName, data: Array) -> Animation:
	var animation := Animation.new()
	animation.resource_name = clip
	animation.length = data[0]
	animation.loop_mode = Animation.LOOP_LINEAR if data[1] else Animation.LOOP_NONE
	var poses: Array[Dictionary] = []
	for key: Array in data[2]:
		var pose := STAND.duplicate()
		pose.merge(key[1], true)
		poses.append(_solve(pose))
	for bone: String in poses[0]:
		var is_position := bone.begins_with("@")
		if is_position and bone != "@root.x" and poses.all(func(pose: Dictionary) -> bool: return _same(pose[bone], poses[0][bone])):
			continue # руку здесь не тянут
		var track := animation.add_track(Animation.TYPE_POSITION_3D if is_position else Animation.TYPE_ROTATION_3D)
		animation.track_set_path(track, TRACK + bone.trim_prefix("@"))
		animation.track_set_interpolation_type(track, Animation.INTERPOLATION_LINEAR)
		for i in poses.size():
			var value = poses[i][bone]
			# Лишний ключ посреди неподвижной кости не нужен
			if i > 0 and _same(value, poses[i - 1][bone]) and (i == poses.size() - 1 or _same(value, poses[i + 1][bone])):
				continue
			var key := animation.track_insert_key(track, data[2][i][0], value)
			animation.track_set_key_transition(track, key, data[2][i][2] if data[2][i].size() > 2 else SOFT)
	return animation


func _same(a: Variant, b: Variant) -> bool:
	return a.is_equal_approx(b)


## Поза словами -> {кость: локальный поворот, "@root.x": сдвиг таза}
func _solve(pose: Dictionary) -> Dictionary:
	var result := {}
	var globals := {} # Кость -> поза в осях скелета
	var root := _skeleton.find_bone("root.x")
	var parent := _skeleton.get_bone_global_rest(_skeleton.get_bone_parent(root))
	result["@root.x"] = parent.affine_inverse() * (_rest("root.x").origin + pose.drop)
	var turn := Basis.IDENTITY
	for part: String in TORSO:
		var bone: String = TORSO[part]
		turn = turn * _euler(pose[part])
		var place := _place(bone, globals)
		if part == "hips":
			place = _rest("root.x").origin + pose.drop
		_put(bone, Transform3D(turn * _rest(bone).basis, place), globals, result)
	var chest: Transform3D = globals["spine_02.x"] * _rest("spine_02.x").affine_inverse()
	for side: String in ["l", "r"]:
		var mirror := Vector3(1 if side == "l" else -1, 1, 1)
		_solve_arm(side, mirror, chest, pose, globals, result)
		_solve_leg(side, mirror, pose, globals, result)
	return result


func _solve_arm(side: String, mirror: Vector3, chest: Transform3D, pose: Dictionary, globals: Dictionary, result: Dictionary) -> void:
	var shoulder := "shoulder." + side
	var angles: Vector3 = pose["shoulder_" + side]
	var lift := _euler(Vector3(angles.x, angles.y * mirror.x, angles.z * mirror.x))
	_put(shoulder, Transform3D(chest.basis * lift * _rest(shoulder).basis, _place(shoulder, globals)), globals, result)
	var space: Transform3D = Transform3D.IDENTITY if pose["forward_" + side] else chest
	var target: Vector3 = space * (pose["hand_" + side] * mirror)
	var pole: Vector3 = space.basis * (pose["elbow_" + side] * mirror)
	_reach("arm_stretch." + side, "forearm_stretch." + side, "hand." + side, target, pole, Vector3.FORWARD, globals, result, pose["stretch_" + side])
	# Кисть: пальцы и ладонь смотрят, куда сказано
	var hand := "hand." + side
	var rest_fingers := (_rest("middle1." + side).origin - _rest(hand).origin).normalized()
	var rest_palm := PALM * mirror
	var fingers: Vector3 = space.basis * (pose["fingers_" + side] * mirror)
	var palm: Vector3 = space.basis * (pose["palm_" + side] * mirror)
	var hand_turn := _frame(fingers, palm) * _frame(rest_fingers, rest_palm).inverse()
	_put(hand, Transform3D(hand_turn * _rest(hand).basis, _place(hand, globals, result)), globals, result)
	for finger in FINGERS:
		var bone := "%s.%s" % [finger, side]
		var rest := _skeleton.get_bone_rest(_skeleton.find_bone(bone)).basis.get_rotation_quaternion()
		result[bone] = rest.slerp(_fist[bone], pose["fist_" + side])


func _solve_leg(side: String, mirror: Vector3, pose: Dictionary, globals: Dictionary, result: Dictionary) -> void:
	var foot := "foot." + side
	var target: Vector3 = _rest(foot).origin + pose["foot_" + side] * mirror
	_reach("thigh_stretch." + side, "leg_stretch." + side, foot, target, Vector3(0.25, 0, 1) * mirror, Vector3(0, 0, 1), globals, result)
	_put(foot, Transform3D(_rest(foot).basis, _place(foot, globals)), globals, result)


## Двухкостная конечность: конец в target, сгиб в сторону pole
func _reach(upper: String, lower: String, end: String, target: Vector3, pole: Vector3, rest_pole: Vector3, globals: Dictionary, result: Dictionary, stretch := 1.0) -> void:
	var from := _place(upper, globals)
	var a := _rest(upper).origin.distance_to(_rest(lower).origin) * stretch
	var b := _rest(lower).origin.distance_to(_rest(end).origin) * stretch
	var reach := clampf(from.distance_to(target), absf(a - b) + 0.01, (a + b) * 0.998)
	if from.distance_to(target) > a + b + 0.01:
		print("не дотянуться: ", end, " ", snappedf(from.distance_to(target) - a - b, 0.001))
	var line := (target - from).normalized()
	var side := (pole - line * pole.dot(line)).normalized()
	var bend := acos(clampf((a * a + reach * reach - b * b) / (2.0 * a * reach), -1.0, 1.0))
	var middle := from + (line * cos(bend) + side * sin(bend)) * a
	var tip := from + line * reach
	for step: Array in [[upper, lower, from, middle], [lower, end, middle, tip]]:
		var rest_line := _rest(step[1]).origin - _rest(step[0]).origin
		var bone_turn := _frame(step[3] - step[2], side) * _frame(rest_line, rest_pole).inverse()
		_put(step[0], Transform3D(bone_turn * _rest(step[0]).basis, step[2]), globals, result)
		if upper.begins_with("arm"):
			result["@" + step[1]] = _skeleton.get_bone_rest(_skeleton.find_bone(step[1])).origin * stretch


func _frame(along: Vector3, side: Vector3) -> Basis:
	var x := along.normalized()
	var y := (side - x * side.dot(x)).normalized()
	return Basis(x, y, x.cross(y))


func _euler(degrees: Vector3) -> Basis:
	return Basis.from_euler(degrees * PI / 180.0, EULER_ORDER_YXZ)


func _rest(bone: String) -> Transform3D:
	return _skeleton.get_bone_global_rest(_skeleton.find_bone(bone))


## Где окажется начало кости при уже поставленном родителе
func _place(bone: String, globals: Dictionary, result := {}) -> Vector3:
	var parent := _skeleton.get_bone_name(_skeleton.get_bone_parent(_skeleton.find_bone(bone)))
	if not globals.has(parent):
		return _rest(bone).origin
	return globals[parent] * result.get("@" + bone, _skeleton.get_bone_rest(_skeleton.find_bone(bone)).origin)


func _put(bone: String, value: Transform3D, globals: Dictionary, result: Dictionary) -> void:
	globals[bone] = value
	var parent := _skeleton.get_bone_name(_skeleton.get_bone_parent(_skeleton.find_bone(bone)))
	var base: Transform3D = globals.get(parent, _rest(parent))
	result[bone] = (base.basis.orthonormalized().inverse() * value.basis.orthonormalized()).get_rotation_quaternion()
