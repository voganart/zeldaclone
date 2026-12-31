"""Уровень 8. Город-призрак: боёв нет. Площадь и четыре улицы кольцом вокруг неё, порядок окон открывает улицы, огонёк бежит по крышам.

Город 104×104 м, середина (0, -70). Юг -> запад -> север (крыши) -> восток -> площадь -> ворота на холм."""
import math
from blockout import Raw
from common710 import Blockout

L = Blockout("Level_08_GhostTown", sky=("#2a3048", "#7d88a0"), sun=("#cdd6f0", 0.75), fog=("#8a94ac", 0.005), ambient=("#9aa4c0", 0.65))
STREET, YARD, WOOD, WALL, STONE = "#8b8f9e", "#7d8a86", "#7a6a68", "#5f6472", "#6f7686"
RED, BLUE, GREEN, YELLOW, VIOLET = "#e0605a", "#5a8ee0", "#62c07a", "#e8c050", "#b070d8"
WALLS = ["#b8b0ac", "#a9aebc", "#b4b8aa", "#b6a9b8"]
S, W, N, E = 180, -90, 0, 90                  # куда смотрит дверь: -Z узла. S — на юг (+Z), W-сторона улицы смотрит на восток…
L.start(0, 0.1, 3, 180)
people = 0


def person(p, height=1.7, lying=False, yaw=0):
    """Вабо и человек над ним."""
    global people
    people += 1
    L.vabo(p)
    L.code(f"Person{people}", "level_08/silhouette.gd", p, yaw, group="People", height=height, lying=lying)


class House:
    """Дом-коробка. Локально дверь к -Z, x — вдоль фасада. flat — плоская крыша, по ней можно ходить."""
    def __init__(self, n, x, z, yaw, color, frame=None, w=9.0, d=8.0, h=4.2, y=0.0, flat=False, window=True):
        self.n, self.x, self.z, self.yaw, self.y, self.w, self.d, self.h = n, x, z, yaw, y, w, d, h
        t, door, g, wall = 0.4, 2.2, f"Houses/{n}", WALLS[len(L.groups) % 4]
        if "Houses" not in L.groups: L.groups.append("Houses")
        cut = lambda name, lx, lz, size, up=0.0, color=wall, **kw: L.cut(name, self.at(lx, h + up, lz), size, color, g, yaw=yaw, **kw)
        L.block("Floor", self.at(0, 0.06, 0), (w - 0.1, 0.5, d - 0.1), "#a08f80", yaw=yaw, group=g)
        cut("Back", 0, d / 2 - t / 2, (w, h, t))
        cut("SideA", -w / 2 + t / 2, 0, (t, h, d - 2 * t)); cut("SideB", w / 2 - t / 2, 0, (t, h, d - 2 * t))
        dx, f = 2.0, -d / 2 + t / 2             # дверь сдвинута, рядом место окну
        a, b = -w / 2, dx - door / 2; cut("FrontA", (a + b) / 2, f, (b - a, h, t))
        a, b = dx + door / 2, w / 2; cut("FrontB", (a + b) / 2, f, (b - a, h, t))
        cut("Lintel", dx, f, (door, h - 2.7, t))
        if flat: cut("Roof", 0, 0, (w + 0.8, 0.5, d + 0.8), 0.5, color)
        else: cut("Roof", 0, 0, (w + 1.2, 2.4, d + 1.0), 2.4, color, gable=True)
        self.top = y + h + (0.5 if flat else 2.4)
        L.code(f"{n}RoofCut", "res://common/utils/roof_cut.gd", self.at(0, 0, 0), yaw, refs={"roofs": [g]}, size=(w - 0.5, h - 0.3, d - 0.5))
        if frame: self.window(f"{n}Window", -1.8, 1.7, -d / 2 - 0.02, frame)

    def at(self, lx, ly, lz):
        c, s = math.cos(math.radians(self.yaw)), math.sin(math.radians(self.yaw))
        return round(self.x + lx * c + lz * s, 3), round(self.y + ly, 3), round(self.z - lx * s + lz * c, 3)

    def window(self, name, lx, ly, lz, frame, turn=0): L.code(name, "level_08/town_window.gd", self.at(lx, ly, lz), yaw=self.yaw + turn, color=frame)
    def bed(self, lx, lz=2.4, who=True, height=1.5):
        n = f"{self.n}Bed{len(L.nodes)}"
        L.block(n, self.at(lx, 0.5, lz), (1.3, 0.45, 2.2), "#8aa0b8", yaw=self.yaw, group="Props"); L.block(n + "Head", self.at(lx, 1.0, lz + 1.05), (1.3, 0.95, 0.15), WOOD, yaw=self.yaw, group="Props")
        if who: person(self.at(lx, 0.55, lz), height, True, self.yaw + 180)
    def table(self, lx, lz, who=(1.5,)):
        n = f"{self.n}Table{len(L.nodes)}"
        L.block(n, self.at(lx, 0.86, lz), (1.4, 0.8, 1.0), WOOD, yaw=self.yaw, group="Props")
        for i, s in enumerate((-1.1, 1.1)):
            L.block(f"{n}Stool{i + 1}", self.at(lx + s, 0.5, lz), (0.45, 0.45, 0.45), "#94807a", yaw=self.yaw, group="Props")
            if i < len(who): person(self.at(lx + s, 0.5, lz), who[i])


