"""Уровень 10. Ядро Квантубикеи: башня внутрь Сердца, путь вниз по кругу. python tools/blockout/level_10.py

Место на дороге — градус d: 0 — юг, где вышел Тико, дальше на восток. Полтора витка вниз, три зоны тишины, зал, Эхо, Сердце на дне."""
import math
from blockout import Raw
from common710 import Blockout

L = Blockout("Level_10_Core", sky=("#0f1024", "#4a3a68"), sun=("#ffe6c0", 0.85), fog=("#4c4470", 0.003), ambient=("#a89fc8", 0.7))
FLOOR, STEP, WALL, SOFT, DEEP, GOLD = "#8f88b0", "#a8a0c8", "#6a6290", "#c8b8e8", "#3c3658", "#ffe0a0"
CZ, R, HALF = -60.0, 46.0, 5.0
L.start(0, 0.1, CZ + R + 1)

# Куски дороги: имя, от, до, высота в начале и в конце. Балконы (зоны, зал) стоят между кусками внахлёст
ROAD = [("Start", -16, 24, 0, 0), ("Down1", 24, 44, 0, -4), ("Swings", 44, 92, -4, -4), ("Down2", 118, 128, -4, -4), ("Down2b", 128, 150, -4, -9), ("Yard", 150, 172, -9, -9),
        ("Press", 185, 236, -10, -10), ("Down3", 268, 282, -10, -10), ("Down3b", 282, 304, -10, -15), ("Squad", 304, 330, -15, -15),
        ("Bars", 366, 408, -19, -19), ("Down4", 444, 456, -19, -19), ("Down4b", 456, 478, -19, -24), ("ToHall", 478, 491, -24, -24), ("FromHall", 533, 541, -24, -24), ("Down5", 541, 566, -24, -30), ("Last", 566, 598, -30, -30)]
ZONES = [(105, -4, 15, 13), (252, -10, 16, 14), (426, -19, 18.5, 16.5)]        # градус, высота, балкон, купол
HALL = (513, -24, 23)


def high(d):
    for n, a, b, h0, h1 in ROAD:
        if a - .01 <= d <= b + .01: return h0 + (h1 - h0) * (d - a) / (b - a)
    raise ValueError(d)


def spot(d, r, y): return round(math.sin(math.radians(d)) * r, 3), round(y, 3), round(CZ + math.cos(math.radians(d)) * r, 3)
def at(d, out=0, up=0): return spot(d, R + out, high(d) + up)


along, ahead = lambda d: d - 90, lambda d: d + 90        # -Z вперёд по дороге; +Z вперёд
arc = lambda n, d0, d1, r0, r1, h0, h1, color=FLOOR, thick=2.0, walk=True, group="Road": L.code(n, "level_06/arc.gd", (0, h0, CZ), d0, kind="StaticBody3D", group=group, inner=float(r0), outer=float(r1), sweep=float(d1 - d0), rise=round(h1 - h0, 3), color=color, thick=float(thick), walk=walk)
for i, (n, a, b, h0, h1) in enumerate(ROAD):
    arc(n, a, b, R - HALF, R + HALF, h0, h1, FLOOR if i % 2 else STEP)
    # Стена башни снаружи: низкая, чтобы не закрывать обзор
    arc(n + "Rail", a, b, R + HALF, R + HALF + 0.8, h0 + 0.7, h1 + 0.7, WALL, 4, False, "Rails")
foes = {}


def foe(kind, d, out=0, **kw):
    foes[kind] = foes.get(kind, 0) + 1
    x, y, z = at(d, out); L.put(f"{kind.capitalize()}{foes[kind]}", kind, (x, y + 0.15, z), yaw=d - 90, group="Enemies", **kw)
def pack(kind, *spots, **kw):
    for d, o in spots: foe(kind, d, o, **kw)
def trap(what, d, out=0, yaw=None, **kw): L.put(f"{what.capitalize()}{len(L.nodes)}", what, at(d, out), yaw=along(d) if yaw is None else yaw, group="Traps", **kw)
def save(n, d, pid, altar=False): L.put(n, "altar" if altar else "autosave", at(d, 2.2 if altar else 0), yaw=d + 180 if altar else ahead(d), group="Saves", checkpoint_id=pid)
def trail(*ds, out=0): L.vabo(*[at(d, out) for d in ds])
def crates(d, out, n=2):
    for i in range(n): L.put(f"Crate{len(L.nodes)}", "crate", at(d + i * 1.7, out, 0.05), yaw=i * 25, group="Crates")


# Жилы Сердца: видны с любого витка, под ними свет
for i, d in enumerate((0, 62, 118, 262, 305)):
    L.cut(f"Vein{i + 1}", spot(d, 20, 14), (1.1, 78, 1.1), "#b9a0ff", "Veins", form="cylinder", glow=0.9)
