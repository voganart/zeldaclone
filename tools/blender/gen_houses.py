# Домики деревни для «Руин Зари» (уровень 1): 5 развалин, 3 стыкуемых куска, мелочи и 3 готовые композиции.
# Запуск: blender.exe -b --factory-startup -P tools/blender/gen_houses.py
# Пишет assets/models/environment/houses/houses_kit.glb и сцены House_*, Prop_*, Set_*, showcase. Потом нужен импорт Godot.
# Сцены пишутся заново при каждом запуске: своё собирать в отдельных сценах, а не править эти.
# Кирпичики (Kit, slab, tube) — из gen_hub.py, оси Godot (x вправо, y вверх, z к зрителю), вход домиков +Z.
# Материалы — общие с руинами: Mat_ruins_stone и Mat_ruins_props (цвет лежит в вершинах).
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, "gen_hub.py"), encoding="utf-8") as src:
    exec(compile(src.read().split("\n# ------------------------------------------------------------------ scenes")[0], "gen_hub.py", "exec"))

OUT = os.path.join(ROOT, "assets", "models", "environment", "houses")
RES = "res://assets/models/environment/houses"
MATERIALS = {"GardenPalette": ("RuinProps", "res://assets/models/environment/ruins/materials/Mat_ruins_props.tres"),
             "GardenStone": ("RuinStone", "res://assets/models/environment/ruins/materials/Mat_ruins_stone.tres"),
             "GardenGlow": ("RuinGlow", "res://assets/models/environment/hub/materials/Mat_hub_glow.tres")}
# Ржавчина и глина — те же цвета, что у шестерёнок и горшков gen_ruins.py
C.update(rust=(0.44, 0.2, 0.08), rust_light=(0.55, 0.3, 0.13), rust_dark=(0.3, 0.14, 0.08), brass=(0.74, 0.52, 0.2), pot=(0.7, 0.38, 0.22), pot_dark=(0.55, 0.26, 0.16),
         pot_pale=(0.76, 0.6, 0.42), grey_wood=(0.62, 0.55, 0.45), grey_wood_dark=(0.47, 0.4, 0.33), paper=(0.95, 0.91, 0.8), ink=(0.3, 0.26, 0.24), vabo=(0.35, 0.8, 0.82),
         iron=(0.45, 0.47, 0.49), iron_light=(0.6, 0.62, 0.63), iron_dark=(0.24, 0.25, 0.28))
F = 0.23  # верх пола
AXES = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # Godot -> Blender
HubKit = Kit
CELLS = {}


class Kit(HubKit):
    """Как в хабе, но цвет палитры пишется в вершины и есть местная система координат."""
    xf = Matrix.Identity(4)

    def __init__(self, name):
        super().__init__(name)
        self.cloth = set()  # полотно из двух слоёв: стороны заданы вручную

    def at(self, x=0.0, y=0.0, z=0.0, yaw=0.0, scale=1.0, pitch=0.0, roll=0.0):
        self.xf = (Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(yaw), 4, "Y") @ Matrix.Rotation(math.radians(pitch), 4, "X")
                   @ Matrix.Rotation(math.radians(roll), 4, "Z") @ Matrix.Scale(scale, 4))

    def v(self, x, y, z):
        return self.bm.verts.new(P(*(self.xf @ Vector((x, y, z)))))

    def face(self, pts, color, mat="GardenPalette", smooth=False, uvs=None):
        return super().face([p if isinstance(p, bmesh.types.BMVert) else self.v(*p) for p in pts], color, mat, smooth, uvs)

    def box(self, c, size, color, mat="GardenPalette", bevel=0.0, rot=(0, 0, 0), jitter=0.0):
        m = (AXES @ self.xf @ AXES.inverted() @ Matrix.Translation(P(*c)) @ Matrix.Rotation(math.radians(rot[1]), 4, "Z")
             @ Matrix.Rotation(math.radians(rot[0]), 4, "X") @ Matrix.Rotation(-math.radians(rot[2]), 4, "Y") @ Matrix.Diagonal((size[0], size[2], size[1], 1)))
        vs = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)["verts"]
        faces = {f for v in vs for f in v.link_faces}
        if bevel:
            res = bmesh.ops.bevel(self.bm, geom=list({e for v in vs for e in v.link_edges}), offset=min(bevel, min(size) * 0.3), segments=1, affect="EDGES", profile=0.5)
            faces = {f for f in faces if f.is_valid} | set(res["faces"]) | {f for v in res["verts"] for f in v.link_faces}
        self.paint(faces, color, mat)

    def lathe(self, prof, n, color, mat="GardenPalette", center=(0, 0, 0), smooth=True, cap=True, a0=0.0, colors=None, wob=0.0):
        """Донышко закрыто: колёса и горшки лежат на боку, их видно снизу"""
        rings = super().lathe(prof, n, color, mat, center, smooth, cap, a0, colors, wob)
        if cap:
            self.face(list(rings[0]), colors[0] if colors else color, mat)
        return rings

    def done(self, collection, weld=False):
        """Нормали наружу у каждой детали отдельно, пока детали не склеены. Плоские листы (ткань, листья) двусторонние, их не трогаем."""
        self.bm.normal_update()
        seen, flipped, sheets = set(), 0, 0
        for start in self.bm.faces:
            if start in seen:
                continue
            part, todo = [], [start]
            seen.add(start)
            while todo:
                f = todo.pop()
                part.append(f)
                for e in f.edges:
                    for g in e.link_faces:
                        if g not in seen:
                            seen.add(g)
                            todo.append(g)
            border = sum(1 for f in part for e in f.edges if len(e.link_faces) == 1)
            if border > len(part) or start in self.cloth:
                sheets += 1
                continue
            before = [f.normal.copy() for f in part]
            bmesh.ops.recalc_face_normals(self.bm, faces=part)
            verts = {v for f in part for v in f.verts}
            mid = sum((v.co for v in verts), Vector()) / len(verts)
            if sum(f.normal.dot(f.calc_center_median() - mid) * f.calc_area() for f in part) < 0:
                bmesh.ops.reverse_faces(self.bm, faces=part)
            flipped += sum(1 for f, n in zip(part, before) if f.normal.dot(n) < 0)
        print("NORMALS %-18s flipped %d, sheets %d" % (self.name, flipped, sheets))
        return super().done(collection, weld=False)

    def paint(self, faces, color, mat, smooth=False, uvs=None):
        super().paint(faces, "husk" if mat == "GardenPalette" else color, mat, smooth, uvs)
        if mat == "GardenPalette":
            rgb = C[color] if len(C[color]) == 3 else CELLS[C[color]]
            for f in faces:
                for l in f.loops:
                    s = l[self.col][0]  # тень умножается в линейном цвете, как в палитровом материале
                    l[self.col] = (*(to_srgb(to_linear(c) * s) for c in rgb), 1.0)


def to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def to_srgb(c):
    return c * 12.92 if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


# ================================================================ общие части
def gear(k, c, r, teeth, thick, color, axis="y", hole=0.3, phase=0.0, spokes=0, tooth=0.17):
    """Шестерёнка: кольцо с зубьями, при spokes — ступица со спицами. axis — ось вращения."""
    x, y, z = c
    put = {"y": lambda u, v, w: (x + u, y + w, z + v), "z": lambda u, v, w: (x + u, y + v, z + w), "x": lambda u, v, w: (x + w, y + v, z + u)}[axis]
    n = teeth * 4
    inner = r * (0.66 if spokes else hole)
    ring = []
    for i in range(n):
        a = (i + (0.25 if i % 4 in (0, 2) else -0.25) * (1 if i % 4 < 2 else -1)) / n * TAU + phase
        q = r if i % 4 in (1, 2) else r * (1 - tooth)
        ca, sa = math.cos(a), math.sin(a)
        ring.append([k.v(*put(ca * d, sa * d, w)) for d, w in ((q, -thick / 2), (q, thick / 2), (inner, thick / 2), (inner, -thick / 2))])
    for a, b in zip(ring, ring[1:] + ring[:1]):
        for q in range(4):
            k.face([a[q], b[q], b[(q + 1) % 4], a[(q + 1) % 4]], color)
    if spokes:
        for i in range(spokes):
            a = i / spokes * TAU + phase + 0.2
            ca, sa = math.cos(a), math.sin(a)
            u = lambda d, s, w: put(ca * d - sa * s, sa * d + ca * s, w)
            lo, hi = [[k.v(*u(d, s, w * thick * 0.35)) for d, s in ((r * 0.1, -r * 0.06), (r * 0.7, -r * 0.05), (r * 0.7, r * 0.05), (r * 0.1, r * 0.06))] for w in (-1, 1)]
            k.face(lo, color)
            k.face(hi[::-1], color)
            for q in range(4):
                k.face([lo[q], hi[q], hi[(q + 1) % 4], lo[(q + 1) % 4]], color)
        lo, hi = [[k.v(*put(math.cos(i / 8 * TAU) * r * 0.2, math.sin(i / 8 * TAU) * r * 0.2, w * thick * 0.75)) for i in range(8)] for w in (-1, 1)]
        k.face(lo, color)
        k.face(hi[::-1], color)
        for q in range(8):
            k.face([lo[q], hi[q], hi[(q + 1) % 8], lo[(q + 1) % 8]], color)


def stones(k, spots, rnd, at, side=False, thick=0.42, h=0.25):
    """Камни кладки там, где отвалилась штукатурка: (вдоль стены, высота, ширина)"""
    for u, y, w in spots:
        c = (at, y, u) if side else (u, y, at)
        k.box(c, (thick, h, w) if side else (w, h, thick), "husk", S, 0.05, (rnd.uniform(-2, 2), rnd.uniform(-2, 2), rnd.uniform(-2, 2)))


def base(k, hx, hz, rnd, skip=(), miss=0.15):
    """Фундамент из старых блоков и дощатый пол. hx, hz — до осей стен; skip — пропавшие блоки."""
    k.shade = grad(-0.1, 1.5, 0.62, 1.0)
    count = 0
    for sz in (-1, 1):
        n = round((hx * 2 + 0.7) / 0.86)
        w = (hx * 2 + 0.7) / n
        for i in range(n):
            count += 1
            if count not in skip:
                k.box((-hx - 0.35 + w * (i + 0.5), -0.06 + rnd.uniform(-0.03, 0.02), sz * hz), (w - 0.03, 0.62, 0.7), "husk", S, 0.06, (0, rnd.uniform(-3, 3), 0))
    for sx in (-1, 1):
        n = max(1, round((hz * 2 - 0.7) / 0.86))
        w = (hz * 2 - 0.7) / n
        for i in range(n):
            count += 1
            if count not in skip:
                k.box((sx * hx, -0.06 + rnd.uniform(-0.03, 0.02), -hz + 0.35 + w * (i + 0.5)), (0.7, 0.62, w - 0.03), "husk", S, 0.06, (0, rnd.uniform(-3, 3), 0))
    fx, fz = hx - 0.33, hz - 0.33
    k.box((0, 0.0, 0), (fx * 2, 0.26, fz * 2), "soil")
    n = round(fz * 2 / 0.44)
    w = fz * 2 / n
    for i in range(n):
        x = -fx
        while x < fx - 0.05:
            ln = min(rnd.uniform(1.3, 2.6), fx - x)
            if fx - x - ln < 0.4:
                ln = fx - x
            if rnd.random() > miss:
                k.box((x + ln / 2, F - 0.04 + rnd.uniform(-0.012, 0.012), -fz + w * (i + 0.5)), (ln - 0.03, 0.08, w - 0.03), rnd.choice(("plank_old", "beam_light", "plank_old")), bevel=0.012,
                      rot=(0, rnd.uniform(-0.6, 0.6), 0))
            x += ln


def ramp(hx, hz):
    """Коллайдер пола: низкая усечённая пирамида, порог не нужно перепрыгивать"""
    return ("hull", [(sx * (hx + a), y, sz * (hz + a)) for y, a in ((F, 0.32), (-0.12, 1.05)) for sx in (-1, 1) for sz in (-1, 1)])


def window(k, x, y, w, h, at, frame="beam", side=False, depth=0.46):
    """Рама с крестовиной; середина проёма (x, y)"""
    def b(u, v, su, sv, d, bevel=0.02):
        k.box((at, v, u) if side else (u, v, at), (d, sv, su) if side else (su, sv, d), frame, bevel=bevel)
    for s in (-1, 1):
        b(x, y + s * h / 2, w + 0.26, 0.15, depth)
        b(x + s * w / 2, y, 0.15, h, depth)
    b(x, y, 0.06, h, 0.07, 0)
    b(x, y, w, 0.06, 0.07, 0)