def gate(n, x, z, w, source, along_x=True, h=11.8):
    L.cut(n, (x, h, z), (w, h, 0.6) if along_x else (0.6, h, w), "#c9a860", "Doors"); L.mover(n + "Opens", source, f"Doors/{n}", (0, -h - 0.4, 0))
def lamp(n, x, z, y=0.0): L.block(n, (x, y + 3.2, z), (0.25, 3.2, 0.25), WOOD, group="Props"); L.block(n + "Head", (x, y + 3.7, z), (0.6, 0.5, 0.6), "#4c5164", group="Props")
def fence(n, x0, z0, x1, z1, h=1.3): L.wall(n, x0, z0, x1, z1, 0, h, "#8a7a70", 0.25, group="Fences")


# Пристань и земля города
L.floor("Pier", 0, 0, 0, 12, 12, YARD)
L.put("SavePier", "autosave", (0, 0, -3), yaw=180, checkpoint_id="&level_08_pier")
L.sign("LanternHint", "Зажги фонарь (F) рядом с Вабо", (0, 3, -4), 44)
L.block("Boat", (-4.2, 0.7, 3), (1.8, 0.7, 4), WOOD, yaw=15, group="Props"); person((-4.2, 0.7, 3), 1.6)
L.floor("Bridge", 0, 0, -12, 4, 12, WOOD); person((1.2, 0, -12), 1.3)
L.floor("Town", 0, 0, -70, 104, 104, YARD)
for n, x, z, w, d in (("South", 0, -34, 90, 9), ("West", -34, -70, 9, 81), ("North", 0, -106, 77, 9), ("East", 34, -70, 9, 81), ("Avenue", 0, -23.8, 6, 11.5), ("Square", 0, -70, 30, 38), ("ToHill", 34, -70, 36, 6)):
    L.block(f"Road{n}", (x, 0.04 + 0.004 * len(n), z), (w, 0.3, d), STREET, group="Floors")
# Стены: вокруг города и между улицами. Выше прыжка с крыши
H = 12
for n, a in (("CityS1", (-52, -18.5, -3, -18.5)), ("CityS2", (3, -18.5, 52, -18.5)), ("CityW", (-51.5, -18.5, -51.5, -121.5)), ("CityN", (-52, -121.5, 52, -121.5)), ("CityE1", (51.5, -18.5, 51.5, -66.6)), ("CityE2", (51.5, -73.4, 51.5, -121.5))):
    L.wall(n, *a, 0, 9 if n.startswith("CityE") else 5.4, WALL)