L.code("TowerFall", "level_10/tower_fall.gd", kind="Node")

# 1. Вход: башня видна до дна
L.sign("YarnScene", "[Сцена] Тико привязывает нитку клубка у входа", at(6, -2, 3.4), 40, "#a8d8ff")
trail(5, 14, 22, 32, 41); pack("runt", (33, 2), (36, -2), (40, 1.5)); crates(20, 3.4)

# 2. Маятники и шипы во всю ширину
for i, d in enumerate((49, 55, 61)): trap("swing", d, swing=48.0, period=2.6, delay=round(i * 0.65, 2))
trap("spikes", 67, size=Raw("Vector2(10, 2.6)"), period=2.8); trap("spikes", 71, size=Raw("Vector2(10, 2.6)"), period=2.8, delay=1.4)
pack("runt", (78, -2), (80, 2)); foe("blower", 83, 2); trail(52, 58, 64, 75)


def zone(n, i, guards, walls, extra=""):
    """Балкон с куполом: рычаг в середине, стражи внутри, решётка дальше открывается рычагом. Точки — (вдоль, наружу) от середины."""
    d, y, wide, r = ZONES[i]
    c, s = math.cos(math.radians(d)), math.sin(math.radians(d))
    x0, _, z0 = spot(d, R + 3, y)
    p = lambda t, o, up=0: (round(x0 + t * c + o * s, 3), round(y + up, 3), round(z0 - t * s + o * c, 3))
    L.block(f"{n}Shelf", (x0, y + 0.02, z0), (wide * 2, 2, wide * 2), SOFT, form="cylinder", walk=True, group="Shelves"); L.block(f"{n}Root", (x0, y - 2, z0), (wide * 1.3, 6, wide * 1.3), DEEP, form="cylinder", group="Shelves")
    L.code(n, "level_10/silence_zone.gd", (x0, y + 0.03, z0), d, radius=float(r))
    for j, (t, o, w, h, turn) in enumerate(walls): L.cut(f"{n}Wall{j + 1}", p(t, o, h), (w, h + 0.3, 0.9), WALL, "Cover", yaw=d + turn)
    for kind, t, o, look, kw in guards:
        foes[kind] = foes.get(kind, 0) + 1
        L.put(f"{kind.capitalize()}{foes[kind]}", kind, p(t, o, 0.2), yaw=d + look, group="Enemies", **kw)
    g = math.degrees(wide / (R + 2)) * 0.9 + d
    gx, gy, gz = spot(g + 0.5, R + 2, y + 6)
    L.cut(f"{n}Gate", (gx, gy, gz), (wide * 2 - 2, 7, 0.8), GOLD, "Doors", yaw=along(g)); L.mover(f"{n}Opens", n, f"Doors/{n}Gate", (0, -8.4, 0), time=1.0)
    L.sign(f"{n}GateSign", "Откроет рычаг", (gx, gy + 1.5, gz), 40)
    return p


HARD = dict(elite_chance=1.0)
# 3. Первая зона: трое, укрытий много
L.sign("SilenceSign", "Зона тишины: только кулаки и присед.\\nСтражей обойди, дёрни рычаг", at(87, 0, 4.2), 48, GOLD)
p = zone("Silence1", 0, [("armored", 3, 5, 200, {}), ("gogo", 5, -5, 90, HARD), ("armored", -1, -8, 20, {})],
         [(-8, 0, 5, 1.2, 90), (-5, 5, 4, 1.2, 0), (-4.5, -4.5, 4, 1.2, 0), (0, 3, 4, 2.6, 0), (3.2, -1, 4, 1.2, 90), (7, 1, 4, 1.2, 90), (-9, 8, 3.4, 2.6, 30)])
save("Save1", 125, "&level_10_dash")

# 4. Двор: драка на спуске, потом широкая пропасть
foe("shmyakalaec", 146, 0); pack("runt", (138, 2), (141, -2), (144, 2)); foe("vyukolaec", 157, -2); pack("runt", (160, 2), (163, -1)); foe("acorn", 167, 1)
crates(153, 3.4); trail(133, 143, 155, 168)
L.sign("DashSign", "Рывок", at(170, 0, 3.2), 40); L.vabo(spot(178.5, R, -7.4))

# 5. Прессы и пар
for i, d in enumerate((192, 198)):
    for j, o in enumerate((-3.3, 0, 3.3)): trap("crusher", d, o, size=Raw("Vector2(3.3, 3.3)"), period=3.2, delay=round(i * 1.6 + j * 0.25, 2))
for i, d in enumerate((206, 211)): trap("jet", d, -5, yaw=d + 180, length=10.0, on_time=1.2, off_time=2.0, delay=i * 1.6, kind="steam")
pack("acorn", (218, -1.5), (222, 2)); pack("bubulaec", (227, 1.5)); pack("runt", (220, 0), (225, -2.5)); trail(188, 195, 203, 215, 229)

