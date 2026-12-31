"""Уровень 4. Кузня Пепла: кратер, дорога по кругу вниз к горну, лава уходит ступенями. python tools/blockout/level_04.py"""
import math, os
from blockout import KIT, ROOT, Raw
from parts46 import Map

STONE, WARM, IRON, COAL, BRICK, HOT = "#a58a90", "#c08a78", "#7f8496", "#5d5a6e", "#b0604e", "#ff8a3c"
TITAN = "res://entities/enemies/boss/titan/titan_arena.tscn"
L = Map("Level_04_AshForge", sky=("#3a1a30", "#e8784a"), sun=("#ffc090", 1.0), fog=("#b0583c", 0.003), ambient=("#c89a98", 0.7), dark="#54404c")

# Кратер. Место на дороге — градус пути d: 0 — юг, дальше на восток, 630 — запад, дно. out — от середины дороги к стене.
HALF, END = 4.0, 630
# Лава: (отлив, прилив) на каждой ступени. Роняют её два шлюза и загадка свай
TIDES = [(-11.2, -8.9), (-21.5, -19.0), (-29.0, -26.6), (-42.4, -42.0)]
DROPS = ["level_04_sluice_1", "level_04_sluice_2", "level_04_piles"]
mid = lambda d: 84 - 14 * d / 360
SLOPES = [  # спуск: от, до, на сколько метров (плюс — вверх: берег после залива)
    (16, 48, -4.5), (112, 138, -3.3), (146, 153, -2.6), (168, 175, 2.4), (192, 199, -2.4), (229, 236, 2.3), (320, 352, -6.2),
    (396, 424, -4), (486, 493, -2.6), (522, 529, 2.5), (566, 574, -1.9), (584, 592, -1.9), (602, 610, -1.9), (616, 624, -1.9)]
HOLES = [(440, 468)]     # дорога обвалилась, дальше только плоты
NICHES = [(10, 15, 4)]   # тупик за коркой
high = lambda d: sum(up * min(max((d - a) / (b - a), 0), 1) for a, b, up in SLOPES)
FLOOR = round(high(END), 3)
profile = []
for d in range(END + 1):
    near, far = mid(d) - HALF, mid(d) + HALF
    for a, b, deep in NICHES:
        if a <= d <= b: far += deep
    if any(a < d < b for a, b in HOLES): near = far - 0.2
    profile.append((near, far, high(d)))
points = lambda ps: Raw("PackedVector3Array(" + ", ".join("%g" % round(v, 3) for q in ps for v in q) + ")")


def at(d, out=0, up=0):
    a, r = math.radians(d), mid(d) + out
    return round(r * math.sin(a), 3), round(high(d) + up, 3), round(r * math.cos(a), 3)


along = lambda d: d - 90   # -Z узла смотрит вперёд по дороге
inward = lambda d: d       # -Z узла смотрит на озеро
G = "Crater"
L.start(*at(5, 0, 0.1), yaw=along(5) + 180)
L.scripted("Body", "StaticBody3D", "level_04/crater.gd", (0, 0, 0), group=G, profile=points(profile))
L.scripted("Lava", "MeshInstance3D", "level_04/lava.gd", (0, TIDES[0][0], 0), group=G,
           levels=Raw("PackedVector2Array(%s)" % ", ".join("%g" % v for t in TIDES for v in t)),
           drops=Raw("Array[StringName]([%s])" % ", ".join('&"%s"' % i for i in DROPS)))


def shelf(n, d, size=17, color=STONE):
    """Площадка над озером: место для драки, вровень с дорогой."""
    x, y, z = at(d, -(HALF + size / 2 - 2.5))
    L.block(n, (x, y + 0.01, z), (size, 1.6, size), color, form="cylinder", walk=True, group=G)
    L.block(n + "Root", (x, y - 1.6, z), (size * 0.55, 30, size * 0.55), L.dark, form="cylinder", group=G)


def hill(kind, spots):
    for d, out in spots: L.add(kind, at(d, out, 0.1), yaw=along(d) + 180, group=G)


