"""Уровень 5. Замёрзшие Шпили: через деревню и ветреный карниз, потом гора — три витка дороги до вершины. python tools/blockout/level_05.py"""
import math
from blockout import KIT, Raw
from parts46 import Map

SNOW, ICE, ROCK, WOOD, DEEP, WARM = "#dfe9f5", "#9fd0ea", "#8791b5", "#a98a78", "#6f7fae", "#ffcf7a"
RUNT, GOGO, BLOWER = KIT["runt"], KIT["gogo"], KIT["blower"]
L = Map("Level_05_FrozenSpires", sky=("#24365f", "#a9c6e8"), sun=("#dfeaff", 0.9), fog=("#a9c4e4", 0.004), ambient=("#a8bbe0", 0.7), dark="#66739c")
L.start(0, 0.1, 5)
L.scripted("Mist", "MeshInstance3D", "level_04/sea.gd", (0, -34, -150), size=Raw("Vector2(420, 520)"), color="#5878b4", glow=0.2)

# 1. Санная стоянка: сосулька в стороне от дороги падает — видно, как она работает
g = "Island1_Sledges"
L.island(g, 0, 0, 0, 18, 16, SNOW)
L.block("Sledge", (-6, 0.7, 2), (2, 0.7, 4), WOOD, yaw=12, group=g)
L.crates([(-6, 0.7, 2.8), (-6, 0.7, 1.2), (-7.6, 0, -1.2)], g)
L.block("IceArch", (6.6, 7.4, -1), (4.6, 1, 4), ICE, group=g); L.block("IceLeg", (8.4, 6.6, -1), (1, 6.6, 3), ICE, group=g)
L.add("icicle", (6, 0, -1), group=g, height=6.0)
L.trail([(0, 0.6, -2), (0, 0.6, -6.5)], g)

# 2. Заметённый обоз: первая драка у ледяной полыньи
g = "Island2_Convoy"
L.island(g, 0, 1.2, -21, 22, 18, SNOW); L.hop("Island1_Sledges", g, "single")
L.block("Wagon", (-7.5, 2.8, -25), (3, 1.6, 5), WOOD, yaw=20, group=g)
L.block("Drift", (8, 2.4, -14.5), (4, 1.2, 3), "#eef4fb", form="cylinder", group=g)
L.add("pool", (6.4, 1.2, -23), group=g, size=Raw("Vector2(6, 6)"), kind="ice_water")
L.foes("runt", [(-4, 1.3, -18), (1, 1.3, -18), (-2, 1.3, -22), (1, 1.3, -26), (-4, 1.3, -27)], g); L.foes("shmyakalaec", [(0, 1.3, -24)], g)
L.crates([(-7.8, 1.2, -20.4), (-9, 1.2, -19.8), (-8.4, 2.25, -20)], g)
L.put("FindMitten", "find", (-9.6, 1.6, -28.6), group=g, find_id="&find_mitten")

# 3. Галерея сосулек: теперь они над самой дорогой, а между ними шипы
g = "Island3_Gallery"
L.island(g, -3, 3.2, -46, 7, 22, ICE); L.hop("Island2_Convoy", g, "double")
for i, z in enumerate((-39, -46, -53)):
    L.block(f"Rib{i}", (-3, 10.6, z), (9, 1, 1.6), ROCK, group=g); L.block(f"RibLeg{i}", (1.6, 9.6, z), (1.2, 12, 1.6), ROCK, group=g)
    L.add("icicle", (-3 + (i - 1) * 1.6, 3.2, z), group=g, height=6.0)
L.add("spikes", (-3, 3.2, -49.5), group=g, size=Raw("Vector2(6, 2.4)"), period=3.0)
L.trail([(-3, 3.8, -42.5), (-3, 3.8, -55.5)], g)