def vabo_mark(k, u, y, at, side=False):
    """Знак Вабо краской на наружной стене"""
    a = at if not side else u
    c = u if not side else at
    for r, w, color in ((1.0, 0.03, "leaf_teal"), (0.72, 0.045, "plaster"), (0.5, 0.06, "vabo")):
        slab(k, [(c - 0.24 * r, y), (c, y - 0.4 * r), (c + 0.24 * r, y), (c, y + 0.4 * r)], a - w, a + w, color, side=side)


def door_leaf(k, w, h, color, dark):
    """Дощатая дверь: петли в x = 0, низ в y = 0, полотно вдоль +X"""
    n = max(3, round(w / 0.3))
    for i in range(n):
        k.box((w * (i + 0.5) / n, h / 2 - (0.05 if i == n - 1 else 0), 0), (w / n - 0.015, h - (0.1 if i == n - 1 else 0), 0.08), dark if i == 1 else color, bevel=0.012)
    for y in (h * 0.2, h * 0.8):
        k.box((w / 2, y, 0), (w * 0.94, 0.15, 0.14), "beam", bevel=0.015)
    k.lathe([(0.045, 0), (0.06, 0.04), (0.02, 0.09)], 6, "brass", center=(w * 0.86, h * 0.48, 0.09))


# ================================================================ мелочи: каждая рисует себя вокруг (0, 0, 0), перед +Z
def prop_bench(k):
    for sx in (-0.72, 0.72):
        k.box((sx, 0.19, 0), (0.3, 0.42, 0.42), "husk", S, 0.05, (0, sx * 5, 0))
    k.box((0, 0.44, -0.1), (1.95, 0.08, 0.2), "beam_light", bevel=0.02, rot=(0, 0.7, 0.4))
    k.box((0.04, 0.44, 0.11), (1.86, 0.08, 0.2), "plank_old", bevel=0.02, rot=(0, -0.5, 0.2))
    k.box((-0.55, 0.52, 0.0), (0.42, 0.09, 0.38), "red", bevel=0.035, rot=(0, 8, 0))


def prop_chair(k):
    for sx in (-0.21, 0.21):
        k.box((sx, 0.22, 0.2), (0.07, 0.46, 0.07), "beam_light", bevel=0.012)
        k.sweep([(sx, -0.01, -0.21), (sx, 0.46, -0.2), (sx * 1.05, 1.02, -0.3)], 0.07, 0.07, "beam_light", side=(1, 0, 0))
        k.box((sx, 0.2, 0.0), (0.045, 0.05, 0.4), "beam_light")
    k.box((0, 0.46, 0.01), (0.54, 0.06, 0.52), "plank_old", bevel=0.018)
    for y, h in ((0.72, 0.1), (0.94, 0.15)):
        k.box((0, y, -0.235 - (y - 0.7) * 0.18), (0.44, h, 0.045), "plank_old", bevel=0.012, rot=(-10, 0, 0))
    k.box((0, 0.51, 0.02), (0.42, 0.06, 0.4), "mustard", bevel=0.025)


def prop_chair_fallen(k):
    keep = k.xf.copy()
    k.xf = keep @ Matrix.Translation((0.08, 0.05, 0.28)) @ Matrix.Rotation(math.radians(24), 4, "Y") @ Matrix.Rotation(math.radians(-96), 4, "X") @ Matrix.Translation((0, 0, 0.26))
    prop_chair(k)
    k.xf = keep


def prop_table(k):
    for sx in (-0.68, 0.68):
        for sz in (-0.3, 0.3):
            k.box((sx, 0.36, sz), (0.11, 0.76, 0.11), "beam_light", bevel=0.02, rot=(sz * 8, 0, -sx * 4))
        k.box((sx, 0.62, 0), (0.07, 0.12, 0.6), "beam", bevel=0.01)
    for i in range(3):
        k.box(((0.0, 0.03, -0.02)[i], 0.77, -0.28 + i * 0.28), ((1.8, 1.74, 1.82)[i], 0.07, 0.265), "plank_old" if i != 1 else "beam_light", bevel=0.018)


def dishes(k):
    """Ужин на двоих. В кастрюле шестерёнка: её так и не нашли"""
    k.lathe([(0.15, 0.81), (0.2, 0.85), (0.21, 1.02), (0.23, 1.04)], 10, "iron", center=(0, 0, 0.0))
    k.lathe([(0.19, 1.0), (0.18, 1.005)], 10, "orange", center=(0, 0, 0))
    k.at_local(lambda: gear(k, (0, 0, 0), 0.12, 7, 0.035, "brass", "y"), 0.04, 1.03, 0.02, 0, 62)
    for sx in (-1, 1):
        k.lathe([(0.08, 0.808), (0.15, 0.835), (0.13, 0.84)], 9, "linen", center=(sx * 0.56, 0, 0.1))
        k.sweep([(sx * 0.56 + 0.16, 0.83, 0.28), (sx * 0.56 + 0.12, 0.85, 0.02)], 0.03, 0.015, "iron")
    k.lathe([(0.055, 0.808), (0.06, 0.93)], 7, "pot", center=(0.4, 0, -0.24))
    k.lathe([(0.055, 0.0), (0.06, 0.12)], 7, "pot", center=(-0.34, 0.86, -0.2))


def at_local(self, draw, x=0.0, y=0.0, z=0.0, yaw=0.0, pitch=0.0, roll=0.0, scale=1.0):
    """Нарисовать что-то в местных координатах и вернуться"""
    old = self.xf.copy()
    self.at(x, y, z, yaw, scale, pitch, roll)
    self.xf = old @ self.xf
    draw()
    self.xf = old


Kit.at_local = at_local


def pots_row(k, spots):
    for x, y, z, r, h, c in spots:
        k.lathe([(r * 0.65, 0), (r, h * 0.32), (r * 0.92, h * 0.65), (r * 0.5, h * 0.85), (r * 0.62, h)], 8, c, center=(x, y, z))


def books(k, x, y, z, heights, colors, rnd):
    for h, c in zip(heights, colors):
        k.box((x, y + h / 2, z), (0.065, h, 0.2), c, bevel=0.01, rot=(0, 0, rnd.uniform(-3, 3)))
        x += 0.078


def prop_shelf(k):
    rnd = random.Random(5)
    for x in (-0.72, 0.72):
        k.box((x, 0.9, -0.05), (0.09, 1.86, 0.38), "beam_light", bevel=0.02, rot=(0, 0, 1.2))
    for i, (y, t) in enumerate(((0.12, 0.5), (0.62, -0.4), (1.12, 7), (1.68, 0.3))):
        k.box((0, y, -0.05), (1.4, 0.06, 0.36), "plank_old", bevel=0.014, rot=(0, 0, t))
    k.box((0, 0.95, -0.22), (0.07, 1.7, 0.04), "beam", rot=(0, 0, 36))
    pots_row(k, [(-0.45, 0.15, 0, 0.14, 0.3, "pot"), (0.42, 0.15, 0, 0.17, 0.24, "pot_pale"), (0.45, 0.65, 0, 0.11, 0.26, "pot_dark"), (-0.4, 1.71, 0, 0.12, 0.22, "pot_pale")])
    books(k, -0.6, 0.65, -0.03, (0.3, 0.26, 0.31, 0.27, 0.3), ("red", "leaf_teal", "mustard", "red_dark", "linen"), rnd)
    # полка съехала, и всё съехало с ней
    books(k, -0.62, 1.07, -0.03, (0.26, 0.29, 0.25), ("mustard", "violet", "leaf_teal"), rnd)
    gear(k, (0.3, 1.86, 0.0), 0.15, 8, 0.05, "rust", "z")


def prop_book_open(k):
    k.box((0, 0.02, 0), (0.52, 0.025, 0.36), "red_dark", bevel=0.008)
    for s in (-1, 1):
        k.sweep([(0.0, 0.045, 0), (s * 0.08, 0.075, 0), (s * 0.17, 0.068, 0), (s * 0.245, 0.045, 0)], 0.32, 0.03, "paper", side=(0, 0, 1))
        for i in range(4 if s < 0 else 2):
            k.box((s * 0.13, 0.091, -0.1 + i * 0.055), (0.15 - 0.03 * (i == 3), 0.004, 0.014), "ink")
    k.at_local(lambda: gear(k, (0, 0, 0), 0.055, 7, 0.006, "rust", "y"), 0.13, 0.092, 0.07)


def prop_book_stack(k):
    y = 0.0
    for w, h, d, c, a in ((0.42, 0.09, 0.3, "red_dark", 4), (0.38, 0.07, 0.28, "leaf_teal", -9), (0.4, 0.1, 0.27, "mustard", 14), (0.3, 0.06, 0.23, "violet", -4), (0.33, 0.08, 0.24, "red", 24)):
        k.box((0, y + h / 2, 0), (w, h, d), c, bevel=0.01, rot=(0, a, 0))
        q = math.radians(a)
        k.box((0.012 * math.cos(q), y + h / 2, -0.012 * math.sin(q)), (w - 0.015, h * 0.66, d + 0.01), "paper", rot=(0, a, 0))
        y += h
    k.lathe([(0.045, 0), (0.05, 0.08)], 7, "pot_pale", center=(0.02, y, 0))


def prop_papers(k):
    rnd = random.Random(14)
    for i, (x, z, a) in enumerate(((0, 0, 10), (0.38, 0.12, 52), (-0.34, 0.2, -24), (0.12, 0.42, 78), (-0.12, -0.36, 33), (0.52, -0.32, -12), (-0.6, -0.2, 66))):
        y = 0.018 + (i % 3) * 0.012

        def sheet():
            k.sweep([(-0.14, 0, 0), (0.05, 0.004, 0), (0.14, 0.045 if i % 2 else 0.01, 0)], 0.2, 0.006, "paper", side=(0, 0, 1))
            if i in (0, 3):
                gear(k, (-0.03, 0.009, 0), 0.06, 7, 0.006, "rust_light", "y")
            elif i == 2:  # чертёж Вабо
                k.face([(-0.08, 0.009, 0), (-0.03, 0.009, 0.035), (0.02, 0.009, 0), (-0.03, 0.009, -0.035)], "vabo")
            else:
                for q in range(3):
                    k.box((-0.05, 0.007, -0.05 + q * 0.05), (0.13 - 0.03 * (q == 2), 0.004, 0.012), "ink")
        k.at_local(sheet, x, y, z, a, rnd.uniform(-3, 3))


def prop_box(k, seed=1, lid=True):
    """Ящик, который не разбивается: низкий, серый, из толстых досок, с железными углами и ручками. Разбиваемый — рыжий куб в метр"""
    rnd = random.Random(seed)
    w, h, d = 0.86, 0.5, 0.56
    k.box((0, h / 2, 0), (w - 0.06, h - 0.04, d - 0.06), "grey_wood_dark")
    for i in range(2):
        y = h * (0.27 + 0.46 * i)
        for s in (-1, 1):
            k.box((0, y, s * (d / 2 - 0.03)), (w, h * 0.43, 0.06), "grey_wood" if (i + s) % 2 else "grey_wood_dark", bevel=0.012)
            k.box((s * (w / 2 - 0.03), y, 0), (0.06, h * 0.43, d - 0.02), "grey_wood", bevel=0.012)
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.box((sx * (w / 2 - 0.02), h / 2, sz * (d / 2 - 0.02)), (0.12, h + 0.02, 0.12), "iron_dark", bevel=0.015)
        k.sweep([(sx * (w / 2 + 0.02), 0.32, -0.1), (sx * (w / 2 + 0.08), 0.26, -0.06), (sx * (w / 2 + 0.08), 0.26, 0.06), (sx * (w / 2 + 0.02), 0.32, 0.1)], 0.03, 0.03, "dry", side=(0, 1, 0))
    if lid:
        for i in range(3):
            k.box((0, h + 0.02, -d / 3 + i * d / 3), (w + 0.04, 0.05, d / 3 - 0.012), "grey_wood" if i != 1 else "grey_wood_dark", bevel=0.012, rot=(0, rnd.uniform(-1, 1), 0))
    else:  # открыт: железки и чей-то носок
        k.box((0, h - 0.04, 0), (w - 0.14, 0.02, d - 0.14), "soil")
        k.at_local(lambda: gear(k, (0, 0, 0), 0.19, 9, 0.06, "rust", "y"), -0.18, h + 0.02, 0.02, 0, 24)
        k.at_local(lambda: gear(k, (0, 0, 0), 0.14, 8, 0.05, "brass", "y"), 0.12, h + 0.03, -0.06, 0, -40, 20)
        k.at_local(lambda: sock(k, "red", "linen", 0.8), 0.3, h + 0.12, d / 2 + 0.01, 0)


