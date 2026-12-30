"""Монстры Затонувших садов: Бубулаец, Бубулёк, Гоголаец в горшках, Шмякалаец, Вьюколаец.
Собрать всё заново (сотрёт ручные правки в .blend):
  blender -b --factory-startup -P tools/blender/gen_garden_monsters.py
Только выгрузить модели из .blend после ручных правок:
  blender -b --factory-startup -P tools/blender/gen_garden_monsters.py -- --export
-> tools/blender/garden_monsters.blend + assets/models/characters/garden_monsters/*.glb
Имена в .blend: "Монстр.часть", экшены "Монстр.анимация". Белую обводку строит выгрузка."""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gogo_common import CHAR_DIR, FPS, Builder, ellipsoid, finish_action, new_action, reset_scene, rigid, smooth, sparse_fit, write_curve

HERE = os.path.dirname(os.path.abspath(__file__))
BLEND = os.path.join(HERE, "garden_monsters.blend")
OUT = os.path.join(CHAR_DIR, "garden_monsters")
RES = "res://assets/models/characters/garden_monsters/"
PALETTE = os.path.join(OUT, "garden_palette.png")
LOOPS = ("idle", "move", "stun")
MAX_KEYS = 6                       # 2 крайних + до 4 в середине
MONSTERS = ["Bubulaec", "Bubulek", "ArmoredGogolaec", "Shmyakalaec", "Vyukolaec"]

COLORS = {
    "jelly": "E0608F", "puddle": "B93660", "drip": "C23C68", "white": "E2DED4", "pupil": "2C2632", "mouth": "6A2034",
    "tongue": "F28C9C", "pot_blue": "5A80B4", "pot_blue_d": "466A9C", "boot": "E6B23C", "sole": "54392E",
    "teal": "3C9C8C", "teal_d": "2C7C72", "edge": "1F6468", "soil": "63402E", "petal": "DE6A98", "yolk": "F9D24E",
    "leaf": "5C9A42", "stem": "417C36", "slate": "8C7258", "slate_l": "A48C70", "nose": "E54A42", "bucket": "D8702C",
    "bucket_d": "CB6322", "mud": "4C7F5E", "mud_l": "63986F", "strap": "9A6540", "brow": "503429", "pumpkin": "F28D30",
    "pumpkin_d": "DB741F", "cheek": "DE8A50", "horn": "DDB032", "horn_d": "8E4A24", "marble": "BDB8AE", "marble_d": "A19C92", "sand": "C68C68",
    "tooth": "EFE4C4", "maw": "35131F", "sclera": "E9C648", "fly": "6E9A34", "fly_in": "C23350", "carve": "54200F",
    # g_ — светится само, материал garden_glow
    "g_yellow": "FFCE2E", "g_red": "FF3B1C", "g_orange": "F07A12", "g_hot": "FFF08A",
}
FACE_COLORS = ("white", "pupil", "sclera", "tooth", "maw", "mouth", "tongue")  # на них градиент почти не виден
NAMES = list(COLORS)
COLS, ROWS, CELL = 8, 8, 32


def cell_uv(name):
    i = NAMES.index(name)
    return ((i % COLS + 0.5) / COLS, 1 - (i // COLS + 0.5) / ROWS)


def write_palette():
    os.makedirs(OUT, exist_ok=True)
    w, h = COLS * CELL, ROWS * CELL
    px = [1.0] * (w * h * 4)
    for i, n in enumerate(NAMES):
        c = [int(COLORS[n][k:k + 2], 16) / 255 for k in (0, 2, 4)]
        for y in range(CELL):
            for x in range(CELL):
                o = ((h - 1 - (i // COLS * CELL + y)) * w + i % COLS * CELL + x) * 4
                px[o:o + 3] = c
    im = bpy.data.images.new("garden_palette", w, h)
    im.pixels = px
    im.filepath_raw, im.file_format = PALETTE, "PNG"
    im.save()
    bpy.data.images.remove(im)


def material(name, alpha=1.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.9
    b.inputs["Alpha"].default_value = alpha
    if name == "monstr":
        path = os.path.join(CHAR_DIR, "..", "..", "_master", "MasterTexture_v2.png")
    else:
        path = PALETTE
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(os.path.normpath(path), check_existing=True)
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], b.inputs["Base Color"])
    nt.nodes.active = tex
    m.diffuse_color = (1, 1, 1, alpha)
    return m


# ------------------------------------------------------------------ формы
def fine(pts, k=2):
    """Плавная кривая через те же точки: k отрезков вместо одного (Катмулл — Ром)."""
    P = [tuple(p) for p in pts]
    out = []
    for i in range(len(P) - 1):
        a, b, c, d = P[max(i - 1, 0)], P[i], P[i + 1], P[min(i + 2, len(P) - 1)]
        for q in range(k):
            t = q / k
            out.append(tuple(0.5 * (2 * y + (z - x) * t + (2 * x - 5 * y + 4 * z - w) * t * t + (3 * y - x - 3 * z + w) * t ** 3) for x, y, z, w in zip(a, b, c, d)))
    return out + [P[-1]]


def line(pts, x):
    """Высота ломаной [(x, z)] в точке x."""
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        if x <= x1:
            return z0 + (z1 - z0) * max(0, x - x0) / (x1 - x0)
    return pts[-1][1]


def on_round(R, sy=1.0, k=1.0):
    """Точка на лицевой стороне тела вращения R(угол, z): x, z спереди и отступ наружу."""
    def f(x, z, out):
        a = 0
        for _ in range(8):
            rr = R(a, z) + out
            a = math.asin(max(-0.98, min(0.98, x / rr)))
        return Vector((x, -math.cos(a) * rr * sy, z)) * k
    return f


class Shape(Builder):
    """Всё гладкое. Жёсткие рёбра — только названные явно: hard — номера колец, lines — продольные линии."""

    def __init__(self):
        super().__init__()
        self.sharp = set()

    def loft(self, rings, color, wfn, cap0=True, cap1=True, mat=0, hard=(0, -1), lines=()):
        base, n = len(self.verts), len(rings[0])
        super().loft(rings, color, wfn, cap0, cap1, mat)
        for h in hard:
            o = base + (h % len(rings)) * n
            self.sharp |= {frozenset((o + i, o + (i + 1) % n)) for i in range(n)}
        for i in lines:
            self.sharp |= {frozenset((base + q * n + i, base + (q + 1) * n + i)) for q in range(len(rings) - 1)}

    def revolve(self, prof, n, color, wfn, M=Matrix(), closed=False, sy=1.0, phase=0.0, hard=()):
        """prof: [(радиус, высота)]; радиус 0 — полюс. closed — профиль замкнут (стенка с толщиной)."""
        rows, verts, base = [], [], len(self.verts)
        for r, z in prof:
            if r < 1e-6:
                verts.append(M @ Vector((0, 0, z)))
                rows.append([len(verts) - 1] * n)
            else:
                rows.append(list(range(len(verts), len(verts) + n)))
                for i in range(n):
                    a = 2 * math.pi * (i + phase) / n
                    verts.append(M @ Vector((math.sin(a) * r, -math.cos(a) * r * sy, z)))
        faces, cols = [], []
        pairs = list(zip(rows, rows[1:])) + ([(rows[-1], rows[0])] if closed else [])
        for k, (a, b) in enumerate(pairs):
            for i in range(n):
                j = (i + 1) % n
                f = []
                for x in (a[i], a[j], b[j], b[i]):
                    if x not in f:
                        f.append(x)
                if len(f) > 2:
                    faces.append(tuple(f))
                    cols.append(color if isinstance(color, str) else color[k])
        self.add(verts, faces, cols, wfn)
        for h in hard:
            self.sharp |= {frozenset((base + rows[h][i], base + rows[h][(i + 1) % n])) for i in range(n)}

    def ball(self, c, r, color, wfn, seg=8, rings=5, rot=(0, 0, 0)):
        r = (r, r, r) if isinstance(r, (int, float)) else r
        vs, fs = ellipsoid(c, r, round(seg * 1.5), round(rings * 1.5), rot)
        self.add(vs, fs, color, wfn)

    def tube(self, pts, radii, color, wfn, n=6, flat=None, k=2):
        """Труба по точкам. flat=(ширина, толщина, [нормали]) — плоский ремень."""
        n += 3
        if k > 1 and not flat:
            full = fine([(*p, q) for p, q in zip(pts, radii)], k)
            pts, radii = [q[:3] for q in full], [q[3] for q in full]
        pts = [Vector(p) for p in pts]
        rings, side = [], None
        for k, p in enumerate(pts):
            t = (pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]).normalized()
            if flat:
                nor = flat[2][k]
                s = t.cross(nor).normalized() * flat[0]
                u = nor * flat[1]
                rings.append([p + s, p + s + u, p - s + u, p - s])
                continue
            if side is None:
                side = t.orthogonal().normalized()
            side = (side - t * side.dot(t)).normalized()
            up = t.cross(side)
            rings.append([p + (side * math.cos(a) + up * math.sin(a)) * radii[k] for a in (2 * math.pi * i / n for i in range(n))])
        self.loft(rings, color, wfn, lines=range(4) if flat else ())

    def patch(self, on, top, bot, out, color, wt, rows=4, cols=12, depth=0.05):
        """Накладка по поверхности on между линиями top и bot. wt(t): t = 0 у верхней линии, 1 у нижней."""
        x0, x1 = top[0][0], top[-1][0]
        xs = sorted({round(x0 + (x1 - x0) * c / cols, 5) for c in range(cols + 1)} | {round(q[0], 5) for q in top + bot if x0 <= q[0] <= x1})
        n, vs, ts = len(xs), [], []
        for o in (out, out - depth):
            for q in range(rows + 1):
                for x in xs:
                    a, b = line(top, x), line(bot, x)
                    vs.append(on(x, a + (min(b, a - 0.006) - a) * q / rows, o))
                    ts.append(q / rows)
        m = (rows + 1) * n
        fs = []
        for q in range(rows):
            for i in range(n - 1):
                a = q * n + i
                fs += [(a, a + 1, a + n + 1, a + n), (m + a + n, m + a + n + 1, m + a + 1, m + a)]
        rim = [i for i in range(n)] + [q * n + n - 1 for q in range(1, rows + 1)] + [rows * n + i for i in range(n - 2, -1, -1)] + [q * n for q in range(rows - 1, 0, -1)]
        base = len(self.verts)
        for a, b in zip(rim, rim[1:] + rim[:1]):
            fs.append((b, a, m + a, m + b))
            self.sharp.add(frozenset((base + a, base + b)))
        self.add(vs, fs, color, lambda v, i: wt(ts[i]))

    def tooth(self, c, w, h, bone, color="tooth", lean=0.0):
        """Зуб: h > 0 растёт вверх, h < 0 — вниз. bone — кость или функция веса."""
        M = Matrix.Translation(Vector(c)) @ Matrix.Rotation(math.radians(lean), 4, "Y") @ Matrix.Rotation(0 if h > 0 else math.pi, 4, "X")
        h = abs(h)
        self.revolve([(0, -h * 0.12), (w, -h * 0.12), (w * 0.86, h * 0.3), (w * 0.5, h * 0.72), (0, h)], 10, color, rigid(bone) if isinstance(bone, str) else bone, M, sy=0.7, hard=(1,))

    def maw(self, on, top, bot, upper, jaw, ups, downs, out=0.03, k=1.0):
        """Пасть: тёмная прорезь тянется от кости upper до кости jaw. ups, downs: [(x, ширина, длина)] — зубы."""
        self.patch(on, top, bot, out, "maw", lambda t: {upper: 1 - t, jaw: t}, rows=5)
        for x, w, h in ups:
            self.tooth(on(x, line(top, x), out + 0.012), w * k, -h * k, upper)
        for x, w, h in downs:
            self.tooth(on(x, line(bot, x), out + 0.024), w * k, h * k, jaw)

    def eye(self, c, r, bone, look=(0, 0), pupil=0.5, seg=10, color="white"):
        """Белок и зрачок на одной кости: вращение кости двигает взгляд."""
        c = Vector(c)
        self.ball(c, r, color, rigid(bone), seg, 6)
        R = Euler((math.radians(look[1]), 0, math.radians(look[0]))).to_matrix()
        self.ball(c + R @ Vector((0, -r * 0.84, 0)), (r * pupil, r * 0.26, r * pupil), "pupil", rigid(bone), 8, 4, (look[1], 0, look[0]))

    def lid(self, c, r, bone, color, pitch, roll=0):
        """Веко: верхняя половина чуть большего шара, повёрнутая на pitch вниз."""
        M = Matrix.Translation(Vector(c)) @ Matrix.Rotation(math.radians(roll), 4, "Y") @ Matrix.Rotation(math.radians(pitch), 4, "X")
        self.revolve([(0, 0)] + [(r * math.cos(a), r * math.sin(a)) for a in (math.pi / 2 * q / 6 for q in range(6))] + [(0, r)], 16, color, rigid(bone), M, hard=(1,))

    def brow(self, c, half, h, tilt, bone, color="brow"):
        M = Matrix.Translation(Vector(c)) @ Matrix.Rotation(math.radians(tilt), 4, "Y")
        prof = [(-0.6, -1), (0.6, -1), (1, 0), (0.6, 1), (-0.6, 1), (-1, 0)]
        self.loft([[M @ Vector((x, a * h, b * h * k)) for a, b in prof] for x, k in ((-half, 0.6), (-half * 0.8, 0.85), (0, 1), (half * 0.8, 0.85), (half, 0.6))], color, rigid(bone))

    def make(self, name, bones=(), mat="garden", origin=None):
        """origin — точка опоры объекта."""
        o = Vector(origin or (0, 0, 0))
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v - o) for v in self.verts], [], self.faces)
        uv = me.uv_layers.new(name="UVMap")
        for p in me.polygons:
            for li in p.loop_indices:
                uv.data[li].uv = cell_uv(self.cols[p.index])
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bm.to_mesh(me)
        bm.free()
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        for e in me.edges:
            e.use_edge_sharp = frozenset(e.vertices) in self.sharp
        me.update()
        me.materials.append(material(mat, 0.6 if mat == "garden_jelly" else 1.0))
        lit = [int(c.startswith("g_")) for c in self.cols]
        if any(lit):
            me.materials.append(material("garden_glow"))
            u = {cell_uv(n) for n in NAMES if n.startswith("g_")}
            for p in me.polygons:
                q = me.uv_layers[0].data[p.loop_start].uv
                p.material_index = int(any(abs(q.x - a) + abs(q.y - b) < 0.01 for a, b in u))
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        ob.location = o
        for b in bones:
            ob.vertex_groups.new(name=b)
        if bones:
            for i, w in enumerate(self.weights):
                tot = sum(w.values())
                for b, x in w.items():
                    if x > 0.001:
                        ob.vertex_groups[b].add([i], x / tot, "REPLACE")
        return ob