# 6. Вторая зона: пятеро, чихуны и балка вокруг рычага
p = zone("Silence2", 1, [("shmyakalaec", 6, 4, 250, {}), ("armored", 6.5, -5, 60, {}), ("gogo", -2, 8, 160, HARD), ("gogo", -1, -9, 0, HARD)],
         [(-9, 0, 5, 1.2, 90), (-6, 6, 4, 1.2, 20), (-6, -6, 4, 1.2, -20), (9.5, 0, 5, 1.2, 90), (2, 8.6, 3.4, 2.6, 90), (3, -7, 3.4, 1.2, 0)])
for i, (t, o) in enumerate(((-7.4, 3), (-7.4, -3.2), (3, 6), (4.5, -3.8))): L.put(f"Sneezer{i + 1}", "shroom", p(t, o), group="Traps", radius=9.0)
L.put("LeverBar", "spinner", p(0, 0), group="Traps", length=4.6, speed=55.0)
save("Save2", 273, "&level_10_sword", True)

# 7. Отряд, потом столбы над пустотой
pack("armored", (296, 0), (318, -2)); pack("bubulaec", (311, 2)); pack("runt", (287, 2), (290, -2), (293, 1), (313, -1), (316, 2)); foe("blower", 322, 2)
crates(307, 3.4); trail(285, 299, 310, 326)
for i, (d, o, y) in enumerate(((337, 1, -15.6), (346, -1.5, -16.8), (355.5, 1, -18))):
    L.block(f"Pillar{i + 1}", spot(d, R + o, y), (3.4, 14, 3.4), STEP, form="cylinder", group="Road"); L.vabo(spot(d, R + o, y))

# 8. Балки поверху и понизу
trap("spinner", 374, length=5.0, high=True, speed=75.0); trap("spinner", 382, length=5.0, speed=-85.0); trap("spinner", 390, length=5.0, high=True, speed=95.0)
trap("spikes", 397, size=Raw("Vector2(10, 2.6)"), period=2.6)
foe("vyukolaec", 402, 2); pack("runt", (400, -2), (404, 0)); trail(370, 378, 386, 394)

# 9. Третья зона: шестеро, кислота вокруг рычага, прессы с обеих сторон
p = zone("Silence3", 2, [("armored", 8, 5, 230, {}), ("armored", 8, -5, 300, {}), ("shmyakalaec", 1, 10, 180, {}), ("gogo", 0, -10.5, 0, HARD), ("gogo", 11, 0, 270, HARD)],
         [(-12, 0, 6, 1.2, 90), (-8, 7, 4, 1.2, 0), (-8, -7, 4, 1.2, 0), (-2, 6.8, 5, 1.2, 0), (-2, -6.8, 5, 1.2, 0), (5, 0, 4.4, 2.6, 90), (11.5, 8, 3.4, 1.2, 60), (11.5, -8, 3.4, 1.2, -60)])
for i, (t, o) in enumerate(((0, 3.9), (0, -3.9))): L.put(f"Acid{i + 1}", "pool", p(t, o, 0.02), yaw=ZONES[2][0], group="Traps", size=Raw("Vector2(7, 3.6)"), kind="acid")
for i, t in enumerate((-3.2, 3.2)): L.put(f"LeverPress{i + 1}", "crusher", p(t, 0, 0.02), yaw=ZONES[2][0], group="Traps", size=Raw("Vector2(3, 4)"), period=3.6, delay=i * 1.8)
for i, (t, o) in enumerate(((-9.6, 3), (-9.6, -3), (8, 0))): L.put(f"Sneezer{i + 5}", "shroom", p(t, o), group="Traps", radius=9.0)
save("Save3", 448, "&level_10_hall", True)
pack("acorn", (462, 1), (468, -1)); pack("runt", (471, 2), (474, -2)); trail(452, 465, 481)

# 10. Зал: всё работает, врагов больше всего
d, y, wide = HALL
hx, _, hz = spot(d, R + 6, y)
L.block("Hall", (hx, y + 0.02, hz), (wide * 2, 2, wide * 2), SOFT, form="cylinder", walk=True, group="Shelves"); L.block("HallRoot", (hx, y - 2, hz), (wide * 1.3, 8, wide * 1.3), DEEP, form="cylinder", group="Shelves")
L.arena("Arena", (hx, y + 0.02, hz), [7, 6], ["runt", "gogo"], 5, "level_10_arena")
for i, (kind, a, r) in enumerate((("armored", 20, 16), ("bubulaec", 80, 17), ("vyukolaec", 140, 16), ("acorn", 200, 17), ("shmyakalaec", 250, 17), ("blower", 310, 17))):
    foes[kind] = foes.get(kind, 0) + 1
    L.put(f"{kind.capitalize()}{foes[kind]}", kind, (hx + r * math.sin(math.radians(a)), y + 0.2, hz + r * math.cos(math.radians(a))), yaw=a + 180, group="Enemies")