# 4. Деревня: тихое место, дом с воспоминанием, ребёнок в снегу
g = "Island4_Village"
L.island(g, -3, 5.4, -73, 26, 20, SNOW); L.hop("Island3_Gallery", g, "double")
L.block("House", (-10, 9.6, -76), (7, 4.2, 6), WOOD, group=g); L.block("Roof", (-10, 11, -76), (8.4, 1.4, 7.4), "#eef4fb", group=g)
L.block("Door", (-10, 8, -72.9), (1.5, 2.6, 0.3), WARM, group=g); L.block("Chimney", (-12, 12.8, -77.5), (1, 2, 1), ROCK, group=g)
L.note("Здесь: воспоминание.\\nЖивая Вабита шьёт алый плащ", (-10, 13.6, -73), g, color="#9fd8ff")
L.block("Drift1", (5.6, 6.8, -79), (3.4, 1.4, 2.4), "#eef4fb", form="cylinder", group=g)
L.note("Здесь: ребёнок в снегу.\\nТико показывает кулачок, как показывала она", (5.6, 8.8, -78), g, color="#ffd27a")
L.put("Altar", "altar", (3, 5.4, -66), yaw=180, group=g, checkpoint_id="&level_05_village")
L.crates([(-14.6, 5.4, -72), (-14.4, 5.4, -70.6), (-14.6, 6.45, -71.4)], g)
L.put("FindBook", "find", (-15, 5.8, -80.6), group=g, find_id="&find_neighbour_book")
g = "Side1_Watch"
L.island(g, 23.5, 6.6, -73, 8, 8, ROCK); L.hop("Island4_Village", g, "dash")
L.put("Chest", "chest", (25, 6.6, -74), yaw=-90, group=g, persistent_id="&level_05_watch_chest")
L.trail([(12.5, 7.6, -73), (16, 8, -73)], g)

# 5. Ветреный карниз: сбить сосульки в щели, докатить ком до плиты
g = "Island5_WindLedge"
L.island(g, -3, 7.6, -105, 15, 34, ICE); L.hop("Island4_Village", g, "double")
L.block("Cliff", (6, 16.6, -105), (3, 9, 34), ROCK, group=g)
for i, z in enumerate((-101, -110)):
    L.add("wind", (4, 7.6, z), yaw=90, group=g, size=Raw("Vector3(5, 4, 15)"), force=20.0)
    # Висит у ближнего края потока, падает прямо в щель
    L.scripted(f"IcePlug{i + 1}", "StaticBody3D", "level_05/ice_plug.gd", (3, 7.6, z + 3.6), group=g, links=["fan"], plug_offset=(0, 0, -3.6), fan=Raw(f'NodePath("../Wind{i + 1}")'))
L.scripted("Snowball", "CharacterBody3D", "level_05/snowball.gd", (-3, 7.7, -93), group=g)
L.block("Gate", (-3, 14.6, -119), (15, 7, 1.4), DEEP, group=g)
L.block("GatePostL", (-12, 17, -119), (3.4, 14, 2.4), ROCK, group=g)
L.scripted("Plate", "Node3D", "level_05/ball_plate.gd", (-3, 7.6, -115.4), group=g, links=["ball", "gate"], ball=Raw('NodePath("../Snowball")'), gate=Raw('NodePath("../Gate")'))
L.note("Ком — на плиту", (-3, 10.4, -116), g)

# 6. Гора: дорога врезана в склон, три раза обходит её и сужается к вершине.
# Место на дороге — градус пути d: 0 — юг, где герой пришёл, дальше на восток, 1080 — вершина. out — от середины дороги наружу.
CX, CZ, H0, HALF, END = -3, -192.5, 9.2, 3.5, 1080
mid = lambda d: 62 - 36 * d / END
SLOPES = [  # подъём: от, до, на сколько метров. Между ними ровно: там ловушки, драки и прыжки
    (16, 75, 6.5), (118, 140, 2.5), (160, 185, 2.8), (240, 262, 2.6), (322, 345, 2.6),
    (360, 395, 3.4), (395, 425, 2.6), (425, 445, 2), (492, 530, 3.6), (577, 640, 5.5), (665, 700, 3),
    (720, 745, 2.4), (790, 830, 4), (830, 860, 1.8), (935, 985, 4.6), (1000, 1045, 4), (1064, 1080, 1.4)]
HOLES = [(90, 95), (99, 104), (108, 114), (395, 425), (642, 648), (652, 659), (830, 860)]  # дорога обвалилась
NICHES = [(28, 34), (43, 49), (58, 64), (588, 595), (603, 610), (619, 626)]               # спрятаться от кома
high = lambda d: H0 + sum(up * min(max((d - a) / (b - a), 0), 1) for a, b, up in SLOPES)
SUMMIT = high(END) + 0.8
profile = []
for d in range(END + 1):
    near, far = mid(d) - HALF, mid(d) + HALF
    if any(a <= d <= b for a, b in NICHES): near -= 2.6
    if any(a < d < b for a, b in HOLES): far = near + 0.2
    profile.append((near, far, high(d)))
for d in range(END - 359): assert high(d + 360) - high(d) > 11, f"витки слишком близко: {d}"
points = lambda ps: Raw("PackedVector3Array(" + ", ".join("%g" % round(v, 3) for q in ps for v in q) + ")")