def shade_cut(me):
    """После выреза: гладко, края сколов и трещин острые. Свои острые рёбра вырез сохраняет."""
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    u, uv, near = cell_uv("edge"), me.uv_layers[0].data, {}
    for p in me.polygons:
        q = uv[p.loop_start].uv
        for k in p.edge_keys:
            near.setdefault(k, []).append((abs(q[0] - u[0]) + abs(q[1] - u[1]) < 0.01, p.normal.copy()))
    for e in me.edges:
        f = near[e.key]
        if len(f) == 2 and (f[0][0] != f[1][0] or f[0][0] and f[0][1].angle(f[1][1], 0) > 0.35):
            e.use_edge_sharp = True
    me.update()


def armature(who, bones):
    """bones: [(имя, голова, родитель)]. Все кости вертикальные: оси кости = оси мира."""
    ad = bpy.data.armatures.new(who + ".root")
    arm = bpy.data.objects.new(who + ".root", ad)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, head, parent in bones:
        eb = ad.edit_bones.new(name)
        eb.head = Vector(head)
        eb.tail = Vector(head) + Vector((0, 0, 0.18))
        eb.roll = 0
        if parent:
            eb.parent = ad.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"
    arm.animation_data_create()
    return arm


def skin(arm, *obs):
    for ob in obs:
        ob.parent = arm
        ob.modifiers.new("Armature", "ARMATURE").object = arm


# ------------------------------------------------------------------ анимации
# up/fwd/side — сдвиг, pitch(+ нос вниз, рука назад)/yaw/roll(+ низ к +X) — градусы,
# s — сжатие с сохранением объёма, u — общий масштаб, sx/sy/sz — по осям.
LOC = {"side": 0, "up": 1, "fwd": 2}
ROT = {"pitch": 0, "yaw": 1, "roll": 2}
SCL = {"sx": 0, "sz": 1, "sy": 2}


def make_actions(who, arm, anims, scale=1.0, rest=None):
    """rest: каналы, которые добавляются в каждое действие, где их нет."""
    for name, (length, bones) in anims.items():
        loop = name in LOOPS
        act = new_action(arm, "%s.%s" % (who, name))
        bones = {b: dict(c) for b, c in bones.items()}
        for b, chans in (rest or {}).items():
            for ch, v in chans.items():
                bones.setdefault(b, {}).setdefault(ch, [(0, v), (length, v)])
        for b, chans in bones.items():
            base = 'pose.bones["%s"].' % b
            for ch, keys in chans.items():
                assert len(keys) <= MAX_KEYS and keys[0][0] == 0 and keys[-1][0] == length, (who, name, b, ch)
                assert not loop or keys[0][1] == keys[-1][1], (who, name, b, ch)
                if ch in LOC:
                    write_curve(act, base + "location", LOC[ch], b, [(k[0], k[1] * scale, *k[2:]) for k in keys], loop)
                elif ch in ROT:
                    write_curve(act, base + "rotation_euler", ROT[ch], b, [(f, math.radians(v)) for f, v in keys], loop)
                elif ch == "s":
                    write_curve(act, base + "scale", 1, b, keys, loop)
                    for i in (0, 2):
                        write_curve(act, base + "scale", i, b, [(f, 1 / math.sqrt(v)) for f, v in keys], loop)
                elif ch == "u":
                    for i in range(3):
                        write_curve(act, base + "scale", i, b, keys, loop)
                else:
                    write_curve(act, base + "scale", SCL[ch], b, keys, loop)
        finish_action(act, length, loop)
    act = bpy.data.actions[who + ".idle"]
    arm.animation_data.action = act
    arm.animation_data.action_slot = act.slots[0]


