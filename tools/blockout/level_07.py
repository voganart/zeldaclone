"""Уровень 7. Кристальные пещеры: шахта вниз вокруг кристального столба, темно, Отголосок повторяет путь, в конце Тень Тико.

Сверху: вход на юге, залы идут вниз по кругу (восток, север, запад, юг), ниже — развилка с тремя ходами и клеть наверх,
ещё ниже — «Двое», жила, штрек и зеркальный зал под развилкой. y — глубина, высота уровня 30 м.
"""
from blockout import Raw
from common710 import Blockout

L = Blockout("Level_07_CrystalCaves", sky=("#07061a", "#15133a"), sun=("#8f8cff", 0.12), fog=("#15133a", 0.012), ambient=("#9a96e0", 0.42))
FLOOR, STEP, WALL, ROCK, WOOD = "#7a76a8", "#928dc0", "#56528a", "#48457a", "#8a6a50"
CYAN, PINK, GOLD, LILAC = "#66e0ff", "#ff8fd0", "#ffd166", "#bfa0ff"
V2 = lambda a, b: Raw(f"Vector2({a}, {b})")
V3 = lambda a, b, c: Raw(f"Vector3({a}, {b}, {c})")
L.start(0, 0.1, 4, 180)
halls = {}


def hall(n, x, y, z, w, d, color=FLOOR, h=2.0, **k):
    halls[n] = (x, y, z, w, d)
    L.floor(n, x, y, z, w, d, color, h, **k)


def wall(n, side, h=6.0, *holes, **k):
    L.edge(n, halls[n], side, WALL, h, holes, **k)


def gem(n, x, y, z, h, color, light=0.0, reach=9.0):
    """Кристалл. light — светит сам: по ним видно дорогу."""
    L.cut(n, (x, y + h, z), (0.8, h + 0.3, 0.8), color, "Gems", yaw=35, glow=0.8)
    L.cut(n + "b", (x + 0.7, y + h * 0.55, z + 0.4), (0.5, h * 0.55 + 0.3, 0.5), color, "Gems", yaw=15, glow=0.8)
    if light: L.light(f"Light{n}", (x + 0.3, y + h + 0.6, z + 0.3), color, light, reach)


def shade(n, x, y, z, kind, zone, shift=(0, 0, 0), **k):
    if "Shades" not in L.groups: L.groups.append("Shades")
    from blockout import _value, transform
    rows = [f'[node name="{n}" type="StaticBody3D" parent="Shades"]', "transform = " + transform((x, y, z), 180),
            f'script = ExtResource("{L._res("res://levels/components/Blockout/level_07/echo_shade.gd", "Script")}")',
            f'kind = "{kind}"', f"zone = {V3(*zone)}", f"zone_shift = {V3(*shift)}", *[f"{a} = {_value(b)}" for a, b in k.items()]]
    L.node("\n".join(rows))


def plate(n, x, y, z, color=(0.74, 0.62, 1.0)):
    L.code(n, "level_07/echo_plate.gd", (x, y, z), group="Plates", color=Raw("Color(%g, %g, %g, 1)" % color))


def gate(n, plates, door, latch=True):
    L.code(n, "level_07/echo_gate.gd", kind="Node", refs={"plates": [f"Plates/{p}" for p in plates], "door": f"Doors/{door}"}, latch=latch)


def door(n, x, y, z, w, d, color="#a58be0", h=6.0):
    L.cut(n, (x, y + h, z), (w, h, d), color, "Doors", glow=0.15)


L.code("Shaft", "level_07/shaft.gd", kind="Node")
# Кристальный столб посреди шахты: виден отовсюду, по нему понятно, сколько ещё вниз
L.cut("Heart", (0, 7, -42), (8, 46, 8), "#5b6fd8", "Gems", form="cylinder", glow=0.45)
for i, (x, y, z, w, h) in enumerate([(3.6, 2, -39, 1.8, 14), (-3.8, -6, -40, 2.2, 12), (2.6, -13, -45.5, 2, 12), (-3, -19, -45, 2.4, 10), (4, -20, -41, 1.6, 9)]):
    L.cut(f"HeartSpike{i}", (x, y, z), (w, h, w), (CYAN, LILAC)[i % 2], "Gems", yaw=i * 25, glow=0.7)
for i, y in enumerate((1, -10, -21)): L.light(f"HeartLight{i}", (0, y, -35.5), "#8aa0ff", 2.4, 19.0)

