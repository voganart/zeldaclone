"""Промежуточный уровень «Погоня и скачка». python tools/blockout/bonus_ride.py
Трасса — список участков (длина, поворот, спуск), предметы — по метрам от старта скачки (put_at)."""
import math, os, random
from blockout import ROOT, Raw, transform
from parts46 import Map

random.seed(7)
L = Map("Bonus_PigRide", sky=("#4f9fe0", "#ffe2b8"), sun=("#ffe9c4", 1.25), fog=("#ffdcb0", 0.0035), ambient=("#d8d4ff", 0.7), dark="#a8644a")
SAND, CLIFF, CLIFF2, CLIFF3, GRASS, MEADOW = "#e0ab6e", "#d98a5c", "#c9764f", "#e6a06e", "#a7b45a", "#86c05e"
PLANK, POST = "#c08a55", "#8a5a3a"
END = 104  # Длина погони

# ---------- Погоня: коридор вдоль -Z, камера смотрит справа ----------
def floor(name, a, b, group="Corridor"):
    L.block(name, (0, 0, -(a + b) / 2), (8, 6, b - a), SAND, group=group)
floor("FloorA", -26, 26); floor("FloorB", 29, 62); floor("FloorC", 65, END)
for i, p in enumerate(range(-24, 100, 6)):   # Левая стена высокая, с уступами
    h = 8 + (i * 5) % 4
    L.block(f"WallL{i}", (-6.2 + (i % 3) * 0.35, h, -p - 3), (4, h + 7, 6.4), [CLIFF, CLIFF2, CLIFF3][i % 3], yaw=(i * 37) % 9 - 4, group="ChaseWalls")
for i, p in enumerate(range(-24, 104, 8)):   # Правая ниже: сверху видно коридор
    h = 1.1 + (i % 3) * 0.2
    L.block(f"WallR{i}", (6.2, h, -p - 4), (4, h + 7, 8.2), [CLIFF2, CLIFF3, CLIFF][i % 3], group="ChaseWalls")
L.node('''[node name="Fence" type="StaticBody3D" parent="."]
collision_layer = 8
collision_mask = 0

[node name="Right" type="CollisionShape3D" parent="Fence"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 4.6, 8, -40)
shape = SubResource("BoxShape3D_fence")

[node name="Back" type="CollisionShape3D" parent="Fence"]
transform = Transform3D(0, 0, 1, 0, 1, 0, -1, 0, 0, 0, 8, 4)
shape = SubResource("BoxShape3D_fence")''')

def heap(name, p, x, w, h, d=1.6, color="#9d94b8"):
    L.block(name, (x, h, -p), (w, h, d), color, group="Rubble")
def low(name, p):   # Бревно от стены до стены: только прыжок
    heap(name, p, 0, 7.9, 0.85, 1.0, "#a8693f")
low("Log1", 10)
heap("PileL1", 19, -1.7, 4.4, 2.4); heap("PileL1b", 19.4, -2.4, 2.8, 3.2, 1.8, "#b3a9cc")
heap("PileR1", 38, 1.7, 4.4, 1.9); low("Log2", 46)
heap("PileM1", 54, 0, 3.4, 2.2)
heap("PileL2", 74, -1.7, 4.4, 2.4); low("Log3", 81)
heap("PileR2", 89, 1.7, 4.4, 1.9); low("Log4", 96)

# ---------- Трасса ----------
PARTS_ROAD = [  # конец, половина дороги, половина земли, толщина, цвет дороги и земли
    (200, 4.5, 6.6, 9, SAND, GRASS), (350, 3.0, 3.0, 0.5, PLANK, PLANK), (580, 8.5, 24, 9, "#d8bd7c", MEADOW), (830, 5.0, 8.5, 9, SAND, GRASS)]
BENDS = [(40, 0, 0), (50, 45, 2), (45, -60, 2), (65, 30, 0),
         (60, 20, 1), (50, -30, 0), (40, 0, -1),
         (60, -40, 0), (80, 60, 1), (90, -30, -1),
         (50, 40, -7), (60, -70, -12), (60, 60, -12), (50, -30, -6), (30, 0, 0)]
smooth = lambda t: t * t * (3 - 2 * t)
line = []   # (x, y, z, курс) через полметра
x, y, z, head, base = 0.0, 0.0, -float(END), 0.0, 0.0
for length, turn, rise in BENDS:
    n = length * 2
    for k in range(n):
        line.append((x, y, z, head))
        head = base + turn * smooth((k + 1) / n)
        y0 = y; y += rise * (smooth((k + 1) / n) - smooth(k / n))
        flat = math.sqrt(max(0.25 - (y - y0) ** 2, 0))
        a = math.radians(head)
        x += math.sin(a) * flat; z -= math.cos(a) * flat
    base += turn
