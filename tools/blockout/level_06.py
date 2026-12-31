"""Уровень 6. Грибной лес: дорога кольцом вокруг Старого Гриба, он виден отовсюду. python tools/blockout/level_06.py

Место на дороге — градус d: 0 — юг, где вышел Тико, дальше на восток. Внешнее кольцо 0–335, внутреннее 335–600, потом поляна гриба."""
import math
from blockout import Raw
from parts46 import Map

MOSS, DUSK, ROCK, STEM, CAP, CAP2, WOOD = "#6fae96", "#7f8fc0", "#7a78a4", "#e8dcc4", "#c65fa0", "#e8925c", "#a5806a"
L = Map("Level_06_MushroomForest", sky=("#1d2350", "#7f86c8"), sun=("#c8d0ff", 0.6), fog=("#6d78b8", 0.0025), ambient=("#a3a8dc", 0.8), dark="#4d5280")
CZ = -68.0                                    # центр кольца; x = 0
R1, W1, R2, W2, TURN = 68.0, 5.5, 40.0, 4.5, 335
GLADE, TOP = 15.0, 29.4                       # пол поляны и верх шляпки
L.start(0, 0.1, CZ + R1 + 1)
L.scripted("Mist", "MeshInstance3D", "level_04/sea.gd", (0, -30, CZ), size=Raw("Vector2(420, 420)"), color="#4f5a9c", glow=0.3)

# Куски дороги: имя, от, до, высота в начале и в конце, цвет. Между кусками — прыжки
ROAD = [
    ("Edge", -16, 21, 0, 0, MOSS), ("Glade", 24, 72, 0.8, 0.8, DUSK), ("Sleepers", 76.5, 118, 1.8, 1.8, MOSS),
    ("Log", 153, 190, 5.0, 5.0, MOSS), ("Thicket", 193, 246, 5.6, 5.6, DUSK), ("Bell", 250, 296, 6.4, 6.4, DUSK), ("Bend", 299, 324, 6.8, 6.8, MOSS),
    ("Doze", 335, 372, 8.6, 8.6, MOSS), ("RunUp", 372, 382, 8.6, 9.6, MOSS), ("Run", 382, 446, 9.6, 9.6, DUSK),
    ("Mix", 464, 516, 11.4, 11.4, DUSK), ("MixUp", 516, 528, 11.4, 12.4, DUSK), ("Last", 528, 596, 12.4, 12.4, MOSS)]
CAPS = [(124, 2.8, -1.5), (131, 3.4, 2), (138.5, 4.0, -2), (146, 4.6, 1.5)]
CAPS2 = [(455, 10.5, 0)]
ring = lambda d: (R1, W1) if d < TURN - 3 else (R2, W2)


def high(d):
    for n, a, b, h0, h1, c in ROAD:
        if a - 0.01 <= d <= b + 0.01: return h0 + (h1 - h0) * (d - a) / (b - a)
    raise ValueError(f"нет дороги на {d}")


def spot(d, r, y): return round(math.sin(math.radians(d)) * r, 3), round(y, 3), round(CZ + math.cos(math.radians(d)) * r, 3)
def at(d, out=0, up=0): return spot(d, ring(d)[0] + out, high(d) + up)


along = lambda d: d - 90                      # -Z узла смотрит вперёд по дороге
ahead = lambda d: d + 90                      # +Z смотрит вперёд: сохранения, монстры
outward = lambda d: d + 180                   # -Z от гриба
for n, a, b, h0, h1, c in ROAD:
    r, w = ring((a + b) / 2)
    L.scripted(n, "StaticBody3D", "level_06/arc.gd", (0, h0, CZ), yaw=a, group="Road", inner=r - w, outer=r + w, sweep=float(b - a), rise=round(h1 - h0, 3), color=c, thick=2.0)
    L.scripted(n + "Root", "StaticBody3D", "level_06/arc.gd", (0, min(h0, h1) - 2, CZ), yaw=a + 2, group="Road", inner=r - w * 0.6, outer=r + w * 0.6, sweep=float(b - a - 4), color="#4d5280", thick=5.0, walk=False)