def sock(k, color, band, size=1.0, patch=None):
    """Висит за верх, плоский, носок вбок"""
    q = size
    slab(k, [(-0.07 * q, 0), (0.07 * q, 0), (0.075 * q, -0.26 * q), (0.2 * q, -0.33 * q), (0.22 * q, -0.42 * q), (0.12 * q, -0.47 * q), (-0.05 * q, -0.43 * q), (-0.08 * q, -0.3 * q)], -0.02, 0.02, color)
    k.box((0, -0.035 * q, 0), (0.16 * q, 0.07 * q, 0.055), band, bevel=0.01)
    if patch:
        for s in (-1, 1):
            k.box((0.0, -0.24 * q, s * 0.021), (0.1 * q, 0.1 * q, 0.008), patch, rot=(0, 0, 14))


def prop_box_stack(k):
    prop_box(k, 1)
    k.at_local(lambda: prop_box(k, 2, False), 0.06, 0.55, -0.02, 9)
    k.at_local(lambda: prop_box(k, 3), 1.02, 0, 0.12, -24)


def prop_barrel(k):
    k.lathe([(0.27, 0), (0.34, 0.24), (0.36, 0.45), (0.34, 0.66), (0.28, 0.88)], 12, "plank_old", colors=["plank_old"] * 5, smooth=False)
    for r, y in ((0.325, 0.16), (0.325, 0.7)):
        k.lathe([(r + 0.012, y - 0.035), (r + 0.018, y + 0.035)], 12, "iron_dark", smooth=False)
    for i in range(6):
        a = i / 6 * TAU
        k.box((math.cos(a) * 0.357, 0.44, math.sin(a) * 0.357), (0.012, 0.42, 0.02), "beam", rot=(0, -math.degrees(a), 0))
    k.lathe([(0.25, 0.86), (0.245, 0.885)], 12, "beam")
    k.box((0.02, 0.905, 0), (0.6, 0.035, 0.3), "grey_wood", bevel=0.01, rot=(0, 26, 2))
    k.lathe([(0.05, 0), (0.05, 0.06)], 7, "brass", center=(0, 0.92, 0.02))


def prop_basket(k):
    k.lathe([(0.2, 0), (0.27, 0.14), (0.3, 0.3)], 11, "straw", colors=["mustard", "straw", "straw"], smooth=False, cap=False)
    k.lathe([(0.3, 0.25), (0.325, 0.29), (0.325, 0.33), (0.27, 0.33), (0.26, 0.27)], 11, "dry", smooth=False)
    for y, r in ((0.09, 0.253), (0.19, 0.287)):
        k.lathe([(r, y - 0.018), (r + 0.012, y), (r, y + 0.018)], 11, "dry", smooth=False, cap=False)
    k.sweep([(math.cos(a) * 0.3, 0.3 + math.sin(a) * 0.3, 0) for a in [i / 8 * math.pi for i in range(9)]], 0.05, 0.03, "dry", side=(0, 0, 1))
    for x, z, r, c in ((-0.11, 0.05, 0.12, "red"), (0.1, 0.09, 0.11, "gold"), (0.03, -0.12, 0.12, "red"), (-0.02, 0.0, 0.11, "lime")):
        y = 0.27 + (0.07 if c == "lime" else 0)
        k.lathe([(r * 0.4, y - r * 0.8), (r, y), (r * 0.8, y + r * 0.6), (r * 0.15, y + r * 0.8)], 7, c, center=(x, 0, z))


def prop_pots(k):
    pots_row(k, [(-0.24, 0, -0.08, 0.26, 0.56, "pot"), (0.26, 0, 0.0, 0.2, 0.38, "pot_pale")])
    k.at_local(lambda: pots_row(k, [(0, -0.24, 0, 0.14, 0.3, "pot_dark")]), 0.06, 0.14, 0.34, 40, 82)
    # в большом живёт росток
    for a, h in ((0.4, 0.42), (2.5, 0.34), (4.4, 0.38)):
        k.leaf((-0.24, 0.52, -0.08), a, h, 0.15, 1.1, 0.5, "leaf", "GardenPalette", thick=True)
        k.leaf((-0.24, 0.519, -0.08), a, h, -0.15, 1.1, 0.5, "leaf_dark", "GardenPalette")


def prop_lamp(k):
    k.lathe([(0.15, 0), (0.16, 0.05), (0.1, 0.09)], 8, "rust_dark", smooth=False)
    k.lathe([(0.1, 0.09), (0.12, 0.17), (0.1, 0.27), (0.05, 0.32)], 8, "ember", "GardenGlow", smooth=False)
    for i in range(4):
        a = (i + 0.5) / 4 * TAU
        k.box((math.cos(a) * 0.13, 0.2, math.sin(a) * 0.13), (0.022, 0.26, 0.022), "rust_dark")
    k.lathe([(0.16, 0.31), (0.12, 0.38), (0.04, 0.44)], 8, "rust", smooth=False)
    k.sweep([(math.cos(a) * 0.13, 0.4 + math.sin(a) * 0.17, 0) for a in [i / 6 * math.pi for i in range(7)]], 0.022, 0.022, "iron_dark", side=(0, 0, 1))


def prop_broom(k):
    """Прислонена к стене позади: верх палки у z = -0.3"""
    tube(k, [(0.0, 0.34, 0.06), (0.04, 0.95, -0.11), (0.1, 1.5, -0.27)], 0.026, 0.022, "beam_light", 6)
    k.sweep([(-0.02, 0.0, 0.16), (0, 0.22, 0.1), (0.005, 0.42, 0.04)], 0.36, 0.13, "straw", side=(1, 0, 0), taper=lambda t: 1.0 - 0.68 * t)
    k.sweep([(-0.003, 0.29, 0.077), (0.0, 0.33, 0.064)], 0.23, 0.13, "red", side=(1, 0, 0))
    for x in (-0.09, 0.0, 0.08):
        k.box((x, 0.1, 0.198), (0.012, 0.2, 0.01), "dry", rot=(-16, 0, x * -40))


def prop_wheel(k):
    """Колесо от телеги стоит, подпёртое камнем. Плоскость поперёк z"""
    def wheel():
        n = 14
        for i in range(n):
            a = (i + 0.5) / n * TAU
            if i != 9:
                k.box((math.cos(a) * 0.52, math.sin(a) * 0.52, 0), (0.12, 0.245, 0.11), "plank_old" if i % 2 else "beam_light", bevel=0.014, rot=(0, 0, math.degrees(a)))
        for i in range(8):
            a = i / 8 * TAU
            if i != 5:
                k.box((math.cos(a) * 0.29, math.sin(a) * 0.29, 0), (0.4, 0.06, 0.06), "beam_light", rot=(0, 0, math.degrees(a)))
        k.at_local(lambda: k.lathe([(0.11, -0.1), (0.13, 0), (0.09, 0.12)], 8, "iron_dark"), 0, 0, 0, 0, 90)
    k.at_local(wheel, 0, 0.54, 0, 0, -14, 8)
    k.box((0.36, 0.1, -0.2), (0.38, 0.3, 0.34), "husk", S, 0.05, (8, 30, -6))
    k.box((-0.3, 0.08, 0.16), (0.24, 0.2, 0.22), "husk", S, 0.04, (-8, 12, 10))


def prop_gear_s(k):
    gear(k, (0, 0.05, 0), 0.22, 9, 0.07, "rust_light", "y", 0.35)
    k.at_local(lambda: gear(k, (0, 0, 0), 0.15, 8, 0.05, "brass", "y", 0.35), 0.24, 0.1, 0.07, 0, 6, -24)


def prop_gear_m(k):
    k.at_local(lambda: gear(k, (0, 0, 0), 0.5, 12, 0.13, "rust", "y", spokes=4), 0, 0.07, 0, 0, 4, -3)


def prop_gear_l(k):
    """Стоит, вросла в землю"""
    k.at_local(lambda: gear(k, (0, 0, 0), 1.0, 14, 0.24, "rust", "z", spokes=5, phase=0.12), 0, 0.72, 0, 0, -13, 0)
    k.box((-0.55, 0.06, -0.32), (0.5, 0.36, 0.42), "husk", S, 0.05, (8, 24, 6))
    k.box((0.62, 0.05, 0.28), (0.4, 0.28, 0.34), "husk", S, 0.05, (-6, 50, 4))


def prop_workbench(k):
    for sx in (-0.82, 0.82):
        for sz in (-0.26, 0.26):
            k.box((sx, 0.4, sz), (0.14, 0.84, 0.14), "beam", bevel=0.02)
        k.box((sx, 0.24, 0), (0.09, 0.12, 0.5), "beam")
    k.box((0, 0.27, 0), (1.66, 0.05, 0.5), "plank_old", bevel=0.012)
    for i in range(2):
        k.box((0, 0.86, -0.18 + i * 0.36), (2.05, 0.11, 0.345), "beam_light" if i else "plank_old", bevel=0.022, rot=(0, 0.3 - 0.6 * i, 0))
    k.box((0, 1.18, -0.36), (1.9, 0.6, 0.05), "plank_old", bevel=0.015)
    # тиски, молоток, ключ, пила на щите
    k.box((-0.74, 0.99, 0.2), (0.2, 0.16, 0.2), "iron_dark", bevel=0.02)
    k.box((-0.74, 1.03, 0.36), (0.22, 0.18, 0.07), "iron", bevel=0.015)
    k.sweep([(-0.74, 0.98, 0.38), (-0.74, 0.98, 0.52)], 0.035, 0.035, "iron", side=(1, 0, 0))
    k.box((-0.74, 0.98, 0.52), (0.22, 0.025, 0.025), "iron")
    k.box((0.12, 0.945, 0.14), (0.36, 0.04, 0.045), "beam", rot=(0, 24, 0))
    k.box((0.285, 0.965, 0.067), (0.09, 0.09, 0.2), "iron", bevel=0.015, rot=(0, 24, 0))
    for x, h in ((-0.25, 0.34), (-0.12, 0.27), (0.0, 0.3)):
        k.box((x, 1.22, -0.32), (0.035, h, 0.025), "iron")
        k.box((x, 1.22 + h / 2, -0.32), (0.09, 0.07, 0.03), "iron")
    slab(k, [(0.3, 1.1), (0.8, 1.2), (0.8, 1.36), (0.3, 1.24)], -0.33, -0.31, "iron_light")
    k.box((0.24, 1.17, -0.32), (0.14, 0.2, 0.05), "red", bevel=0.02)
    # почти готовая машина: всё сошлось, одна деталь лишняя
    gear(k, (0.62, 1.1, 0.0), 0.18, 9, 0.05, "brass", "z")
    gear(k, (0.86, 1.03, 0.0), 0.11, 7, 0.05, "rust_light", "z", phase=0.3)
    k.box((0.7, 0.96, -0.07), (0.46, 0.1, 0.12), "grey_wood", bevel=0.012)
    gear(k, (-0.32, 0.94, 0.2), 0.1, 7, 0.04, "rust", "y")
    k.box((0.3, 0.38, 0), (0.44, 0.18, 0.36), "grey_wood", bevel=0.015, rot=(0, 6, 0))


def prop_rug(k):
    k.shade = lambda x, y, z: 0.9
    w, d, n = 1.7, 1.1, 9
    colors = ("red", "red", "plaster_old", "red_dark", "mustard", "red_dark", "plaster_old", "red", "red")
    for i in range(n):
        a, b = -w / 2 + w * i / n, -w / 2 + w * (i + 1) / n
        ya, yb = (0.03 + 0.012 * math.sin(q * 2.1) + (0.09 if q == n else 0) for q in (i, i + 1))
        k.sweep([(a, ya, 0), (b, yb, 0)], d, 0.024, colors[i], side=(0, 0, 1))
    for i in range(10):
        z = -d / 2 + d * (i + 0.5) / 10
        k.box((-w / 2 - 0.05, 0.025, z), (0.12, 0.014, 0.035), "linen", rot=(0, (i % 3 - 1) * 10, 0))
        k.box((w / 2 + 0.05, 0.1, z), (0.12, 0.014, 0.035), "linen", rot=(0, (i % 3 - 1) * 10, -20))
    for z in (-0.32, 0.32):
        k.face([(-0.12, 0.062, z), (0, 0.062, z + 0.1), (0.12, 0.062, z), (0, 0.062, z - 0.1)][::1], "mustard")