def jet(d, delay=0.0, on=1.1, off=1.9):
    """Струя из стены через всю дорогу."""
    x, y, z = at(d, HALF - 0.2)
    L.block(L.id("JetPost"), at(d, HALF + 0.5, 3.4), (1.8, 3.4, 1.4), BRICK, yaw=inward(d), group=G)
    L.add("jet", (x, y, z), yaw=inward(d), group=G, length=7.8, on_time=on, off_time=off, delay=delay)


def press(d, delay=0.0, period=3.4):
    L.add("crusher", at(d), yaw=along(d), group=G, size=Raw("Vector2(8, 3)"), height=4.2, period=period, delay=delay)


def swing(d, delay=0.0): L.add("swing", at(d, 0, 0.1), yaw=along(d), group=G, swing=40.0, period=2.7, delay=delay)
def spikes(d, delay=0.0): L.add("spikes", at(d), yaw=along(d), group=G, size=Raw("Vector2(8, 2.6)"), period=2.8, delay=delay)


def bay(a, b, state):
    """Залив a–b: полосы там, докуда достанет прилив, и мерные столбы на дне."""
    low, top = TIDES[state]
    shore = lambda ds: next(d for d in ds if high(d) < top)
    for d in (shore([a + k / 10 for k in range(200)]), shore([b - k / 10 for k in range(200)])):
        L.block(L.id("Shore"), at(d, 0, 0.06), (8, 0.1, 0.5), HOT, yaw=along(d), group=G)
    for d in (a + 8.5, b - 8.5):
        L.scripted(L.id("TidePost"), "Node3D", "level_04/tide_post.gd", at(d, HALF - 0.8), yaw=inward(d), group=G,
                   state=state, low=round(low - high(d), 2), high=round(top - high(d), 2))


def refuge(d, state, wide=4.6):
    x, y, z = at(d)
    L.block(L.id("Refuge"), (x, TIDES[state][1] + 0.6, z), (wide, 6, wide), WARM, form="cylinder", walk=True, group=G)


# Виток 1. Угольный двор на кромке: сразу виден весь кратер и труба горна
x, y, z = at(1.2); L.block("Rubble", (x, 5, z), (12, 5, 3), COAL, yaw=along(1), group=G)
L.block("StartCart", at(3.6, 2.6, 0.9), (2, 0.9, 3), IRON, yaw=along(3), group=G)
L.scripted("CrustVault", "StaticBody3D", "level_04/crust.gd", at(12.5, HALF + 0.5), yaw=inward(12.5) + 180, group=G, size=(7.4, 4.6, 1.4), persistent_id="&level_04_crust_vault")
L.put("VaultChest", "chest", at(12.5, HALF + 2.7), yaw=inward(12.5) + 180, group=G, persistent_id="&level_04_vault_chest")
jet(22); jet(33); jet(38, 1.5)
shelf("CoalYard", 62, color=COAL)
L.block("Heap1", at(60, -14.5, 2.2), (5, 2.2, 5), "#4a4860", form="cylinder", group=G); L.block("Heap2", at(64.5, -14.5, 1.2), (3.6, 1.2, 3.6), "#4a4860", form="cylinder", group=G)
hill("runt", [(57, -3), (60, -7), (64, -9), (66, -4), (62, 1)]); hill("gogo", [(63, -5)])
L.crates([at(54, 2.6), at(55.4, 2.8), at(69, 2.6)], G)
L.put("FindTongs", "find", at(62.4, -18, 0.4), group=G, find_id="&find_broken_tongs")

# Цех прессов: три пресса волной, каждый во всю дорогу
for i, d in enumerate((83, 90, 97)): press(d, round(i * 1.1, 2))
L.block("Anvil1", at(105, 2.4, 1.2), (2, 1.2, 1.2), "#5a5f70", yaw=along(105), group=G)
hill("runt", [(108, -1), (112, 1), (117, -1), (122, 1)]); hill("acorn", [(128, 0)])