# 1. Забой у входа: темно, фонарь на поясе
hall("Entrance", 0, 0, 0, 12, 14)
wall("Entrance", "W"); wall("Entrance", "E"); wall("Entrance", "S")
L.block("Cart1", (3.8, 1.1, -2), (1.6, 0.9, 2.2), WOOD, group="Props"); L.block("Rail1", (3.8, 0.08, 0), (0.15, 0.1, 12), "#6b6f80", group="Props")
L.block("Rail2", (2.9, 0.08, 0), (0.15, 0.1, 12), "#6b6f80", group="Props")
L.put("FindLamp", "find", (4.6, 1, 4.8), find_id="&find_miner_lamp")
L.sign("LampSign", "Темно. Фонарь на поясе", (0, 3.2, -5.5), 44, "#ffe0a0")
gem("G1", -4.6, 0, -5, 1.6, CYAN, 1.2)
L.vabo((0, 0, 0), (0, 0, -5.5))

# 2. Балкон над шахтой: первая драка, отсюда видно дно
hall("Balcony", 0, -1.5, -16.5, 26, 11)
wall("Balcony", "W"); wall("Balcony", "S", 5, (-6, 6.5)); wall("Balcony", "E", 6, (-22, -19))
L.foes("BalconyRunt", "runt", -1.5, [(-3, -17), (0, -19), (3, -17), (-6, -18.5), (6, -18.5)])
L.foes("BalconyBig", "shmyakalaec", -1.5, [(-9, -18)])
gem("G2", -11, -1.5, -20, 2.4, PINK, 1.4); gem("G3", 11, -1.5, -13, 1.6, CYAN, 1.2)
L.vabo((-11, -1.5, -13.5), (8, -1.5, -20), (12, -1.5, -20.5))

# 3. Восточный карниз: сосульки во всю ширину, потом струи льда и шипы
hall("EastLedge", 17.5, -4, -32, 9, 24)
wall("EastLedge", "E", 7); wall("EastLedge", "S", 5, (13, 22))
L.put("Icicles1", "icicles", (17.5, -3.98, -28.5), group="Traps", size=V2(9, 9), height=7.0)
L.put("JetE", "jet", (21.8, -4, -36), yaw=90, group="Traps", length=8.6, kind="ice", on_time=1.2, off_time=1.8)
L.put("SpikesE", "spikes", (17.5, -4, -40), group="Traps", size=V2(9, 2.6), period=3.0)
gem("G4", 21, -4, -22, 1.5, CYAN, 1.2); gem("G5", 14, -4, -43, 1.3, PINK, 1.1)
L.vabo((17.5, -4, -28), (15, -4, -33.5), (17.5, -4, -42.5))

# 4. Тихая комната: Отголосок ждёт. Плита держит дверь, только пока на ней стоят. Уйдёшь — встанет он
hall("EchoRoom", 17.5, -6.5, -55, 16, 22)
wall("EchoRoom", "E"); wall("EchoRoom", "N"); wall("EchoRoom", "W", 6, (-66, -60)); wall("EchoRoom", "S", 4, (12.5, 22.5))
L.put("SaveEcho", "autosave", (17.5, -6.5, -46), yaw=180, checkpoint_id="&level_07_echo")
shade("Helper1", 22.4, -6.5, -48.4, "helper", (15.8, 5, 21.8), (-4.9, 0, -6.6))
plate("P1", 17.5, -6.5, -51)
L.edge("EchoSplit", (17.5, -6.5, -58, 16, 0), "N", WALL, 6, [(15, 20)], bumpy=False)
door("EchoDoor", 17.5, -6.5, -58.5, 5, 0.8)
gate("EchoGate", ["P1"], "EchoDoor", latch=False)
gem("G6", 11, -6.5, -46, 1.8, LILAC, 1.4); gem("G7", 24, -6.5, -64, 2.2, LILAC, 1.4)
L.vabo((17.5, -6.5, -62), (12, -6.5, -63))

# 5. Две плиты разом: встал на одну, добежал до другой, пока он стоит на первой
hall("PairRoom", -3, -9, -60, 25, 14)
wall("PairRoom", "N"); wall("PairRoom", "W", 6, (-62.5, -57.5)); wall("PairRoom", "S", 1.2, (-3, 3), bumpy=False)
shade("Helper2", -0.2, -9, -65, "helper", (24.8, 5, 13.8), (-2.8, 0, 5))
plate("P2", 3.6, -9, -60, (0.5, 0.9, 1)); plate("P3", -3.9, -9, -60, (0.5, 0.9, 1))
door("PairDoor", -16, -9, -60, 0.8, 5)
gate("PairGate", ["P2", "P3"], "PairDoor")
gem("G8", 7.5, -9, -65.6, 2, CYAN, 1.3); gem("G9", -13.5, -9, -65.6, 2.4, CYAN, 1.3)
L.vabo((-9, -9, -60), (-13, -9, -56))