def prop_clothesline(k):
    for sx in (-1, 1):
        tube(k, [(sx * 1.6, -0.25, 0), (sx * 1.62, 1.0, 0.02), (sx * 1.68, 2.0, 0)], 0.06, 0.045, "beam_light", 6)
        k.box((sx * 1.66, 1.86, 0), (0.07, 0.07, 0.5), "beam_light", bevel=0.012)
    y = lambda x: 1.72 + 0.16 * (x / 1.65) ** 2
    k.sweep([(x, y(x), 0) for x in [-1.65 + i * 0.33 for i in range(11)]], 0.025, 0.025, "linen", side=(0, 0, 1))
    # рубаха, штаны с заплатой и носки: два одинаковых и один на великана
    t = y(-1.0)
    slab(k, [(-1.42, t - 0.34), (-1.36, t - 0.12), (-1.2, t + 0.02), (-0.82, t + 0.02), (-0.66, t - 0.12), (-0.6, t - 0.34), (-0.72, t - 0.38), (-0.78, t - 0.24), (-0.76, t - 0.78), (-1.26, t - 0.74), (-1.24, t - 0.24), (-1.3, t - 0.38)], -0.025, 0.025, "linen")
    k.box((-1.1, t - 0.45, 0), (0.16, 0.15, 0.065), "leaf_teal", rot=(0, 0, 8))
    t = y(-0.2)
    slab(k, [(-0.4, t + 0.02), (0.02, t + 0.02), (0.08, t - 0.85), (-0.14, t - 0.86), (-0.19, t - 0.3), (-0.26, t - 0.84), (-0.47, t - 0.82)], -0.025, 0.025, "mustard")
    k.box((-0.33, t - 0.52, 0), (0.14, 0.14, 0.065), "red", rot=(0, 0, -10))
    k.at_local(lambda: sock(k, "red", "linen", 0.8), 0.32, y(0.32) + 0.01, 0, 0, 3)
    k.at_local(lambda: sock(k, "red", "linen", 0.8), 0.58, y(0.58) + 0.01, 0, 0, -4)
    k.at_local(lambda: sock(k, "leaf_teal", "mustard", 1.9, "red"), 1.02, y(1.02) + 0.01, 0, 0, 2)
    for x in (-1.15, -0.87, -0.35, -0.03, 0.32, 0.58, 0.93, 1.12):
        k.box((x, y(x) + 0.01, 0), (0.03, 0.1, 0.07), "beam", bevel=0.006)


def prop_sign(k):
    tube(k, [(0, -0.25, 0), (0.02, 1.2, 0.01), (0, 2.25, 0)], 0.075, 0.06, "beam_light", 7)
    k.box((0.42, 2.08, 0), (1.05, 0.09, 0.09), "beam_light", bevel=0.015)
    k.sweep([(0.03, 1.7, 0), (0.36, 2.05, 0)], 0.06, 0.06, "beam_light", side=(0, 0, 1))
    for x, z in ((0.16, 0.12), (-0.15, 0.08), (0.0, -0.18)):
        k.box((x, 0.06, z), (0.3, 0.28, 0.27), "husk", S, 0.05, (6, x * 200, 5))
    # одна цепь лопнула, вывеска висит на второй
    k.box((0.8, 1.96, 0), (0.025, 0.2, 0.025), "iron_dark")
    k.box((0.24, 1.98, 0), (0.025, 0.14, 0.025), "iron_dark")

    def board():
        slab(k, [(-0.62, 0), (0.05, 0), (0.05, -0.42), (-0.28, -0.52), (-0.62, -0.42)], -0.035, 0.035, "leaf_teal")
        k.box((-0.285, -0.02, 0), (0.72, 0.07, 0.1), "beam", bevel=0.012)
        gear(k, (-0.285, -0.25, 0), 0.17, 8, 0.12, "brass", "z")
    k.at_local(board, 0.8, 1.87, 0, 0, 0, 34)


def prop_toy(k):
    """Утка на колёсиках. Вместо одного колеса — шестерёнка"""
    slab(k, [(-0.2, 0.12), (0.14, 0.11), (0.21, 0.2), (0.2, 0.28), (0.25, 0.32), (0.24, 0.43), (0.16, 0.47), (0.08, 0.43), (0.07, 0.31), (-0.08, 0.27), (-0.25, 0.33)], -0.055, 0.055, "mustard")
    k.box((0.29, 0.365, 0), (0.12, 0.05, 0.07), "orange", bevel=0.012)
    for s in (-1, 1):
        k.box((-0.05, 0.21, s * 0.062), (0.17, 0.09, 0.022), "gold", bevel=0.01, rot=(0, 0, 8))
        k.box((0.17, 0.41, s * 0.057), (0.03, 0.03, 0.012), "ink")
        k.at_local(lambda: k.lathe([(0.085, -0.015), (0.085, 0.015)], 9, "red", smooth=False), 0.12, 0.085, s * 0.09, 0, 90)
    k.at_local(lambda: k.lathe([(0.085, -0.015), (0.085, 0.015)], 9, "red", smooth=False), -0.13, 0.085, -0.09, 0, 90)
    gear(k, (-0.13, 0.1, 0.09), 0.105, 8, 0.03, "rust_light", "z")
    for x in (0.12, -0.13):
        k.box((x, 0.085, 0), (0.025, 0.025, 0.2), "beam")
    k.sweep([(0.2, 0.16, 0), (0.36, 0.03, 0.05), (0.52, 0.015, -0.04), (0.66, 0.015, 0.05)], 0.018, 0.018, "red", side=(0, 0, 1))
    k.box((0.68, 0.02, 0.06), (0.04, 0.035, 0.1), "beam_light", bevel=0.008)


# имя: (рисунок, высота для тени, коллайдер, дальность видимости, тень); SCALE — крупнее жизни, чтобы читалось с игровой камеры
SCALE = {"Prop_BookOpen": 1.5, "Prop_BookStack": 1.35, "Prop_Papers": 1.4, "Prop_Lamp": 1.45, "Prop_Toy": 1.5, "Prop_Basket": 1.25, "Prop_GearS": 1.4, "Prop_Pots": 1.2,
         "Prop_Chair": 1.15, "Prop_ChairFallen": 1.15, "Prop_Broom": 1.1}
box = lambda c, s, yaw=0: ("box", c, s, yaw)
cyl = lambda c, r, h: ("cyl", c, r, h)
PROPS = {
    "Prop_Bench": (prop_bench, 0.6, [box((0, 0.25, 0), (1.95, 0.52, 0.46))], 60, True),
    "Prop_Chair": (prop_chair, 0.9, [box((0, 0.27, 0), (0.54, 0.56, 0.52)), box((0, 0.75, -0.25), (0.52, 0.56, 0.14))], 50, True),
    "Prop_ChairFallen": (prop_chair_fallen, 0.5, [box((0.0, 0.26, 0.0), (0.7, 0.52, 0.8), 24)], 50, True),
    "Prop_Table": (prop_table, 0.8, [box((0, 0.41, 0), (1.82, 0.82, 0.86))], 60, True),
    "Prop_Shelf": (prop_shelf, 1.8, [box((0, 0.92, -0.05), (1.56, 1.86, 0.42))], 70, True),
    "Prop_BookOpen": (prop_book_open, 0.1, None, 30, False),
    "Prop_BookStack": (prop_book_stack, 0.4, None, 38, True),
    "Prop_Papers": (prop_papers, 0.05, None, 30, False),
    "Prop_Box": (prop_box, 0.5, [box((0, 0.27, 0), (0.92, 0.56, 0.62))], 60, True),
    "Prop_BoxStack": (prop_box_stack, 0.9, [box((0, 0.27, 0), (0.92, 0.56, 0.62)), box((0.06, 0.8, -0.02), (0.92, 0.56, 0.62), 9), box((1.02, 0.27, 0.12), (0.92, 0.56, 0.62), -24)], 60, True),
    "Prop_Barrel": (prop_barrel, 0.9, [cyl((0, 0.46, 0), 0.37, 0.94)], 60, True),
    "Prop_Basket": (prop_basket, 0.4, [cyl((0, 0.18, 0), 0.3, 0.38)], 45, True),
    "Prop_Pots": (prop_pots, 0.5, [cyl((-0.24, 0.28, -0.08), 0.27, 0.58), cyl((0.26, 0.19, 0), 0.2, 0.4)], 50, True),
    "Prop_Lamp": (prop_lamp, 0.4, None, 45, True),
    "Prop_Broom": (prop_broom, 0.8, None, 40, True),
    "Prop_Wheel": (prop_wheel, 0.8, [box((0.02, 0.55, -0.02), (1.2, 1.12, 0.42))], 60, True),
    "Prop_GearS": (prop_gear_s, 0.12, None, 35, False),
    "Prop_GearM": (prop_gear_m, 0.2, None, 50, True),
    "Prop_GearL": (prop_gear_l, 1.4, [box((0, 0.8, 0), (1.5, 1.75, 0.55)), box((0, 0.45, 0), (2.0, 0.95, 0.5))], 90, True),
    "Prop_Workbench": (prop_workbench, 1.0, [box((0, 0.46, 0), (2.05, 0.94, 0.74)), box((0, 1.2, -0.34), (1.9, 0.6, 0.14))], 60, True),
    "Prop_Rug": (prop_rug, 0.1, None, 45, False),
    "Prop_Clothesline": (prop_clothesline, 1.2, [cyl((-1.62, 1.0, 0), 0.1, 2.1), cyl((1.62, 1.0, 0), 0.1, 2.1)], 70, True),
    "Prop_Sign": (prop_sign, 1.8, [cyl((0, 1.1, 0), 0.16, 2.3)], 80, True),
    "Prop_Toy": (prop_toy, 0.3, None, 35, True),
}


# ================================================================ домики
def hearth_part(k, rnd):
    """Очаг лицом к +Z, труба до 3.7"""
    for i in range(3):
        k.box((-0.62 + i * 0.62, 0.12, 0.26), (0.6, 0.3, 1.1), "husk", S, 0.05, (0, rnd.uniform(-2, 2), 0))
    for sx in (-1, 1):
        for i in range(3):
            k.box((sx * 0.7, 0.45 + i * 0.34, 0.02), (0.44, 0.33, 0.8), "husk", S, 0.05, (0, rnd.uniform(-3, 3), 0))
    k.box((0, 0.76, -0.3), (1.1, 1.05, 0.12), "coal")
    k.box((0, 0.29, 0.1), (1.0, 0.04, 0.7), "coal")
    k.box((0, 1.42, 0), (1.8, 0.28, 0.84), "husk", S, 0.05)
    k.box((0, 1.62, 0.1), (2.1, 0.14, 0.98), "beam_light", bevel=0.03, rot=(0, 0, -0.8))
    for i in range(6):
        w = 1.2 - i * 0.05
        for sx in ((-1, 1) if i < 5 else (1,)):
            k.box((sx * w * 0.25, 1.86 + i * 0.35, -0.05), (w * 0.5 - 0.015, 0.34, 0.74 - i * 0.02), "husk", S, 0.05, (0, rnd.uniform(-3, 3), rnd.uniform(-1.5, 1.5)))
    for z, r in ((0.0, 8), (0.2, -14)):
        k.box((0, 0.38, z), (0.7, 0.13, 0.14), "beam_light" if r > 0 else "beam", bevel=0.03, rot=(0, r * 1.5, 0))
    pots_row(k, [(-0.8, 1.69, 0.25, 0.1, 0.22, "pot"), (0.78, 1.69, 0.28, 0.12, 0.3, "iron")])
    k.at_local(lambda: gear(k, (0, 0, 0), 0.16, 9, 0.05, "brass", "z"), 0.3, 1.84, 0.3, 0, -12)