# Залив 1: вот прилив. Залив 2: шире, посередине два камня
bay(146, 175, 0)
L.block("LowLedge", at(160.5, -8, 0.01), (8.4, 2, 8.4), IRON, form="cylinder", group=G)
L.put("LedgeChest", "chest", at(160.5, -9), yaw=inward(160.5) + 180, group=G, persistent_id="&level_04_ledge_chest")
L.note("Прилив: полоса на дороге — докуда достанет", at(142, 0, 4), G)
hill("runt", [(179, -1), (182, 1.5), (185, -1)]); hill("blower", [(188, 1)])
bay(192, 236, 0)
refuge(209, 0); refuge(219, 0)

# Стена имён: тихое место, алтарь, сцены
shelf("NamesYard", 275, size=18)
for i, d in enumerate((266, 272.5, 279, 285.5)): L.block(f"NamesWall{i}", at(d, HALF - 0.1, 5.6), (9.4, 5.6, 1.0), "#8d7f92", yaw=along(d) + 90, group=G)
L.note("Имена Хранителей.\\nПоследнее — Вабита, зачёркнуто её рукой", at(276, HALF - 1, 4), G)
L.note("Здесь: Вабита отворачивается.\\n«Я должна была… Я не…»", at(269, -9, 2.8), G, color="#9fd8ff")
L.note("Здесь: Тико срывает Амулет и бросает", at(281, -11, 2.4), G, color="#ffd27a")
L.put("AltarNames", "altar", at(258, 2.4), yaw=inward(258) + 180, group=G, checkpoint_id="&level_04_names")
L.block("Bench", at(275, -5, 0.6), (3, 0.6, 1.2), IRON, yaw=inward(275), group=G)
L.put("FindGlove", "find", at(289, 2.8, 0.4), group=G, find_id="&find_burnt_glove")

# Шлюз 1: дальше дорога под лавой, пока не откроешь
hill("runt", [(299, 0), (302, 2), (302, -2), (306, 0)])
L.scripted("Sluice1", "StaticBody3D", "level_04/sluice.gd", at(314, -2.4), yaw=inward(314), group=G, id="&level_04_sluice_1", state=1)
L.note("Шлюз", at(314, -2.4, 7), G)

# Виток 2: со дна сошла лава
for i, d in enumerate((329, 337, 345)): swing(d, round(i * 0.7, 2))
shelf("SlagYard", 374)
hill("runt", [(367, -3), (370, -8), (373, -11), (377, -9), (380, -4), (374, 1)]); hill("bubulaec", [(375, -6)]); hill("shmyakalaec", [(371, -5)])
L.crates([at(363, 2.6), at(386, 2.6), at(387.6, 2.4)], G)
jet(401); jet(407, 1.0); jet(413, 2.0); spikes(420, 0.6)
hill("acorn", [(428, 1), (431, -1), (434, 1)])

# Плоты: дорога обвалилась, прилив поднимает корку к берегу
for i, d in enumerate((444.6, 451.2, 457.8, 464.2)):
    L.scripted(f"Raft{i + 1}", "AnimatableBody3D", "level_04/lava_raft.gd", at(d, -1.2 if i % 2 else 0.2, -3), group=G, state=1, delay=i * 1.9)
x, y, z = at(454.5, -9.5); L.block("Needle", (x, y + 0.2, z), (4.4, 30, 4.4), IRON, form="cylinder", group=G)
L.put("FindMold", "find", (x, y + 0.7, z), group=G, find_id="&find_amulet_mold")
L.scripted("RaftPost", "Node3D", "level_04/tide_post.gd", at(437, HALF - 0.8), yaw=inward(437), group=G, state=1, low=-3.2, high=0.4)
L.note("Плоты плывут вверх вместе с приливом", at(436, 0, 4), G)

# Залив 3: то же, но под струями и бревном
hill("runt", [(474, 0), (477, 2), (480, -2)])
bay(486, 529, 1)
refuge(503.5, 1); refuge(513, 1); jet(498.5, 0.0, 0.9, 1.9); jet(508.3, 1.0, 0.9, 1.9); swing(518)