line.append((x, y, z, head))
TOTAL = (len(line) - 1) / 2

def spot(s, side=0.0, up=0.0):
    i = min(max(int(round(s * 2)), 0), len(line) - 1)
    x, y, z, h = line[i]; a = math.radians(h); more = s - i / 2
    return (x + math.cos(a) * side + math.sin(a) * more, y + up, z + math.sin(a) * side - math.cos(a) * more), h

STEP = 10
pts = []
for i in range(0, len(line), STEP * 2):
    x, y, z, h = line[i]
    a, b = line[max(i - 1, 0)], line[min(i + 1, len(line) - 1)]
    d = [b[k] - a[k] for k in range(3)]; m = math.sqrt(sum(v * v for v in d)); d = [v / m * STEP / 3 for v in d]
    pts += [*(-v for v in d), *d, x, y, z + END]
with open(os.path.join(ROOT, "levels/components/Blockout/pig_ride/track_curve.tres"), "w", encoding="utf-8", newline="\n") as f:
    n = len(pts) // 9
    f.write('[gd_resource type="Curve3D" format=3]\n\n[resource]\nbake_interval = 0.5\n_data = {\n"points": PackedVector3Array(%s),\n"tilts": PackedFloat32Array(%s)\n}\npoint_count = %d\n'
            % (", ".join("%.5g" % v for v in pts), ", ".join(["0"] * n), n))
curve = L._res("res://levels/components/Blockout/pig_ride/track_curve.tres", "Curve3D")
nums = lambda k: Raw("PackedFloat32Array(%s)" % ", ".join("%g" % p[k] for p in PARTS_ROAD))
def tints(k):
    from blockout import _hex
    return Raw("PackedColorArray(%s)" % ", ".join("%.4g, %.4g, %.4g, 1" % _hex(p[k]) for p in PARTS_ROAD))
L.groups.append("Items")
L.scripted("Track", "Path3D", "pig_ride/track.gd", (0, 0, -END), links=["items"], curve=Raw(f'ExtResource("{curve}")'), items=Raw('NodePath("../Items")'),
           ends=nums(0), road_half=nums(1), ground_half=nums(2), depth=nums(3), road_colors=tints(4), ground_colors=tints(5))

def item(kind, s, side=0.0, size=(2, 2, 2), up=0.0, **more):
    p, h = spot(s, side, up)
    L.scripted(L.id(kind.capitalize()), "Node3D", "pig_ride/ride_item.gd", p, 180 - h, group="Items", form=kind, size=size, **more)

ROCK, SPIKE, FOE = (2.4, 2.2, 2.0), (2.6, 2.0, 1.2), (2.0, 2.2, 2.0)
log = lambda s, w, side=0: item("log", s, side, (w, 0.95, 0.95))
ditch = lambda s, long: item("ditch", s, 0, (60, 1, long))
rock = lambda s, *sides: [item("rock", s, v, ROCK) for v in sides]
spikes = lambda s, side, w=2.6: item("spikes", s, side, (w, 2.0, 1.2))
foe = lambda s, side, sway=0.0, look=0: item("monster", s, side, FOE, sway=float(sway), look=look)
carrot = lambda s, side: item("carrot", s, side)
# (метр, где безопасно, что стоит, прыжок ли)
BEATS = [
    # Каньон: учимся
    (45, 0, lambda s: log(s, 9), 1), (70, 2.6, lambda s: rock(s, -2.6, -0.2), 0), (92, -2.6, lambda s: rock(s, 2.6, 0.2), 0),
    (115, 0, lambda s: ditch(s, 3.2), 1), (138, -2.6, lambda s: spikes(s, 1.6, 5), 0), (152, -2.6, lambda s: carrot(s, -2.6), 0),
    (172, 0, lambda s: log(s, 9), 1), (190, 0, lambda s: rock(s, -3.2, 3.2), 0),
    # Мост: узко, дыры в настиле
    (212, 1.5, lambda s: spikes(s, -1.4), 0), (232, 0, lambda s: ditch(s, 3.6), 1), (252, 1.6, lambda s: foe(s, -1.4, 0, 1), 0),
    (272, 0, lambda s: ditch(s, 4.2), 1), (290, -1.5, lambda s: spikes(s, 1.4), 0), (306, 0, lambda s: carrot(s, 0), 0), (328, 0, lambda s: ditch(s, 4.6), 1),
    # Поле со стадом: широко, монстры ходят
    (374, 3, lambda s: foe(s, -3, 1.8, 0), 0), (397, -2.5, lambda s: rock(s, 1.4, 4.2), 0), (420, 3, lambda s: log(s, 16.5), 1),
    (442, 0, lambda s: ditch(s, 4.6), 1), (464, -4, lambda s: foe(s, 2.5, 2.4, 2), 0), (482, -3, lambda s: carrot(s, -3), 0),
    (506, 3.5, lambda s: spikes(s, -3.2, 7), 0), (530, 3, lambda s: log(s, 16.5), 1), (554, 0, lambda s: (foe(s, -4.5, 1.6, 3), foe(s + 3, 4.8, 1.6, 0)), 0),
    # Спуск: быстро
    (600, 0, lambda s: log(s, 10), 1), (623, 3, lambda s: rock(s, -2.8, -0.2), 0), (646, 0, lambda s: ditch(s, 5), 1), (669, -3, lambda s: spikes(s, 1.9, 5.4), 0),
    (691, -3, lambda s: foe(s, 1.8, 1.2, 1), 0), (704, -3, lambda s: carrot(s, -3), 0), (728, 0, lambda s: log(s, 10), 1), (750, 0, lambda s: log(s, 10), 1),
    (772, 0, lambda s: ditch(s, 5.4), 1), (794, -3, lambda s: rock(s, 2.8, 0.2), 0)]