for (n, a, b, h0, h1, c), (m, a2, b2, g0, g1, c2) in zip(ROAD, ROAD[1:]):
    if a2 == b or m in ("Log", "Doze", "Mix"): continue
    gap = math.radians(a2 - b) * (ring(a2)[0] + ring(a2)[1])
    print(f"{n}>{m}: {gap:.1f} м, {g0 - h1:+.1f}"); assert 2.5 <= gap <= 7.5 and g0 - h1 <= 1.3


def shroom(d, out, wide, tall, color=CAP):
    x, y, z = at(d, out); n = L.id("Mushroom")
    L.block(n + "Stem", (x, y + tall, z), (wide * 0.34, tall, wide * 0.34), STEM, form="cylinder", group="Trees")
    L.block(n + "Cap", (x, y + tall + 0.9, z), (wide, 0.9, wide), color, form="cylinder", group="Trees")
def rock(d, out=0, w=4.0, h=2.4):
    """Камень поперёк взгляда: тень от него лежит наружу."""
    x, y, z = at(d, out); L.block(L.id("Rock"), (x, y + h, z), (w, h + 0.3, 1.5), ROCK, yaw=d, group="Cover")
def bush(d, out=0): L.scripted(L.id("Bush"), "Node3D", "level_06/bush.gd", at(d, out), group="Cover")
def chihun(d, out=0): L.add("shroom", at(d, out), group="Shrooms", radius=11.0)
def note(text, d, out, up, **kw): L.note(text, at(d, out, up), "Notes", **kw)


def zone(name, center, size, stops, yaw=0, parent="", **kw):
    """Участок взгляда. stops — точки уровня."""
    L.scripted(name, "Node3D", "level_06/gaze_zone.gd", center, yaw=yaw, group=parent, size=size, **kw)
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    for i, p in enumerate(stops):
        x, y, z = (p[k] - center[k] for k in range(3))
        L.node(f'[node name="Stop{i}" type="Marker3D" parent="{parent + "/" if parent else ""}{name}"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {c * x - s * z:g}, {y:g}, {s * x + c * z:g})')


def road_zone(name, a, b, stops, **kw):
    m = (a + b) / 2; r, w = ring(m)
    zone(name, at(m), (2 * r * math.sin(math.radians((b - a) / 2)) + 2, 18, 2 * w + 4), [at(d, o) for d, o in stops], yaw=m, **kw)


def sleeper(kind, d, out=0): L.add(kind, at(d, out, 0.1), yaw=d * 7 % 360, group="Sleepers")


# 1. Опушка: светло и тихо, гриб виден целиком
note("Здесь: ролик. Гриб спит посреди леса,\\nсвет ползёт там, куда он смотрит", 9, -3, 4.5, color="#ffe07a")
L.put("SaveEdge", "autosave", at(8), yaw=ahead(8), group="Saves", checkpoint_id="&level_06_edge")
shroom(-10, 2.5, 6, 6, CAP2); shroom(-13, -3, 4, 3.5); shroom(15, 3.6, 4.6, 5)
L.trail([at(d, 0, 0.6) for d in (5, 12, 19)], "Vabo")

# 2. Поляна света: камни и кусты, первый урок. Свет ходит поперёк, потом вдоль
for d, o in ((30, 0.5), (39, -2), (47.5, 2), (56, -1.5), (65, 1)): rock(d, o)
bush(34.5, 3.4); bush(52, -3); bush(61, 3)
road_zone("Zone1", 24, 72, [(36, -2), (36, 2.5), (44, 2), (52, -2), (60, 2), (68, -1), (60, -2), (48, 0)])
L.trail([at(d, o + 2, 0.6) for d, o in ((30, 0.5), (39, -2), (47.5, 2), (56, -1.5), (65, 1))], "Vabo")
L.put("FindBasket", "find", at(69.5, 4, 0.4), group="Finds", find_id="&find_mushroom_basket")