def house_hearth(k):
    """Дом с очагом. Дверь заперта, стены рядом с ней нет"""
    rnd = random.Random(41)
    hx, hz = 2.65, 2.15
    base(k, hx, hz, rnd, skip=(7, 14))
    k.shade = grad(0.0, 2.6, 0.7, 1.0)
    # левый фронтон с трубой
    slab(k, [(-2.3, .2), (-2.3, 2.05), (-1.95, 2.35), (-1.25, 2.75), (-1.1, 3.0), (-0.3, 3.45), (0.3, 3.4), (0.55, 3.0), (1.2, 2.55), (1.4, 2.0), (1.95, 1.75), (2.0, 1.3), (2.3, 1.2), (2.3, .2)],
         -hx - 0.15, -hx + 0.15, "plaster", side=True)
    k.box((-hx, 1.15, -hz), (0.46, 1.95, 0.46), "beam", bevel=0.03)
    k.box((-hx, 2.12, -0.35), (0.42, 0.2, 3.9), "beam", bevel=0.03)
    stones(k, [(1.5, 1.85, .5), (1.9, 1.5, .45), (2.1, 1.1, .5), (1.25, 2.4, .45), (0.6, 2.95, .45), (-1.2, 2.72, .5), (2.05, 0.5, .5), (1.6, 0.72, .45), (-1.6, 0.6, .5), (-1.2, 0.85, .45), (-1.75, 1.1, .4), (0.5, 1.55, .45), (0.1, 1.3, .5)], rnd, -hx, True)
    vabo_mark(k, -hx - 0.17, 2.72, -0.35, True)
    k.at_local(lambda: hearth_part(k, rnd), -2.02, 0.2, 0.0, 90)
    # задняя стена с окном сходит вправо
    slab(k, [(-2.6, .2), (-2.6, 1.15), (1.75, 1.15), (1.95, 0.8), (2.4, 0.7), (2.6, .2)], -hz - 0.15, -hz + 0.15, "plaster")
    slab(k, [(-2.6, 1.15), (-2.6, 2.1), (-0.55, 2.1), (-0.55, 1.15)], -hz - 0.15, -hz + 0.15, "plaster")
    slab(k, [(0.45, 1.15), (0.45, 2.1), (0.9, 2.05), (1.1, 1.6), (1.5, 1.5), (1.75, 1.15)], -hz - 0.15, -hz + 0.15, "plaster")
    k.box((-0.8, 2.16, -hz), (3.4, 0.2, 0.44), "beam", bevel=0.03, rot=(0, 0, -0.6))
    window(k, -0.05, 1.62, 1.0, 0.94, -hz)
    k.at_local(lambda: k.box((0.24, 0, 0), (0.48, 0.86, 0.06), "leaf_teal", bevel=0.015), 0.53, 1.6, -hz - 0.22, 28, 0, -7)
    stones(k, [(1.35, 1.5, .5), (1.75, 1.05, .5), (2.15, 0.7, .5), (1.2, 0.5, .45), (1.0, 1.85, .4), (-1.6, 0.55, .5), (-1.25, 0.8, .4), (-1.75, 1.6, .45), (-1.35, 1.35, .5)], rnd, -hz)
    # передняя: пролом, запертая дверь, низкий остаток
    slab(k, [(-2.6, .2), (-2.6, 1.15), (-2.35, 1.0), (-2.3, 0.6), (-1.95, 0.5), (-1.9, .2)], hz - 0.15, hz + 0.15, "plaster")
    stones(k, [(-2.2, 0.72, .45), (-1.95, 0.42, .5)], rnd, hz)
    for x in (0.3, 1.62):
        k.box((x, 1.3, hz), (0.22, 2.2, 0.42), "beam", bevel=0.03)
    k.box((0.98, 2.48, hz), (1.85, 0.24, 0.48), "beam", bevel=0.03, rot=(0, 0, -2))
    k.at_local(lambda: door_leaf(k, 1.08, 2.02, "red", "red_dark"), 0.42, 0.27, hz - 0.02)
    slab(k, [(1.7, .2), (1.7, 1.7), (1.95, 1.55), (2.05, 1.05), (2.5, 0.85), (2.7, .2)], hz - 0.15, hz + 0.15, "plaster")
    stones(k, [(1.95, 1.4, .4), (2.3, 0.85, .5), (2.55, 0.5, .5), (1.95, 0.5, .4)], rnd, hz)
    k.box((0.96, 0.05, hz + 0.72), (1.1, 0.04, 0.5), "straw", bevel=0.01, rot=(0, 3, 0))  # половик у запертой двери
    # остаток крыши над очагом
    k.box((-1.15, 3.32, 0.0), (3.2, 0.2, 0.2), "beam", bevel=0.03, rot=(0, 0, -2))
    for x, b in ((-1.75, 0.0), (-0.85, 0.02), (0.05, -0.02)):
        k.sweep([(x, 2.2 + b, -hz - 0.25), (x, 3.4 + b - (x + 1.7) * 0.03, 0.05)], 0.14, 0.16, "beam_light", side=(1, 0, 0))
    for i in range(4):
        t = 0.08 + i * 0.2
        ln = (2.4, 2.1, 1.5, 0.95)[i]
        k.box((-2.05 + ln / 2, 2.32 + 1.2 * t, -hz - 0.2 + 2.25 * t), (ln, 0.06, 0.44), ("red_dark", "pot_dark", "red_dark", "pot")[i], bevel=0.012, rot=(-28, rnd.uniform(-1.5, 1.5), 0))
    rubble(k, [(3.0, 0.0, 1.0), (2.4, 0.2, -1.2), (3.1, 0, -1.6), (2.2, 0.2, -0.4), (-1.5, 0.0, 2.9)], rnd)


def house_corner(k):
    """Угол с окном, лавкой под ним и полкой"""
    rnd = random.Random(9)
    hx, hz = 1.42, 1.32
    base(k, hx, hz, rnd, skip=(8,), miss=0.1)
    k.shade = grad(0.0, 2.6, 0.7, 1.0)
    b0, b1 = -hz - 0.15, -hz + 0.15
    slab(k, [(-1.5, .2), (-1.5, 1.1), (1.45, 1.1), (1.55, .2)], b0, b1, "plaster")
    slab(k, [(-1.5, 1.1), (-1.5, 2.65), (-1.05, 2.8), (-0.95, 1.1)], b0, b1, "plaster")
    slab(k, [(-0.95, 2.15), (-1.05, 2.8), (-0.5, 2.95), (0.15, 2.7), (0.15, 2.15)], b0, b1, "plaster")
    slab(k, [(0.15, 1.1), (0.15, 2.7), (0.6, 2.45), (0.75, 1.95), (1.15, 1.8), (1.45, 1.1)], b0, b1, "plaster")
    window(k, -0.4, 1.63, 1.1, 1.06, -hz)
    for sx, a in ((-1, 0), (1, 0)):
        k.box((-0.4 + sx * 0.82, 1.62, -hz + 0.2), (0.42, 1.0, 0.06), "leaf_teal", bevel=0.015, rot=(0, sx * 5, 0 if sx < 0 else -6))
    k.box((-hx, 1.5, -hz), (0.46, 2.6, 0.46), "beam", bevel=0.03)
    stones(k, [(1.0, 1.75, .5), (1.3, 1.3, .45), (1.35, 0.8, .45), (0.6, 2.3, .4), (0.9, 0.5, .45)], rnd, -hz)
    slab(k, [(-1.3, .2), (-1.3, 2.4), (-0.75, 2.2), (-0.6, 1.6), (0.1, 1.45), (0.35, 0.95), (0.95, 0.85), (1.1, 0.5), (1.45, 0.45), (1.45, .2)], -hx - 0.15, -hx + 0.15, "plaster", side=True)
    stones(k, [(-0.6, 1.85, .45), (0.25, 1.2, .5), (0.85, 0.75, .5), (1.3, 0.42, .5), (-0.05, 0.6, .45)], rnd, -hx, True)
    # лавка под окном, подушка и полка с тем, что не упало
    k.box((-0.35, 0.62, -0.86), (1.75, 0.08, 0.5), "beam_light", bevel=0.02)
    for x in (-1.0, 0.3):
        k.box((x, 0.4, -0.86), (0.1, 0.4, 0.4), "beam", bevel=0.02)
    k.box((-0.75, 0.71, -0.86), (0.55, 0.11, 0.42), "mustard", bevel=0.04, rot=(0, 6, 0))
    k.box((0.72, 1.52, -hz + 0.3), (0.85, 0.06, 0.32), "plank_old", bevel=0.015, rot=(0, 0, -4))
    for x in (0.42, 1.0):
        k.box((x, 1.42, -hz + 0.24), (0.06, 0.2, 0.2), "beam")
    pots_row(k, [(0.48, 1.56, -hz + 0.3, 0.09, 0.22, "pot")])
    books(k, 0.68, 1.54, -hz + 0.3, (0.25, 0.28, 0.22), ("red", "leaf_teal", "mustard"), rnd)
    rubble(k, [(1.7, 0.0, 0.9), (2.0, 0.0, -0.4), (1.2, 0.2, 0.9)], rnd, 0.34)


def house_workshop(k):
    """Мастерская: большая шестерня на задней стене, широкие ворота"""
    rnd = random.Random(17)
    hx, hz = 2.35, 1.95
    base(k, hx, hz, rnd, skip=(5, 13))
    k.shade = grad(0.0, 3.0, 0.7, 1.0)
    slab(k, [(-2.4, .2), (-2.4, 2.1), (-1.9, 2.3), (-1.75, 2.75), (-1.1, 3.0), (-0.95, 3.35), (-0.1, 3.6), (0.5, 3.5), (0.75, 3.05), (1.35, 2.85), (1.5, 2.3), (1.95, 2.1), (2.05, 1.5), (2.4, 1.35), (2.4, .2)],
         -hz - 0.15, -hz + 0.15, "plaster")
    for x, h in ((-hx, 2.05), (hx, 1.35)):
        k.box((x, 0.2 + h / 2, -hz), (0.46, h, 0.46), "beam", bevel=0.03)
    k.box((-0.2, 2.98, -hz), (2.6, 0.2, 0.42), "beam", bevel=0.03, rot=(0, 0, 1))
    stones(k, [(1.75, 2.15, .5), (2.1, 1.55, .45), (1.4, 2.75, .45), (0.7, 3.2, .5), (-1.0, 3.1, .45), (-1.85, 2.4, .45), (1.9, 0.55, .5), (2.1, 0.85, .4), (-2.0, 0.5, .45), (-0.6, 0.7, .5), (-0.2, 0.95, .45), (0.9, 1.6, .5), (-1.2, 1.9, .45)], rnd, -hz)
    vabo_mark(k, 0.0, 2.35, -hz - 0.17)
    k.shade = grad(0.4, 3.0, 0.75, 1.0)
    gear(k, (0.1, 1.75, -hz + 0.34), 1.12, 16, 0.2, "rust", "z", spokes=6, tooth=0.14)
    gear(k, (-1.36, 1.2, -hz + 0.34), 0.5, 8, 0.2, "brass", "z", spokes=4, phase=0.33, tooth=0.24)
    for x, y in ((0.1, 1.75), (-1.36, 1.2)):
        k.at_local(lambda: k.lathe([(0.1, -0.4), (0.1, 0.22), (0.05, 0.27)], 8, "iron_dark"), x, y, -hz + 0.34, 0, 90)
    k.shade = grad(0.0, 2.6, 0.7, 1.0)
    # левая стена с инструментом
    slab(k, [(-1.9, .2), (-1.9, 2.1), (-1.0, 2.1), (-0.75, 1.85), (-0.1, 1.8), (0.1, 1.35), (0.75, 1.25), (1.0, 0.7), (1.6, 0.6), (1.75, .2)], -hx - 0.15, -hx + 0.15, "plaster", side=True)
    stones(k, [(-0.05, 1.55, .5), (0.85, 1.0, .5), (1.5, 0.5, .5), (0.4, 0.6, .45), (-1.3, 0.8, .5), (-0.9, 1.05, .45)], rnd, -hx, True)
    k.box((-hx + 0.2, 1.5, -0.95), (0.06, 0.1, 1.3), "beam_light", bevel=0.015)
    for z, h, c in ((-1.4, 0.55, "iron"), (-1.1, 0.42, "iron_light"), (-0.8, 0.5, "iron")):
        k.box((-hx + 0.26, 1.42 - h / 2, z), (0.045, h, 0.055), "beam_light")
        k.box((-hx + 0.27, 1.44 - h, z), (0.07, 0.12, 0.2), c, bevel=0.015)
    # правая стена: низкая
    slab(k, [(-1.9, .2), (-1.9, 1.3), (-1.4, 1.15), (-1.2, 0.75), (-0.5, 0.65), (-0.3, .2)], hx - 0.15, hx + 0.15, "plaster", side=True)
    stones(k, [(-1.3, 0.95, .5), (-0.5, 0.5, .5), (0.05, 0.3, .5)], rnd, hx, True)
    # ворота: столбы, балка, одна створка ещё висит
    for x in (-1.75, 1.75):
        k.box((x, 1.45, hz), (0.28, 2.5, 0.42), "beam", bevel=0.03)
        k.sweep([(x, 2.1, hz), (x * 0.68, 2.62, hz)], 0.14, 0.14, "beam", side=(0, 0, 1))
    k.box((0, 2.78, hz), (4.3, 0.26, 0.46), "beam", bevel=0.03, rot=(0, 0, 1.2))
    k.at_local(lambda: gear(k, (0, 0, 0), 0.42, 10, 0.1, "brass", "z", spokes=4), 0, 3.12, hz, 0, 0, 0)
    k.at_local(lambda: door_leaf(k, 1.3, 2.2, "leaf_teal", "leaf_dark"), 1.62, 0.3, hz + 0.2, -38, 0, -3)
    slab(k, [(-2.45, .2), (-2.45, 1.0), (-2.1, 0.9), (-1.85, 1.2), (-1.85, .2)], hz - 0.15, hz + 0.15, "plaster")
    stones(k, [(-2.2, 0.85, .4), (2.15, 0.42, .5)], rnd, hz)
    rubble(k, [(2.7, 0.0, 0.7), (2.95, 0, 0.0), (1.8, 0.2, -1.0), (-2.75, 0, 2.2)], rnd)