def at(d, out=0, up=0):
    a, r = math.radians(d), mid(d) + out
    return round(CX + r * math.sin(a), 3), round(high(d) + up, 3), round(CZ + r * math.cos(a), 3)


along = lambda d: d - 90      # -Z узла смотрит вперёд по дороге
outward = lambda d: d + 180   # -Z узла смотрит в пропасть
G = "Mountain"
L.scripted("Body", "StaticBody3D", "level_05/mountain.gd", (CX, 0, CZ), group=G, profile=points(profile), summit=round(SUMMIT, 3))


def shelf(n, d, size=17):
    """Балкон над пропастью: место для драки, вровень с дорогой."""
    x, y, z = at(d, HALF + size / 2 - 2.5)
    L.block(n, (x, y + 0.01, z), (size, 1.6, size), SNOW, form="cylinder", walk=True, group=G)


def pillars(n, spots, wide=2.8):
    for i, (d, out, up) in enumerate(spots):
        x, y, z = at(d, out)
        L.block(f"{n}{i}", (x, y + up, z), (wide, 14, wide), ICE if i % 2 else ROCK, form="cylinder", group=G)


def gust(d, on, off, deep=7.5):
    """Вентилятор в склоне дует поперёк дороги, во всю её ширину."""
    L.add("wind", at(d, -HALF + 0.3), yaw=outward(d), group=G, size=Raw(f"Vector3({deep}, 4, {HALF * 2 + 1})"), force=17.0, on_time=on, off_time=off)


def cover(d):
    x, y, z = at(d, 0.4)
    L.block(L.id("Cover"), (x, y + 2.2, z), (2.4, 2.4, 1.6), ROCK, yaw=along(d) + 90, group=G)


def rain(a, count, step, height=7.0, **kw):
    for i in range(count):
        d = a + step * i
        L.add("icicles", at(d, 0, 0.02), yaw=along(d), group=G, size=Raw("Vector2(7, 9.6)"), height=height, **kw)


def boulder(top, bottom, **kw):
    route = [tuple(b - c for b, c in zip(at(d), (0, 0, 0))) for d in range(top, bottom - 1, -2)]
    L.put(L.id("Boulder"), "roadball", (0, 0, 0), group=G, route=points(route), **kw)


def hill(kind, spots):
    for d, out in spots: L.add(kind, at(d, out, 0.1), yaw=along(d) + 180, group=G)


# Виток 1: дорога шире, каждая ловушка показана по одной
boulder(76, 14, period=6.5)
L.note("Ком во всю дорогу: прячься в нишах", at(14, 0, 4), G)
hill("runt", [(80, -1), (82, 1), (84, 0), (125, 1), (128, -1), (131, 1)])
shelf("Shelf1", 150)
hill("runt", [(146, 3), (148, 7), (151, 10), (153, 5), (155, 8), (150, 1)]); hill("shmyakalaec", [(150, 6)]); hill("blower", [(154, 11)])
L.crates([at(143, -2.2), at(144.5, -2.2), at(157, -2.2)], G)
L.note("С другой стороны горы — ветер: перебегай от камня к камню", at(187, 0, 4), G)
for d, on in ((194, 1.6), (209, 1.8), (224, 1.6)): gust(d, on, 2.3)
for d in (186, 201.5, 216.5, 231.5): cover(d)
hill("acorn", [(246, 0), (254, 1)])
# Пещера: первая сосулька падает впереди, потом сыплется весь пол
L.add("icicle", at(263.5), group=G, height=7.0)
rain(270, 5, 10.6)
for i, d in enumerate(range(262, 325, 9)):
    x, y, z = at(d, 1)
    L.block(f"CaveRoof{i}", (x, y + 10.6, z), (11.5, 1.6, 9.2), ROCK, yaw=along(d), group=G)
    x, y, z = at(d, HALF + 1.4)
    L.block(f"CavePost{i}", (x, y + 9, z), (1.6, 12, 1.8), ROCK, yaw=along(d), group=G)
hill("runt", [(330, 0), (333, 1.5), (336, -1.5)])
L.put("AltarA", "altar", at(352, -2), yaw=outward(352) + 180, group=G, checkpoint_id="&level_05_shelf")
x, y, z = at(346, HALF + 11.5); L.block("Needle1", (x, y + 0.6, z), (6, 16, 6), ROCK, form="cylinder", group=G)
L.put("ChestA", "chest", (x, y + 0.6, z), yaw=outward(346) + 180, group=G, persistent_id="&level_05_needle_chest")