# 3. Спящие споровики и первые спящие монстры: пройти вприсядку между чихунами
L.put("SaveSleepers", "autosave", at(79), yaw=ahead(79), group="Saves", checkpoint_id="&level_06_sleepers")
for d, o in ((84, -3), (84, 1.2), (88, 3.6), (89, -1), (93, 1.6), (94, -3.6), (98, -0.6), (99, 3.4), (103, -3), (104, 1.4), (108, -0.8), (109, 3.8), (113, -3.2), (113, 1.4)): chihun(d, o)
for d, o in ((91, -4.2), (96, 1.2), (101, -4), (107, 2)): sleeper("runt", d, o)
shroom(86, -4.2, 4, 4.4, CAP2); shroom(116, 3.8, 4.6, 5.4)
note("Спят. Бег и удары их разбудят,\\nшаг вприсядку — нет", 82, 0, 4)
L.trail([at(d, o, 0.6) for d, o in ((86.5, -1), (96, -2), (106, 0), (115, -1))], "Vabo")
g = "Side1_Stump"
x, y, z = spot(97, R1 + W1 + 9, 3.0)
L.island(g, x, y, z, 9, 9, WOOD, form="cylinder")
L.put("Chest", "chest", (x + 1, y, z), yaw=-90, group=g, persistent_id="&level_06_stump_chest"); L.add("shroom", (x - 1.6, y, z + 1.6), group=g)

# 4. Шляпки над пропастью: свет ходит по ним, переждать за камнем на второй и четвёртой
for i, (d, y, o) in enumerate(CAPS + CAPS2):
    r = (R1 if d < TURN else R2) + o; x, y, z = spot(d, r, y); n = f"Cap{i + 1}"
    L.block(n, (x, y, z), (5, 1, 5), CAP if i % 2 else CAP2, form="cylinder", group="Caps"); L.block(n + "Leg", (x, y - 1, z), (2, 14, 2), STEM, form="cylinder", group="Caps")
    if i in (1, 3): sx, sy, sz = spot(d, r - 1.6, y + 2.4); L.block(n + "Shield", (sx, sy, sz), (3.4, 2.6, 0.9), ROCK, yaw=d, group="Caps")
    L.trail([(x, y + 0.6, z)], "Vabo")
zone("Zone2", spot(135, R1, 3.6), (40, 16, 16), [spot(d, R1 + o, y) for d, y, o in (CAPS[3], CAPS[2], CAPS[1], CAPS[0], CAPS[1], CAPS[2])], yaw=135, look_time=1.0, doze_time=4.5)

# 5. Бревно: тихое место под большой шляпкой, Вабита и сохранение
x, y, z = at(166, 1.5); L.block("Log", (x, y + 0.8, z), (5.4, 0.8, 1.1), WOOD, yaw=166, group="LogPlace")
note("Здесь: Вабита сидит на бревне, можно сесть рядом.\\n«Дальше я не ходила, мальчик. Дальше ты лучше меня»", 166, 1.5, 3, color="#9fd8ff")
L.put("AltarLog", "altar", at(158, -2.5), yaw=158, group="Saves", checkpoint_id="&level_06_log")
shroom(163, -3.6, 8, 7, CAP2); shroom(182, 3.6, 4, 4)
L.crates([at(171, -4), at(172.4, -3.6), at(171.7, -3.8, 1.05)], "LogPlace")
L.put("FindJar", "find", at(154.5, 4.4, 0.4), group="Finds", find_id="&find_firefly_jar")
g = "Side2_Pond"
x, y, z = spot(187, R1 - W1 - 9, 6.2)
L.island(g, x, y, z, 9, 9, DUSK, form="cylinder")
L.put("Chest", "chest", (x, y, z + 2), yaw=187, group=g, persistent_id="&level_06_pond_chest")
L.add("pool", (x + 1.6, y, z - 1.4), group=g, size=Raw("Vector2(3, 3)"), kind="acid")