def house_shed(k):
    """Лавка под навесом: половина полотна цела"""
    rnd = random.Random(23)
    k.shade = grad(-0.1, 2.2, 0.62, 1.0)
    for x, h in ((-1.95, 2.5), (1.95, 2.42)):
        k.box((x, h / 2 - 0.15, 1.15), (0.17, h + 0.3, 0.17), "beam_light", bevel=0.025)
    for x, h in ((-1.95, 3.0), (0.0, 2.95), (1.95, 2.9)):
        k.box((x, h / 2 - 0.15, -1.35), (0.18, h + 0.3, 0.18), "beam", bevel=0.025)
    k.box((0, 2.92, -1.35), (4.2, 0.15, 0.16), "beam", bevel=0.02, rot=(0, 0, -1.2))
    k.box((0, 2.45, 1.15), (4.2, 0.14, 0.15), "beam_light", bevel=0.02, rot=(0, 0, -1))
    for x in (-1.95, 0.0, 1.95):
        k.sweep([(x, 2.95, -1.45), (x, 2.44, 1.35)], 0.1, 0.11, "beam_light", side=(1, 0, 0))
    # задняя стенка из горбыля
    x = -1.85
    while x < 1.85:
        w = rnd.uniform(0.24, 0.36)
        if not (0.55 < x < 0.95):
            h = rnd.uniform(1.75, 2.3)
            k.box((x + w / 2, h / 2 - 0.05, -1.35 + 0.1), (w - 0.02, h + 0.1, 0.06), rnd.choice(("plank_old", "grey_wood", "plank_old", "beam_light")), bevel=0.012, rot=(0, 0, rnd.uniform(-1.2, 1.2)))
        x += w
    for z in (-0.95, -0.6, -0.25):
        h = rnd.uniform(1.0, 1.7) - (z + 0.95) * 0.5
        k.box((-1.95, h / 2 - 0.05, z), (0.06, h + 0.1, 0.32), rnd.choice(("plank_old", "grey_wood")), bevel=0.012, rot=(rnd.uniform(-1.5, 1.5), 0, 0))
    k.box((-0.7, 1.35, -1.08), (2.2, 0.06, 0.34), "plank_old", bevel=0.015, rot=(0, 0, 0.8))
    k.box((-0.7, 0.75, -1.08), (2.2, 0.06, 0.34), "plank_old", bevel=0.015, rot=(0, 0, -0.6))
    pots_row(k, [(-1.5, 0.78, -1.05, 0.13, 0.28, "pot"), (-1.1, 0.78, -1.05, 0.11, 0.34, "pot_pale"), (-0.2, 0.78, -1.05, 0.14, 0.24, "pot_dark"), (-0.8, 1.38, -1.05, 0.12, 0.26, "pot"), (0.15, 1.38, -1.05, 0.1, 0.3, "iron")])
    books(k, -1.55, 1.36, -1.05, (0.27, 0.31, 0.25, 0.29), ("violet", "mustard", "red", "leaf_teal"), rnd)
    # прилавок
    for i in range(5):
        k.box((-1.7 + i * 0.46, 0.44, 0.92), (0.44, 0.9, 0.07), ("red", "plaster", "red", "plaster", "red")[i], bevel=0.012, rot=(0, 0, rnd.uniform(-0.8, 0.8)))
    k.box((-0.78, 0.94, 0.78), (2.5, 0.09, 0.62), "beam_light", bevel=0.022, rot=(0, 0, 0.4))
    for x in (-1.85, 0.3):
        k.box((x, 0.44, 0.62), (0.1, 0.92, 0.1), "beam")
    # весы: Вабо против шестерёнок. Перевешивают шестерёнки
    k.at_local(lambda: scales(k), -0.5, 0.98, 0.78)
    pots_row(k, [(-1.55, 0.98, 0.78, 0.13, 0.26, "pot_pale")])
    # полотно: полосы, провис, заплаты; правая половина сорвана
    k.shade = lambda x, y, z: 0.8 + 0.2 * (1.4 - z) / 2.8
    n, m = 9, 5
    width = 4.3
    at = lambda i, j: (-2.15 + width * i / n, 3.05 - 0.55 * j / m - 0.13 * math.sin(math.pi * j / m) - (0.05 if i % 2 else 0), -1.6 + 3.2 * j / m)
    torn = [5, 5, 5, 6, 5, 4, 3, 2, 1]
    grid = [[k.v(*at(i, j)) for j in range(m + 1)] for i in range(n + 1)]
    under = [[k.v(at(i, j)[0], at(i, j)[1] - 0.025, at(i, j)[2]) for j in range(m + 1)] for i in range(n + 1)]
    for i in range(n):
        for j in range(min(m, torn[i])):
            c = {(1, 2): "mustard", (3, 1): "leaf_teal", (5, 0): "mustard"}.get((i, j), "red" if i % 2 else "plaster")
            k.cloth.add(k.face([grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]], c, smooth=True))
            k.cloth.add(k.face([under[i + 1][j], under[i + 1][j + 1], under[i][j + 1], under[i][j]], c, smooth=True))
        j = min(m, torn[i])
        a, b = at(i, j), at(i + 1, j)
        tip = ((a[0] + b[0]) / 2, min(a[1], b[1]) - 0.28, a[2] + 0.03)
        for pts in ([a, tip, b], [b, tip, a]):
            k.face(pts, "red" if i % 2 else "plaster")
    k.shade = grad(-0.1, 1.5, 0.62, 1.0)
    rubble(k, [(1.95, 0.0, 0.85), (-2.2, 0, 1.2)], rnd, 0.3)


def scales(k):
    k.lathe([(0.12, 0), (0.1, 0.03), (0.025, 0.06), (0.02, 0.42)], 8, "brass")
    k.box((0, 0.42, 0), (0.6, 0.025, 0.03), "brass", rot=(0, 0, -14))
    for s, y in ((-1, 0.27), (1, 0.13)):
        k.lathe([(0.05, y), (0.11, y + 0.03)], 8, "brass", center=(s * 0.28, 0, 0))
        k.box((s * 0.28, y + 0.12, 0), (0.01, 0.2, 0.01), "iron_dark")
    k.lathe([(0.01, 0.3), (0.045, 0.36), (0.01, 0.44)], 5, "vabo", center=(-0.28, 0, 0), smooth=False)
    gear(k, (0.28, 0.18, 0), 0.075, 7, 0.03, "rust", "y")
    gear(k, (0.29, 0.21, 0.01), 0.06, 7, 0.03, "rust_light", "y", phase=0.3)


TOP = 2.2  # площадка башенки


def house_tower(k):
    """Обломок башенки: снаружи лестница, наверху площадка с флюгером"""
    rnd = random.Random(31)
    k.shade = grad(-0.2, 2.6, 0.6, 1.0)
    x0, x1, z0, z1 = -2.1, 0.65, -1.5, 1.5
    k.box(((x0 + x1) / 2, TOP / 2 - 0.25, 0), (x1 - x0 - 0.5, TOP + 0.3, z1 - z0 - 0.5), "stone_dark")
    rows = 4
    h = (TOP + 0.2) / rows
    for r in range(rows):
        y = -0.3 + h * (r + 0.5) + (0.0 if r else -0.05)
        for sz in (-1, 1):
            n = 3 if r % 2 else 4
            w = (x1 - x0) / n
            for i in range(n):
                k.box((x0 + w * (i + 0.5), y, sz * (z1 - 0.22) + rnd.uniform(-0.03, 0.03)), (w - 0.02, h - 0.015, 0.5), "husk", S, 0.06, (0, rnd.uniform(-2, 2), 0))
        for x in (x0 + 0.22, x1 - 0.22):
            n = 3 if r % 2 else 2
            w = (z1 - z0 - 0.7) / n
            for i in range(n):
                k.box((x + rnd.uniform(-0.03, 0.03), y, z0 + 0.35 + w * (i + 0.5)), (0.5, h - 0.015, w - 0.02), "husk", S, 0.06, (0, rnd.uniform(-2, 2), 0))
    # пол площадки
    for i in range(7):
        w = (z1 - z0 - 0.1) / 7
        k.box(((x0 + x1) / 2, TOP - 0.04, z0 + 0.05 + w * (i + 0.5)), (x1 - x0 - 0.1, 0.09, w - 0.03), "plank_old" if i % 3 else "beam_light", bevel=0.014, rot=(0, rnd.uniform(-0.6, 0.6), 0))
    # дверь по росту Вабо
    k.box((-0.75, 0.55, z1 + 0.05), (0.98, 1.2, 0.12), "beam", bevel=0.025)
    k.at_local(lambda: door_leaf(k, 0.74, 0.98, "red", "red_dark"), -1.12, 0.06, z1 + 0.13)
    k.box((-0.75, -0.02, z1 + 0.35), (0.8, 0.14, 0.4), "husk", S, 0.04)
    # лестница справа, подъём от +Z к -Z
    n = 9
    for i in range(n):
        y = TOP * (i + 1) / n
        z = 2.35 - (i + 0.5) * 3.05 / n
        k.box((1.32, y / 2 - 0.15, z), (1.28, y + 0.3, 3.05 / n + 0.02), "husk", S, 0.045, (0, rnd.uniform(-1.2, 1.2), 0))
    k.box((1.32, TOP / 2 - 0.15, -1.1), (1.28, TOP + 0.3, 0.8), "husk", S, 0.06)
    # зубцы и угол, который ещё помнит крышу
    k.shade = grad(TOP - 0.3, 3.8, 0.72, 1.0)
    for x, z, w, d, hh in ((-1.93, 1.0, 0.36, 0.8, 0.55), (-1.93, 0.1, 0.36, 0.85, 0.75), (-0.9, 1.33, 0.8, 0.34, 0.5), (0.1, 1.33, 0.75, 0.34, 0.32), (-0.35, -1.33, 0.8, 0.34, 0.62), (1.55, -1.33, 0.75, 0.32, 0.45), (0.55, -1.33, 0.8, 0.34, 0.4)):
        k.box((x, TOP + hh / 2 - 0.02, z), (w, hh, d), "husk", S, 0.06, (0, rnd.uniform(-3, 3), 0))
    slab(k, [(-2.08, TOP), (-2.08, 3.7), (-1.6, 3.55), (-1.45, 3.1), (-1.0, 2.95), (-0.85, TOP)], -1.48, -1.18, "plaster")
    slab(k, [(-1.45, TOP), (-1.45, 3.6), (-0.95, 3.35), (-0.8, 2.85), (-0.5, TOP)], -2.08, -1.78, "plaster", side=True)
    k.box((-1.93, 2.95, -1.33), (0.4, 1.6, 0.4), "beam", bevel=0.03)
    stones(k, [(-1.25, 3.05, .4), (-0.95, 2.6, .4)], rnd, -1.33, thick=0.4)
    # флюгер: шестерёнка и стрелка
    k.box((-1.93, 4.0, -1.33), (0.05, 0.75, 0.05), "iron_dark")
    k.at_local(lambda: (gear(k, (0, 0, 0), 0.2, 9, 0.05, "brass", "z"), k.box((0, -0.26, 0), (0.85, 0.045, 0.04), "iron_dark"),
                        slab(k, [(0.4, -0.38), (0.4, -0.14), (0.62, -0.26)], -0.02, 0.02, "red"), slab(k, [(-0.6, -0.38), (-0.6, -0.14), (-0.4, -0.2), (-0.4, -0.32)], -0.02, 0.02, "red")), -1.93, 4.45, -1.33, 35, 0, 6)
    k.shade = grad(-0.1, 1.5, 0.62, 1.0)
    rubble(k, [(-2.4, 0.0, 1.5), (0.35, 0.0, 1.85), (-1.8, 0, -1.9)], rnd, 0.36)