for n, a in (("SW1", (-51.5, -50, -39.2, -50)), ("SW2", (-28.8, -50, -3.2, -50)), ("SE1", (3.2, -50, 28.8, -50)), ("SE2", (39.2, -50, 51.5, -50)),
             ("NW1", (-51.5, -90, -39.2, -90)), ("NW2", (-28.8, -90, 28.8, -90)), ("NE2", (39.2, -90, 51.5, -90)),
             ("PlazaW", (-16, -50, -16, -90)), ("PlazaE1", (16, -50, 16, -66.6)), ("PlazaE2", (16, -73.4, 16, -90))):
    L.wall(n, *a, 0, H, WALL)

# 1. Южная улица: загадка в три окна, порядок на доске
baker = House("Baker", -14, -24.6, N, "#8a5a5a", RED); smith = House("Smith", 14, -24.6, N, "#54627a", BLUE); school = House("School", 15, -43.6, S, "#58805f", GREEN)
cook = House("Cook", -15, -43.6, S, "#8c6a4e"); fisher = House("Fisher", -30, -24.6, N, "#5f7488"); cooper = House("Cooper", 31, -24.6, N, "#7a6250")
L.code("Board", "level_08/town_windows.gd", (-6, 0.04, -30.2), refs={"windows": ["SmithWindow", "BakerWindow", "SchoolWindow"]})
L.sign("BoardSign", "В таком порядке гасли окна", (-6, 3.1, -30.2), 44)
baker.bed(-3); baker.table(-0.4, 0.6, (1.5,)); smith.table(-2.2, 1, (1.7, 1.2)); fisher.bed(-3, height=1.7); fisher.table(1, 1.6)
for i in range(4):
    L.block(f"Desk{i + 1}", school.at(-2.6 + (i % 2) * 2.4, 0.76, -0.6 + (i // 2) * 2), (1.2, 0.7, 0.7), WOOD, group="Props"); person(school.at(-2.6 + (i % 2) * 2.4, 0.1, 0.2 + (i // 2) * 2), 1.0)
cook.table(-2, 1.4, (1.6, 1.0)); cooper.bed(-3, height=1.7)
for i, x in enumerate((40, 41.4, 40.7)): L.block(f"Barrel{i + 1}", (x, 1.1 + (1.1 if i == 2 else 0), -27), (1.1, 1.1, 1.1), WOOD, form="cylinder", group="Props")
lamp("Lamp1", 7, -30.2); lamp("Lamp2", -24, -38.4); lamp("Lamp3", 24, -38.4)
gate("GateWest", -34, -50, 9.6, "Board"); gate("GateSquare", 0, -50, 5.6, "Clock"); gate("GateSouthEast", 34, -50, 9.6, "Clock")
L.sign("SquareSign", "Площадь", (0, 5, -48.6), 60)
L.vabo((0, 0, -17), (0, 0, -24), (-22, 0, -34), (-34, 0, -40), (22, 0, -34), (42, 0, -34))

# 2. Западная улица: четыре окна, одной дощечки нет. Одно окно во дворе, одно на крыше, одно внутри дома
tailor = House("Tailor", -44, -58, W, "#5a6a92", BLUE); potter = House("Potter", -24.4, -58, E, "#8c7a4e")
carpenter = House("Carpenter", -44, -80, W, "#7a5a48"); weaver = House("Weaver", -24.4, -79, E, "#6c6880", flat=True)
potter.window("PotterWindow", -1.6, 1.7, 4.02, YELLOW, 180)
carpenter.window("CarpenterWindow", -2.2, 1.7, 3.55, GREEN)
A = weaver.at(-1.6, weaver.top, 1.6)
L.cut("Attic", (A[0], A[1] + 4, A[2]), (3, 4, 3), WALLS[1], "Houses"); L.cut("AtticRoof", (A[0], A[1] + 5.4, A[2]), (3.8, 1.4, 3.8), "#6c6880", "Houses", yaw=90, gable=True)
L.code("WeaverWindow", "level_08/town_window.gd", (A[0] - 1.52, A[1] + 1.6, A[2]), yaw=E, color=RED)
for i, (z, h) in enumerate(((-86.2, 1.4), (-84.4, 2.8))): L.block(f"WeaverStep{i + 1}", (-27.5, h, z - 0.4), (1.8, h, 1.8), WOOD, group="Props")
L.code("Board2", "level_08/town_windows.gd", (-30.2, 0.04, -69), yaw=-90, refs={"windows": ["PotterWindow", "TailorWindow", "WeaverWindow", "CarpenterWindow"]}, hidden=2)
L.sign("Board2Sign", "Одной дощечки не хватает", (-30.2, 3.1, -69), 44)
tailor.bed(-3); tailor.table(0.4, 1.6, (1.6,)); potter.table(-1.6, 0.4, (1.3, 1.0)); carpenter.table(1, 0.6, (1.7,)); weaver.bed(-3); weaver.bed(-1.2, height=1.0)
L.put("FindHorse", "find", tailor.at(3.4, 0.9, 2.8), find_id="&find_toy_horse"); L.block("HorseShelf", tailor.at(3.4, 0.7, 2.8), (1.2, 0.65, 0.9), WOOD, group="Props")
person((-19, 0, -66), 1.0); person((-20, 0, -68.4), 1.0)
fence("YardW1", -29, -64.6, -29, -67.4); fence("YardW2", -29, -70.6, -29, -73)
L.put("SaveWest", "autosave", (-34, 0, -53), yaw=180, checkpoint_id="&level_08_west")
lamp("Lamp4", -38.6, -69)
gate("GateNorth", -34, -90, 9.6, "Board2")
L.vabo((-34, 0, -58), (-34, 0, -74), (-19, 0, -58), (-34, 0, -86))

# 3. Северная улица: завал, дальше только по крышам за огоньком
L.put("SaveRoofs", "autosave", (-34, 0, -94), yaw=180, checkpoint_id="&level_08_roofs")
L.wall("Collapse", -14, -90, -14, -121.5, 0, 6.2, "#6a6468", 2.4)
for i, (z, h, w) in enumerate(((-103, 3, 3), (-107, 2.2, 2.6), (-110, 3.4, 2.8))): L.block(f"Rubble{i + 1}", (-16.4, h, z), (w, h, w), "#77706e", yaw=i * 25 + 10, group="Props")
roof = [House("Miller", -24, -96.8, S, "#7f6a72", flat=True, h=4.4), House("Lamp", -22, -115.6, N, "#5e7a7a", flat=True, h=5.6), House("Widow", -5, -115.6, N, "#7c6f8c", flat=True, h=6.2),
        House("Clock", 6.5, -96.8, S, "#6e7f5a", flat=True, h=7.0), House("Singer", 21, -115.6, N, "#85695a", flat=True, h=6.2)]
L.block("MillStep1", (-29.9, 1.5, -98.4), (2, 1.5, 2), WOOD, group="Props"); L.block("MillStep2", (-29.9, 3.0, -96.4), (2, 3.0, 2), WOOD, group="Props")
L.block("BackStep1", (0.9, 2.2, -117.8), (2, 2.2, 2), WOOD, group="Props"); L.block("BackStep2", (0.9, 4.4, -115.8), (2, 4.4, 2), WOOD, group="Props")
for h, (lx, lz) in zip(roof, ((-3, 2.6), (3, 2.6), (-3, 2.8), (3.2, 2.6), (3, 2.6))): L.block(f"{h.n}Chimney", h.at(lx, h.h + 2.2, lz), (0.9, 1.9, 0.9), STONE, group="Props")
for h in roof: h.table(-2.2, 1, (1.6,)) if h.n in ("Miller", "Clock") else h.bed(-3, height=1.6)
L.block("Awning", (-23, 5.4, -106.2), (3.4, 0.3, 3.4), "#a05a50", group="Props"); L.block("AwningPost", (-23, 5.1, -106.2), (0.4, 5.1, 0.4), WOOD, group="Props")
L.block("Plank", (17, 7.0, -105.75), (1.6, 0.3, 11.1), WOOD, group="Props"); L.block("PlankPost", (17, 6.7, -106), (0.5, 6.7, 0.5), WOOD, group="Props")
up = lambda h, lx=0, lz=0: h.at(lx, h.h + 1.7, lz)
lampman = House("Lampman", 44, -97, E, "#8c7a4e")
L.code("LampmanWindow", "level_08/town_window.gd", (39.98, 1.7, -98.8), yaw=E, color="#ffd070", reach=0.0)
route = [(-30, 1.8, -103), up(roof[0], -1), up(roof[1], 1), up(roof[2], 0), up(roof[3], 0), (17, 8.4, -107), up(roof[4], 0), (32, 4, -112), (36, 2.4, -99)]
L.code("Wisp", "level_08/wisp.gd", route[0], refs={"window": "LampmanWindow"}, route=Raw("PackedVector3Array(%s)" % ", ".join("%g" % round(v, 3) for p in route for v in p)))
L.sign("WispSign", "Испытание: догони огонёк. Упал — он подождёт", (-30, 4.6, -103), 44, "#ffe07a")
L.put("RoofChest", "chest", up(roof[4], 2, -1.4)[:1] + (roof[4].top,) + up(roof[4], 2, -1.4)[2:], yaw=180, persistent_id="&level_08_roof_chest")
L.put("FindClock", "find", (roof[3].x - 3, roof[3].top + 0.4, roof[3].z + 2.4), find_id="&find_wall_clock")
person((roof[1].x + 3, roof[1].top, roof[1].z + 1.5), 1.6); person((roof[2].x - 2, roof[2].top, roof[2].z - 2), 1.0)
lampman.bed(-3, height=1.7); L.block("Ladder", (39.2, 3.6, -101.4), (0.4, 3.6, 1.0), WOOD, group="Props"); person((38, 0, -100.4), 1.7)
gate("GateEast", 34, -90, 9.6, "Wisp")
L.vabo((-34, 0, -106), (4, 0, -106), (22, 0, -106), (36, 0, -106))
lamp("Lamp5", -20, -102); lamp("Lamp6", 25, -102)

# 4. Восточная улица: дворы и качели. Дверь на площадь открыта
doctor = House("Doctor", 44, -82, E, "#6c6880"); family = House("Family", 44, -57.4, E, "#8a5a5a"); mason = House("Mason", 24.4, -81.4, W, "#707a86")
doctor.bed(-3.2); doctor.bed(-1.2); mason.table(-1.6, 1.4, (1.7, 1.5)); family.table(-1, 0.8, (1.6, 1.0)); family.bed(-3.2, height=1.0)
L.put("SaveEast", "autosave", (34, 0, -87), yaw=0, checkpoint_id="&level_08_east")
fence("YardE1", 28.6, -51.4, 28.6, -57); fence("YardE2", 28.6, -60, 28.6, -65.6); fence("YardE3", 17.4, -65.6, 28.6, -65.6)
for i, x in enumerate((20.4, 23.6)): L.block(f"SwingPost{i + 1}", (x, 2.6, -57), (0.2, 2.6, 0.2), WOOD, group="Props")
L.block("SwingBeam", (22, 2.8, -57), (3.6, 0.2, 0.2), WOOD, group="Props"); L.block("SwingSeat", (22, 0.6, -57), (1.2, 0.12, 0.5), "#94807a", group="Props")
for i, x in enumerate((21.5, 22.5)): L.block(f"SwingRope{i + 1}", (x, 2.65, -57), (0.06, 2.1, 0.06), "#c9b98a", group="Props")
person((22, 0.6, -57), 1.0); person((22, 0, -54.4), 1.6)
L.block("Sandbox", (24.4, 0.3, -62), (3, 0.3, 3), "#d8c890", group="Props"); person((24, 0.3, -62), 0.9)
L.put("FindPaper", "find", (18.6, 0.5, -52.4), find_id="&find_newspaper")
L.block("BenchEast", (39.0, 0.5, -70 + 6), (0.6, 0.45, 2.2), WOOD, group="Props"); person((39.0, 0.5, -64), 1.3)
lamp("Lamp7", 29.2, -74.2); lamp("Lamp8", 38.8, -74.2)
L.vabo((34, 0, -84), (34, 0, -78), (34, 0, -60), (30, 0, -70), (20, 0, -70))

# 5. Площадь: дощечек нет вовсе, порядок показывают сами окна
L.put("SaveSquare", "autosave", (13, 0, -70), yaw=-90, checkpoint_id="&level_08_square")
FRONTS = [("Bank", -8.5, -87.8, S, "#5a6a92", BLUE), ("Post", 8.5, -87.8, S, "#8a5a5a", RED), ("Inn", -13.8, -77, W, "#58805f", GREEN), ("Shop", -13.8, -62, W, "#8c7a4e", YELLOW), ("Hall", 8.5, -52.2, N, "#7a5a8c", VIOLET)]
for n, x, z, yaw, color, frame in FRONTS:
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    L.cut(f"{n}Front", (x, 5.2, z), (9, 5.2, 3.2), WALLS[1], "Houses", yaw=yaw); L.cut(f"{n}FrontRoof", (x, 7.4, z), (9.8, 2.2, 4), color, "Houses", yaw=yaw, gable=True)
    L.block(f"{n}Door", (x + 2.4 * c - 1.62 * s, 2.5, z - 2.4 * s - 1.62 * c), (1.5, 2.5, 0.1), WOOD, yaw=yaw, group="Props")
    L.code(f"{n}Window", "level_08/town_window.gd", (x - 1.6 * c - 1.62 * s, 1.7, z + 1.6 * s - 1.62 * c), yaw=yaw, color=frame)
L.code("Clock", "level_08/town_windows.gd", (0, 0.04, -73.5), refs={"windows": ["InnWindow", "PostWindow", "ShopWindow", "BankWindow", "HallWindow"]}, shows=True)
L.sign("ClockSign", "Дощечек нет. Смотри на окна", (0, 3.3, -73.5), 44)
L.block("Well", (0, 1.0, -66), (2.6, 1.0, 2.6), STONE, form="cylinder", group="Props")
L.block("Bench", (6, 0.5, -76), (0.6, 0.45, 2.2), WOOD, group="Props"); person((6, 0.5, -76), 1.3); person((2.4, 0, -64.6), 1.6); person((-4.6, 0, -58), 1.0); person((-3, 0, -59.4), 1.0)
for i, (x, z) in enumerate(((-9, -56), (9, -82), (-6, -82))): lamp(f"LampSq{i + 1}", x, z)
L.vabo((4, 0, -70), (-6, 0, -70), (0, 0, -82), (0, 0, -56))

# 6. Ворота, холм и последний дом
L.put("SaveStreet", "autosave", (44, 0, -70), yaw=90, checkpoint_id="&level_08_gate")
L.cut("TownGate", (51.5, 8.8, -70), (0.6, 8.8, 6.2), "#c9a860", "Doors"); L.mover("GateOpens", "Clock", "Doors/TownGate", (0, -9.2, 0))
L.path = [p for p in L.path if p[0] == "Town"]
L.floor("Hill1", 60, 1.2, -70, 10, 10, YARD); L.floor("Hill2", 73, 2.4, -73, 10, 10, YARD); person((74, 2.4, -76), 1.6); L.vabo((60, 1.2, -70), (72, 2.4, -72))
L.floor("HomeYard", 92, 3.6, -73, 22, 20, YARD)
home = House("Home", 93, -78, S, "#4f7f9a", w=10, d=9, y=3.6)
home.bed(-3.4, who=False); home.table(0.4, 1.6, ())
L.put("AltarHome", "altar", (84.5, 3.6, -66.5), checkpoint_id="&level_08_home")
L.sign("HomeScene", "[Сцена] Воспоминание: живая Вабита, последняя минута дома. Машет острову", (93, 6.4, -78), 40, "#a8d8ff")
L.sign("HandScene", "[Сцена] Тико светит на горсть Вабо, потом на Амулет", (88, 6.4, -67), 40, "#a8d8ff")
L.vabo((86, 3.6, -70), (99, 3.6, -68), (100, 3.6, -76))
L.floor("Out", 109, 3.6, -70, 12, 8, STREET)
L.put("Exit", "exit", (112.5, 3.6, -70), persistent_id="&level_08_complete", next_level_path="res://levels/Hub.tscn"); L.sign("OutSign", "Выход", (114.5, 7.2, -70), 64)
L.check_path()
print("людей", people, "Вабо", L.count)
L.save()