# Испытание: пробежка меж двух лучей. Полоса уходит от гриба наружу, тень от камня — с дальней стороны
T, TY, T0, T1 = 176, 5.0, R1 + W1 + 3.5, R1 + W1 + 57
lane = lambda r, side=0, up=0: tuple(round(v, 3) for v in (math.sin(math.radians(T)) * r + math.cos(math.radians(T)) * side, TY + up, CZ + math.cos(math.radians(T)) * r - math.sin(math.radians(T)) * side))
L.block("Lane", lane((T0 + T1) / 2), (11, 2, T1 - T0), DUSK, yaw=T, walk=True, group="Trial"); L.block("LaneRoot", lane((T0 + T1) / 2, 0, -2), (6, 5, T1 - T0 - 6), "#4d5280", yaw=T, group="Trial")
for i, (r, s) in enumerate(((10, -3), (19, 3), (28, -2.5), (37, 3), (45, -2))): L.block(f"Stone{i + 1}", lane(T0 + r, s, 2.4), (4.4, 2.7, 1.4), ROCK, yaw=T, group="Trial")
L.block("Goal", lane(T1 + 4.5, 0, 0.02), (12, 2, 12), MOSS, form="cylinder", walk=True, group="Trial")
L.put("Chest", "chest", lane(T1 + 6), yaw=T + 180, group="Trial", persistent_id="&level_06_trial_chest")
L.trail([lane(T1 + 4, s, 0.6) for s in (-3, -2, 2, 3)] + [lane(T0 + r, s, 0.6) for r, s in ((12, -3), (21, 3), (30, -2.5), (39, 3), (47, -2))], "Vabo")
L.note("Испытание: пробежка меж двух лучей", lane(T0 + 1, 0, 4), "Notes", color="#ffe07a")
MID, back = (T0 + T1) / 2 + 2, lane(T0 + 2, 0, 0.3)
kw = dict(yaw=T, look_time=0.4, doze_time=0.0, speed=5.5, back=back)
zone("TrialZoneA", lane(MID), (12, 14, T1 - T0 - 7), [lane(T0 + 8, -2.5), lane(T1 - 4, -2.5)], **kw)
zone("TrialZoneB", lane(MID), (12, 14, T1 - T0 - 7), [lane(T1 - 4, 2.5), lane(T0 + 8, 2.5)], zone_group="&gaze_zones_b", **kw)
L.scripted("TrialEnd", "Node3D", "level_06/trial.gd", lane(T1 + 4.5), links=["zones"], zones=Raw('[NodePath("../TrialZoneA"), NodePath("../TrialZoneB")]'))

# 6. Чаща: свет, спящие и чихуны вместе
for d, o in ((198, -1), (207, 2), (216, -2), (226, 1.5), (237, -1)): rock(d, o)
bush(202.5, 3.2); bush(212, -3.2); bush(231.5, -2.6); bush(242, 2.6)
for d, o in ((204, -2.6), (210, 1), (219, 2.6), (222, -1.5), (229, 2.6), (234, 2.4), (240, -3)): chihun(d, o)
sleeper("gogo", 213, 3.4); sleeper("runt", 220, -4); sleeper("runt", 232, 4); sleeper("acorn", 239, 3.6)
road_zone("Zone3", 193, 246, [(203, 2), (211, -1), (219, 2), (228, -1), (237, 2), (242, -1), (232, 2), (221, -2), (208, 0)], doze_time=4.0)
L.trail([at(d, o + 2, 0.6) for d, o in ((198, -1), (207, 2), (216, -2), (226, 1.5), (237, -1))], "Vabo")
L.put("SaveBell", "autosave", at(252), yaw=ahead(252), group="Saves", checkpoint_id="&level_06_bell")