was, lane = 14, 0.0
for i, (s, to, make, jump) in enumerate(BEATS):   # Вабо ведут взгляд по безопасной линии
    make(s)
    stop = s - (9 if jump else -3)
    if i % 3 != 2 and stop - was > 5:
        k = was + 3
        while k <= stop:
            item("vabo", k, lane + (to - lane) * smooth(min((k - was) / max(stop - was - 3, 1), 1)), up=0.5)
            k += 6
    if jump:
        for ds in (-3.4, 0, 3.4): item("vabo", s + ds, to, up=0.6 + 1.7 * (1 - (ds / 4.6) ** 2))
    was, lane = s + 5, to
for i in range(5): item("vabo", 806 + i * 3.5, 0, up=0.5)
for i in range(26):   # Стадо бежит следом за хозяйкой, по обе стороны от безопасной линии
    item("pig", 362 + i * 7.4, (-1) ** i * (4.2 + (i * 7) % 4), look=(i * 5) % 6)

# ---------- Декорации у трассы ----------
def side_block(name, s, side, w, h, d, color, form="box", deep=5, turn=0, group="Scenery"):
    p, head = spot(s, side, h)
    L.block(name, p, (w, h + deep, d), color, yaw=-head + turn, form=form, group=group)
for i, s in enumerate(range(4, 200, 8)):
    for n, sign in (("L", -1), ("R", 1)):
        if sign < 0 and s < 12: continue   # Нора свинки
        h = 5 + (i * 7 + (sign > 0) * 3) % 5
        if sign > 0 and s < 26: h = 1.2 + i * 0.3   # Посадку снимает камера справа
        side_block(f"Canyon{n}{i}", s, sign * (8.0 + (i * 3) % 3 * 0.4), 4.5, h, 9.2, [CLIFF, CLIFF2, CLIFF3][(i + (sign > 0)) % 3], deep=9, turn=(i * 41) % 13 - 6)
for i, s in enumerate(range(203, 350, 7)):
    for n, side in (("L", -3.15), ("R", 3.15)): side_block(f"Post{n}{i}", s, side, 0.3, 1.1, 0.3, POST, deep=0.6, group="Bridge")
for i, s in enumerate(range(215, 345, 32)): side_block(f"Pillar{i}", s, 0, 2.2, -0.55, 2.2, CLIFF2, deep=30, group="Bridge", form="cylinder")
for i, (s, side) in enumerate([(210, -19), (228, 21), (250, -26), (268, 18), (292, -18), (312, 24), (330, -22)]):
    side_block(f"Spire{i}", s, side, 6 + i % 3 * 2, -2 + i * 3 % 8, 6 + i % 3 * 2, [CLIFF, CLIFF3][i % 2], form="cylinder", deep=32, group="Bridge")