# 6. Западный карниз: такой же, только злой
hall("WestLedge", -20.5, -11.5, -55, 10, 26)
wall("WestLedge", "W", 6, (-64, -57)); wall("WestLedge", "N"); wall("WestLedge", "E", 1.2, (-62.5, -57.5), bumpy=False)
L.put("SaveWest", "autosave", (-18, -11.5, -60), yaw=90, checkpoint_id="&level_07_west")
shade("Angry1", -20.5, -11.5, -50, "angry", (10, 5, 26), (0, 0, -5))
L.sign("AngrySign", "Этот повторяет и удары. Ударил — отойди", (-20.5, -7.6, -51), 42, "#ffb0d0")
L.foes("WestRunt", "runt", -11.5, [(-22, -46), (-18.5, -47), (-23, -49), (-18, -44)])
L.foes("WestPot", "armored", -11.5, [(-21, -44.5)])
gem("G10", -24, -11.5, -66, 2.2, PINK, 1.3); gem("G11", -16.6, -11.5, -43.5, 1.2, PINK, 1.1)
L.vabo((-20.5, -11.5, -66), (-20.5, -11.5, -44))
# Ответвление: полка рудокопа за стеной, в темноте
L.block("Shelf", (-35, -10.5, -60.5), (8, 2, 9), STEP, walk=True, group="Floors")
halls["Shelf"] = (-35, -10.5, -60.5, 8, 9); wall("Shelf", "W", 5); wall("Shelf", "N", 5); wall("Shelf", "S", 5)
L.put("Chest1", "chest", (-37.4, -10.5, -63), yaw=60, persistent_id="&level_07_chest_shelf")
L.put("FindDrawing", "find", (-37.6, -9.6, -58), find_id="&find_child_drawing")
L.put("IcicleShelf", "icicle", (-32.8, -10.5, -60.5), group="Traps")
L.vabo((-28, -10.5, -60.5), (-35, -10.5, -60.5))

# 7. Зал песни
hall("Song", -19, -14, -29, 18, 19)
wall("Song", "W"); wall("Song", "S"); wall("Song", "E", 6, (-33, -28)); wall("Song", "N", 1.2, (-24, -16), bumpy=False)
L.put("AltarSong", "altar", (-25.5, -14, -35.5), checkpoint_id="&level_07_song")
L.sign("SongScene", "[Сцена] Эхо поёт колыбельную Вабиты, без последней ноты", (-19, -10.4, -24), 40, "#a8d8ff")
for n, x, c, note, h in (("C1", -23.5, CYAN, 392.0, 1.6), ("C2", -19, PINK, 523.25, 2.2), ("C3", -14.5, GOLD, 659.25, 2.8)):
    L.code(n, "level_07/crystal.gd", (x, -14, -22.5), kind="StaticBody3D", group="Song", color=c, note=note, height=h)
    L.light(f"Song{n}", (x, -11, -23.5), c, 1.3, 6.5)
L.code("Melody", "level_07/crystal_song.gd", (-19, -14, -26.5), refs={"crystals": ["Song/C1", "Song/C2", "Song/C3"]}, melody=Raw("PackedInt32Array(0, 2, 1)"))
door("SongDoor", -9.5, -14, -30.5, 0.8, 5, "#8fb8ff")
L.mover("SongOpens", "Melody", "Doors/SongDoor", (0, -6.4, 0))
L.vabo((-19, -14, -35), (-13, -14, -30.5))