shelf("ChainYard", 547)
hill("runt", [(540, -3), (543, -8), (546, -11), (550, -9), (553, -4), (547, 1)]); hill("vyukolaec", [(548, -6)]); hill("armored", [(544, -5)])
L.crates([at(536, 2.6), at(537.6, 2.6)], G)
L.put("AltarUpper", "altar", at(557, 2.4), yaw=inward(557) + 180, group=G, checkpoint_id="&level_04_upper")
L.scripted("Sluice2", "StaticBody3D", "level_04/sluice.gd", at(563, -2.4), yaw=inward(563), group=G, id="&level_04_sluice_2", state=2)

# Спуск к горну: ловушка на каждой ступени
L.add("spinner", at(579), yaw=along(579), group=G, length=4.1, speed=85.0)
press(597); spikes(612.5, 0.5); spikes(615, 1.9)
hill("runt", [(587, 1), (590, -1), (605, 1.5), (608, -1.5)]); hill("gogo", [(626, 0)])
L.block("RoadEnd", at(633.4, 0, 1.4), (8, 28, 2.4), COAL, yaw=along(633.4), group=G)
L.trail([at(d, 1.5 * math.sin(d), 0.6) for d in range(18, 628, 20) if not any(a < d < b for a, b in HOLES)], G)

# Дно: площадь, направо кузница, налево ворота к Титану
g = "Plaza"
P = (-26, FLOOR, 0)
L.block("Causeway", (-46.5, FLOOR + 0.02, 0), (22, 3, 7), WARM, walk=True, group=g)
L.block("Floor", P, (24, 2.4, 24), STONE, form="cylinder", walk=True, group=g); L.block("Root", (-26, FLOOR - 2.4, 0), (15, 28, 15), L.dark, form="cylinder", group=g)
L.put("Altar", "altar", (-17.5, FLOOR, 0), yaw=-90, group=g, checkpoint_id="&level_04_forge")
L.block("SignForge", (-20.5, FLOOR + 0.05, 7.6), (3.4, 0.06, 5), HOT, group=g)
L.note("Кузница", (-20, FLOOR + 5.4, 15), g); L.note("К Титану", (-24, FLOOR + 8.6, -14.5), g)
L.block("ForgeWalk", (-20, FLOOR + 0.02, 14.4), (6.5, 1.6, 10), WARM, walk=True, group=g)
for s in (-1, 1): L.block(f"ForgePier{s + 1}", (-20 + s * 4.2, FLOOR + 5, 18.6), (1.6, 6, 1.6), BRICK, group=g)
L.block("GateWalk", (-24, FLOOR + 0.02, -15.5), (8.5, 1.6, 10), IRON, walk=True, group=g)
for s in (-1, 1): L.block(f"GatePier{s + 1}", (-24 + s * 5, FLOOR + 7, -14.5), (2.2, 9, 2.6), BRICK, group=g)
L.scripted("CrustGate", "StaticBody3D", "level_04/crust.gd", (-24, FLOOR, -14.5), group=g, size=(8, 5.4, 1.8), persistent_id="&level_04_crust_gate", state=3)
cart, stop = (-14.6, FLOOR + 0.05, 9.6), at(4.6, -HALF - 2.1, 0.02)
L.scripted("Cart", "AnimatableBody3D", "level_04/cable_cart.gd", cart, group=g, to=tuple(b - a for a, b in zip(cart, stop)))
L.block("CartDock", (-16.4, FLOOR + 0.02, 7), (3.4, 1.4, 3.4), IRON, group=g)