# ---------------------------------------------------------------- куски: шаг 1.5 м, поворот 90°
def wall_foot(k, u0, u1, at, rnd, side=False):
    n = max(1, round((u1 - u0) / 0.75))
    w = (u1 - u0) / n
    for i in range(n):
        u = u0 + w * (i + 0.5)
        k.box((at, 0.08, u) if side else (u, 0.08, at), (0.5, 0.6, w - 0.02) if side else (w - 0.02, 0.6, 0.5), "husk", S, 0.06, (0, rnd.uniform(-2, 2), 0))


def piece_corner(k):
    """Угол: стены по x = -1.5 и z = -1.5, концы на +1.5"""
    rnd = random.Random(51)
    k.shade = grad(-0.1, 2.4, 0.64, 1.0)
    wall_foot(k, -1.25, 1.5, -1.5, rnd)
    wall_foot(k, -1.25, 1.5, -1.5, rnd, True)
    slab(k, [(-1.5, .3), (-1.5, 2.4), (-0.7, 2.45), (-0.45, 2.0), (0.3, 1.85), (0.5, 1.4), (1.1, 1.3), (1.5, 1.2), (1.5, .3)], -1.65, -1.35, "plaster")
    slab(k, [(-1.5, .3), (-1.5, 2.4), (-0.9, 2.3), (-0.7, 1.75), (0.0, 1.6), (0.35, 1.25), (1.5, 1.2), (1.5, .3)], -1.65, -1.35, "plaster", side=True)
    k.box((-1.5, 1.25, -1.5), (0.44, 2.7, 0.44), "beam", bevel=0.03)
    k.box((1.42, 0.65, -1.5), (0.26, 1.35, 0.42), "beam", bevel=0.03)
    k.box((-1.5, 0.65, 1.42), (0.42, 1.35, 0.26), "beam", bevel=0.03)
    stones(k, [(-0.4, 1.95, .5), (0.45, 1.55, .5), (0.9, 0.7, .5), (0.6, 0.95, .45)], rnd, -1.5)
    stones(k, [(-0.7, 1.95, .45), (0.2, 1.4, .5), (0.6, 0.75, .5)], rnd, -1.5, True)


def piece_door(k):
    """Стена с дверным проёмом вдоль x от -1.5 до 1.5"""
    rnd = random.Random(52)
    k.shade = grad(-0.1, 2.4, 0.64, 1.0)
    wall_foot(k, -1.5, -0.85, 0, rnd)
    wall_foot(k, 0.85, 1.5, 0, rnd)
    slab(k, [(-1.5, .3), (-1.5, 1.25), (-1.3, 1.6), (-1.2, 2.35), (-0.85, 2.7), (-0.85, .3)], -0.15, 0.15, "plaster")
    slab(k, [(0.85, .3), (0.85, 2.5), (1.15, 2.2), (1.25, 1.6), (1.5, 1.3), (1.5, .3)], -0.15, 0.15, "plaster")
    slab(k, [(-0.85, 2.4), (-0.85, 2.7), (-0.4, 2.95), (0.2, 2.85), (0.5, 2.5), (0.5, 2.4)], -0.15, 0.15, "plaster")
    for sx in (-1, 1):
        k.box((sx * 0.82, 1.1, 0), (0.22, 2.5, 0.44), "beam", bevel=0.03)
        k.box((sx * 1.42, 0.65, 0), (0.24, 1.35, 0.4), "beam", bevel=0.03)
    k.box((0, 2.42, 0), (2.15, 0.24, 0.48), "beam", bevel=0.03, rot=(0, 0, 1.5))
    k.box((0, -0.02, 0), (1.42, 0.12, 0.6), "husk", S, 0.04)
    k.at_local(lambda: door_leaf(k, 1.3, 2.1, "mustard", "straw"), -0.7, 0.08, -0.12, 74)
    stones(k, [(-1.25, 1.85, .4), (1.2, 1.9, .4), (1.3, 0.8, .4), (-0.1, 2.75, .45)], rnd, 0)
    k.at_local(lambda: gear(k, (0, 0, 0), 0.2, 9, 0.06, "brass", "z"), 0.05, 2.46, 0.27)


def piece_roof(k):
    """Обрушенная крыша: верх на стене z = -1.5 (y 2.3), низ на земле у z = +1.5. По ней можно взбежать"""
    rnd = random.Random(53)
    k.shade = grad(-0.1, 2.4, 0.6, 1.0)
    for x in (-1.3, 1.3):
        k.box((x, 1.0, -1.42), (0.22, 2.4, 0.22), "beam", bevel=0.03, rot=(0, 0, x * 1.5))
    k.box((0, 2.2, -1.42), (3.0, 0.2, 0.22), "beam", bevel=0.03, rot=(0, 0, 1))
    ang = math.degrees(math.atan2(2.3, 3.0))
    line = lambda t: (2.3 - 2.3 * t, -1.5 + 3.0 * t)
    for x, a, b in ((-1.3, -0.03, 1.02), (0.0, -0.06, 1.04), (1.3, 0.0, 0.98)):
        (ya, za), (yb, zb) = line(a), line(b)
        k.sweep([(x, ya - 0.08, za), (x, yb - 0.08, zb)], 0.13, 0.15, "beam_light", side=(1, 0, 0))
    n = 8
    for i in range(n):
        y, z = line((i + 0.5) / n)
        gaps = {2: (0.35, 1.0), 5: (-1.1, -0.5)}.get(i)
        x = -1.5
        parts = [(-1.5, gaps[0]), (gaps[1], 1.5)] if gaps else [(-1.5 - rnd.uniform(0, 0.08), 0.1), (0.12, 1.5 + rnd.uniform(-0.12, 0.08))]
        for a, b in parts:
            k.box(((a + b) / 2, y + 0.03, z), (b - a - 0.02, 0.06, 0.52), ("pot_dark", "red_dark", "pot", "red_dark")[(i + (a > 0)) % 4], bevel=0.014, rot=(ang - 5, rnd.uniform(-1.2, 1.2), 0))
    # под крышей всё забито обломками
    k.box((0, 0.35, -0.85), (2.5, 1.5, 0.9), "stone_dark", rot=(0, 0, 0))
    rubble(k, [(x, y, z) for x in (-1.25, 1.25) for y, z in ((0.0, -0.9), (0.0, -0.3), (0.35, -0.75), (0.0, 0.3), (0.7, -1.05))], rnd, 0.5)
    rubble(k, [(-0.8, 0.0, -1.55), (0.1, 0.0, -1.6), (0.85, 0.0, -1.5), (-0.4, 0.4, -1.4), (0.5, 0.4, -1.4)], rnd, 0.6)


HOUSES = {
    "House_Hearth": (house_hearth, [ramp(2.65, 2.15), box((-2.65, 1.3, -0.15), (0.34, 2.3, 4.3)), box((-2.65, 2.9, -0.35), (0.34, 1.0, 1.7)),
                                    box((-1.95, 1.1, 0), (0.95, 1.85, 1.95)), box((-1.5, 0.35, 0), (0.55, 0.32, 1.85)), box((-2.07, 3.0, 0), (0.75, 2.0, 1.25)),
                                    box((-0.65, 1.2, -2.15), (4.2, 2.1, 0.34)), box((2.05, 0.65, -2.15), (1.1, 1.0, 0.34)),
                                    box((-2.25, 0.6, 2.15), (0.85, 1.0, 0.36)), box((0.97, 1.4, 2.15), (1.6, 2.5, 0.38)), box((2.2, 0.75, 2.15), (0.95, 1.3, 0.36))]),
    "House_Corner": (house_corner, [ramp(1.42, 1.32), box((-0.35, 1.55, -1.32), (2.4, 2.8, 0.34)), box((1.2, 0.95, -1.32), (0.75, 1.6, 0.34)), box((-1.42, 1.15, -0.65), (0.34, 2.1, 1.5)),
                                    box((-1.42, 0.65, 0.75), (0.34, 1.0, 1.4)), box((-0.35, 0.45, -0.88), (1.8, 0.5, 0.56))]),
    "House_Workshop": (house_workshop, [ramp(2.35, 1.95), box((-0.3, 1.7, -1.95), (4.2, 3.2, 0.34)), box((2.1, 0.8, -1.95), (0.75, 1.4, 0.36)), box((-0.4, 1.5, -1.6), (3.2, 2.6, 0.36)),
                                        box((-2.35, 1.1, -0.9), (0.34, 2.0, 2.0)), box((-2.35, 0.65, 0.95), (0.34, 1.2, 1.7)), box((2.35, 0.65, -1.1), (0.34, 1.0, 1.7)),
                                        box((-2.05, 0.75, 1.95), (0.9, 1.2, 0.4)), box((-1.75, 1.45, 1.95), (0.32, 2.6, 0.44)), box((1.75, 1.45, 1.95), (0.32, 2.6, 0.44)),
                                        box((2.13, 1.35, 2.55), (1.35, 2.3, 0.2), -38), box((0, 2.8, 1.95), (4.3, 0.34, 0.46))]),
    "House_Shed": (house_shed, [box((0, 1.1, -1.3), (4.1, 2.3, 0.26)), box((-0.7, 0.75, -1.08), (2.25, 1.5, 0.4)), box((-1.95, 0.8, -0.6), (0.16, 1.7, 1.2)), box((-0.78, 0.48, 0.8), (2.5, 1.0, 0.66)),
                                box((-1.95, 1.2, 1.15), (0.2, 2.6, 0.2)), box((1.95, 1.2, 1.15), (0.2, 2.6, 0.2))]),
    "House_Tower": (house_tower, [box((-0.725, TOP / 2 - 0.2, 0), (2.8, TOP + 0.4, 3.05)), box((1.32, TOP / 2 - 0.2, -1.1), (1.3, TOP + 0.4, 0.84)),
                                  ("hull", [(x, y, z) for x in (0.67, 1.97) for y, z in ((-0.2, 2.68), (-0.2, -0.75), (TOP, -0.68))]),
                                  box((-1.93, TOP + 0.35, 0.5), (0.36, 0.8, 1.9)), box((-0.45, TOP + 0.25, 1.33), (1.95, 0.55, 0.34)), box((0.5, TOP + 0.28, -1.33), (2.9, 0.6, 0.34)),
                                  box((-1.5, TOP + 0.7, -1.33), (1.2, 1.5, 0.34)), box((-1.93, TOP + 0.65, -1.0), (0.36, 1.4, 1.0)), box((-0.75, 0.0, 1.8), (0.85, 0.12, 0.5))]),
    "House_PieceCorner": (piece_corner, [box((-0.95, 1.2, -1.5), (1.5, 2.6, 0.4)), box((0.65, 0.75, -1.5), (1.75, 1.7, 0.4)), box((-1.5, 1.2, -1.05), (0.4, 2.6, 1.1)), box((-1.5, 0.75, 0.5), (0.4, 1.7, 2.05))]),
    "House_PieceDoor": (piece_door, [box((-1.12, 1.2, 0), (0.78, 2.6, 0.4)), box((1.12, 1.2, 0), (0.78, 2.6, 0.4)), box((0, 2.65, 0), (1.5, 0.5, 0.4)), box((-0.55, 1.1, -0.75), (0.12, 2.1, 1.25), -16)]),
    "House_PieceRoof": (piece_roof, [("hull", [(x, y, z) for x in (-1.5, 1.5) for y, z in ((-0.2, 1.72), (2.36, -1.52), (-0.2, -1.6))])]),
}