# 7. Колокольчик: гриб не сводит глаз с узкого прохода, пока не зазвенит в стороне
for i, d in enumerate((264, 272, 280, 288)):
    x, y, z = at(d, 4.2); L.block(f"WallOut{i}", (x, y + 5, z), (9.8, 5.3, 3), ROCK, yaw=d, group="BellPass")
    x, y, z = at(d, -4.6); L.block(f"WallIn{i}", (x, y + 1.0, z), (8.6, 1.3, 2), ROCK, yaw=d, group="BellPass")
rock(256.5, -1, 6)
x, y, z = spot(262, R1 - W1 - 7, 7.6); L.block("BellRock", (x, y, z), (4, 9, 4), ROCK, form="cylinder", group="BellPass")
L.scripted("Bell", "Node3D", "level_06/bell.gd", (x, y, z), yaw=262, group="BellPass"); L.note("Клубком в колокольчик", (x, y + 4, z), "Notes", size=40)
road_zone("Zone4", 262, 292, [(270, -1), (283, -1)], look_time=0.0, doze_time=0.0, speed=7.0)
L.trail([at(d, 0, 0.6) for d in (268, 276, 284, 293)], "Vabo")
shroom(303, 3.4, 5, 5.6, CAP2); shroom(320, 3.6, 4, 4)
L.crates([at(308, 3.8), at(309.2, 3.8), at(310.5, 3.6)], "LogPlace")
note("Наверх, ближе к грибу", 316, -3, 3.4)
STEPS = [(318, 57, 7.4), (326, 49.5, 8.0)]
for i, (d, r, y) in enumerate(STEPS):
    x, y, z = spot(d, r, y); L.block(f"Step{i + 1}", (x, y, z), (4.6, 9, 4.6), ROCK, form="cylinder", group="Caps"); L.trail([(x, y + 0.6, z)], "Vabo")

# 8. Внутреннее кольцо. Спят те, кто больнее бьёт
L.put("SaveRing2", "autosave", at(341), yaw=ahead(341), group="Saves", checkpoint_id="&level_06_ring2")
sleeper("shmyakalaec", 354, 1.5); sleeper("armored", 361, -2); sleeper("runt", 357, -3); sleeper("runt", 366, 2.4)
for d, o in ((351, -1.5), (358, 3), (363.5, 0.6), (369, -2.4)): chihun(d, o)
shroom(347, 3.2, 4, 4.6)
L.trail([at(d, o, 0.6) for d, o in ((349, 0), (356, -0.6), (368, 0))], "Vabo")

# 9. Перебежки: свет идёт следом по дороге и обгоняет, камни стоят всё реже
for d, o in ((388, 0.5), (399, -1.5), (411, 1.5), (425, -1), (440, 1)): rock(d, o, 3.6)
bush(418, -2.6); bush(433, 2.4)
road_zone("Zone5", 383, 446, [(386, 0), (444, 0)], look_time=0.6, doze_time=2.5, speed=5.0)
L.trail([at(d, o + 2, 0.6) for d, o in ((388, 0.5), (399, -1.5), (411, 1.5), (425, -1), (440, 1))], "Vabo")

# 10. Всё вместе: шипы во всю ширину, чихуны, свет туда и обратно
rock(468, 0, 5); rock(483, -1.5, 4); rock(498, 1.5, 4); rock(511, -1, 4)
bush(476, 2.4); bush(490.5, 2.2); bush(504, -2.4)
for d in (479.5, 507.5): L.add("spikes", at(d), yaw=along(d), group="Traps", size=Raw("Vector2(9, 2.4)"), period=3.4, up_time=1.2)
for d, o in ((472, -2.6), (487, 2.6), (493, -2.4), (502, 2.8), (514, 2.6)): chihun(d, o)
road_zone("Zone6", 464, 520, [(470, 1), (480, -1), (490, 1), (500, -1), (512, 1), (500, 1), (488, -1), (478, 1)], look_time=0.6, doze_time=3.5, speed=4.6)
L.trail([at(d, o, 0.6) for d, o in ((468, 2), (483, 1), (498, 3), (511, 1))], "Vabo")