# Виток 2: дорога рвётся, ловушки парами
hill("runt", [(372, 1), (375, -1), (378, 1), (381, -1)])
pillars("StoneA", [(400.8, 0.5, 0), (408, -1.2, 0), (415, 1.2, 0), (421, 0, 0)])
L.add("spikes", at(449), yaw=along(449), group=G, size=Raw("Vector2(7, 2.6)"), period=2.6)
L.add("spinner", at(456), yaw=along(456), group=G, length=3.6, speed=95.0)
L.add("spikes", at(463), yaw=along(463), group=G, size=Raw("Vector2(7, 2.6)"), period=2.6, delay=1.3)
shelf("Shelf2", 481)
hill("runt", [(475, 3), (477, 7), (480, 11), (483, 8), (486, 5), (479, 0), (484, 0)]); hill("gogo", [(481, 5)]); hill("acorn", [(478, 9), (485, 9)])
L.crates([at(472, -2.2), at(488, -2.2), at(490, -2.2)], G)
L.put("SaveTurn2", "autosave", at(496), yaw=along(496) + 180, group=G, checkpoint_id="&level_05_turn2")
for i, d in enumerate((537, 549, 561)): L.add("swing", at(d), yaw=along(d), group=G, swing=36.0, period=2.6, delay=round(i * 0.65, 2))
boulder(641, 574, period=5.0, speed=10.5)
hill("runt", [(668, 0), (672, 1.5), (676, -1.5), (680, 0)])
L.put("AltarB", "altar", at(708, -2), yaw=outward(708) + 180, group=G, checkpoint_id="&level_05_turn3")
x, y, z = at(714, HALF + 11.5); L.block("Needle2", (x, y + 0.6, z), (6, 14, 6), ROCK, form="cylinder", group=G)
L.put("FindTeapot", "find", (x, y + 1.2, z), group=G, find_id="&find_frozen_teapot"); L.note("Кто-то сидел тут с чайником", (x, y + 3.4, z), G)

# Виток 3: всё сразу, ветер и лёд вперемешку
hill("runt", [(728, 1), (732, -1), (736, 1)])
rain(752, 3, 15.2, period=1.6)
hill("blower", [(788, 0)]); hill("acorn", [(808, 0), (814, 1.5), (820, -1.5)])
pillars("StoneB", [(836.5, 0.8, 0), (845, -1, 0), (853.5, 0.8, 0)])
L.add("icicle", at(845, -1), group=G, height=6.0, respawn=2.0)
shelf("Shelf3", 873)
hill("runt", [(866, 3), (869, 7), (872, 11), (876, 8), (879, 4), (873, 0)]); hill("armored", [(870, 5), (877, 5)]); hill("shmyakalaec", [(873, 8)])
L.crates([at(863, -2.2), at(883, -2.2)], G)
gust(896, 1.7, 2.1); cover(908); gust(921, 1.7, 2.1); cover(932)
hill("runt", [(950, 1), (955, -1), (960, 1), (965, -1)]); hill("gogo", [(975, 0)])
L.add("swing", at(989), yaw=along(989), group=G, swing=36.0, period=2.4); L.add("spikes", at(997), yaw=along(997), group=G, size=Raw("Vector2(7, 2.6)"), period=2.4)
hill("acorn", [(1015, 1), (1022, -1), (1029, 0)])
L.put("AltarC", "altar", at(1054, -2), yaw=outward(1054) + 180, group=G, checkpoint_id="&level_05_before_arena")
L.trail([at(d, 1.5 * math.sin(d), 0.6) for d in range(24, 1060, 22) if not any(a < d < b for a, b in HOLES)], G)

# 7. Вершина: бой с Замёрзшим Хранителем. Зубцы, врата с замком и костёр собирает keeper_arena.gd
g = "Summit"
assert min(near for near, far, y in profile[END - 360:]) - 2 > 19, "вершина уже арены"
L.put("Arena", "res://entities/enemies/boss/frozen_keeper/keeper_arena.tscn", (CX, SUMMIT, CZ), group=g,
      persistent_id="&level_05_arena", exit_path=Raw('NodePath("../Exit")'))
L.put("Exit", "exit", (CX, SUMMIT, CZ - 24.8), group=g, persistent_id="&level_05_complete", next_level_path="res://levels/Hub.tscn")
print("гора: дорога %d м, вершина %.1f" % (sum(math.radians(1) * mid(d) for d in range(END)), SUMMIT))
L.finish()