# 8. Развилка: два хода в стороны, клеть наверх и дорога дальше вниз
hall("Fork", 3, -16.5, -19.5, 26, 17)
wall("Fork", "W", 5, (-28, -28)); wall("Fork", "S", 6, (-6.5, -1.5), (9, 15)); wall("Fork", "E", 6, (-23, -17))
L.put("AltarFork", "altar", (0.5, -16.5, -13), checkpoint_id="&level_07_fork")
L.foes("ForkRunt", "runt", -16.5, [(3, -22), (6, -20), (9, -23), (5, -25), (11, -19)])
L.foes("ForkBlow", "blower", -16.5, [(13, -14)])
shade("Angry2", 6, -16.5, -23, "angry", (26, 5, 17), (-3, 0, 3.5))
L.block("LiftLid", (-4, 0.02, -9), (4, 0.3, 4), WOOD, group="Props")
L.code("Lift", "level_07/shaft_lift.gd", (-4, -16.5, -9), kind="AnimatableBody3D", refs={"lid": "Props/LiftLid"}, rise=16.5)
L.block("LiftBack", (-4, -14, -6.7), (4.6, 4, 0.5), WOOD, group="Props")
L.sign("LiftSign", "Клеть наверх", (-4, -13.2, -10.5), 44, "#ffe0a0")
gem("G12", 14.6, -16.5, -26.5, 2.4, GOLD, 1.5); gem("G13", -8, -16.5, -13, 2, CYAN, 1.3)
L.vabo((3, -16.5, -19), (12, -16.5, -13))
# Ход на юг: старая выработка, катается ком, за ним дневник
L.block("Mine", (12, -16.5, 0), (9, 2, 16), FLOOR, walk=True, group="Floors")
halls["Mine"] = (12, -16.5, 0, 9, 16); wall("Mine", "W", 5); wall("Mine", "E", 5); wall("Mine", "S", 5)
L.put("SwingMine", "swing", (12, -16.5, -5), group="Traps", swing=42.0, height=6.0, period=2.8)
L.foes("MineRunt", "runt", -16.5, [(10, 1), (14, 2), (12, 4)]); L.foes("MineGogo", "gogo", -16.5, [(12, 1.5)])
L.put("FindDiary", "find", (14.8, -15.5, 6.6), find_id="&find_miner_diary")
L.sign("DiaryScene", "[Сцена] Дневник рудокопа обрывается. Рядом лежит Вабо", (13.4, -13.4, 6.4), 36, "#a8d8ff")
L.crates("MineCrate", 8.8, -16.5, 5.4, 4)
gem("G14", 8.4, -16.5, -6.6, 1.4, GOLD, 1.2)
L.vabo((13.8, -16.5, 5.4), (12, -16.5, -2))
# Ход на восток: клетка с сундуком. Две плиты, между ними балка: он сквозь неё пройдёт, ты перепрыгни
L.block("Side", (28.5, -15.5, -20), (15, 2, 14), FLOOR, walk=True, group="Floors")
halls["Side"] = (28.5, -15.5, -20, 15, 14); wall("Side", "N"); wall("Side", "S"); wall("Side", "E", 6, (-22.5, -17.5))
shade("Helper3", 34, -15.5, -25, "helper", (14.8, 5, 13.8), (-5.5, 0, 5))
plate("P4", 28, -15.5, -24.6, (1, 0.8, 0.4)); plate("P5", 28, -15.5, -15.4, (1, 0.8, 0.4))
L.put("SpinSide", "spinner", (28, -15.5, -20), group="Traps", length=3.2, speed=75.0)
L.block("Niche", (39, -15.5, -20), (6, 2, 7), STEP, group="Floors")
halls["Niche"] = (39, -15.5, -20, 6, 7); wall("Niche", "N", 5); wall("Niche", "S", 5); wall("Niche", "E", 5)
door("SideDoor", 36.5, -15.5, -20, 0.8, 5, "#e0b860")
gate("SideGate", ["P4", "P5"], "SideDoor")
L.put("Chest2", "chest", (40.4, -15.5, -20), yaw=-90, persistent_id="&level_07_chest_pair")
gem("G15", 40.8, -15.5, -22.4, 1.6, GOLD, 1.3); gem("G16", 34.6, -15.5, -14.4, 1.8, GOLD, 1.2)
L.vabo((18.6, -15.5, -20), (39, -15.5, -20))

# 9. Камни вокруг столба: вниз, к северу
hall("Stone1", 11, -17.8, -33, 6, 5, STEP, 6)
hall("Stone2", 13.5, -19, -42, 6, 6, STEP, 6)
hall("Stone3", 9, -20.2, -51.5, 6, 5, STEP, 6)
L.put("SwingStone", "swing", (13.5, -19, -42), yaw=90, group="Traps", swing=38.0, height=6.0)
gem("G17", 13, -17.8, -31.4, 1, CYAN, 1.1); gem("G18", 6.9, -20.2, -53, 1, LILAC, 1.1)
L.vabo((11, -17.8, -33), (13.5, -19, -42), (9, -20.2, -51.5))