# 11. Последнее тихое место
L.put("AltarSummit", "altar", at(574, 2.4), yaw=574 + 180, group="Saves", checkpoint_id="&level_06_summit")
shroom(540, 2.6, 5, 5.6); shroom(556, -2.8, 4, 4.4, CAP2); shroom(592, 2.6, 4.4, 5, CAP2)
L.crates([at(546, -3), at(548, -3), at(564, 3), at(566, 3)], "LogPlace")
note("Старый Гриб. Сверху он мягкий:\\nпо шляпкам наверх и удар о землю. Три раза", 582, -2, 4.4, color="#ffe07a")
L.trail([at(d, 0, 0.6) for d in (533, 541, 550, 562)], "Vabo")
x, y, z = spot(585, 31, 13.6); L.block("StepGlade", (x, y, z), (4.4, 9, 4.4), ROCK, form="cylinder", group="Caps")

# 12. Поляна Старого Гриба. Подъём — пять шляпок по кругу
g = "Summit"
L.block("Glade", (0, GLADE, CZ), (52, 2, 52), MOSS, form="cylinder", group=g); L.block("GladeRoot", (0, GLADE - 2, CZ), (34, 6, 34), "#4d5280", form="cylinder", group=g)
L.block("Trunk", (0, GLADE - 8, CZ), (11, 30, 11), STEM, form="cylinder", group=g)
glade = lambda d, r, up=0: spot(d, r, GLADE + up)
SHELVES = [(-40, 17, 2.4), (-14, 17, 5.0), (12, 17, 7.6), (38, 16.5, 10.2), (64, 15.6, 12.8)]
for i, (d, r, up) in enumerate(SHELVES):
    x, y, z = glade(d, r, up)
    L.block(f"Shelf{i + 1}", (x, y, z), (4.4, 0.8, 4.4), CAP if i % 2 else CAP2, form="cylinder", group=g); L.block(f"Shelf{i + 1}Leg", (x, y - 0.8, z), (1.3, up - 0.8, 1.3), STEM, form="cylinder", group=g)
for i, (d, r, w) in enumerate(((268, 21, 4.5), (292, 17, 4), (306, 22.5, 3.6), (200, 18, 4.5), (150, 21, 4.5), (118, 17, 4), (88, 21.5, 4.5), (232, 21.5, 4), (175, 14, 3.6), (346, 22.5, 4))):
    x, y, z = glade(d, r, 2.4); L.block(f"Stone{i + 1}", (x, y, z), (w, 2.7, 1.5), ROCK, yaw=d, group=g)
for d, r in ((280, 14.5), (215, 14), (134, 15.5), (102, 22), (327, 18.5), (185, 22.5)): L.scripted(L.id("Bush"), "Node3D", "level_06/bush.gd", glade(d, r), group="Cover")
for d, r in ((160, 17), (140, 18.5), (208, 21), (110, 19.5), (285, 20), (76, 19)): L.add("shroom", glade(d, r), group="Shrooms", radius=11.0)
P1, P2, P3 = glade(246, 23.5, 0.1), glade(165, 23.5, 0.1), glade(127, 23.5, 0.1)
for i, p in enumerate((P2, P3)): L.node(f'[node name="Start{i + 2}" type="Marker3D" parent="Summit"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {p[0]}, {p[1]}, {p[2]})')
FULL, C = (54, 34, 54), glade(0, 0)
climb = [glade(d, r, up) for d, r, up in SHELVES]
turn = lambda *ds, r=18.5: [glade(d, r) for d in ds]
for i in (1, 2, 3): L.groups.append(f"Phase{i}")
zone("Eye", C, FULL, turn(262, 285, 305, 320) + [climb[0]] + turn(320, 300, 275), parent="Phase1", look_time=0.8, doze_time=5.0, speed=4.0, back=P1)
zone("Eye", C, FULL, turn(170, 205, 240, 275, 310) + [climb[0], climb[1], climb[2]] + turn(330, 290, 250, 210), parent="Phase2", look_time=0.6, doze_time=3.0, speed=6.5, back=P2)
zone("EyeA", C, FULL, turn(140, 185, 230, 275, 318) + climb[:3] + turn(318, 275, 230, 185), parent="Phase3", look_time=0.5, doze_time=2.5, speed=6.5, back=P3)
zone("EyeB", C, FULL, [climb[1]] + turn(320, 275, 230, 185, 140, 185, 230, 275, 320), parent="Phase3", zone_group="&gaze_zones_b", look_time=0.5, doze_time=2.5, speed=6.5, back=P3)
L.scripted("OldMushroom", "Node3D", "level_06/old_mushroom.gd", (0, GLADE, CZ), group=g, links=["phases", "starts", "gazes"],
           phases=Raw('[NodePath("../../Phase1"), NodePath("../../Phase2"), NodePath("../../Phase3")]'), starts=Raw('[NodePath("../Start2"), NodePath("../Start3")]'), gazes=Raw('[NodePath("../../Gaze"), NodePath("../../GazeB")]'))