# Кузница. Корень — у жерла горна, дальше всё от него
g = "Forge"
FX, FZ = -20, 38.8
L.block("Floor", (-16, FLOOR, 31), (26, 2, 26), WARM, walk=True, group=g); L.block("Root", (-16, FLOOR - 2, 31), (18, 28, 18), L.dark, group=g)
L.block("Furnace", (FX, FLOOR + 6.5, FZ + 2.7), (8, 6.5, 5), BRICK, group=g)
L.block("Chimney", (-23, 3, 46.5), (7, 60, 7), "#8d4f48", form="cylinder", group=g); L.block("ChimneyRing", (-23, 3.8, 46.5), (8.4, 1.6, 8.4), IRON, form="cylinder", group=g)
L.block("ChimneyGlow", (-23, 3.95, 46.5), (5, 0.3, 5), HOT, form="cylinder", group=g)
L.block("Mouth", (FX, FLOOR + 3.6, FZ + 0.3), (3.6, 3.6, 0.3), "#3a2a34", group=g)
L.block("Rack", (-9, FLOOR + 2.4, 43.2), (6, 2.4, 1), IRON, group=g); L.block("Barrel", (-13.4, FLOOR + 1.4, 42.8), (1.5, 1.4, 1.5), "#4f7ea8", form="cylinder", group=g)
# Угол 1: яма у лавы, прилив её топит. Угол 2: за прессом. Угол 3: за струями
L.block("Pit", (1.2, FLOOR - 1.6, 36), (8.4, 1.4, 9), IRON, group=g)
L.scripted("PitPost", "Node3D", "level_04/tide_post.gd", (-1.2, FLOOR - 1.6, 32.4), yaw=90, group=g, state=2, low=round(TIDES[2][0] - FLOOR + 1.6, 2), high=round(TIDES[2][1] - FLOOR + 1.6, 2))
L.block("PressNook", (-33.4, FLOOR, 28), (8.8, 2, 7), IRON, group=g)
L.add("crusher", (-32, FLOOR, 28), group=g, size=Raw("Vector2(3.2, 7)"), height=4.2, period=3.6)
L.block("JetNook", (1.2, FLOOR, 22.4), (8.4, 2, 8), IRON, group=g)
L.block("JetNookWall", (1.2, FLOOR + 3, 26.8), (8.4, 5, 0.8), BRICK, group=g)
for i, x in enumerate((-1.2, 1.6)): L.add("jet", (x, FLOOR, 26), group=g, length=7.4, on_time=1.0, off_time=1.8, delay=i * 1.2)
w = g + "/Work"
spot = lambda x, z, up=0.0: (x - FX, up, z - FZ)
L.scripted("Work", "Node3D", "level_04/forge.gd", (FX, FLOOR, FZ), group=g,
           spots=points([spot(-12, 22), spot(-20, 23), spot(-26, 33), spot(-7, 28), spot(-7, 38), spot(-16, 27)]))
L.node(f'[node name="Ingots" type="Node3D" parent="{w}"]')
for i, p in enumerate((spot(2.6, 37, -1.6), spot(-36, 28), spot(4, 22.4))):
    L.scripted(f"Ingot{i + 1}", "Node3D", "level_04/forge_ingot.gd", p, yaw=i * 40, group=w + "/Ingots")
L.scripted("Bellows", "StaticBody3D", "level_04/forge_bellows.gd", spot(-26.4, 38.4), group=w, gauge_at=(2.7, 0, -0.2))
L.scripted("Anvil", "StaticBody3D", "level_04/forge_anvil.gd", spot(-13, 34), group=w)
L.groups.remove(w); L.groups.remove(w + "/Ingots")