# 10. Испытание «Двое»: три двери подряд, без врагов
hall("Two", 0, -22, -66.5, 32, 20)
wall("Two", "N", 7); wall("Two", "E", 7); wall("Two", "S", 6, (6, 12)); wall("Two", "W", 7, (-69, -64))
L.put("SaveTwo", "autosave", (9, -22, -58.6), yaw=180, checkpoint_id="&level_07_two")
L.sign("TwoSign", "Испытание: двое", (10.5, -17.4, -60), 56, LILAC)
shade("Helper4", 14.4, -22, -58.6, "helper", (31.8, 5, 19.8), (-14.4, 0, -7.9))
for n, x, holes in (("TwoA", 5.5, [(-69, -64)]), ("TwoB", -5.5, [(-69, -64)])):
    L.edge(n, (x, -22, -66.5, 0, 20), "W", WALL, 6, holes, bumpy=False)
#   а) две плиты через шипы
plate("P6", 11, -22, -61, (0.5, 0.9, 1)); plate("P7", 11, -22, -70.6, (0.5, 0.9, 1))
L.put("SpikesTwo", "spikes", (11, -22, -65.8), group="Traps", size=V2(10, 2.4), period=2.4)
door("TwoDoorA", 5, -22, -66.5, 0.8, 5); gate("TwoGateA", ["P6", "P7"], "TwoDoorA")
#   б) дверь открыта, только пока он стоит: беги
plate("P8", 2.6, -22, -73.4, (1, 0.6, 0.85))
door("TwoDoorB", -6, -22, -66.5, 0.8, 5); gate("TwoGateB", ["P8"], "TwoDoorB", latch=False)
#   в) две плиты через балку, дальше всего друг от друга
plate("P9", -11, -22, -59.6, (1, 0.8, 0.4)); plate("P10", -11, -22, -70.4, (1, 0.8, 0.4))
L.put("SpinTwo", "spinner", (-11, -22, -65), group="Traps", length=4.4, speed=90.0)
door("TwoDoorC", -16.5, -22, -66.5, 0.8, 5); gate("TwoGateC", ["P9", "P10"], "TwoDoorC")
L.put("Chest3", "chest", (-14, -22, -75), yaw=20, persistent_id="&level_07_chest_two")
gem("G19", 15, -22, -75.4, 2.2, CYAN, 1.4); gem("G20", 0, -22, -58, 2, PINK, 1.4); gem("G21", -8, -22, -75.4, 2, GOLD, 1.4)
L.vabo((11, -22, -74), (0, -22, -64), (-14.5, -22, -66.5))

# 11. Жила: большая драка с тремя злыми
hall("Vein", -26, -24.5, -63, 20, 26)
wall("Vein", "N", 7); wall("Vein", "W", 7); wall("Vein", "E", 6, (-69, -64)); wall("Vein", "S", 5, (-31, -25))
L.put("SaveVein", "autosave", (-18, -24.5, -66.5), yaw=90, checkpoint_id="&level_07_vein")
for i, (x, z) in enumerate([(-24, -60), (-30, -66), (-28, -55)]): shade(f"Angry{i + 3}", x, -24.5, z, "angry", (20, 5, 26), (-26 - x, 0, -63 - z))
L.foes("VeinRunt", "runt", -24.5, [(-24, -66), (-27, -69), (-31, -70), (-22, -57), (-32, -61), (-25, -53), (-33, -56)])
L.foes("VeinPot", "armored", -24.5, [(-30, -59)]); L.foes("VeinPull", "vyukolaec", -24.5, [(-32, -53)])
L.cut("VeinPillar", (-27, -17.5, -63), (2.6, 7, 2.6), ROCK)
gem("G22", -34.6, -24.5, -74, 3, GOLD, 1.7, 12); gem("G23", -17.6, -24.5, -52, 2.4, PINK, 1.5); gem("G24", -34.8, -24.5, -53, 2, CYAN, 1.3)
L.vabo((-33, -24.5, -73), (-18, -24.5, -74), (-28, -24.5, -52))

# 12. Штрек: ком во всю ширину, ниши слева
hall("Drift", -28, -26.5, -30, 8, 34)
wall("Drift", "E", 5, (-19, -14)); wall("Drift", "S", 5); wall("Drift", "W", 5, (-39, -35), (-29, -25), (-19.5, -15.5))
for i, z in enumerate((-37, -27, -17.5)):
    L.block(f"Pocket{i}", (-33.5, -26.5, z), (3, 2, 4), STEP, group="Floors")
    halls[f"Pocket{i}"] = (-33.5, -26.5, z, 3, 4); wall(f"Pocket{i}", "W", 4); wall(f"Pocket{i}", "N", 4); wall(f"Pocket{i}", "S", 4)
    gem(f"G3{i}", -34.5, -26.5, z - 1.4, 1, CYAN, 1.2, 7)