for i in range(26):   # Поле: кусты, стога, деревья по краям
    s, sign = 354 + i * 8.6, 1 if i % 2 else -1
    side = sign * (12 + (i * 5) % 9)
    if i % 4 == 0:
        side_block(f"Trunk{i}", s, side, 0.9, 3, 0.9, POST, form="cylinder", deep=0.5)
        p, _ = spot(s, side, 6.2); L.block(f"Crown{i}", p, (4.4, 3.4, 4.4), "#5fa35a", form="cylinder", group="Scenery")
    elif i % 4 == 2: side_block(f"Hay{i}", s, side, 2.4, 1.6, 2.4, "#a4dc6c", deep=0.4, turn=i * 20)
    else: side_block(f"Bush{i}", s, side, 2.8, 1.2, 2.8, "#5fa35a", form="cylinder", deep=0.4)
for i, s in enumerate(range(586, 812, 9)):
    for n, sign in (("L", -1), ("R", 1)):
        h = 2.5 + (i * 5 + (sign > 0) * 2) % 5
        side_block(f"Slope{n}{i}", s, sign * (9.6 + (i * 7) % 3 * 0.8), 5, h, 7 + i % 2 * 2, [CLIFF3, CLIFF, "#7fae62"][(i + (sign > 0) * 2) % 3], deep=10, turn=(i * 29) % 21 - 10)

# ---------- Финиш ----------
(cx, cy, cz), h = spot(TOTAL + 13.8, 0, 0.02)
L.block("Glade", (cx, cy, cz), (30, 8, 30), MEADOW, form="cylinder", walk=True, group="Finish")
for i in range(11):
    a = math.radians(-h - 120 + i * 24)
    L.block(f"Bush{i}", (cx - 13.4 * math.sin(a), cy + 1.2 + i % 3 * 0.5, cz - 13.4 * math.cos(a)), (3, 1.4 + i % 3 * 0.5, 3), "#5fa35a", form="cylinder", group="Finish")
(ex, ey, ez), _ = spot(TOTAL + 22, 0, 0.02)
for n, side in (("L", -2.4), ("R", 2.4)):
    p, _ = spot(TOTAL + 22, side, 4.0); L.block("Gate" + n, p, (0.9, 4, 0.9), CLIFF3, yaw=-h, group="Finish")
p, _ = spot(TOTAL + 22, 0, 4.9); L.block("GateTop", p, (6.4, 0.9, 1.1), CLIFF, yaw=-h, group="Finish")
L.note("Домой, в Осколок", (ex, ey + 5.8, ez), "Finish")
L.put("Exit", "exit", (ex, ey, ez), yaw=-h, group="Finish", persistent_id="&pig_ride_complete", message_key="&ride_exit", delay_before_menu=1.5, next_level_path="res://levels/Hub.tscn")

# ---------- Герой, свинка, правила ----------
L.start(0, 0.1, -0.5, yaw=180)
(px, py, pz), _ = spot(6, -9.5)
L.node(f'''[node name="Hole" type="Marker3D" parent="."]
transform = {transform((px, py, pz), 90)}

[node name="BigPig" type="Node3D" parent="."]
visible = false

[node name="Body" parent="BigPig" instance=ExtResource("{L._res('res://entities/npc/guinea_pig/guinea_pig.tscn')}")]
transform = {transform((0, 0, 0), 0, 2.0)}
coat = 2
habits = false''')
L.scripted("Ride", "Node3D", "pig_ride/ride.gd", (0, 0, 0), links=["track", "items", "pig", "hole"], track=Raw('NodePath("../Track")'),
           items=Raw('NodePath("../Items")'), pig=Raw('NodePath("../BigPig")'), hole=Raw('NodePath("../Hole")'))
L.scripted("Chase", "Node3D", "pig_ride/chase.gd", (0, 0, 0), links=["ride", "rubble"], ride=Raw('NodePath("../Ride")'), rubble=Raw('NodePath("../Rubble")'), length=float(END))
L.finish()

# Невидимый забор — свой ресурс формы: вставляем рядом с небом и обновляем отметку сборки
import hashlib
path = os.path.join(ROOT, "levels", L.name + ".tscn")
text = open(path, encoding="utf-8").read().replace('[sub_resource type="Sky" id="sky"]', '[sub_resource type="BoxShape3D" id="BoxShape3D_fence"]\nsize = Vector3(1, 16, 136)\n\n[sub_resource type="Sky" id="sky"]', 1)
open(path, "wb").write(text.encode("utf-8"))
open(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".built", L.name), "w").write(hashlib.md5(text.encode("utf-8")).hexdigest())
print("трасса", TOTAL, "м, финиш", [round(v, 1) for v in (cx, cy, cz)], "Вабо", L.count.get("Vabo"))