# Готовые уголки: (что, x, y, z, поворот)
SETS = {
    # Ужин на двоих: один стул отодвинут, другой упал, дверь так и не открыли
    "Set_LateSupper": [("House_Hearth", 0, 0, 0, 0), ("Prop_Rug", 0.45, F, -0.35, 4), ("Prop_SupperTable", 0.45, F, -0.35, 4), ("Prop_Chair", 1.72, F, -0.3, -98), ("Prop_ChairFallen", -0.35, F, -1.3, 100),
                       ("Prop_Basket", 1.95, F, 1.4, 20), ("Prop_Pots", -2.02, F, -1.5, 30), ("Prop_Broom", 0.95, F, -1.6, 0), ("Prop_Toy", -0.75, 0.0, 3.35, -60), ("Prop_Lamp", 1.85, 0.02, 2.95, 0),
                       ("Prop_Barrel", 3.5, 0, -0.5, 0)],
    # Мастер чинил игрушечную утку, а чертежей набросал как на мост
    "Set_DuckRepair": [("House_Workshop", 0, 0, 0, 0), ("Prop_Workbench", 1.05, F, -1.0, 0), ("Prop_Toy", 1.05, 1.15, -0.95, 25), ("Prop_Papers", 0.75, F, 0.15, 0), ("Prop_Papers", -0.75, F, 0.6, 140), ("Prop_Papers", 0.4, 0.02, 3.1, 60),
                       ("Prop_GearS", -1.5, F, 0.3, 0), ("Prop_BoxStack", -3.6, 0, 0.6, 90), ("Prop_GearL", 3.55, -0.02, -0.7, 70), ("Prop_GearM", 3.45, 0.02, 0.85, 0), ("Prop_Sign", -2.7, 0, 3.0, 10), ("Prop_BookOpen", -1.45, F, -0.5, 40)],
    # Собирались стирать, но нашлась хорошая книга
    "Set_WashDay": [("House_Corner", 0, 0, 0, 0), ("Prop_BookOpen", 0.1, 0.66, -0.88, 12), ("Prop_BookStack", 0.98, F, -0.72, 0), ("Prop_Lamp", -0.9, F, 0.15, 0), ("Prop_Rug", 0.05, F, 0.35, 90),
                    ("Prop_Clothesline", 3.9, 0, 0.2, 68), ("Prop_Basket", 3.0, 0, 1.0, 0), ("Prop_Barrel", -2.3, 0, 0.4, 0), ("Prop_Bench", -2.35, 0, 1.9, 60), ("Prop_Broom", 1.75, 0.0, -1.0, -90)],
}


# ================================================================ сцены
WALL = 64  # как у остальных развалин уровня: держит героя, врагов и камеру


def num(v):
    return "%g" % (round(v, 4) + 0.0)


def vec3(*p):
    return ", ".join(num(c) for c in p)


def transform(x, y, z, yaw=0.0):
    c, q = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    return "Transform3D(%s)" % vec3(c, 0, q, 0, 1, 0, -q, 0, c, x, y, z)


def save_text(name, text):
    with open(os.path.join(OUT, name + ".tscn"), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def write_piece(name, shapes, far=0, shadow=True):
    q = SCALE.get(name, 1.0)
    look = ('mesh = ExtResource("mesh")' + ("" if shadow else "\ncast_shadow = 0") + ("\nvisibility_range_end = %.1f\nvisibility_range_end_margin = 5.0" % far if far else ""))
    out = '[gd_scene format=3]\n\n[ext_resource type="ArrayMesh" path="%s/meshes/%s.res" id="mesh"]\n\n' % (RES, name)
    if not shapes:
        save_text(name, out + '[node name="%s" type="MeshInstance3D"]\n%s\n' % (name, look))
        return
    nodes = ['[node name="%s" type="StaticBody3D"]\ncollision_layer = %d\ncollision_mask = 0' % (name, WALL), '[node name="Mesh" type="MeshInstance3D" parent="."]\n' + look]
    for i, s in enumerate(shapes):
        where = "" if s[0] == "hull" else "transform = %s\n" % transform(*(c * q for c in s[1]), s[3] if s[0] == "box" else 0)
        body = {"box": lambda: 'type="BoxShape3D" id="s%d"]\nsize = Vector3(%s)' % (i, vec3(*(c * q for c in s[2]))),
                "cyl": lambda: 'type="CylinderShape3D" id="s%d"]\nheight = %s\nradius = %s' % (i, num(s[3] * q), num(s[2] * q)),
                "hull": lambda: 'type="ConvexPolygonShape3D" id="s%d"]\npoints = PackedVector3Array(%s)' % (i, ", ".join(vec3(*p) for p in s[1]))}[s[0]]()
        out += "[sub_resource %s\n\n" % body
        nodes.append('[node name="Shape%d" type="CollisionShape3D" parent="."]\n%sshape = SubResource("s%d")' % (i + 1, where, i))
    save_text(name, out + "\n\n".join(nodes) + "\n")


def write_group(name, items, labels=()):
    kinds = list(dict.fromkeys(i[0] for i in items))
    out = "[gd_scene format=3]\n\n" + "".join('[ext_resource type="PackedScene" path="%s/%s.tscn" id="%s"]\n' % (RES, n, n) for n in kinds) + '\n[node name="%s" type="Node3D"]\n' % name
    seen = {}
    for n, x, y, z, yaw in items:
        seen[n] = seen.get(n, 0) + 1
        out += '\n[node name="%s" parent="." instance=ExtResource("%s")]\ntransform = %s\n' % (n + (str(seen[n]) if seen[n] > 1 else ""), n, transform(x, y, z, yaw))
    for text, x, y, z in labels:
        out += '\n[node name="Label_%s" type="Label3D" parent="."]\ntransform = %s\npixel_size = 0.004\nbillboard = 1\nmodulate = Color(1, 0.95, 0.8, 1)\ntext = "%s"\nfont_size = 72\noutline_size = 18\n' % (text, transform(x, y, z), text)
    return out


def write_showcase(size):
    """Витрина: домики, куски, мелочи и композиции рядами, с подписями"""
    items, labels, z = [], [], 0.0
    rows = [[n for n in HOUSES if "Piece" not in n], [n for n in HOUSES if "Piece" in n], list(PROPS)[:12], list(PROPS)[12:], list(SETS)]
    width = 0.0
    for r, row in enumerate(rows):
        gap = (2.4, 2.4, 1.1, 1.1, 5.0)[r]
        widths = [10.5 if n in SETS else max(size[n][0], 1.3) for n in row]
        total = sum(widths) + gap * (len(row) - 1)
        width = max(width, total)
        x = -total / 2
        for n, w in zip(row, widths):
            c = (0, 0) if n in SETS else size[n][3:5]
            items.append((n, x + w / 2 - c[0], 0, z - c[1], 0))
            labels.append((n, x + w / 2, 0.35 if r in (2, 3) else 0.45, z + (4.6 if n in SETS else size[n][2] / 2 + 0.75)))
            x += w + gap
        z += (8.5, 5.0, 4.0, 9.0, 0.0)[r]
    # как стыкуются куски: дверь закрывает угол (z + 1.5), крыша ложится на стену угла. Втроём в одну клетку нельзя: притолока ниже головы на скате
    for x, other, dz in ((12.5, "House_PieceDoor", 1.5), (17.5, "House_PieceRoof", 0)):
        items += [("House_PieceCorner", x, 0, 8.5, 0), (other, x, 0, 8.5 + dz, 0)]
        labels.append(("Corner_" + other[11:], x, 0.45, 11.4))
    out = write_group("showcase", items, labels)
    out = out.replace('\n[node name="showcase"', '\n[sub_resource type="ProceduralSkyMaterial" id="sky_mat"]\nsky_top_color = Color(0.36, 0.66, 0.92, 1)\nsky_horizon_color = Color(0.75, 0.88, 0.95, 1)\nground_horizon_color = Color(0.75, 0.88, 0.95, 1)\n\n'
                      '[sub_resource type="Sky" id="sky"]\nsky_material = SubResource("sky_mat")\n\n[sub_resource type="Environment" id="env"]\nbackground_mode = 2\nsky = SubResource("sky")\ntonemap_mode = 2\n\n'
                      '[sub_resource type="StandardMaterial3D" id="grass"]\nalbedo_color = Color(0.36, 0.55, 0.2, 1)\nroughness = 1.0\n\n[sub_resource type="BoxMesh" id="floor"]\nmaterial = SubResource("grass")\nsize = Vector3(%s)\n\n'
                      '[sub_resource type="BoxShape3D" id="floor_shape"]\nsize = Vector3(%s)\n\n[node name="showcase"' % ((vec3(width + 10, 1, 42),) * 2), 1)
    out += ('\n[node name="Floor" type="StaticBody3D" parent="."]\ntransform = %s\ncollision_layer = 8\ncollision_mask = 0\n\n[node name="Mesh" type="MeshInstance3D" parent="Floor"]\nmesh = SubResource("floor")\n'
            '\n[node name="Shape" type="CollisionShape3D" parent="Floor"]\nshape = SubResource("floor_shape")\n\n[node name="Env" type="WorldEnvironment" parent="."]\nenvironment = SubResource("env")\n'
            '\n[node name="Sun" type="DirectionalLight3D" parent="."]\ntransform = Transform3D(0.8, -0.35, 0.49, 0, 0.81, 0.58, -0.6, -0.46, 0.65, 0, 12, 0)\nlight_color = Color(1, 0.95, 0.84, 1)\nlight_energy = 1.2\nshadow_enabled = true\n'
            '\n[node name="Camera3D" type="Camera3D" parent="."]\ntransform = Transform3D(1, 0, 0, 0, 0.819, 0.574, 0, -0.574, 0.819, 0, 20, 44)\nfov = 60.0\n') % transform(0, -0.5, 13)
    save_text("showcase", out)


def write_import(names):
    """Настройки импорта: внешние материалы и меши файлами. Переписываются, только если появились новые меши."""
    where = os.path.join(OUT, "houses_kit.glb.import")
    uid = ""
    if os.path.exists(where):
        old = open(where, encoding="utf-8").read()
        if all('"houses_kit_%s"' % n in old for n in names):
            return
        found = re.search(r'^uid=.*\n', old, re.M)
        uid = found[0] if found else ""
    sub = {"materials": {m: {"use_external/enabled": True, "use_external/fallback_path": p, "use_external/path": p} for m, p in MATERIALS.values()},
           "meshes": {"houses_kit_" + n: {"generate/lightmap_uv": 0, "generate/lods": 1, "generate/shadow_meshes": 0, "lods/normal_merge_angle": 20.0, "save_to_file/enabled": True,
                                          "save_to_file/fallback_path": "%s/meshes/%s.res" % (RES, n), "save_to_file/path": "%s/meshes/%s.res" % (RES, n)} for n in names}}
    with open(where, "w", encoding="utf-8", newline="\n") as f:
        f.write('[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n%s\n[deps]\n\nsource_file="%s/houses_kit.glb"\n\n[params]\n\n_subresources=%s\n' % (uid, RES, json.dumps(sub, indent=0)))


def supper_table(k):
    prop_table(k)
    dishes(k)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    img = bpy.data.images.load(os.path.join(ROOT, "assets", "_master", "MasterTexture_v2.png"))
    px, w = list(img.pixels), img.size[0]
    for c in set(v for v in C.values() if len(v) == 2):
        o = ((w - 1 - int(c[1] * 51.85 + 26)) * w + int(c[0] * 51.8 + 26)) * 4
        CELLS[c] = tuple(px[o:o + 3])
    for m in MATS:
        bpy.data.materials.new(m).use_backface_culling = True
    kit = bpy.data.collections.new("Houses")
    bpy.context.scene.collection.children.link(kit)
    os.makedirs(os.path.join(OUT, "meshes"), exist_ok=True)
    PROPS_ALL = dict(PROPS, Prop_SupperTable=(supper_table, 0.9, PROPS["Prop_Table"][2], 60, True))
    size = {}

    def build(name, draw, high):
        k = Kit(name)
        q = SCALE.get(name, 1.0)
        k.shade = grad(0.0, high * q, 0.66, 1.0)
        k.at_local(lambda: draw(k), scale=q)
        ob = k.done(kit)
        pts = [(v.co.x, v.co.z, -v.co.y) for v in ob.data.vertices]
        lo, hi = [min(p[i] for p in pts) for i in range(3)], [max(p[i] for p in pts) for i in range(3)]
        size[name] = (hi[0] - lo[0], hi[1], hi[2] - lo[2], (hi[0] + lo[0]) / 2, (hi[2] + lo[2]) / 2)

    for name, (draw, shapes) in HOUSES.items():
        build(name, draw, 2.5)
        write_piece(name, shapes)
    for name, (draw, high, shapes, far, shadow) in PROPS_ALL.items():
        build(name, draw, high)
        write_piece(name, shapes, far, shadow)
    for (name, tris) in STATS:
        s = size[name]
        print("PIECE %-18s %5d  %.1f x %.1f  h %.1f  centre %.2f %.2f" % (name, tris, s[0], s[2], s[1], s[3], s[4]))
    for old, (new, _) in MATERIALS.items():
        bpy.data.materials[old].name = new
    write_import(list(size))
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "houses_kit.glb"), export_format="GLB", use_selection=True, export_yup=True, export_materials="EXPORT", export_image_format="NONE",
                              export_vertex_color="NAME", export_vertex_color_name="Col", export_all_vertex_colors=False, export_normals=True, export_tangents=False, export_animations=False)
    for name, items in SETS.items():
        save_text(name, write_group(name, items))
    write_showcase(size)


main()