L.put("Ball", "roadball", (0, 0, 0), group="Traps", route=Raw("PackedVector3Array(" + ", ".join(f"-28, -26.5, {z}" for z in range(-21, -47, -2)) + ")"), radius=3.5, speed=8.0, period=5.5)
L.sign("BallSign", "Прячься в нишах", (-28, -22, -43), 44)
L.foes("DriftAcorn", "acorn", -26.5, [(-27, -16), (-29, -15)])
L.vabo((-33.5, -26.5, -37), (-33.5, -26.5, -27), (-28, -26.5, -32), (-28, -26.5, -22))

# 13. Перед залом: алтарь, запас ящиков
hall("Rest", -15.8, -28.5, -16, 16.4, 11, STEP)
wall("Rest", "N", 5); wall("Rest", "S", 5); wall("Rest", "W", 5, (-19, -14))
L.put("AltarArena", "altar", (-14, -28.5, -19), checkpoint_id="&level_07_arena")
L.crates("RestCrate", -20, -28.5, -12.6, 4)
gem("G25", -18, -28.5, -20.4, 1.6, LILAC, 1.4)
L.vabo((-11, -28.5, -16),)

# 14. Зеркальный зал: Тень Тико
AX, AY, AZ = 6, -30.5, -16
import math
L.floor("Mirror", AX, AY, AZ, 28, 28, "#8c93d8", 1.0, form="cylinder")
for i in range(20):
    a = math.radians(i * 18)
    s, c = math.sin(a), math.cos(a)
    if abs(c) < (0.32 if s < 0 else 0.2): continue # Вход с запада, выход на востоке
    L.cut(f"MirrorWall{i}", (AX + 14.6 * s, AY + 7 + i % 3 * 0.8, AZ + 14.6 * c), (4.7, 8.5 + i % 3 * 0.8, 1.2), WALL, yaw=i * 18)
for i in range(4):
    a = math.radians(45 + 90 * i)
    x, z = AX + 9.4 * math.sin(a), AZ + 9.4 * math.cos(a)
    L.code(f"A{i + 1}", "level_07/crystal.gd", (x, AY, z), kind="StaticBody3D", group="Song", color=(CYAN, PINK, GOLD, LILAC)[i], note=(392.0, 523.25, 659.25, 783.99)[i], height=2.4)
    L.grouped("arena_crystals")
    L.light(f"ArenaGem{i}", (x, AY + 3.2, z), (CYAN, PINK, GOLD, LILAC)[i], 1.4, 9.0)
L.code("ShadowTiko", "level_07/shadow_tiko.gd", (AX + 3, AY, AZ), yaw=-90, kind="StaticBody3D", persistent_id="&level_07_arena")
L.sign("ShadowSign", "[Сцена] Отголосок не остановился. После боя: Тень садится, показывает кулачок и гаснет", (AX + 3, AY + 6, AZ), 36, "#c9b8ff")
door("ArenaBack", -8.6, AY - 6.5, AZ, 0.8, 9, "#8f7fd0", 7)
L.mover("ArenaShuts", "ShadowTiko", "Doors/ArenaBack", (0, 6.6, 0), "&fight_started", 0.5)
L.mover("ArenaBackOpens", "ShadowTiko", "Doors/ArenaBack", (0, -6.6, 0), "&solved")
door("ArenaDoor", 20.4, AY, AZ, 0.8, 9, "#8f7fd0", 7)
L.mover("ArenaOpens", "ShadowTiko", "Doors/ArenaDoor", (0, -7.4, 0), "&solved")
L.floor("Out", 25.4, AY - 1, AZ, 14, 9, STEP)
halls["Out"] = (25.4, AY - 1, AZ, 14, 9); wall("Out", "N", 5, (18, 21)); wall("Out", "S", 5, (18, 21))
L.put("Exit", "exit", (30, AY - 1, AZ), yaw=-90, persistent_id="&level_07_complete", next_level_path="res://levels/Hub.tscn")
L.sign("OutSign", "Выход", (31, AY + 2.6, AZ), 64); L.light("OutLight", (28, AY + 3, AZ), "#ffe8c0", 2.0, 12.0)
L.check_path()
L.save()