# Двор свай: молот вбивает их по картине, лава уходит, металл застывает мостом к Титану
g = "PileYard"
HX, HZ = -24, -30
L.block("Floor", (HX, FLOOR, HZ), (24, 2.4, 20), IRON, walk=True, group=g); L.block("Root", (HX, FLOOR - 2.4, HZ), (16, 28, 13), L.dark, group=g)
L.block("WallN", (HX, FLOOR + 7, HZ - 9.4), (24, 7, 1.2), BRICK, group=g); L.block("WallW", (HX - 11.4, FLOOR + 5, HZ), (1.2, 5, 18), BRICK, group=g)
L.foes("armored", [(HX - 6, FLOOR + 0.1, HZ + 5), (HX - 3, FLOOR + 0.1, HZ - 3)], g); L.foes("runt", [(HX - 8, FLOOR + 0.1, HZ - 1), (HX + 1, FLOOR + 0.1, HZ - 3), (HX, FLOOR + 0.1, HZ + 4)], g)
bridge, T = (HX + 11.6, FLOOR, HZ + 3), (24, -36, -14)
far = math.dist((bridge[0], bridge[2]), (T[0], T[2]))
end = tuple(t + (b - t) / far * 16.6 for t, b in ((T[0], bridge[0]), (T[2], bridge[2])))
L.scripted("Piles", "Node3D", "level_04/pile_puzzle.gd", (HX, FLOOR, HZ - 3), group=g, links=["bridge"], order=Raw("Array[int]([2, 3, 1])"), bridge=Raw('NodePath("../MeltBridge")'), persistent_id="&level_04_piles")
for mark, x in ((1, -7), (2, 0), (3, 7)): L.scripted(f"Pile{mark}", "StaticBody3D", "level_04/pile.gd", (x, 0, 0), group=g + "/Piles", mark=mark)
L.groups.remove(g + "/Piles")
L.block("Picture", (HX, FLOOR + 6.2, HZ - 8.6), (10, 4.4, 0.5), "#e8d8b8", group=g)
for n, (marks, x) in enumerate(((2, -3), (3, 0), (1, 3))):
    for k in range(marks): L.block(f"Mark{n}_{k}", (HX + x + (k - (marks - 1) / 2) * 0.6, FLOOR + 5, HZ - 8.25), (0.28, 1.8, 0.3), HOT, group=g)
L.note("→", (HX, FLOOR + 2.6, HZ - 8), g, size=140, color=HOT)
L.scripted("MeltBridge", "StaticBody3D", "level_04/melt_bridge.gd", bridge, group=g, to=(end[0] - bridge[0], T[1] - FLOOR, end[1] - bridge[2]), width=5)
L.put("SaveArena", "autosave", (bridge[0] - 3, FLOOR, bridge[2]), yaw=math.degrees(math.atan2(end[0] - bridge[0], end[1] - bridge[2])), group=g, checkpoint_id="&level_04_before_arena")

# Титан
g = "Titan"
READY = os.path.exists(os.path.join(ROOT, TITAN[6:]))
if READY: L.put("Arena", TITAN, T, group=g, persistent_id="&level_04_arena")
else: L.block("Arena", T, (36, 2, 36), "#8a5a58", form="cylinder", walk=True, group=g)
L.block("ArenaRoot", (T[0], T[1] - 2.2, T[2]), (24, 16, 24), L.dark, form="cylinder", group=g)
L.block("ExitFloor", (T[0] + 22.5, T[1], T[2]), (10, 2, 10), STONE, group=g)
for s in (-1, 1): L.block(f"ExitPier{s + 1}", (T[0] + 21.5, T[1] + 8, T[2] + s * 4.4), (2, 9, 2.4), BRICK, group=g)
L.block("ExitTop", (T[0] + 21.5, T[1] + 9, T[2]), (2.4, 1.6, 11), BRICK, group=g)
L.block("ExitGate", (T[0] + 21.5, T[1] + 7, T[2]), (1, 7, 6.6), IRON, group=g)
L.scripted("Link", "Node", "level_04/titan_link.gd", (0, 0, 0), group=g, links=["arena", "gate"], arena=Raw('NodePath("../Arena")'), gate=Raw('NodePath("../ExitGate")'), persistent_id="&level_04_arena")
L.nodes[-1] = "\n".join(r for r in L.nodes[-1].split("\n") if not r.startswith("transform"))
L.put("Exit", "exit", (T[0] + 25, T[1], T[2]), yaw=-90, group=g, persistent_id="&level_04_complete", next_level_path="res://levels/Hub.tscn")
print("дорога %d м, дно %.1f, Титан %s" % (sum(math.radians(1) * mid(d) for d in range(END)), FLOOR, "есть" if READY else "заглушка"))
L.finish()