L.scripted("Gaze", "Node3D", "level_06/gaze.gd", (0, GLADE + 9.4, CZ), orbit=6.2, eye_size=1.5, radius=3.6)
L.scripted("GazeB", "Node3D", "level_06/gaze.gd", (0, GLADE + 7.0, CZ), orbit=6.0, eye_size=1.3, radius=3.6, zone_group="&gaze_zones_b", only_inside=True, eye_places=Raw("Array[float]([0.0])"))
x, y, z = glade(75, 32); L.block("BellPost", (x, y + 1, z), (4, 12, 4), ROCK, form="cylinder", group=g); L.scripted("Bell", "Node3D", "level_06/bell.gd", (x, y + 1, z), yaw=75, group=g)
L.crates([glade(258, 24), glade(255, 24), glade(136, 24)], g)
L.put("FindSlipper", "find", glade(20, 23.5, 0.4), group="Finds", find_id="&find_slipper")
L.note("Здесь: искажение вылетает облаком спор,\\nна месте гриба — маленький сонный", glade(0, 0, 18), "Notes")
# Выход поднимается из земли, когда гриб уснул
x, y, z = glade(52, 21.5, -60)
for i, (dx, h) in enumerate(((-2.4, 4.6), (2.4, 4.6))): L.block(f"Post{i + 1}", (x + dx, y + h, z), (0.8, h, 0.8), WOOD, group="WayOut")
L.block("Beam", (x, y + 5.3, z), (6.4, 0.8, 1), CAP2, group="WayOut"); L.note("Выход", (x, y + 6.4, z), "WayOut")
L.put("Exit", "exit", (x, y, z), group="WayOut", persistent_id="&level_06_complete", next_level_path="res://levels/Hub.tscn")
L.scripted("WayOpens", "Node", "common710/mover.gd", (0, 0, 0), links=["source", "target"], source=Raw('NodePath("../Summit/OldMushroom")'), target=Raw('NodePath("../WayOut")'), event="&calmed", shift=(0, 60, 0), time=2.0)
L.nodes[-1] = "\n".join(r for r in L.nodes[-1].split("\n") if not r.startswith("transform"))
print("дорога %d м, спящих %d" % (sum(math.radians(b - a) * ring((a + b) / 2)[0] for _, a, b, *_ in ROAD), sum(L.count.get(k.capitalize(), 0) for k in ("runt", "gogo", "armored", "shmyakalaec", "acorn"))))

# Скрипт спящих — на сам узел Sleepers
i = L._res("res://levels/components/Blockout/level_06/sleepers.gd", "Script")
L.groups.remove("Sleepers"); L.nodes.insert(0, f'[node name="Sleepers" type="Node3D" parent="."]\nscript = ExtResource("{i}")\n')
L.finish()