for i in range(6):
    a = math.radians(i * 60 + 48); L.cut(f"HallPost{i + 1}", (hx + 20.6 * math.sin(a), y + 7, hz + 20.6 * math.cos(a)), (1.6, 7.3, 1.6), WALL, "Shelves", form="cylinder")
L.vabo(*[(hx + 12 * math.sin(i), y, hz + 12 * math.cos(i)) for i in range(6)])
gx, gy, gz = spot(536.2, R + 4, y + 6)
L.cut("HallGate", (gx, gy, gz), (40, 7, 0.8), GOLD, "Doors", yaw=along(536)); L.mover("HallOpens", "Arena", "Doors/HallGate", (0, -8.4, 0), "&cleared", 1.0)
save("SaveEcho", 580, "&level_10_echo", True); trail(545, 556, 570, 590); crates(588, 3.4)

# 11. Эхо Пустоты: площадка над Сердцем, двенадцать кусков пола
EY = -31.5
for i, (r, y) in enumerate(((35.5, -30), (28.6, -30.6), (21.5, -31))): L.block(f"EchoStep{i + 1}", spot(592, r, y), (4.2, 5, 4.2), STEP, form="cylinder", group="Road"); L.vabo(spot(592, r, y))
L.block("EchoHub", (0, EY, CZ), (9, 2, 9), SOFT, form="cylinder", group="Echo")
for i in range(12): arc(f"Sector{i + 1:02}", i * 30, i * 30 + 30, 4.4, 14, EY, EY, STEP if i % 2 else FLOOR, 1.2, False, "Echo")
L.code("EchoBoss", "level_10/echo_boss.gd", (0, EY, CZ), refs={"sectors": [f"Echo/Sector{i + 1:02}" for i in range(12)], "ending": "Signs/EchoScene"})
L.sign("EchoScene", "[Сцена] Фантом Вабиты кивает и исчезает", (0, EY + 6, CZ), 44, "#a8d8ff")

# 12. Спуск вокруг площадки к Сердцу: мост поднимается, когда руки отпустили
arc("HeartRamp", 200, 340, 22, 27, EY - 0.5, -47, STEP)
bx, by, bz = spot(204, 18, EY - 0.2)
L.block("EchoBridge", (bx, by - 14, bz), (4, 1, 8.4), GOLD, yaw=204, group="Road"); L.mover("BridgeRises", "EchoBoss", "Road/EchoBridge", (0, 14, 0), time=2.0)
arc("HeartLanding", 340, 366, 22, 27, -47, -47, FLOOR)
L.block("HeartFloor", (0, -48, CZ), (44, 3, 44), FLOOR, form="cylinder", group="Road")
L.put("AltarHeart", "altar", spot(345, 17, -48), yaw=345 + 180, group="Saves", checkpoint_id="&level_10_heart")
L.put("SealHeart", "seal", spot(0, 11, -48), start_available=True)
L.code("Heart", "level_10/heart.gd", (0, -42.5, CZ), refs={"seal": "SealHeart"}, small=1.4, big=4.2)
L.sign("HeartScene", "[Сцена] Тико вставляет Амулет. Сердце запускает он сам, ударом сверху", spot(0, 11, -43.6), 40, "#a8d8ff")
trail_heart = [spot(d, 24.5, -32 - (d - 200) / 140 * 15) for d in (225, 260, 295, 330)]; L.vabo(*trail_heart)
ex, ey, ez = spot(90, 17, -88)
L.put("Exit", "exit", (ex, ey, ez), yaw=90, group="WayOut", persistent_id="&level_10_complete", next_level_path="res://levels/Hub.tscn")
for i, dz in enumerate((-2.6, 2.6)): L.block(f"Post{i + 1}", (ex, ey + 5, ez + dz), (0.9, 5, 0.9), GOLD, group="WayOut")
L.block("Beam", (ex, ey + 5.8, ez), (1, 0.8, 6.8), GOLD, group="WayOut"); L.node(f'[node name="OutSign" type="Label3D" parent="WayOut"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {ex}, {ey + 7}, {ez})\nbillboard = 1\npixel_size = 0.011\nfont_size = 64\noutline_size = 14\ntext = "Выход"')
L.mover("HeartOpens", "Heart", "WayOut", (0, 40, 0), time=2.0)
total = sum(foes.values())
print("на карте", total, foes, "+ волны 13; дорога %d м" % sum(math.radians(b - a) * R for _, a, b, *_ in ROAD))
L.save()