def dizzy(length, bones, a=24):
    """Зрачки ходят по кругу, в разные стороны."""
    L = length
    out = {}
    for b, d in bones:
        out[b] = {"yaw": [(0, 0), (L // 4, a * d), (L * 3 // 4, -a * d), (L, 0)], "pitch": [(0, -a), (L // 2, a), (L, -a)]}
    return out


# ================================================================== Бубулаец и Бубулёк
DROP = [(0.50, 0.03), (0.61, 0.20), (0.64, 0.42), (0.58, 0.70), (0.46, 0.94), (0.31, 1.18), (0.15, 1.42), (0, 1.62)]
DROP = fine(DROP)


def drop_r(z):
    for (r0, z0), (r1, z1) in zip(DROP, DROP[1:]):
        if z <= z1:
            return r0 + (r1 - r0) * max(0, z - z0) / (z1 - z0)
    return 0


def blob(who, S, items):
    bones = [("root", (0, 0, 0), None), ("puddle", (0, 0, 0), "root"), ("body", (0, 0, 0.03), "root"),
             ("half_l", (0.25, 0, 0.1), "body"), ("half_r", (-0.25, 0, 0.1), "body"),
             ("mid", (0, 0, 0.62), "body"), ("tip", (0, 0, 1.12), "mid"),
             ("eye_l", (0.19, -0.39, 1.03), "mid"), ("eye_r", (-0.19, -0.39, 1.03), "mid"), ("mouth", (0, -0.47, 0.86), "mid"),
             ("jaw", (0, -0.55, 0.68), "mid"), ("lid_l", (0.19, -0.39, 1.03), "mid"), ("lid_r", (-0.19, -0.39, 1.03), "mid")]
    if items:
        bones += [("teapot", (-0.24, -0.10, 0.10), "root"), ("boot", (0.27, -0.12, 0.10), "root")]
    arm = armature(who, [(n, Vector(h) * S, p) for n, h, p in bones])
    names = [b[0] for b in bones]

    def w(v, i):
        z, x = v.z / S, v.x / S
        t = smooth((z - 0.95) / 0.45)
        m = smooth((z - 0.35) / 0.45) * (1 - t)
        low = 1 - t - m
        k = smooth(x / 0.7 + 0.5)
        return {"tip": t, "mid": m, "half_l": low * k, "half_r": low * (1 - k)}
    sc = Matrix.Scale(S, 4)
    J = Shape()
    J.revolve([(0, 0.03)] + DROP, 24, "jelly", w, sc, hard=(1,))
    jelly = J.make(who + ".Jelly", names, "garden_jelly")
    # задняя стенка капли: непрозрачная, видна только изнутри. Без неё сквозь розовое просвечивает трава и желе сереет
    back = J.make(who + ".JellyBack", names)
    back.data.flip_normals()

    B = Shape()
    # лужа: плоская клякса
    n = 30
    rings = []
    for k, z in ((1.0, 0.0), (1.0, 0.045), (0.90, 0.08), (0.55, 0.095)):
        rings.append([Vector((math.sin(a) * r, -math.cos(a) * r * 0.86, z)) * S for a, r in
                      ((2 * math.pi * i / n, k * 0.94 * (1 + 0.10 * math.cos(3 * 2 * math.pi * i / n + 0.6) + 0.07 * math.cos(5 * 2 * math.pi * i / n))) for i in range(n))])
    B.loft(rings, "puddle", rigid("puddle"), hard=(0, 1))
    # потёк на макушке: шапочка с неровным краем
    low = [1.32, 1.30, 1.18, 1.22, 1.34, 1.32, 1.24, 1.34, 1.10, 0.98, 1.24, 1.31]
    low = [q[0] for q in fine([(z,) for z in low + low[:1]])][:-1]
    rows = []
    for t, out in ((0.0, -0.02), (0.0, 0.03), (0.3, 0.035), (0.65, 0.035), (1.0, 0.035)):
        row = []
        for i in range(24):
            z = low[i] + (1.46 - low[i]) * t
            a = 2 * math.pi * i / 24
            r = drop_r(z) + out
            row.append(Vector((math.sin(a) * r, -math.cos(a) * r, z)) * S)
        rows.append(row)
    rows.append([Vector((math.sin(a) * 0.045, -math.cos(a) * 0.045, 1.61)) * S for a in (2 * math.pi * i / 24 for i in range(24))])
    B.loft(rows, "drip", w, hard=(0, 1))
    er = 0.155 if items else 0.165
    for s, b in ((1, "l"), (-1, "r")):
        e = Vector((0.19 * s, -0.39, 1.03)) * S
        B.eye(e, er * S, "eye_" + b, (-10 * s, 2), 0.38, color="sclera")
        B.lid(e, er * 1.16 * S, "lid_" + b, "puddle", -14, -24 * s)
        B.brow(e + Vector((-0.005 * s, -0.085, 0.125)) * S, 0.175 * S, 0.040 * S, -26 * s, "lid_" + b, "puddle")
    on = on_round(lambda a, z: drop_r(z), k=S)
    B.maw(on, [(-0.33, 0.87), (-0.17, 0.81), (0, 0.79), (0.17, 0.81), (0.33, 0.87)], [(-0.33, 0.85), (-0.2, 0.69), (0, 0.63), (0.2, 0.69), (0.33, 0.85)], "mouth", "jaw",
          [(x, 0.05, h) for x, h in ((-0.23, 0.10), (-0.12, 0.12), (0, 0.10), (0.12, 0.12), (0.23, 0.10))], [(x, 0.048, 0.10) for x in (-0.17, -0.06, 0.06, 0.17)], k=S)
    if items:
        tp = rigid("teapot")
        # кость теперь — обглоданная кость (имя кости рига осталось прежним)
        a, b = Vector((-0.40, -0.16, 0.16)), Vector((-0.14, -0.22, 0.52))
        d, q = (b - a).normalized(), Vector((0.80, 0, -0.58))
        B.tube([a, a.lerp(b, 0.5), b], [0.055, 0.043, 0.055], "tooth", tp, 6)
        for c in (a - d * 0.02, b + d * 0.02):
            for k in (1, -1):
                B.ball(c + q * 0.055 * k, 0.075, "tooth", tp, 7, 5)
        bt = rigid("boot")
        R = Matrix.Translation((0.27, -0.12, 0.10)) @ Matrix.Rotation(math.radians(-38), 4, "Z")

        def slab(y0, y1, hw, z):
            return [R @ Vector(p) for p in ((-hw * 0.6, y0, z), (hw * 0.6, y0, z), (hw, y0 + 0.07, z), (hw, y1 - 0.04, z), (hw * 0.6, y1, z), (-hw * 0.6, y1, z), (-hw, y1 - 0.04, z), (-hw, y0 + 0.07, z))]
        B.loft([slab(-0.24, 0.13, 0.105, 0), slab(-0.24, 0.13, 0.105, 0.055)], "sole", bt)
        B.loft([slab(-0.225, 0.115, 0.095, 0.055), slab(-0.215, 0.115, 0.092, 0.13), slab(-0.09, 0.11, 0.085, 0.20), slab(-0.075, 0.12, 0.09, 0.36)], "boot", bt)
        B.loft([slab(-0.09, 0.135, 0.105, 0.34), slab(-0.09, 0.135, 0.105, 0.40)], "sole", bt)
    body = B.make(who + ".Parts", names)
    skin(arm, jelly, back, body)

    P = lambda *k: list(k)
    anims = {
        "idle": (60, {
            "body": {"s": P((0, 1), (30, 0.94), (60, 1))},
            "mid": {"roll": P((0, 0), (15, 2.5), (45, -2.5), (60, 0))},
            "tip": {"roll": P((0, 5), (22, -7), (52, 7), (60, 5))},
            "puddle": {"sx": P((0, 1), (30, 1.05), (60, 1)), "sy": P((0, 1), (30, 1.05), (60, 1))},
            "eye_l": {"yaw": P((0, 0), (14, 16), (30, 16), (44, -16), (60, 0)), "sz": P((0, 1), (34, 1), (37, 0.1), (40, 1), (60, 1))},
            "eye_r": {"yaw": P((0, 0), (14, 16), (30, 16), (44, -16), (60, 0)), "sz": P((0, 1), (34, 1), (37, 0.1), (40, 1), (60, 1))},
            "teapot": {"up": P((0, 0), (20, 0.05), (45, 0.01), (60, 0)), "roll": P((0, -3), (30, 5), (60, -3))},
            "boot": {"up": P((0, 0.03), (15, 0), (42, 0.06), (60, 0.03)), "roll": P((0, 4), (30, -4), (60, 4))},
        }),
        # ползёт рывками: сжался — вытянулся вперёд — подтянулся
        "move": (24, {
            "root": {"up": P((0, 0), (5, 0, "arc"), (10, 0.13), (15, 0, "arc"), (24, 0))},
            "body": {"s": P((0, 0.88), (4, 0.78), (10, 1.16), (17, 0.80), (24, 0.88)), "pitch": P((0, 0), (9, 5), (17, -3), (24, 0))},
            "mid": {"pitch": P((0, 3), (5, 6), (11, -8), (19, 9), (24, 3))},
            "tip": {"pitch": P((0, 14), (7, 0), (13, -26), (21, 20), (24, 14))},
            "puddle": {"sx": P((0, 1.05), (10, 0.86), (17, 1.14), (24, 1.05)), "sy": P((0, 1), (10, 1.08), (17, 1.06), (24, 1))},
            "teapot": {"up": P((0, 0), (12, 0.12), (18, 0), (24, 0)), "roll": P((0, 0), (8, -10), (18, 8), (24, 0))},
            "boot": {"up": P((0, 0), (13, 0.10), (19, 0), (24, 0)), "roll": P((0, 0), (8, 9), (18, -9), (24, 0))},
        }),
        # замах до 18-го: присел, отклонился, раздулся; шлепок телом вперёд — кадр 24
        "attack": (44, {
            "root": {"up": P((0, 0), (18, 0, "arc"), (21, 0.16), (24, 0, "arc"), (44, 0)), "fwd": P((0, 0), (12, -0.10), (18, -0.12), (25, 0.34), (31, 0.34), (44, 0))},
            "body": {"s": P((0, 1), (10, 0.70), (18, 0.66), (22, 1.22), (26, 0.62), (44, 1)), "pitch": P((0, 0), (12, -5), (18, -6), (25, 7), (31, 5), (44, 0))},
            "mid": {"pitch": P((0, 0), (12, -20), (18, -24), (25, 38), (31, 28), (44, 0))},
            "tip": {"pitch": P((0, 0), (14, -34), (20, -44), (27, 50), (33, 28), (44, 0))},
            "puddle": {"sx": P((0, 1), (16, 0.86), (26, 1.22), (44, 1)), "sy": P((0, 1), (16, 0.86), (26, 1.22), (44, 1))},
            "eye_l": {"u": P((0, 1), (14, 1.22), (19, 1.25), (26, 0.9), (44, 1))}, "eye_r": {"u": P((0, 1), (14, 1.22), (19, 1.25), (26, 0.9), (44, 1))},
            "mouth": {"up": P((0, 0), (14, 0.02), (24, 0.03), (32, 0.02), (44, 0))},
            "jaw": {"up": P((0, 0), (12, -0.20), (18, -0.25), (24, -0.28), (32, -0.12), (44, 0)), "fwd": P((0, 0), (14, 0.05), (24, 0.06), (44, 0))},
            "teapot": {"up": P((0, 0), (22, 0.16), (27, 0), (44, 0)), "fwd": P((0, 0), (16, -0.08), (26, 0.30), (32, 0.30), (44, 0))},
            "boot": {"up": P((0, 0), (23, 0.12), (28, 0), (44, 0)), "fwd": P((0, 0), (16, -0.08), (26, 0.32), (32, 0.32), (44, 0))},
        }),
        "hit": (16, {
            "body": {"s": P((0, 1), (3, 0.74), (7, 1.14), (11, 0.94), (16, 1)), "pitch": P((0, 0), (3, -6), (9, 3), (16, 0))},
            "mid": {"roll": P((0, 0), (4, 14), (9, -9), (16, 0))},
            "tip": {"pitch": P((0, 0), (5, -40), (11, 16), (16, 0))},
            "eye_l": {"u": P((0, 1), (3, 1.3), (16, 1))}, "eye_r": {"u": P((0, 1), (3, 1.3), (16, 1))},
            "teapot": {"up": P((0, 0), (5, 0.10), (10, 0), (16, 0)), "roll": P((0, 0), (5, 14), (16, 0))},
            "boot": {"up": P((0, 0), (5, 0.12), (10, 0), (16, 0)), "roll": P((0, 0), (5, -14), (16, 0))},
        }),
        "stun": (48, {
            "body": {"s": P((0, 0.80), (24, 0.76), (48, 0.80)), "roll": P((0, 0), (12, 6), (36, -6), (48, 0))},
            "mid": {"roll": P((0, -7), (18, 11), (42, -11), (48, -7))},
            "tip": {"roll": P((0, -40), (22, 48), (46, -42), (48, -40)), "pitch": P((0, 25), (12, 40), (36, 10), (48, 25))},
            "jaw": {"up": P((0, -0.12), (24, -0.04), (48, -0.12))},
            "puddle": {"sx": P((0, 1.12), (24, 1.16), (48, 1.12)), "sy": P((0, 1.12), (24, 1.16), (48, 1.12))},
            **dizzy(24 * 2, (("eye_l", 1), ("eye_r", -1))),
        }),
        # осел в лужу, вещи упали
        "death": (36, {
            "body": {"sz": P((0, 1), (7, 1.18), (17, 0.22), (22, 0.30), (36, 0.22)), "sx": P((0, 1), (7, 0.86), (17, 1.32), (36, 1.36)), "sy": P((0, 1), (7, 0.86), (17, 1.22), (36, 1.26))},
            "tip": {"pitch": P((0, 0), (7, -12), (16, 20), (36, 20)), "u": P((0, 1), (7, 1), (17, 0.45), (36, 0.45))},
            "eye_l": {"sx": P((0, 1), (7, 1.3), (18, 0.9), (36, 0.85)), "sy": P((0, 1), (7, 1.3), (18, 0.9), (36, 0.85)), "sz": P((0, 1), (7, 1.3), (18, 3.6), (22, 3.0), (36, 3.6))}, "eye_r": {"sx": P((0, 1), (7, 1.3), (18, 0.9), (36, 0.85)), "sy": P((0, 1), (7, 1.3), (18, 0.9), (36, 0.85)), "sz": P((0, 1), (7, 1.3), (18, 3.6), (22, 3.0), (36, 3.6))},
            "puddle": {"sx": P((0, 1), (7, 0.9), (19, 1.35), (36, 1.30)), "sy": P((0, 1), (7, 0.9), (19, 1.35), (36, 1.30))},
            "teapot": {"up": P((0, 0), (9, 0.16), (18, 0.13), (36, 0.13)), "roll": P((0, 0), (9, 12), (18, 84), (36, 80)), "side": P((0, 0), (18, -0.12), (36, -0.12))},
            "boot": {"up": P((0, 0), (10, 0.18), (19, 0.13), (36, 0.13)), "roll": P((0, 0), (10, -14), (19, -86), (36, -82)), "side": P((0, 0), (19, 0.08), (36, 0.08))},
        }),
    }
    if items:
        # присел, раздался вширь на две половины, лопнул на кадре 34: тут код ставит двух Бубульков
        anims["split"] = (40, {
            "body": {"s": P((0, 1), (8, 0.74), (16, 1.10), (30, 0.92), (36, 0.9), (40, 0.9)), "u": P((0, 1), (40, 1))},
            "half_l": {"side": P((0, 0), (10, 0.04), (30, 0.42), (40, 0.62)), "roll": P((0, 0), (10, 0), (30, -10), (40, -10)), "u": P((0, 1), (30, 1), (36, 0.55), (40, 0.05))},
            "half_r": {"side": P((0, 0), (10, -0.04), (30, -0.42), (40, -0.62)), "roll": P((0, 0), (10, 0), (30, 10), (40, 10)), "u": P((0, 1), (30, 1), (36, 0.55), (40, 0.05))},
            "mid": {"up": P((0, 0), (16, 0.05), (30, -0.34), (40, -0.60)), "sx": P((0, 1), (16, 0.9), (30, 1.5), (40, 0.05)), "sz": P((0, 1), (30, 0.75), (36, 0.3), (40, 0.05)), "sy": P((0, 1), (30, 0.8), (40, 0.05))},
            "tip": {"roll": P((0, 0), (8, 14), (16, -18), (24, 14), (40, 0)), "up": P((0, 0), (16, 0.06), (32, -0.30), (40, -0.30))},
            "eye_l": {"side": P((0, 0), (12, 0.03), (30, 0.10), (40, 0.10)), "u": P((0, 1), (16, 1.3), (32, 1.3), (40, 0.05))},
            "eye_r": {"side": P((0, 0), (12, -0.03), (30, -0.10), (40, -0.10)), "u": P((0, 1), (16, 1.3), (32, 1.3), (40, 0.05))},
            "puddle": {"sx": P((0, 1), (30, 1.45), (40, 1.5)), "sy": P((0, 1), (30, 0.92), (40, 1.0))},
            "teapot": {"up": P((0, 0), (16, 0.10), (30, 0), (34, 0.24), (40, 0.13)), "roll": P((0, 0), (30, 10), (40, 82))},
            "boot": {"up": P((0, 0), (16, 0.10), (30, 0), (34, 0.24), (40, 0.13)), "roll": P((0, 0), (30, -10), (40, -84))},
        })
        del anims["split"][1]["body"]["u"]
    else:
        for a in anims.values():
            a[1].pop("teapot", None)
            a[1].pop("boot", None)
    for _, a in anims.values():       # веки и брови сжимаются вместе с глазом
        for l in "lr":
            a["lid_" + l] = {c: v for c, v in a.get("eye_" + l, {}).items() if c not in ROT}
    make_actions(who, arm, anims, S)


# ================================================================== Гоголаец в горшках
def crack(pts, w0, w1):
    """Ломаная трещина: контур, широкий у начала."""
    L, R = [], []
    for k, (x, y) in enumerate(pts):
        a, b = Vector(pts[max(k - 1, 0)]), Vector(pts[min(k + 1, len(pts) - 1)])
        d = (b - a).normalized()
        w = w0 + (w1 - w0) * k / (len(pts) - 1)
        L.append((x - d.y * w, y + d.x * w))
        R.append((x + d.y * w, y - d.x * w))
    return L + R[::-1]


def cut(whole, name, cuts):
    """cuts: [(матрица, контур в плоскости XY, z0, z1)]"""
    C = Shape()
    for M, poly, z0, z1 in cuts:
        C.loft([[M @ Vector((x, y, z)) for x, y in poly] for z in (z0, z1)], "edge", rigid("x"))
    cu = C.make("cutter")
    ob = whole.copy()
    ob.data = whole.data.copy()
    ob.name = ob.data.name = name
    bpy.context.scene.collection.objects.link(ob)
    m = ob.modifiers.new("b", "BOOLEAN")
    m.operation, m.solver, m.object, m.use_self = "DIFFERENCE", "EXACT", cu, True
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    ob.modifiers.clear()
    ob.data = me
    me.name = name
    shade_cut(me)
    bpy.data.objects.remove(cu)
    return ob


def basis(origin, z, x=(1, 0, 0)):
    z = Vector(z).normalized()
    y = z.cross(Vector(x)).normalized()
    return Matrix.Translation(Vector(origin)) @ Matrix((y.cross(z), y, z)).transposed().to_4x4()


def merge(*ps):
    out = {}
    for p in ps:
        for b, d in p.items():
            out.setdefault(b, {}).update(d)
    return out


# Позы: r — поворот вокруг осей мира (x: + вперёд-вниз), l — сдвиг. -Y = вперёд.
STANCE = {"root.x": dict(l=(0, 0, -0.03), r=(4, 0, 0)), "spine_01.x": dict(r=(6, 0, 0)), "head.x": dict(r=(-6, 0, 0)),
          "arm_stretch.l": dict(r=(-10, -10, 0)), "arm_stretch.r": dict(r=(-10, 10, 0)),
          "forearm_stretch.l": dict(r=(-18, 0, 0)), "forearm_stretch.r": dict(r=(-18, 0, 0))}
UP = merge(STANCE, {"jaw": dict(l=(0, -0.01, -0.045)), "root.x": dict(l=(0, 0.10, 0.02), r=(-8, 0, 0)), "spine_01.x": dict(r=(-18, 0, 0)), "head.x": dict(r=(12, 0, 0)),
                    "arm_stretch.l": dict(r=(-165, 14, 0)), "arm_stretch.r": dict(r=(-165, -14, 0)),
                    "forearm_stretch.l": dict(r=(-30, 0, 0)), "forearm_stretch.r": dict(r=(-30, 0, 0)),
                    "thigh_stretch.l": dict(r=(6, 0, 0)), "thigh_stretch.r": dict(r=(6, 0, 0))})
UP2 = merge(UP, {"spine_01.x": dict(r=(-24, 0, 0)), "arm_stretch.l": dict(r=(-178, 14, 0)), "arm_stretch.r": dict(r=(-178, -14, 0))})
DOWN = merge(STANCE, {"jaw": dict(l=(0, -0.01, -0.03)), "root.x": dict(l=(0, -0.14, -0.10), r=(26, 0, 0)), "spine_01.x": dict(r=(34, 0, 0)), "head.x": dict(r=(-30, 0, 0)),
                      "arm_stretch.l": dict(r=(-78, 8, 0)), "arm_stretch.r": dict(r=(-78, -8, 0)),
                      "forearm_stretch.l": dict(r=(-8, 0, 0)), "forearm_stretch.r": dict(r=(-8, 0, 0)),
                      "thigh_stretch.l": dict(r=(-50, 0, 0)), "thigh_stretch.r": dict(r=(-14, 0, 0)),
                      "leg_stretch.l": dict(r=(24, 0, 0)), "leg_stretch.r": dict(r=(20, 0, 0)), "foot.r": dict(r=(-10, 0, 0))})
DIZZY = {"root.x": dict(l=(0, 0, -0.05), r=(8, 0, 0)), "arm_stretch.l": dict(r=(-14, -6, 0)), "arm_stretch.r": dict(r=(-14, 6, 0)),
         "forearm_stretch.l": dict(r=(-8, 0, 0)), "forearm_stretch.r": dict(r=(-8, 0, 0))}


def dz(x, y, hx, hy):
    return merge(DIZZY, {"spine_01.x": dict(r=(8 + x, y, 0)), "head.x": dict(r=(-6 + hx, hy, 0))})


BLOWN = merge(STANCE, {"jaw": dict(l=(0, -0.01, -0.045)), "root.x": dict(l=(0, 0.12, -0.03), r=(-10, 0, 0)), "spine_01.x": dict(r=(-20, 0, 10)), "head.x": dict(r=(-14, 0, 0)),
                       "arm_stretch.l": dict(r=(-20, -74, 0)), "arm_stretch.r": dict(r=(-20, 74, 0)),
                       "forearm_stretch.l": dict(r=(-20, -30, 0)), "forearm_stretch.r": dict(r=(-20, 30, 0)), "thigh_stretch.l": dict(r=(-16, 0, 0)), "thigh_stretch.r": dict(r=(16, 0, 0))})
LOOK = merge(STANCE, {"spine_01.x": dict(r=(14, 0, 0)), "head.x": dict(r=(26, 0, 0)), "arm_stretch.l": dict(r=(-34, -26, 0)), "arm_stretch.r": dict(r=(-34, 26, 0)),
                      "forearm_stretch.l": dict(r=(-60, 0, 0)), "forearm_stretch.r": dict(r=(-60, 0, 0))})
SHAKE = merge(STANCE, {"jaw": dict(l=(0, -0.01, -0.06)), "spine_01.x": dict(r=(-8, 0, 0)), "head.x": dict(r=(-16, 0, 0)), "arm_stretch.l": dict(r=(-70, -34, 0)), "arm_stretch.r": dict(r=(-70, 34, 0)),
                       "forearm_stretch.l": dict(r=(-80, 0, 0)), "forearm_stretch.r": dict(r=(-80, 0, 0))})
ARMOR_ANIMS = {
    # два кулака сверху: замах с 6-го, держит до 26-го, удар — кадр 31
    "attack": (66, {0: STANCE, 17: UP, 26: UP2, 31: DOWN, 46: DOWN, 66: STANCE}),
    "stun": (60, {0: dz(0, 10, 0, 14), 15: dz(6, 0, 8, 0), 30: dz(0, -10, 0, -14), 45: dz(-6, 0, -8, 0), 60: dz(0, 10, 0, 14)}),
    # отшатнулся, посмотрел на себя, разозлился
    "armor_lost": (54, {0: STANCE, 6: BLOWN, 22: LOOK, 32: LOOK, 41: SHAKE, 54: STANCE}),
}


def armored():
    who = "ArmoredGogolaec"
    before = set(bpy.data.objects), set(bpy.data.actions), set(bpy.data.materials)
    bpy.ops.import_scene.gltf(filepath=os.path.join(CHAR_DIR, "Monstr.glb"))
    obs = {o.name.split(".")[0]: o for o in set(bpy.data.objects) - before[0]}
    acts = {a.name: a for a in set(bpy.data.actions) - before[1]}
    arm, mon = obs["root"], obs["Monstr"]
    bpy.data.objects.remove(obs["Icosphere"])
    for t in list(arm.animation_data.nla_tracks):
        arm.animation_data.nla_tracks.remove(t)
    arm.name = arm.data.name = who + ".root"
    mon.name = mon.data.name = who + ".Monstr"
    mon.data.materials.clear()
    mon.data.materials.append(material("garden"))
    # камни с плеч, груди и спины убраны: они протыкали бы горшки. Остались брови и глаза
    bm = bmesh.new()
    bm.from_mesh(mon.data)
    seen, drop = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        isle, todo = [], [v]
        seen.add(v)
        while todo:
            q = todo.pop()
            isle.append(q)
            for e in q.link_edges:
                o = e.other_vert(q)
                if o not in seen:
                    seen.add(o)
                    todo.append(o)
        c = sum((q.co for q in isle), Vector()) / len(isle)
        if len(isle) < 60 and not (abs(c.x) < 0.25 and c.y < 0.25 and c.z > 1.35):
            drop += isle
    print("STONES removed verts", len(drop))
    bmesh.ops.delete(bm, geom=drop, context="VERTS")
    lay = bm.loops.layers.uv[0]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.loops[0][lay].uv.x < 0.155], context="FACES")     # старые глаза
    # своё песочное тело, гладкое: сливаем швы, скругляем подразделением. Исходный Monstr.glb не меняется
    uv = bm.loops.layers.uv
    for u in list(uv.values())[1:]:
        uv.remove(u)
    lay = uv.verify()
    tone = {}
    for f in bm.faces:
        q = f.loops[0][lay].uv
        tone[f] = "sand" if q.x > 0.2 else "brow"
    for f, n in tone.items():
        for l in f.loops:
            l[lay].uv = cell_uv(n)
        f.smooth = True
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bmesh.ops.join_triangles(bm, faces=bm.faces, angle_face_threshold=0.7, angle_shape_threshold=0.9, cmp_uvs=True)
    bm.to_mesh(mon.data)
    bm.free()
    if mon.data.has_custom_normals:
        with bpy.context.temp_override(object=mon, active_object=mon, mesh=mon.data):
            bpy.ops.mesh.customdata_custom_splitnormals_clear()
    sub = mon.modifiers.new("Smooth", "SUBSURF")
    sub.levels = sub.render_levels = 1
    old = [m for m in mon.modifiers if m.type == "ARMATURE"]
    for m in old:
        m.show_viewport = False
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(mon.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    mon.modifiers.remove(sub)
    for m in old:
        m.show_viewport = True
    mon.data = me
    me.name = mon.name
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    # злое лицо: горящие прорези и оскал поверх головы, в том же меше
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones.new("jaw")
    eb.head, eb.tail, eb.parent = (0, -0.40, 1.30), (0, -0.40, 1.42), arm.data.edit_bones["head.x"]
    bpy.ops.object.mode_set(mode="OBJECT")
    skin_uv = cell_uv("sand")
    tree = BVHTree.FromPolygons([v.co for v in me.vertices], [tuple(p.vertices) for p in me.polygons if abs(me.uv_layers[0].data[p.loop_start].uv.x - skin_uv[0]) < 0.01])

    def on(x, z, out):
        h = tree.ray_cast(Vector((x, -2, z)), Vector((0, 1, 0)))[0]
        assert h, ("мимо головы", x, z)
        return h - Vector((0, out, 0))
    F = Shape()
    for s in (1, -1):
        for g, out, col in ((0.022, 0.018, "maw"), (0.0, 0.032, "g_red"), (-0.020, 0.044, "g_yellow")):
            t, b = [(0.055 - g, 1.485 + g), (0.235 + g, 1.60 + g)], [(0.055 - g, 1.470 - g * 0.6), (0.13, 1.435 - g), (0.235 + g, 1.50 - g)]
            if s < 0:
                t, b = [(-x, z) for x, z in t[::-1]], [(-x, z) for x, z in b[::-1]]
            F.patch(on, t, b, out, col, lambda t: {"head.x": 1}, rows=3, cols=6)
    F.maw(on, [(-0.21, 1.335), (-0.1, 1.385), (0, 1.39), (0.1, 1.385), (0.21, 1.335)], [(-0.21, 1.30), (-0.1, 1.285), (0, 1.285), (0.1, 1.285), (0.21, 1.30)], "head.x", "jaw",
          [(x, 0.034, h) for x, h in ((-0.15, 0.075), (-0.05, 0.055), (0.05, 0.055), (0.15, 0.075))], [(x, 0.034, 0.06) for x in (-0.10, 0, 0.10)], out=0.02)
    face = F.make("face", ["head.x", "jaw"])
    with bpy.context.temp_override(active_object=mon, object=mon, selected_objects=[mon, face], selected_editable_objects=[mon, face]):
        bpy.ops.object.join()

    # ---- броня: у каждой части опора в её середине, висит на одной кости
    parts = []

    def part(name, bone, S, origin, cuts):
        whole = S.make("%s.%s_whole" % (who, name), origin=origin)
        broken = cut(whole, "%s.%s_cracked" % (who, name), cuts)
        parts.extend((ob, bone) for ob in (whole, broken))

    S = Shape()
    c = Vector((0, -0.06, 1.76))
    T = Matrix.Translation(c)
    S.revolve([(0, 0.32), (0.25, 0.32), (0.41, 0.0), (0.51, 0.0), (0.51, 0.13), (0.43, 0.13), (0.35, 0.45), (0.27, 0.45), (0.25, 0.39), (0, 0.41)],
              18, ["teal_d", "teal_d", "teal_d", "teal", "teal", "teal", "teal", "teal_d", "soil"], rigid("x"), T, sy=1.04, hard=range(1, 9))
    f = c + Vector((0, -0.03, 0.70))
    S.tube([c + Vector((0, 0, 0.38)), c + Vector((0.02, 0.0, 0.55)), f], [0.03, 0.026, 0.024], "stem", rigid("x"), 5)
    for z, a in ((0.44, 0.6), (0.52, 3.4), (0.60, 1.9)):       # шипы на стебле
        q = basis(c + Vector((0.01, 0, z)), (math.sin(a), -math.cos(a), 0.35))
        S.revolve([(0, 0), (0.022, 0), (0, 0.085)], 6, "fly", rigid("x"), q)
    # мухоловка: две створки на общей петле, по краю зубы
    for k, deg in ((1, 24), (-1, -40)):
        L = Matrix.Translation(f + Vector((0, 0.03, 0.03))) @ Matrix.Rotation(math.radians(deg), 4, "X") @ Matrix.Translation((0, -0.17, 0)) @ Matrix.Diagonal((1.12, 1, k, 1))
        S.revolve([(0, -0.10), (0.09, -0.088), (0.155, -0.05), (0.185, 0.0), (0.155, 0.0), (0.12, -0.035), (0.07, -0.06), (0, -0.066)], 18, ["fly"] * 4 + ["fly_in"] * 3, rigid("x"), L, hard=(3, 4))
        for i in range(7):
            a = math.radians(-99 + 33 * i + (0 if k > 0 else 9))
            q = L @ Matrix.Translation((math.sin(a) * 0.168, -math.cos(a) * 0.168, -0.01))
            S.revolve([(0, 0), (0.024, 0), (0.017, 0.045), (0, 0.095)], 7, "tooth", rigid("x"), q)
    front = lambda deg: T @ Matrix.Rotation(math.radians(deg), 4, "Z") @ Matrix.Rotation(math.radians(90), 4, "X")   # XY контура: вбок/вверх, Z наружу
    part("Helmet", "head.x", S, c + Vector((0, 0, 0.2)), [
        (front(18), crack([(0.02, -0.05), (0.08, 0.10), (-0.03, 0.20), (0.07, 0.31), (0.02, 0.41)], 0.05, 0.012), 0.24, 0.7),
        (front(-42), [(-0.16, -0.05), (0.14, -0.05), (0.09, 0.10), (0.02, 0.20), (-0.05, 0.11)], 0.26, 0.7),
        (front(165), crack([(0, -0.05), (-0.07, 0.12), (0.05, 0.22), (-0.02, 0.38)], 0.05, 0.012), 0.24, 0.7)])

    for s, k in ((".l", 1), (".r", -1)):
        S = Shape()
        o = Vector((0.585 * k, 0.0, 1.205))
        M = basis(o, (0.72 * k, -0.05, 0.70), (0, -1, 0))
        S.revolve([(0, 0.31), (0.10, 0.297), (0.19, 0.258), (0.265, 0.192), (0.315, 0.11), (0.335, 0.03), (0.40, 0.03), (0.40, -0.06), (0.32, -0.06), (0.26, 0.10), (0.15, 0.20), (0, 0.24)],
                  18, ["teal"] * 7 + ["teal_d"] * 4, rigid("x"), M, hard=range(5, 9))
        part("Shoulder" + s[1:].upper(), "arm_stretch" + s, S, o + M.to_3x3() @ Vector((0, 0, 0.12)), [
            (M, crack([(0.42, 0.10), (0.27, 0.02), (0.20, 0.11), (0.06, 0.0), (-0.02, 0.09), (-0.13, 0.02)], 0.05, 0.012), -0.1, 0.5),
            (M, [(-0.12, -0.45), (0.17, -0.45), (0.10, -0.27), (0.03, -0.19), (-0.05, -0.28)], -0.1, 0.5)])
        S = Shape()
        o = Vector((0.62 * k, 0.03, 0.50))
        M = Matrix.Translation(o)
        S.revolve([(0.20, 0), (0.29, 0), (0.29, 0.10), (0.245, 0.10), (0.23, 0.34), (0.19, 0.34)], 16, ["teal_d", "teal", "teal", "teal", "teal", "teal_d"],
                  rigid("x"), M, closed=True, hard=range(6))
        fr = lambda deg: M @ Matrix.Rotation(math.radians(deg), 4, "Z") @ Matrix.Rotation(math.radians(90), 4, "X")
        part("Bracer" + s[1:].upper(), "forearm_stretch" + s, S, o + Vector((0, 0, 0.17)), [
            (fr(20 * k), crack([(0.0, 0.38), (0.05, 0.25), (-0.05, 0.16), (0.02, 0.05)], 0.04, 0.012), 0.12, 0.5),
            (fr(-50 * k), [(-0.10, -0.03), (0.11, -0.03), (0.05, 0.08), (0.0, 0.17), (-0.05, 0.07)], 0.12, 0.5)])
    S = Shape()
    o = Vector((0, -0.335, 0.86))
    M = basis(o, (0, -1, 0.10))
    S.revolve([(0, 0.05), (0.24, 0.05), (0.27, 0.09), (0.34, 0.09), (0.375, 0.04), (0.36, -0.01), (0, -0.03)], 22, ["teal", "teal_d", "teal", "teal", "teal", "teal_d"], rigid("x"), M, hard=(1, 2, 3, 5))
    part("Chest", "spine_01.x", S, o, [
        (M, crack([(0.10, 0.42), (0.02, 0.24), (0.11, 0.13), (-0.03, 0.02), (0.06, -0.10), (-0.02, -0.20)], 0.045, 0.012), -0.1, 0.2),
        (M, crack([(-0.42, -0.02), (-0.25, 0.04), (-0.16, -0.05), (-0.03, 0.02)], 0.04, 0.012), -0.1, 0.2),
        (M, [(0.42, -0.30), (0.20, -0.42), (0.17, -0.27), (0.13, -0.20), (0.24, -0.19), (0.33, -0.12)], -0.1, 0.2)])
    for ob, bone in parts:
        w = ob.matrix_world.copy() if ob.parent else Matrix.Translation(ob.location)
        ob.parent, ob.parent_type, ob.parent_bone = arm, "BONE", bone
        b = arm.data.bones[bone]
        ob.matrix_parent_inverse = Matrix.Identity(4)
        ob.matrix_basis = (b.matrix_local @ Matrix.Translation((0, b.length, 0))).inverted() @ w
        ob.hide_render = ob.name.endswith("_cracked")

    # ---- общие движения Гоголайца: те же, но ключи только на пиках
    sc = bpy.context.scene
    for src, name, inner in (("Monstr_idle", "idle", 2), ("Monstr_walk", "move", 4), ("Monstr_hit", "hit", 2), ("Monstr_death", "death", 4)):
        a = acts[src]
        arm.animation_data.action = a
        arm.animation_data.action_slot = a.slots[0]
        n = round(a.frame_range[1])
        rows, prev = [], {}
        for f in range(n + 1):
            t = a.frame_range[1] * f / n
            sc.frame_set(int(t), subframe=t % 1)
            r = []
            for pb in arm.pose.bones:
                q = pb.rotation_quaternion.copy()
                if pb.name in prev and prev[pb.name].dot(q) < 0:
                    q = -q
                prev[pb.name] = q
                r += list(q) + list(pb.location)
            rows.append(r)
        loop = name in LOOPS
        ts, V, _, err = sparse_fit(rows, loop, inner)
        if name == "death":             # лежит на земле, а не в ней; голова приподнята под горшок
            for k, up, tilt in ((-2, 0.25, -16), (-1, 0.15, -10)):
                for b, pb in enumerate(arm.pose.bones):
                    R = pb.bone.matrix_local.to_quaternion()
                    if pb.name == "root.x":
                        V[k, b * 7 + 4:b * 7 + 7] += list(R.inverted() @ Vector((0, 0, up)))
                    elif pb.name == "head.x":
                        q = R.inverted() @ Euler((math.radians(tilt), 0, 0)).to_quaternion() @ R
                        V[k, b * 7:b * 7 + 4] = list(q @ Quaternion(V[k, b * 7:b * 7 + 4]))
        act = new_action(arm, "%s.%s" % (who, name))
        for b, pb in enumerate(arm.pose.bones):
            for i in range(7):
                v = V[:, b * 7 + i]
                if max(abs(v - (1 if i == 0 else 0))) < 1e-3:
                    continue
                write_curve(act, 'pose.bones["%s"].%s' % (pb.name, "rotation_quaternion" if i < 4 else "location"), i if i < 4 else i - 4, pb.name, list(zip(ts, map(float, v))), loop)
        finish_action(act, n, loop)
        print("FIT", name, "keys", ts, "rms %.4f" % err)
    for a in acts.values():
        bpy.data.actions.remove(a)
    for name, (length, keys) in ARMOR_ANIMS.items():
        act = new_action(arm, "%s.%s" % (who, name))
        for b in sorted({b for p in keys.values() for b in p}):
            R = arm.data.bones[b].matrix_local.to_quaternion()
            qs, ls = [], []
            for f in sorted(keys):
                d = keys[f].get(b, {})
                q = R.inverted() @ Euler([math.radians(x) for x in d.get("r", (0, 0, 0))], "XYZ").to_quaternion() @ R
                if qs and qs[-1][1].dot(q) < 0:
                    q = -q
                qs.append((f, q))
                ls.append((f, R.inverted() @ Vector(d.get("l", (0, 0, 0)))))
            for i in range(4):
                write_curve(act, 'pose.bones["%s"].rotation_quaternion' % b, i, b, [(f, q[i]) for f, q in qs], name in LOOPS)
            if any(l.length > 1e-5 for _, l in ls):
                for i in range(3):
                    write_curve(act, 'pose.bones["%s"].location' % b, i, b, [(f, l[i]) for f, l in ls], name in LOOPS)
        finish_action(act, length, name in LOOPS)
    act = bpy.data.actions[who + ".idle"]
    arm.animation_data.action = act
    arm.animation_data.action_slot = act.slots[0]
    for m in set(bpy.data.materials) - before[2]:
        if m.name != "monstr" and not m.users:
            bpy.data.materials.remove(m)


# ================================================================== Шмякалаец
PEAR = [(0.30, 0.40), (0.60, 0.54), (0.76, 0.82), (0.72, 1.12), (0.56, 1.38), (0.50, 1.56), (0.51, 1.80), (0.42, 2.04), (0.22, 2.21), (0, 2.27)]
PEAR = fine(PEAR)


def pear(a, z, out=0.0):
    for (r0, z0), (r1, z1) in zip(PEAR, PEAR[1:]):
        if z <= z1:
            r = r0 + (r1 - r0) * max(0, z - z0) / (z1 - z0) + out
            return Vector((math.sin(a) * r, -math.cos(a) * r * 0.92, z))
    return Vector((0, 0, z))


DIE = 0.84                         # высота, на которой он лежит на ведре


def shmyak():
    who = "Shmyakalaec"
    bones = [("root", (0, 0, 0), None), ("body", (0, 0, 0.50), "root"), ("head", (0, 0, 1.45), "body"),
             ("leg_l", (0.33, 0, 0.58), "root"), ("leg_r", (-0.33, 0, 0.58), "root"),
             ("arm_l", (0.55, 0, 1.30), "body"), ("fore_l", (0.88, -0.02, 0.98), "arm_l"),
             ("arm_r", (-0.55, 0, 1.30), "body"), ("fore_r", (-0.88, -0.02, 0.98), "arm_r"),
             ("bucket", (0, 0.62, 0.85), "body"), ("ball", (0, -0.15, 2.72), "body"),
             ("nose", (0, -0.50, 1.70), "head"), ("jaw", (0, -0.44, 1.48), "head"), ("eye_l", (0.21, -0.40, 1.88), "head"), ("eye_r", (-0.21, -0.40, 1.88), "head"),
             ("lid_l", (0.21, -0.40, 1.88), "head"), ("lid_r", (-0.21, -0.40, 1.88), "head"),
             ("brow_l", (0.21, -0.50, 2.05), "head"), ("brow_r", (-0.21, -0.50, 2.05), "head")]
    arm = armature(who, bones)
    names = [b[0] for b in bones]
    B = Shape()

    def w(v, i):
        h = smooth((v.z - 1.28) / 0.34)
        return {"head": h, "body": 1 - h}
    B.revolve([(0, 0.38)] + PEAR, 20, "slate", w, sy=0.92)
    for s, l in ((1, "l"), (-1, "r")):
        lw, aw, fw = rigid("leg_" + l), "arm_" + l, "fore_" + l
        B.tube([(0.33 * s, 0, 0.72), (0.34 * s, 0, 0.45), (0.35 * s, 0, 0.12)], [0.27, 0.24, 0.20], "slate", lw, 8)
        foot = lambda z, k: [Vector((0.36 * s + math.sin(a) * 0.23 * k, -0.10 - math.cos(a) * 0.32 * k, z)) for a in (2 * math.pi * i / 14 for i in range(14))]
        B.loft([foot(0, 1), foot(0.09, 1), foot(0.16, 0.85), foot(0.20, 0.55), foot(0.21, 0.2)], "slate_l", lw, hard=(0,))

        def armw(v, i, s=s, aw=aw, fw=fw):
            t = smooth((v.x * s - v.z * 0.9 + 0.12) / 0.26)
            return {aw: 1 - t, fw: t}
        B.tube([(0.42 * s, 0, 1.36), (0.62 * s, 0, 1.24), (0.80 * s, -0.01, 1.06), (0.90 * s, -0.03, 0.90), (0.95 * s, -0.07, 0.62)],
               [0.17, 0.20, 0.185, 0.18, 0.15], "slate", armw, 8)
        B.ball((0.96 * s, -0.09, 0.50), (0.17, 0.20, 0.20), "slate_l", rigid(fw), 8, 6)
        B.ball((0.84 * s, -0.24, 0.52), (0.07, 0.10, 0.08), "slate_l", rigid(fw), 6, 4)
        # лямка по телу
        pts, nor = [], []
        for deg, z in fine(((150, 1.36), (100, 1.47), (52, 1.36), (40, 1.10), (62, 0.84), (110, 0.72), (150, 0.74)), 3):
            a = math.radians(deg) * s
            pts.append(pear(a, z, 0.0))
            nor.append(Vector((math.sin(a), -math.cos(a), 0.25)).normalized())
        B.tube(pts, None, "strap", rigid("body"), flat=(0.075, 0.055, nor))
        e = Vector((0.21 * s, -0.40, 1.88))
        B.ball(e + Vector((0, 0.035, -0.005)), (0.155, 0.10, 0.125), "maw", rigid("head"), 9, 6)
        B.eye(e + Vector((0, -0.025, 0)), 0.115, "eye_" + l, (-8 * s, 4), 0.36, color="g_yellow")
        B.lid(e + Vector((0, -0.025, 0)), 0.133, "lid_" + l, "slate_l", -8, -26 * s)
        B.brow((0.195 * s, -0.455, 2.035), 0.215, 0.076, -25 * s, "brow_" + l)
    # широкая пасть уголками вниз, нижняя губа вперёд, клыки снизу
    on = on_round(lambda a, z: line([(z1, r1) for r1, z1 in PEAR], z), 0.92)
    bot = [(-0.38, 1.455), (-0.22, 1.47), (0, 1.48), (0.22, 1.47), (0.38, 1.455)]
    B.maw(on, [(-0.38, 1.475), (-0.22, 1.60), (0, 1.63), (0.22, 1.60), (0.38, 1.475)], bot, "head", "jaw", [(x, 0.036, 0.07) for x in (-0.13, 0, 0.13)],
          [(-0.235, 0.062, 0.24), (-0.075, 0.04, 0.09), (0.075, 0.04, 0.09), (0.235, 0.062, 0.24)])
    B.tube([on(x, line(bot, x) - 0.03, 0.02) for x in (-0.40, -0.27, -0.13, 0, 0.13, 0.27, 0.40)], [0.03, 0.055, 0.062, 0.064, 0.062, 0.055, 0.03], "slate_l", rigid("jaw"), 7)
    # ведро
    M = Matrix.Translation((0, 0.70, 0.72)) @ Matrix.Rotation(math.radians(-13), 4, "X")
    bk = rigid("bucket")
    B.revolve([(0, 0), (0.33, 0), (0.45, 0.72), (0.52, 0.72), (0.52, 0.86), (0.43, 0.86), (0.42, 0.74), (0, 0.74)], 16,
              ["bucket_d", "bucket", "bucket_d", "bucket", "bucket", "bucket_d", "mud"], bk, M, hard=range(1, 7))
    for c, r, col in (((0.0, 0.0, 0.78), 0.41, "mud"), ((0.10, -0.02, 0.98), 0.22, "mud_l")):
        B.ball(M @ Vector(c), (r, r, r * 0.62), col, bk, 9, 6)
    body = B.make(who + ".Body", names)
    K = Shape()
    K.ball((0, -0.15, 2.72), 0.40, "mud", rigid("ball"), 9, 6)
    K.ball((0.10, -0.38, 2.88), (0.18, 0.16, 0.13), "mud_l", rigid("ball"), 7, 4)
    ball = K.make(who + ".MudBall", names)
    skin(arm, body, ball)

    P = lambda *k: list(k)
    both = lambda n, d: {n + "_l": d, n + "_r": d}

    def arms(pitch, out, fore):
        """Обе руки зеркально: наклон, отведение, локоть."""
        r = {}
        for s, l in ((1, "l"), (-1, "r")):
            r["arm_" + l] = {"pitch": pitch, "roll": [(f, v * s) for f, v in out]}
            r["fore_" + l] = {"pitch": fore}
        return r
    anims = {
        "idle": (72, {
            "body": {"s": P((0, 1), (36, 0.965), (72, 1)), "roll": P((0, 0), (18, 1.5), (54, -1.5), (72, 0))},
            "head": {"pitch": P((0, 0), (40, 4), (72, 0)), "yaw": P((0, 0), (16, 9), (30, 9), (50, -9), (72, 0))},
            **both("lid", {"pitch": P((0, 0), (40, 0), (44, 80), (48, 0), (72, 0))}),
            **arms(P((0, 0), (36, -6), (72, 0)), P((0, 0), (36, 5), (72, 0)), P((0, -8), (36, -16), (72, -8))),
            "bucket": {"roll": P((0, 0), (22, -2), (58, 2), (72, 0))},
        }),
        "move": (32, {
            "root": {"up": P((0, 0.05), (8, 0.02), (16, 0.05), (24, 0.02), (32, 0.05))},
            "body": {"roll": P((0, 0), (8, 8), (24, -8), (32, 0)), "yaw": P((0, 9), (16, -9), (32, 9)), "s": P((0, 0.95), (8, 1.04), (16, 0.95), (24, 1.04), (32, 0.95))},
            "head": {"roll": P((0, 0), (10, -6), (26, 6), (32, 0)), "yaw": P((0, -7), (16, 7), (32, -7))},
            "leg_l": {"pitch": P((0, -22), (16, 22), (32, -22)), "up": P((0, 0), (16, 0), (24, 0.12), (32, 0))},
            "leg_r": {"pitch": P((0, 22), (16, -22), (32, 22)), "up": P((0, 0), (8, 0.12), (16, 0), (32, 0))},
            "arm_l": {"pitch": P((0, 28), (16, -28), (32, 28)), "roll": P((0, 10), (16, 14), (32, 10))},
            "arm_r": {"pitch": P((0, -28), (16, 28), (32, -28)), "roll": P((0, -14), (16, -10), (32, -14))},
            "fore_l": {"pitch": P((0, -10), (18, -36), (32, -10))}, "fore_r": {"pitch": P((0, -36), (16, -10), (32, -36))},
            "bucket": {"roll": P((0, 3), (12, -6), (28, 6), (32, 3))},
        }),
        # полез за спину (10), поднял ком над головой (24), держит до 34, бросок — кадр 39
        "attack": (64, {
            "root": {"fwd": P((0, 0), (24, -0.06), (34, -0.12), (40, 0.16), (48, 0.14), (64, 0))},
            "body": {"pitch": P((0, 0), (10, 10), (24, -8), (34, -16), (40, 30), (64, 0)), "s": P((0, 1), (10, 0.92), (26, 1.05), (34, 1.0), (41, 0.88), (64, 1))},
            "head": {"pitch": P((0, 0), (10, 12), (24, -8), (34, 4), (40, -20), (64, 0))},
            **{"arm_" + l: {"pitch": P((0, 0), (10, -190), (24, -170), (34, -170), (40, -64), (64, 0)), "roll": P((0, 0), (10, -14 * k), (24, 31 * k), (34, 31 * k), (40, 22 * k), (64, 0)),
                            "up": P((0, 0), (10, 0), (24, 0.12), (34, 0.12), (42, 0), (64, 0)), "u": P((0, 1), (10, 1), (24, 1.2), (34, 1.2), (42, 1), (64, 1))} for l, k in (("l", 1), ("r", -1))},
            **{"fore_" + l: {"pitch": P((0, -8), (10, -50), (24, 3), (34, 3), (40, -4), (64, -8)), "roll": P((0, 0), (24, 3 * k), (34, 3 * k), (64, 0))} for l, k in (("l", 1), ("r", -1))},
            "ball": {"u": P((0, 0.01), (9, 0.01), (16, 1), (38, 1), (40, 0.01), (64, 0.01)), "fwd": P((0, -0.75), (24, 0), (34, 0), (38, 0.85), (41, -0.75), (64, -0.75)),
                     "up": P((0, -1.5), (10, -1.2), (24, 0.02), (37, 0.02), (41, -1.5), (64, -1.5))},
            **both("lid", {"pitch": P((0, 0), (12, -15), (34, -20), (42, 20), (64, 0))}),
            **both("brow", {"up": P((0, 0), (24, 0.03), (34, 0.03), (40, -0.03), (64, 0))}),
            "jaw": {"up": P((0, 0), (12, 0), (26, -0.17), (34, -0.13), (40, -0.20), (64, 0)), "fwd": P((0, 0), (26, 0.05), (40, 0.07), (64, 0))},
            "leg_l": {"pitch": P((0, 0), (34, 6), (40, -26), (50, -24), (64, 0))}, "leg_r": {"pitch": P((0, 0), (34, 4), (40, 18), (50, 16), (64, 0))},
            "bucket": {"roll": P((0, 0), (10, 8), (17, -6), (24, 0), (64, 0))},
        }),
        "hit": (16, {
            "body": {"pitch": P((0, 0), (3, -16), (9, 5), (16, 0)), "s": P((0, 1), (3, 0.86), (8, 1.06), (16, 1))},
            "head": {"pitch": P((0, 0), (5, -18), (11, 6), (16, 0))},
            **arms(P((0, 0), (4, -46), (16, 0)), P((0, 0), (4, 34), (16, 0)), P((0, -8), (4, -30), (16, -8))),
            **both("lid", {"pitch": P((0, 0), (3, 70), (9, 60), (16, 0))}),
            "jaw": {"up": P((0, 0), (3, -0.13), (16, 0))},
            "bucket": {"pitch": P((0, 0), (5, 10), (11, -5), (16, 0))},
        }),
        "stun": (48, {
            "body": {"roll": P((0, 0), (12, 7), (36, -7), (48, 0)), "pitch": P((0, 10), (24, 4), (48, 10)), "s": P((0, 0.93), (24, 0.90), (48, 0.93))},
            "head": {"roll": P((0, -9), (18, 13), (42, -13), (48, -9)), "pitch": P((0, 12), (12, 18), (36, 4), (48, 12))},
            **arms(P((0, -10), (24, -18), (48, -10)), P((0, 12), (24, 4), (48, 12)), P((0, 0), (24, -10), (48, 0))),
            **both("lid", {"pitch": P((0, -30), (24, -20), (48, -30))}),
            "jaw": {"up": P((0, -0.08), (24, -0.04), (48, -0.08)), "fwd": P((0, 0.04), (48, 0.04)), "side": P((0, 0), (12, 0.03), (36, -0.03), (48, 0))},
            **both("brow", {"up": P((0, 0.01), (24, 0.03), (48, 0.01))}),
            **dizzy(48, (("eye_l", 1), ("eye_r", -1)), 20),
            "bucket": {"roll": P((0, 4), (18, -7), (42, 7), (48, 4))},
        }),
        # качнулся и сел на ведро, лёг на спину
        "death": (44, {
            "root": {"pitch": P((0, 0), (8, 8), (24, -76), (29, -68), (34, -74), (44, -74)), "up": P((0, 0), (8, -0.03), (24, DIE), (29, DIE + 0.07), (44, DIE)), "fwd": P((0, 0), (24, 0.15), (44, 0.15))},
            "body": {"s": P((0, 1), (8, 1.05), (25, 0.86), (31, 1.04), (44, 0.96))},
            "head": {"pitch": P((0, 0), (8, 14), (26, 24), (34, -6), (44, 4))},
            **arms(P((0, 0), (8, -30), (24, -70), (44, -20)), P((0, 0), (12, 50), (26, 86), (44, 62)), P((0, -8), (24, -20), (44, 0))),
            "leg_l": {"pitch": P((0, 0), (22, -44), (30, 6), (44, -4))}, "leg_r": {"pitch": P((0, 0), (24, -36), (33, 8), (44, -2))},
            **both("lid", {"pitch": P((0, 0), (8, -25), (30, 95), (44, 114))}),
            "jaw": {"up": P((0, 0), (8, -0.10), (26, -0.04), (44, -0.08))},
            "bucket": {"fwd": P((0, 0), (16, 0), (24, 0.33), (31, 0), (44, 0.18))},
        }),
    }
    make_actions(who, arm, anims, rest={"ball": {"u": 0.01, "fwd": -0.75, "up": -1.5}, "fore_l": {"pitch": -8}, "fore_r": {"pitch": -8}})


# ================================================================== Вьюколаец
COL_H = 1.36


def vyuk():
    who = "Vyukolaec"
    C0 = Vector((0, 0, COL_H + 0.60))
    prof = fine([(0.34, -0.58), (0.62, -0.42), (0.76, -0.12), (0.76, 0.16), (0.62, 0.42), (0.38, 0.57), (0.16, 0.55)])
    lobe = lambda a: 0.935 + 0.065 * math.cos(8 * a)
    on = on_round(lambda a, z: line([(q, r) for r, q in prof[:-2]], z - C0.z) * lobe(a))
    eye = lambda s: on(0.27 * s, 2.19, 0.045)
    cheek = lambda s: Vector((0.56 * s, -0.34, 1.64))
    m0 = Vector((0, -0.70, 1.88))
    horn_end = Vector((0.0, -1.36, 1.72))
    bones = [("root", (0, 0, 0), None), ("body", (0, 0, COL_H), "root"), ("top", C0, "body"), ("horn", m0, "top"), ("bell", horn_end, "horn"),
             ("cheek_l", (0.48, -0.29, 1.67), "top"), ("cheek_r", (-0.48, -0.29, 1.67), "top"), ("mouth", on(0, 1.86, 0.045), "top"), ("glow", on(0, 1.86, 0.045), "top"),
             ("eye_l", eye(1), "top"), ("eye_r", eye(-1), "top"), ("lid_l", eye(1), "top"), ("lid_r", eye(-1), "top"),
             ("brow_l", eye(1) + Vector((0, -0.05, 0.2)), "top"), ("brow_r", eye(-1) + Vector((0, -0.05, 0.2)), "top"),
             ("leaf_l", (0.05, 0, 2.66), "top"), ("leaf_r", (-0.05, 0, 2.66), "top"),
             ("arm_l", (0.68, -0.02, 1.90), "body"), ("arm_r", (-0.68, -0.02, 1.90), "body")]
    arm = armature(who, bones)
    names = [b[0] for b in bones]
    B = Shape()

    def w(v, i):
        t = smooth((v.z - COL_H - 0.08) / 0.34)
        return {"top": t, "body": 1 - t}
    # тыква: 8 долек, приплюснута, ямка сверху
    n = 40
    rows = []
    for r, z in prof:
        rows.append([C0 + Vector((math.sin(a) * r * k, -math.cos(a) * r * k, z)) for a, k in
                     ((2 * math.pi * i / n, 0.935 + 0.065 * math.cos(2 * math.pi * i / 5)) for i in range(n))])
    vs = [p for r in rows for p in r]
    fs, cs = [], []
    for q in range(len(rows) - 1):
        for i in range(n):
            j = (i + 1) % n
            fs.append((q * n + i, q * n + j, (q + 1) * n + j, (q + 1) * n + i))
            cs.append("pumpkin")
    fs += [tuple(reversed(range(n))), tuple(range((len(rows) - 1) * n, len(rows) * n))]
    cs += ["pumpkin_d", "pumpkin_d"]
    B.add(vs, fs, cs, w)
    B.tube([(0, 0, 2.48), (0.01, 0.02, 2.66), (0.06, 0.05, 2.80), (0.15, 0.05, 2.88)], [0.12, 0.085, 0.07, 0.075], "stem", rigid("top"), 6)
    for s, l in ((1, "l"), (-1, "r")):
        # лист: согнутая пластина, свисает набок
        rr = []
        for x, hw, z in ((0.05, 0.03, 0.0), (0.20, 0.17, 0.09), (0.40, 0.20, 0.09), (0.58, 0.12, 0.0), (0.70, 0.02, -0.10)):
            rr.append([Vector((x * s, y, 2.64 + z + dz_)) for y, dz_ in ((-hw, 0.03), (0, -0.01), (hw, 0.03), (hw, 0.06), (0, 0.025), (-hw, 0.06))])
        B.loft([[Vector(q) for q in zip(*[iter(c)] * 3)] for c in fine([tuple(x for v in ring for x in v) for ring in rr])], "leaf", rigid("leaf_" + l), lines=(0, 2, 3, 5))
        e = eye(s)
        # прорезь: тёмный срез, рыжий свет (кость lid) и раскалённая середина (кость eye)
        t, b = [(0.09, 2.11), (0.44, 2.37)], [(0.09, 2.09), (0.25, 2.05), (0.44, 2.21)]
        for k, out, col, bone in ((1.2, 0.012, "carve", "top"), (1.0, 0.028, "g_orange", "lid_" + l), (0.8, 0.045, "g_hot", "eye_" + l)):
            t1, b1 = ([((0.27 + (x - 0.27) * k) * s, 2.18 + (z - 2.18) * k) for x, z in h][::s] for h in (t, b))
            B.patch(on, t1, b1, out, col, lambda q, bone=bone: {bone: 1}, rows=4, cols=8)
        B.brow(on(0.27 * s, 2.36, 0.05), 0.24, 0.05, -36 * s, "brow_" + l, "stem")
        B.ball(cheek(s), (0.17, 0.17, 0.16), "cheek", rigid("cheek_" + l), 10, 6)
        B.tube([(0.66 * s, -0.02, 1.92), (0.90 * s, -0.12, 1.80), (0.86 * s, -0.30, 1.52), (0.58 * s, -0.42, 1.42)], [0.075, 0.07, 0.065, 0.06], "leaf", rigid("arm_" + l), 6)
        B.ball((0.53 * s, -0.44, 1.40), (0.13, 0.10, 0.085), "leaf", rigid("arm_" + l), 7, 5)
    # резной рот вокруг рожка: зубы — невырезанная тыква
    t = [(-0.52, 2.06), (-0.26, 1.985), (0, 1.97), (0.26, 1.985), (0.52, 2.06)]
    b = [(-0.52, 2.03), (-0.34, 1.76), (0, 1.62), (0.34, 1.76), (0.52, 2.03)]
    for k, out, col, bone in ((1.12, 0.012, "carve", "top"), (1.0, 0.028, "g_orange", "glow"), (0.8, 0.045, "g_hot", "mouth")):
        B.patch(on, *([(x * k, 1.86 + (z - 1.86) * k) for x, z in h] for h in (t, b)), out, col, lambda q, bone=bone: {bone: 1}, rows=5)
    for x, h in ((-0.37, -0.12), (-0.22, -0.13), (0.22, -0.13), (0.37, -0.12), (-0.30, 0.14), (-0.15, 0.13), (0, 0.13), (0.15, 0.13), (0.30, 0.14)):
        B.tooth(on(x, line(t if h < 0 else b, x) - math.copysign(0.02, h), 0.05), 0.055, h, "top", "pumpkin")
    # витой рожок: из губ вперёд, петля, раструб. Отдельный предмет: в игре отлетает вместе с колонной
    N = Shape()
    R0 = 0.21
    pts, rad = [m0 + Vector((0, 0.10, 0)), m0 + Vector((0, -0.10, 0))], [0.05, 0.055]
    cc = m0 + Vector((R0, -0.24, 0))
    turns = 20
    for k in range(turns + 1):
        a = math.pi + 2 * math.pi * k / turns
        lift = 0.10 * (1 + math.cos(a)) - 0.20 * k / turns
        pts.append(cc + Vector((math.cos(a) * R0, math.sin(a) * R0, lift)))
        rad.append(0.058 + 0.028 * k / turns)
    pts += [horn_end + Vector((0, 0.17, 0)), horn_end + Vector((0, 0.02, 0.02))]
    rad += [0.095, 0.12]
    base = len(pts)

    def hw(v, i):
        t = smooth((-(v.y) - 1.08) / 0.2) if v.x < 0.13 else 0
        return {"bell": t, "horn": 1 - t}
    N.tube(pts, rad, "horn", hw, 8, k=1)
    d = Vector((0, -1, 0.42)).normalized()
    M = basis(horn_end + Vector((0, 0.03, 0.02)), d)
    N.revolve([(0, -0.02), (0.115, -0.02), (0.125, 0.05), (0.155, 0.12), (0.21, 0.19), (0.27, 0.23), (0.31, 0.24), (0.30, 0.28), (0.24, 0.26), (0.16, 0.18), (0.11, 0.10), (0, 0.06)], 20,
              ["horn"] * 8 + ["horn_d"] * 3, rigid("bell"), M, hard=(6, 7, 8))
    N.revolve([(0.05, -0.05), (0.105, -0.05), (0.105, 0.05), (0.05, 0.05)], 14, "horn_d", rigid("horn"), basis(m0 + Vector((0, -0.06, 0)), (0, -1, 0)), closed=True, hard=range(4))
    skin(arm, B.make(who + ".Pumpkin", names), N.make(who + ".Horn", names))

    # колонна: отдельный предмет, не на костях
    K = Shape()

    def box(hw0, hw1, z0, z1, col):
        q = lambda h, z: [Vector((x * h, y * h, z)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        K.loft([q(hw0, z0), q(hw1, z1)], col, rigid("x"), lines=range(4))
    box(0.56, 0.56, 0.0, 0.17, "marble")
    box(0.46, 0.40, 0.17, 0.27, "marble_d")
    # ствол кольцами: тень в складках лежит только у концов
    shaft = [(0.36 - 0.03 * k, 0.27 + (COL_H - 0.52) * k) for k in (0, 0.12, 0.3, 0.5, 0.7, 0.88, 1)]
    K.loft([[Vector((x * h, y * h, z)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for h, z in shaft], "marble", rigid("x"), lines=range(4))
    box(0.40, 0.46, COL_H - 0.25, COL_H - 0.16, "marble_d")
    box(0.56, 0.56, COL_H - 0.16, COL_H, "marble")
    vine = []
    for k in range(15):
        a = 2 * math.pi * k / 8
        r = 0.40 / max(abs(math.sin(a)), abs(math.cos(a)))
        vine.append(Vector((math.sin(a) * r, -math.cos(a) * r, 0.30 + 0.82 * k / 14)))
    K.tube(vine, [0.03] + [0.062] * 13 + [0.05], "leaf", rigid("x"), 5)
    K.make(who + ".Column")

    P = lambda *k: list(k)
    both = lambda n, d: {n + "_l": d, n + "_r": d}
    mir = lambda n, ch, keys: {n + "_l": {ch: keys}, n + "_r": {ch: [(f, -v) for f, v in keys]}}
    anims = {
        # сторожит: надувается, глаза то щурятся, то вспыхивают
        "idle": (90, {
            "body": {"s": P((0, 1), (40, 1.045), (90, 1)), "roll": P((0, 0), (24, 1.5), (68, -1.5), (90, 0))},
            "top": {"pitch": P((0, 0), (50, 5), (66, 5), (74, -3), (90, 0))},
            "horn": {"pitch": P((0, 0), (52, 5), (74, -6), (90, 0))},
            "bell": {"u": P((0, 1), (40, 0.93), (90, 1))},
            **both("cheek", {"u": P((0, 1), (40, 1.18), (66, 0.95), (90, 1))}),
            **both("lid", {"sz": P((0, 1), (50, 0.72), (66, 0.72), (74, 1.08), (90, 1))}),
            **both("eye", {"u": P((0, 0.5), (50, 0.35), (66, 0.35), (74, 0.68), (90, 0.5))}),
            **mir("leaf", "roll", P((0, 0), (44, 7), (76, -6), (90, 0))),
        }),
        # вдох: щёки шаром, откинулся (16-26), выстрел — кадр 30
        "attack": (52, {
            "body": {"s": P((0, 1), (16, 1.10), (26, 1.13), (31, 0.80), (38, 1.05), (52, 1)), "pitch": P((0, 0), (16, -8), (26, -11), (31, 9), (52, 0))},
            "top": {"pitch": P((0, 0), (16, -12), (26, -15), (31, 13), (39, -3), (52, 0)), "u": P((0, 1), (16, 1.06), (26, 1.09), (31, 0.97), (52, 1))},
            "horn": {"pitch": P((0, 0), (18, 14), (26, 16), (31, -8), (52, 0)), "sy": P((0, 1), (18, 0.80), (26, 0.76), (31, 1.22), (38, 0.96), (52, 1))},
            "bell": {"u": P((0, 1), (18, 0.72), (27, 0.68), (31, 1.45), (38, 0.94), (52, 1))},
            **both("cheek", {"u": P((0, 1), (16, 1.36), (26, 1.48), (31, 0.70), (52, 1))}),
            **both("lid", {"sz": P((0, 1), (16, 1.10), (26, 1.12), (32, 0.7), (52, 1))}),
            **both("eye", {"u": P((0, 0.5), (16, 1.0), (26, 1.22), (30, 1.22), (36, 0.4), (52, 0.5))}),
            "mouth": {"sx": P((0, 0.8), (16, 1.0), (26, 1.15), (30, 1.15), (36, 0.7), (52, 0.8)), "sz": P((0, 0.5), (16, 0.95), (26, 1.18), (30, 1.18), (36, 0.4), (52, 0.5))},
            **both("brow", {"up": P((0, 0), (16, 0.02), (26, 0.03), (31, -0.03), (52, 0))}),
            **mir("leaf", "roll", P((0, 0), (16, -14), (26, -18), (32, 34), (40, -8), (52, 0))),
            **mir("arm", "roll", P((0, 0), (20, 5), (31, -5), (52, 0))),
        }),
        "hit": (16, {
            "body": {"s": P((0, 1), (3, 0.82), (8, 1.08), (16, 1)), "roll": P((0, 0), (3, 7), (9, -4), (16, 0))},
            "top": {"pitch": P((0, 0), (4, -14), (10, 5), (16, 0))},
            "horn": {"yaw": P((0, 0), (4, 18), (10, -9), (16, 0))},
            **both("lid", {"sz": P((0, 1), (3, 0.35), (9, 0.45), (16, 1))}),
            **both("eye", {"u": P((0, 0.5), (3, 0.2), (16, 0.5))}),
            **both("cheek", {"u": P((0, 1), (3, 0.75), (8, 1.2), (16, 1))}),
            **mir("leaf", "roll", P((0, 0), (4, 26), (10, -10), (16, 0))),
        }),
        "stun": (48, {
            "body": {"roll": P((0, 0), (12, 6), (36, -6), (48, 0)), "s": P((0, 0.93), (24, 0.90), (48, 0.93))},
            "top": {"roll": P((0, -6), (18, 9), (42, -9), (48, -6)), "pitch": P((0, 6), (12, 11), (36, 1), (48, 6))},
            "horn": {"pitch": P((0, 20), (24, 26), (48, 20)), "yaw": P((0, 0), (14, 12), (38, -12), (48, 0))},
            "bell": {"u": P((0, 0.85), (24, 0.92), (48, 0.85))},
            **both("cheek", {"u": P((0, 0.75), (24, 0.82), (48, 0.75))}),
            **both("lid", {"sz": P((0, 1.06), (24, 0.95), (48, 1.06))}),
            **both("brow", {"up": P((0, 0.01), (24, 0.03), (48, 0.01))}),
            **mir("leaf", "roll", P((0, 26), (24, 34), (48, 26))),
            **{"eye_" + l: {"u": P((0, 0.4), (48, 0.4)), "side": P((0, 0), (12, 0.07 * k), (36, -0.07 * k), (48, 0)), "up": P((0, 0.05), (24, -0.05), (48, 0.05))} for l, k in (("l", 1), ("r", -1))},
        }),
        # без колонны: скачет. В полёте с 5-го по 15-й кадр, как у Бубулайца
        "move": (24, {
            "root": {"up": P((0, 0), (5, 0, "arc"), (10, 0.38), (15, 0, "arc"), (24, 0))},
            "body": {"s": P((0, 0.90), (4, 0.76), (9, 1.16), (17, 0.78), (24, 0.90)), "pitch": P((0, 0), (5, 10), (11, -6), (17, 6), (24, 0))},
            "top": {"pitch": P((0, 0), (5, 8), (11, -10), (18, 8), (24, 0))},
            **both("cheek", {"u": P((0, 1), (5, 0.85), (11, 1.2), (18, 0.9), (24, 1))}),
            **both("lid", {"sz": P((0, 0.85), (10, 1.1), (18, 0.7), (24, 0.85))}),
            **both("eye", {"u": P((0, 0.7), (10, 0.95), (18, 0.6), (24, 0.7))}),
            "mouth": {"sz": P((0, 0.7), (10, 1.1), (17, 0.5), (24, 0.7))}, "glow": {"sz": P((0, 0.9), (10, 1.15), (17, 0.75), (24, 0.9))},
            **mir("leaf", "roll", P((0, 0), (5, -14), (11, 30), (18, -16), (24, 0))),
            **mir("arm", "roll", P((0, 10), (10, 55), (18, 0), (24, 10))),
        }),
        # укус с прыжка: присел и распахнул пасть (12-18), клац — кадр 24
        "bite": (44, {
            "root": {"up": P((0, 0), (18, 0, "arc"), (21, 0.30), (24, 0, "arc"), (44, 0))},
            "body": {"s": P((0, 1), (12, 0.74), (18, 0.70), (22, 1.20), (26, 0.72), (44, 1)), "pitch": P((0, 0), (12, -14), (18, -18), (24, 22), (31, 10), (44, 0))},
            "top": {"pitch": P((0, 0), (12, -16), (19, -22), (24, 20), (31, 6), (44, 0))},
            "mouth": {"sx": P((0, 0.8), (12, 1.15), (21, 1.25), (24, 1.0), (44, 0.8)), "sz": P((0, 0.5), (12, 1.3), (21, 1.5), (24, 0.15), (32, 0.3), (44, 0.5))},
            "glow": {"sx": P((0, 1), (12, 1.1), (21, 1.15), (24, 1), (44, 1)), "sz": P((0, 1), (12, 1.35), (21, 1.5), (24, 0.4), (32, 0.6), (44, 1))},
            **both("lid", {"sz": P((0, 1), (12, 0.75), (20, 1.2), (25, 0.5), (44, 1))}),
            **both("eye", {"u": P((0, 0.5), (12, 1.0), (21, 1.2), (26, 0.4), (44, 0.5))}),
            **both("brow", {"up": P((0, 0), (12, -0.03), (21, 0.03), (26, -0.03), (44, 0))}),
            **mir("leaf", "roll", P((0, 0), (14, -20), (21, 38), (27, -12), (44, 0))),
            **mir("arm", "roll", P((0, 0), (14, -10), (21, 70), (27, 10), (44, 0))),
        }),
        # сдулся как шарик и обмяк на колонне
        "death": (46, {
            "body": {"sz": P((0, 1), (7, 1.12), (22, 0.50), (28, 0.60), (46, 0.52)), "sx": P((0, 1), (7, 1.08), (22, 1.10), (46, 1.12)), "sy": P((0, 1), (7, 1.08), (22, 1.06), (46, 1.08)),
                     "roll": P((0, 0), (10, 10), (16, -10), (24, 5), (46, 0))},
            "top": {"pitch": P((0, 0), (7, -12), (24, 14), (46, 18))},
            "horn": {"pitch": P((0, 0), (7, -20), (24, 30), (30, 22), (46, 34)), "yaw": P((0, 0), (10, -22), (16, 22), (24, -8), (46, 0))},
            "bell": {"u": P((0, 1), (9, 1.4), (24, 0.7), (46, 0.75))},
            **both("cheek", {"u": P((0, 1), (7, 1.5), (22, 0.55), (46, 0.6))}),
            # свет гаснет: огонь уходит внутрь, остаются тёмные прорези
            "glow": {"sz": P((0, 1), (7, 1.05), (30, 0.3), (46, 0.3)), "fwd": P((0, 0), (22, 0), (34, -0.12), (46, -0.12))},
            **both("lid", {"sz": P((0, 1), (7, 1.1), (30, 0.3), (46, 0.3)), "fwd": P((0, 0), (22, 0), (34, -0.12), (46, -0.12))}),
            **both("eye", {"u": P((0, 0.5), (7, 0.9), (24, 0.1), (46, 0.1)), "fwd": P((0, 0), (22, 0), (34, -0.12), (46, -0.12))}),
            "mouth": {"sx": P((0, 0.8), (7, 1), (24, 0.1), (46, 0.1)), "sz": P((0, 0.5), (7, 0.9), (24, 0.1), (46, 0.1)), "fwd": P((0, 0), (22, 0), (34, -0.12), (46, -0.12))},
            **mir("leaf", "roll", P((0, 0), (8, -22), (24, 30), (46, 24))),
            **mir("arm", "roll", P((0, 0), (10, 40), (26, 6), (46, 10))),
        }),
    }
    make_actions(who, arm, anims, rest={"eye_l": {"u": 0.5}, "eye_r": {"u": 0.5}} | {"mouth": {"sx": 0.8, "sz": 0.5}})


# ================================================================== выгрузка
def outline_of(objs, name):
    """Копия с усреднёнными нормалями и слитыми вершинами: по ней рисуется белый контур."""
    copies = []
    for o in objs:
        c = o.copy()
        c.data = o.data.copy()
        bpy.context.scene.collection.objects.link(c)
        copies.append(c)
    if len(copies) > 1:
        with bpy.context.temp_override(active_object=copies[0], object=copies[0], selected_objects=copies, selected_editable_objects=copies):
            bpy.ops.object.join()
    ob = copies[0]
    ob.name = ob.data.name = name
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    for e in bm.edges:
        e.smooth = True
    for f in bm.faces:
        f.smooth = True
        f.material_index = 0
    bm.to_mesh(me)
    bm.free()
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    me.materials.clear()
    me.materials.append(bpy.data.materials.get("garden_outline") or bpy.data.materials.new("garden_outline"))
    return ob


def gradient_uv(objs):
    """Вторая развёртка, как у героя: по высоте модели низ — 0.35 (ниже слишком синё), верх — 1. По ней ложится градиент материала.
    Колонна считается отдельно: без неё тыква остаётся со своим полным градиентом."""
    for part in ([o for o in objs if o.name == "Column"], [o for o in objs if o.name != "Column"]):
        zs = [(o.matrix_world @ v.co).z for o in part for v in o.data.vertices]
        if not zs:
            continue
        lo, size = min(zs), max(zs) - min(zs)
        flat = {cell_uv(n) for n in FACE_COLORS}
        for o in part:
            me = o.data
            me.uv_layers.new(name="gradient")
            uv, gr = me.uv_layers[0], me.uv_layers["gradient"]
            for li, loop in enumerate(me.loops):
                q = uv.data[li].uv
                face = any(abs(q.x - a) + abs(q.y - b) < 0.01 for a, b in flat)
                h = ((o.matrix_world @ me.vertices[loop.vertex_index].co).z - lo) / size
                gr.data[li].uv = (0.5, 0.6 if face else 0.35 + 0.65 * h)


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def export(who):
    bpy.ops.wm.open_mainfile(filepath=BLEND)
    pre = who + "."
    for o in list(bpy.data.objects):
        if not o.name.startswith(pre):
            bpy.data.objects.remove(o)
    for a in list(bpy.data.actions):
        if a.name.startswith(pre):
            a.name = a.name[len(pre):]
        else:
            bpy.data.actions.remove(a)
    for o in list(bpy.data.objects):
        o.hide_render = False
        o.hide_set(False)
        o.name = o.name[len(pre):]
        o.data.name = o.name
    arm = bpy.data.objects["root"]
    arm.location = (0, 0, 0)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    total = {o.name: tris(o) for o in meshes}
    skinned = [o for o in meshes if o.find_armature() and o.name != "JellyBack"]
    gradient_uv(meshes)
    if skinned:
        outline_of([o for o in skinned if o.name != "Horn"], "Outline")
        if "Horn" in total:
            outline_of([bpy.data.objects["Horn"]], "Horn_outline")
    for o in meshes:
        if o not in skinned and o.name != "JellyBack":
            if o.parent is None:
                o.location = (0, 0, 0)
            c = outline_of([o], o.name + "_outline")
            c.parent, c.parent_type, c.parent_bone = o, "OBJECT", ""
            c.matrix_parent_inverse = Matrix.Identity(4)
            c.matrix_basis = Matrix.Identity(4)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT, who + ".glb"), export_format="GLB", use_selection=False, export_yup=True, export_apply=False,
        export_texcoords=True, export_normals=True, export_materials="EXPORT", export_image_format="NONE", export_skins=True,
        export_def_bones=True, export_rest_position_armature=True, export_animations=True, export_animation_mode="ACTIONS",
        export_force_sampling=True, export_frame_range=False, export_anim_slide_to_zero=False, export_reset_pose_bones=True,
        export_anim_single_armature=True, export_optimize_animation_size=False)
    print("EXPORTED", who, "tris", total, "actions", {a.name: int(a.frame_end) for a in bpy.data.actions})
    write_import(who)


def write_import(who):
    p = os.path.join(OUT, who + ".glb.import")
    if os.path.exists(p):
        return
    mats = {"garden": RES + "garden_palette.tres", "garden_jelly": RES + "garden_jelly.tres", "garden_glow": RES + "garden_glow.tres",
            "garden_outline": "res://assets/_master/x-ray_mat.tres", "monstr": "res://assets/_master/MasterPalette.tres"}
    sub = '"animations": {\n' + ",\n".join('"%s": {\n"settings/loop_mode": 1\n}' % n for n in LOOPS) + '\n},\n"materials": {\n' + ",\n".join(
        '"%s": {\n"use_external/enabled": true,\n"use_external/fallback_path": "%s",\n"use_external/path": "%s"\n}' % (m, q, q) for m, q in mats.items()) + "\n}"
    open(p, "w", encoding="utf-8", newline="\n").write(
        '[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[deps]\n\nsource_file="%s%s.glb"\n\n[params]\n\n'
        'meshes/ensure_tangents=false\nmeshes/generate_lods=false\nanimation/import=true\nanimation/fps=30\n_subresources={\n%s\n}\n' % (RES, who, sub))


def build():
    reset_scene()
    write_palette()
    blob("Bubulaec", 1.0, True)
    blob("Bubulek", 0.45, False)
    armored()
    shmyak()
    vyuk()
    for who, x in zip(MONSTERS, (-4.6, -3.0, -1.2, 1.4, 4.2)):
        col = bpy.data.collections.new(who)
        bpy.context.scene.collection.children.link(col)
        for o in list(bpy.data.objects):
            if o.name.startswith(who + "."):
                for c in list(o.users_collection):
                    c.objects.unlink(o)
                col.objects.link(o)
                if o.parent is None:
                    o.location.x += x
                if o.name.endswith("_cracked"):
                    o.hide_set(True)
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 0, 60
    sc.frame_set(0)
    bpy.ops.outliner.orphans_purge(do_recursive=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=BLEND, relative_remap=True)


if __name__ == "__main__":
    if "--export" not in sys.argv:
        build()
    for m in MONSTERS:
        export(m)
