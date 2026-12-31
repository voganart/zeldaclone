"""Босс Цветок (уровень 2): модель, корень-стражник и поливалка. Концепт docs/design/sketches/enemies/boss_flower_A.png.
  blender -b --factory-startup -P tools/blender/gen_flower.py              собрать заново (сотрёт ручные правки в .blend)
  blender -b --factory-startup -P tools/blender/gen_flower.py -- --export  только выгрузить из .blend
-> tools/blender/flower_boss.blend + assets/models/characters/flower_boss/*.glb
Серый и цветущий вид — одна модель и две палитры: flower_palette.png и flower_bloom.png, смешивает их flower_look.gd.
Формы, анимации и выгрузка общие с монстрами Садов (gen_garden_monsters.py). Перёд: -Y в Blender, +Z в Godot."""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_garden_monsters as G  # noqa: E402
from gen_garden_monsters import Shape, armature, basis, fine, line, make_actions, on_round, rigid, skin, smooth  # noqa: E402

RES = "res://assets/models/characters/flower_boss/"
# имя: (серый гнилой, цветущий). g_ — светится само
PAIRS = {
    "head": ("6A6C81", "FFC93C"), "head_d": ("515365", "F7A52C"), "petal": ("595B70", "F2589C"), "petal_d": ("404051", "C93A8C"),
    "petal_in": ("686980", "FF8FBE"), "skirt": ("4F5064", "8E5BD8"), "skirt_d": ("393A4A", "6A3DB8"), "rot": ("33292F", "FFE27A"),
    "stem": ("68705F", "4FA63C"), "stem_d": ("525A4C", "3A8636"), "leaf": ("6A7360", "6CC046"), "leaf_d": ("525748", "48A03E"),
    "root": ("63635A", "7A9A48"), "root_d": ("4B4B43", "5C7E3C"), "thorn": ("241F24", "FF9FC4"), "thorn_l": ("3A3238", "FFC7DC"),
    "brow": ("2F2C34", "D98320"), "white": ("DAD6BE", "FFFFFF"), "pupil": ("1E1A20", "3A2430"), "maw": ("1E0E16", "7A2038"),
    "tooth": ("E6DDBE", "FFF6E0"), "tongue": ("9C4A60", "FF8FA2"), "lid": ("5E6075", "FFB934"), "cheek": ("6A6C81", "FF8E6A"),
    "frame": ("2FA698", "4FE0C8"), "mouth": ("1E1A20", "7A2038"), "metal": ("8A9296", "8A9296"), "metal_d": ("626A70", "626A70"),
    "gold": ("C89438", "F2BC48"), "gold_d": ("946A28", "C08C30"), "glass": ("7FB8B0", "8FE8DC"), "g_core": ("FF5E8A", "FFE48A"),
    "g_hot": ("FFB06A", "FFF6C8"),
}
G.COLORS.clear()
G.COLORS.update({n: c[0] for n, c in PAIRS.items()})
G.NAMES[:] = list(PAIRS)
G.OUT = os.path.join(G.CHAR_DIR, "flower_boss")
G.BLEND = os.path.join(G.HERE, "flower_boss.blend")
G.MONSTERS[:] = ["Flower", "FlowerRoot", "FlowerValve"]
G.LOOPS = ("sleep", "idle", "stun", "calm", "spray")
G.FACE_COLORS = ("white", "pupil", "tooth", "maw", "mouth", "tongue")
P = lambda *k: list(k)


def palettes():
    for name, i in (("flower_bloom", 1), ("flower_palette", 0)):
        G.PALETTE = os.path.join(G.OUT, name + ".png")
        G.COLORS.update({n: c[i] for n, c in PAIRS.items()})
        G.write_palette()


def turn(a):
    return Matrix.Rotation(math.radians(a), 3, "Z")


def petal(S, base, az, spine, widths, cup, color, back, bone, edge=0.0, spot=False):
    """Лепесток-чаша. spine: [(наружу, вверх)] от основания; widths — полуширина; cup — насколько края загнуты внутрь."""
    M, base = turn(az), Vector(base)
    n = 4                                            # точек от середины до края
    rings, K = [], len(spine)
    for k, ((r, z), w) in enumerate(zip(spine, widths)):
        a, b = spine[max(k - 1, 0)], spine[min(k + 1, K - 1)]
        t = Vector((0, -(b[0] - a[0]), b[1] - a[1])).normalized()
        nor = Vector((1, 0, 0)).cross(t)             # к середине цветка
        if nor.y < 0:
            nor = -nor
        w *= 1 + (edge if k % 2 else -edge) * (0 < k < K - 1)
        front, rear = [], []
        for i in range(-n, n + 1):
            u = i / n
            p = Vector((u * w, -r, z)) + nor * (cup * w * u * u)
            th = 0.055 * (1 - 0.7 * abs(u)) * (1 if 0 < k < K - 1 else 0.5) + (0.03 if i == 0 else 0)
            front.append(base + M @ (p + nor * th))
            rear.append(base + M @ (p - nor * th))
        rings.append(front + rear[::-1])
    m = 2 * n + 1
    b0 = len(S.faces)
    S.loft(rings, color, rigid(bone), lines=(0, m - 1, m, 2 * m - 1), hard=())
    for f in range(b0, len(S.faces)):
        q = f - b0
        if q < (K - 1) * 2 * m and q % (2 * m) < m - 1:
            S.cols[f] = back                          # внутренняя сторона другого цвета
        elif spot and q < (K - 1) * 2 * m and q // (2 * m) >= K - 4:
            S.cols[f] = "rot"                         # гнилой кончик


def orient(arm, names):
    """Кость смотрит наружу: pitch + раскрывает лепесток."""
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for n, a in names.items():
        eb = arm.data.edit_bones[n]
        eb.align_roll(turn(a) @ eb.z_axis)
    bpy.ops.object.mode_set(mode="OBJECT")


CROWN = {"c0": 62, "c1": 118, "c2": 180, "c3": 242, "c4": 298}
SKIRT = {"s%d" % i: 25 + i * 51.43 for i in range(7)}
ROOTS = {"r%d" % i: 12 + i * 45 for i in range(8)}


def flower():
    who = "Flower"
    prof = fine([(0.28, 1.95), (0.80, 2.10), (1.14, 2.50), (1.24, 2.95), (1.12, 3.45), (0.80, 3.95), (0.42, 4.35), (0.12, 4.62)])
    lobe = lambda a: 0.965 + 0.035 * math.cos(6 * a)
    on = on_round(lambda a, z: line([(q, r) for r, q in prof], z) * lobe(a))
    eye = lambda s: on(0.46 * s, 3.30, -0.10)
    bones = [("root", (0, 0, 0), None), ("stem1", (0, 0, 0.25), "root"), ("stem2", (0, 0, 1.10), "stem1"), ("head", (0, 0, 1.95), "stem2"),
             ("upper", on(0, 2.86, -0.12), "head"), ("jaw", on(0, 2.70, -0.12), "head"), ("frown", on(0, 2.72, -0.1), "head"), ("smile", on(0, 2.78, -0.1), "head"),
             ("tongue", on(0, 2.62, -0.05), "jaw"), ("crack", on(0, 3.0, -0.2), "head")]
    for s, l in ((1, "l"), (-1, "r")):
        bones += [("eye_" + l, eye(s), "head"), ("lid_" + l, eye(s), "head"), ("brow_" + l, eye(s) + Vector((0, -0.2, 0.36)), "head"),
                  ("leaf_" + l, (0.30 * s, 0, 1.05), "stem1"), ("tip_" + l, (1.20 * s, -0.1, 1.30), "leaf_" + l)]
    base = lambda a, r, z: turn(a) @ Vector((0, -r, 0)) + Vector((0, 0, z))
    bones += [(n, base(a, 0.72, 2.12), "head") for n, a in CROWN.items()]
    bones += [(n, base(a, 0.55, 2.02), "head") for n, a in SKIRT.items()]
    bones += [(n, base(a, 0.35, 0.45), "root") for n, a in ROOTS.items()]
    arm = armature(who, bones)
    orient(arm, {**CROWN, **SKIRT, **ROOTS})
    names = [b[0] for b in bones]
    B = Shape()

    def body(v, i):
        a, b = smooth((v.z - 0.75) / 0.7), smooth((v.z - 1.55) / 0.5)
        return {"stem1": 1 - a, "stem2": a * (1 - b), "head": a * b}
    # стебель и корни
    B.tube([(0, 0, 0.15), (0.03, 0.03, 0.7), (-0.04, 0.05, 1.3), (0, 0, 2.05)], [0.50, 0.36, 0.30, 0.36], ["stem"] * 0 or "stem", body, 9, k=3)
    for z, a in ((0.85, 40), (1.2, 200), (1.5, 110), (1.65, -50)):
        d = turn(a) @ Vector((0, -1, 0))
        B.revolve([(0, 0), (0.075, 0), (0, 0.26)], 7, "thorn", body, basis(Vector((0, 0, z)) + d * 0.30, d + Vector((0, 0, 0.5))), hard=(1,))
    for n, a in ROOTS.items():
        k = int(n[1])
        M, L = turn(a), 2.25 + 0.35 * ((k * 5) % 3 - 1)
        sway = 0.28 * (-1) ** k
        pts = [(0, -0.10, 0.62), (0.05, -0.62, 0.50), (sway, -1.25, 0.20), (sway * 0.4, -L * 0.8, 0.08), (sway * 1.3, -L, -0.05)]
        B.tube([M @ Vector(p) for p in pts], [0.30, 0.26, 0.20, 0.13, 0.03], "root" if k % 2 else "root_d", rigid(n), 7, k=2)
        for q, (y, z) in enumerate(((-0.75, 0.60), (-1.25, 0.34), (-1.72, 0.18))):
            if (k + q) % 3:
                B.revolve([(0, -0.04), (0.085, -0.04), (0, 0.34)], 7, "thorn", rigid(n), basis(M @ Vector((sway * 0.7, y, z)), M @ Vector((0.25 * (-1) ** q, -0.3, 1))), hard=(1,))
    # листья
    for s, l in ((1, "l"), (-1, "r")):
        wl = lambda v, i, l=l: {"tip_" + l: smooth((abs(v.x) - 0.95) / 0.5), "leaf_" + l: 1 - smooth((abs(v.x) - 0.95) / 0.5)}
        B.tube([(0.22 * s, 0, 1.0), (0.45 * s, -0.03, 1.08), (0.70 * s, -0.06, 1.20)], [0.09, 0.075, 0.06], "stem_d", wl, 5)
        rr = []
        for x, hw, z in fine([(0.60, 0.05, 1.16), (0.90, 0.40, 1.32), (1.30, 0.52, 1.38), (1.70, 0.40, 1.28), (2.05, 0.16, 1.05), (2.25, 0.02, 0.86)]):
            hw *= 1.12 if round(x * 10) % 2 else 0.92
            rr.append([Vector((x * s, y - 0.10, z + d)) for y, d in ((-hw, 0.10), (-hw * .5, 0.02), (0, -0.03), (hw * .5, 0.02), (hw, 0.10), (hw, 0.15), (hw * .5, 0.075), (0, 0.03), (-hw * .5, 0.075), (-hw, 0.15))])
        f0 = len(B.faces)
        B.loft(rr, "leaf" if s > 0 else "leaf_d", wl, lines=(0, 4, 5, 9, 7), hard=())
        for f in range(f0 + 5 * 10, f0 + 7 * 10):
            if (f - f0) % 10 in (5, 6):
                B.cols[f] = "rot"                     # гнилая дыра, а у цветущего — жёлтое пятнышко
    # бутон
    n = 36
    rings = [[Vector((math.sin(a) * r * lobe(a), -math.cos(a) * r * lobe(a), z)) for a in (2 * math.pi * i / n for i in range(n))] for r, z in prof]
    B.loft(rings, "head", body, hard=())
    for a in range(30, 390, 60):                      # швы бутона
        pts = [turn(a) @ Vector((0, -(r * 0.93 + 0.012), z)) for r, z in prof[3:]]
        if abs((a + 180) % 360 - 180) > 40:
            B.tube(pts, [0.03] * len(pts), "head_d", rigid("head"), 3, k=1)
    # светящиеся трещины
    for pts, w in (([(0.02, 4.15), (-0.05, 3.9), (0.05, 3.62), (0, 3.42)], 0.05), ([(-0.80, 3.62), (-0.86, 3.3), (-0.78, 3.0), (-0.84, 2.6)], 0.045), ([(0.84, 3.05), (0.76, 2.8), (0.84, 2.55), (0.74, 2.3)], 0.045)):
        q = [on(x, z, 0.012) for x, z in fine(pts, 2)]
        B.tube(q, [w * (0.35 + 0.65 * math.sin(math.pi * (i + 0.4) / len(q))) for i in range(len(q))], "g_core", rigid("crack"), 3, k=1)
    # глаза, веки, брови
    for s, l in ((1, "l"), (-1, "r")):
        e = eye(s)
        B.eye(e, 0.27, "eye_" + l, (6 * s, 6), 0.42, 12)
        B.lid(e, 0.30, "lid_" + l, "lid", 0)
        B.brow(e + Vector((0.01 * s, -0.24, 0.29)), 0.33, 0.075, 0, "brow_" + l)
        B.ball(on(0.86 * s, 2.86, -0.10), (0.17, 0.14, 0.13), "cheek", rigid("head"), 9, 5)
    # пасть: линия закрыта, кости upper и jaw растягивают её
    top = [(-0.66, 2.86), (-0.36, 2.80), (0, 2.79), (0.36, 2.80), (0.66, 2.86)]
    bot = [(-0.66, 2.83), (-0.36, 2.71), (0, 2.68), (0.36, 2.71), (0.66, 2.83)]
    B.maw(on, top, bot, "upper", "jaw", [(-0.50, 0.075, 0.17), (-0.30, 0.09, 0.25), (-0.10, 0.075, 0.17), (0.10, 0.075, 0.17), (0.30, 0.09, 0.25), (0.50, 0.075, 0.17)],
          [(-0.40, 0.08, 0.19), (-0.20, 0.08, 0.22), (0, 0.075, 0.17), (0.20, 0.08, 0.22), (0.40, 0.08, 0.19)])
    B.ball(on(0, 2.66, -0.02), (0.24, 0.10, 0.07), "tongue", rigid("tongue"), 9, 5)
    # хмурая складка спящего и улыбка цветущего: видна одна из трёх
    B.patch(on, [(-0.42, 2.62), (-0.2, 2.76), (0, 2.80), (0.2, 2.76), (0.42, 2.62)], [(-0.42, 2.60), (-0.2, 2.69), (0, 2.72), (0.2, 2.69), (0.42, 2.60)], 0.03, "mouth", lambda t: {"frown": 1}, rows=2)
    B.patch(on, [(-0.52, 2.92), (-0.25, 2.80), (0, 2.77), (0.25, 2.80), (0.52, 2.92)], [(-0.52, 2.89), (-0.30, 2.60), (0, 2.48), (0.30, 2.60), (0.52, 2.89)], 0.03, "mouth", lambda t: {"smile": 1}, rows=4)
    B.patch(on, [(-0.24, 2.60), (0, 2.65), (0.24, 2.60)], [(-0.24, 2.59), (0, 2.50), (0.24, 2.59)], 0.045, "tongue", lambda t: {"smile": 1}, rows=2, cols=8)
    # венец обнимает бутон, юбка торчит под ним
    sp = [(0.0, 0.0), (0.42, 0.42), (0.62, 0.95), (0.60, 1.50), (0.42, 2.00), (0.24, 2.36), (0.16, 2.58)]
    for i, (nm, a) in enumerate(CROWN.items()):
        k = (1.0, 1.12, 1.18, 1.06, 0.95)[i]
        q = fine([(r, z * k, w) for (r, z), w in zip(sp, (0.24, 0.52, 0.70, 0.66, 0.44, 0.20, 0.02))])
        petal(B, base(a, 0.72, 2.12), a, [t[:2] for t in q], [t[2] for t in q], 0.45, "petal", "petal_in", nm, 0.05, True)
    sk = [(0.0, 0.0), (0.45, 0.10), (0.90, 0.05), (1.25, -0.16), (1.48, -0.46), (1.56, -0.72)]
    for i, (nm, a) in enumerate(SKIRT.items()):
        k = 1 + 0.10 * ((i * 3) % 4 - 1.5)
        q = fine([(r * k, z * k + (0.06 if i % 2 else 0), w) for (r, z), w in zip(sk, (0.20, 0.42, 0.50, 0.40, 0.20, 0.02))])
        petal(B, base(a, 0.55, 2.02), a, [t[:2] for t in q], [t[2] for t in q], 0.22, "skirt_d" if i % 2 else "skirt", "skirt", nm, 0.07, True)
    # обломок теплицы на боку: врос в лепесток
    R = lambda a, z, r=1.42: turn(a) @ Vector((0, -r, z))
    grid = [[R(a, z, 1.40 + 0.10 * math.sin((z - 2.6) * 2)) for z in (2.65, 3.1, 3.55, 3.95)] for a in (48, 66, 84)]
    for g in grid:
        B.tube(g[:3 if g is grid[0] else 4], [0.045] * (3 if g is grid[0] else 4), "frame", rigid("c0"), 2, k=1)
    for z in range(3):
        B.tube([g[z] for g in grid], [0.045] * 3, "frame", rigid("c0"), 2, k=1)
    skin(arm, B.make(who + ".Body", names, mat="flower"))

    both = lambda n, d: {n + "_l": d, n + "_r": d}
    mir = lambda n, ch, keys: {n + "_l": {ch: keys}, n + "_r": {ch: [(f, -v) for f, v in keys]}}
    crown = lambda keys, lag=0: {n: {"pitch": [(f if f in (0, keys[-1][0]) else f + lag * (i % 2), v) for f, v in keys]} for i, n in enumerate(CROWN)}
    skirt = lambda keys, lag=0: {n: {"pitch": [(f if f in (0, keys[-1][0]) else f + lag * (i % 3), v) for f, v in keys]} for i, n in enumerate(SKIRT)}
    roots = lambda keys, lag=0: {n: {"pitch": [(f if f in (0, keys[-1][0]) else f + lag * (i % 3), v) for f, v in keys]} for i, n in enumerate(ROOTS)}

    def mouth(keys, tongue=None):
        """Раскрытие пасти: 0 закрыта, 1 настежь."""
        return {"jaw": {"up": [(f, -0.50 * v) for f, v in keys], "fwd": [(f, 0.10 * v) for f, v in keys]}, "upper": {"up": [(f, 0.16 * v) for f, v in keys]},
                "tongue": {"u": [(f, max(0.02, min(1.3, v * 1.5))) for f, v in keys]}}
    lids = lambda keys: both("lid", {"pitch": keys})          # + закрывает
    brows = lambda tilt, up: {**mir("brow", "roll", tilt), **{}} | {"brow_l": {"roll": tilt, "up": up}, "brow_r": {"roll": [(f, -v) for f, v in tilt], "up": up}}
    flat = lambda L, v: P((0, v), (L, v))
    ANGRY, SAD = 24, -20
    HIDE = 0.02
    closed = {"upper": {"u": 0.02}, "jaw": {"u": 0.02}}
    m = G.merge if hasattr(G, "merge") else None

    def mix(*ds):
        out = {}
        for d in ds:
            for b, c in d.items():
                out.setdefault(b, {}).update(c)
        return out
    anims = {
        # стоит как декорация: повис, глаза закрыты, еле дышит
        "sleep": (150, mix({
            "stem1": {"pitch": flat(150, 4), "roll": P((0, 0), (75, 1.2), (150, 0))}, "stem2": {"pitch": P((0, 10), (75, 11.5), (150, 10))},
            "head": {"pitch": P((0, 16), (75, 18), (150, 16)), "s": P((0, 1), (75, 1.012), (150, 1))},
            "frown": {"u": flat(150, 1)}, "upper": {"u": flat(150, HIDE)}, "jaw": {"u": flat(150, HIDE)},
            **mir("leaf", "roll", P((0, 22), (75, 24), (150, 22)))}, lids(flat(150, 78)), brows(flat(150, SAD), flat(150, -0.03)), skirt(P((0, 14), (75, 16), (150, 14))))),
        # глаза открылись, поднял голову, наклонил её и уставился; на 80-м кадре ухмылка с зубами
        "wake": (120, mix({
            "stem1": {"pitch": P((0, 4), (40, -4), (75, 2), (120, 0))}, "stem2": {"pitch": P((0, 10), (18, 13), (45, -6), (78, 6), (120, 4))},
            "head": {"pitch": P((0, 16), (20, 20), (48, -8), (80, 10), (120, 8)), "roll": P((0, 0), (52, 0), (78, 13), (104, 13), (120, 8)), "s": P((0, 1), (20, 0.95), (45, 1.05), (70, 1), (120, 1))},
            "frown": {"u": P((0, 1), (70, 1), (80, HIDE), (120, HIDE))}, "upper": {"u": P((0, HIDE), (70, HIDE), (82, 1), (120, 1))}, "jaw": {"u": P((0, HIDE), (70, HIDE), (82, 1), (120, 1)), "up": P((0, 0), (76, 0), (92, -0.14), (120, -0.10))},
            **mir("leaf", "roll", P((0, 22), (22, 28), (48, -14), (120, 0)))},
            lids(P((0, 78), (20, 78), (32, 8), (38, 40), (46, 6), (120, 18))), brows(P((0, SAD), (30, SAD), (72, ANGRY), (120, ANGRY)), P((0, -0.03), (32, 0.05), (72, -0.05), (120, -0.05))),
            crown(P((0, 0), (22, -4), (48, 14), (120, 3)), 3), skirt(P((0, 14), (22, 18), (48, -12), (120, 0)), 3), roots(P((0, 0), (24, 3), (44, -5), (120, 0)), 4))),
        # рёв: пасть настежь, лепестки веером
        "roar": (66, mix({
            "stem1": {"pitch": P((0, 0), (12, -10), (22, 8), (50, 7), (66, 0))}, "stem2": {"pitch": P((0, 4), (12, -16), (22, 14), (50, 12), (66, 4))},
            "head": {"pitch": P((0, 8), (12, -20), (22, 4), (50, 2), (66, 4)), "roll": P((0, 8), (22, -4), (32, 5), (42, -4), (66, 0)), "s": P((0, 1), (12, 0.92), (22, 1.10), (50, 1.07), (66, 1))},
            **mir("leaf", "roll", P((0, 0), (12, 26), (24, -34), (50, -28), (66, 0)))},
            mouth(P((0, 0.2), (12, 0), (22, 1.25), (50, 1.15), (66, 0.1))), lids(P((0, 18), (12, 45), (22, -4), (50, 4), (66, 14))), brows(P((0, ANGRY), (22, 32), (66, ANGRY)), P((0, -0.05), (22, 0.04), (66, -0.05))),
            crown(P((0, 3), (12, -7), (22, 40), (50, 36), (66, 3)), 2), skirt(P((0, 0), (12, 14), (22, -24), (50, -18), (66, 0)), 2), roots(P((0, 0), (12, 4), (22, -9), (50, -6), (66, 0)), 2), {"crack": {"fwd": P((0, 0), (22, 0.05), (66, 0))}})),
        # высматривает: покачивается, скалится
        "idle": (96, mix({
            "stem1": {"roll": P((0, 0), (24, 4), (72, -4), (96, 0))}, "stem2": {"roll": P((0, 0), (30, 4), (78, -4), (96, 0)), "pitch": P((0, 4), (48, 8), (96, 4))},
            "head": {"roll": P((0, 0), (36, -7), (82, 7), (96, 0)), "pitch": P((0, 4), (48, 8), (96, 4)), "s": P((0, 1), (48, 1.025), (96, 1))},
            **mir("leaf", "roll", P((0, 0), (40, 8), (74, -6), (96, 0)))},
            mouth(P((0, 0.1), (48, 0.22), (96, 0.1))), lids(P((0, 14), (56, 14), (60, 60), (64, 14), (96, 14))), brows(P((0, ANGRY), (48, 28), (96, ANGRY)), flat(96, -0.05)),
            crown(P((0, 3), (48, 8), (96, 3)), 4), skirt(P((0, 0), (48, -7), (96, 0)), 4), roots(P((0, 0), (48, -2), (96, 0)), 5))),
        # шипы: сжался и надулся (до 24), выстрел — кадр 27
        "thorns": (54, mix({
            "stem1": {"s": P((0, 1), (20, 0.84), (25, 0.82), (28, 1.08), (54, 1))}, "head": {"s": P((0, 1), (20, 0.90), (25, 0.88), (28, 1.16), (36, 0.97), (54, 1)), "u": None, "yaw": P((0, 0), (24, -20), (32, 26), (54, 0)), "pitch": P((0, 4), (24, 14), (29, -6), (54, 4))},
            **mir("leaf", "roll", P((0, 0), (22, 30), (29, -36), (54, 0)))},
            mouth(P((0, 0.1), (24, 0), (29, 0.8), (54, 0.1))), lids(P((0, 14), (20, 55), (25, 60), (29, 0), (54, 14))), brows(P((0, ANGRY), (24, 34), (54, ANGRY)), flat(54, -0.05)),
            crown(P((0, 3), (20, -8), (25, -9), (29, 44), (38, 26), (54, 3))), skirt(P((0, 0), (20, 26), (25, 28), (29, -30), (54, 0))), roots(P((0, 0), (22, 4), (29, -8), (54, 0))))),
        # укус: отвёл голову (до 24), бросок вниз и вперёд — кадр 30, голова лежит на полу до 52-го
        "bite": (78, mix({
            "stem1": {"pitch": P((0, 0), (22, -20), (26, -22), (31, 56), (54, 54), (78, 0)), "sz": P((0, 1), (24, 0.9), (31, 1.3), (54, 1.25), (78, 1))},
            "stem2": {"pitch": P((0, 4), (22, -26), (26, -28), (31, 40), (54, 38), (78, 4)), "sz": P((0, 1), (24, 0.9), (31, 1.3), (54, 1.25), (78, 1))},
            "head": {"pitch": P((0, 4), (22, 10), (26, 8), (31, -62), (54, -58), (78, 4)), "sz": P((0, 1), (24, 1.06), (31, 0.62), (54, 0.64), (78, 1))},
            **mir("leaf", "roll", P((0, 0), (24, -20), (31, 26), (54, 22), (78, 0)))},
            mouth(P((0, 0.1), (22, 1.2), (28, 1.35), (32, 0), (54, 0.05), (78, 0.1))), lids(P((0, 14), (24, 0), (32, 66), (54, 40), (78, 14))), brows(P((0, ANGRY), (24, 34), (54, 10), (78, ANGRY)), flat(78, -0.05)),
            crown(P((0, 3), (24, 22), (31, -4), (54, 2), (78, 3)), 2), skirt(P((0, 0), (24, -16), (31, 12), (78, 0))), roots(P((0, 0), (24, 3), (31, -4), (78, 0))))),
        # листьями по земле: замах (до 20), удар — кадр 25, корни вздыбились
        "slam": (54, mix({
            "stem1": {"s": P((0, 1), (18, 1.12), (25, 0.80), (34, 1.03), (54, 1))}, "stem2": {"pitch": P((0, 4), (18, -14), (25, 20), (54, 4))},
            "head": {"pitch": P((0, 4), (18, -14), (25, 18), (54, 4)), "s": P((0, 1), (18, 1.05), (25, 0.9), (54, 1))},
            **mir("leaf", "roll", P((0, 0), (18, -62), (22, -66), (26, 40), (36, 30), (54, 0)))},
            mouth(P((0, 0.1), (18, 0.7), (26, 0.05), (54, 0.1))), lids(P((0, 14), (18, 0), (26, 50), (54, 14))), brows(P((0, ANGRY), (24, 34), (54, ANGRY)), flat(54, -0.05)),
            crown(P((0, 3), (18, 16), (26, -6), (54, 3)), 2), skirt(P((0, 0), (18, -14), (26, 16), (54, 0))), roots(P((0, 0), (18, -14), (25, 5), (54, 0))))),
        "hit": (18, mix({
            "stem2": {"pitch": P((0, 4), (4, -14), (10, 7), (18, 4))}, "head": {"pitch": P((0, 4), (4, -14), (10, 9), (18, 4)), "roll": P((0, 0), (4, 9), (10, -6), (18, 0)), "s": P((0, 1), (4, 0.88), (9, 1.05), (18, 1))}},
            mouth(P((0, 0.2), (4, 0.7), (18, 0.2))), lids(P((0, 14), (4, 74), (10, 60), (18, 14))), brows(P((0, ANGRY), (5, SAD), (18, ANGRY)), flat(18, 0)), crown(P((0, 3), (5, 16), (18, 3))), skirt(P((0, 0), (5, -14), (18, 0))))),
        # сердцевина открыта: раскис, лепестки распались, язык наружу
        "stun": (60, mix({
            "stem1": {"pitch": P((0, 24), (30, 27), (60, 24)), "roll": P((0, 0), (15, 4), (45, -4), (60, 0))}, "stem2": {"pitch": P((0, 34), (30, 38), (60, 34))},
            "head": {"pitch": P((0, 2), (30, 6), (60, 2)), "roll": P((0, -6), (18, 9), (46, -10), (60, -6)), "sz": flat(60, 0.86)},
            "crack": {"fwd": P((0, 0.06), (30, 0.10), (60, 0.06))}, **mir("leaf", "roll", P((0, 40), (30, 46), (60, 40)))},
            mouth(P((0, 0.75), (30, 0.95), (60, 0.75))), lids(P((0, 40), (30, 30), (60, 40))), brows(flat(60, SAD), flat(60, 0.04)),
            crown(P((0, 66), (30, 72), (60, 66)), 4), skirt(P((0, 18), (30, 22), (60, 18)), 3), roots(P((0, 6), (30, 8), (60, 6))),
            {"eye_l": {"yaw": P((0, 0), (15, 22), (45, -22), (60, 0)), "pitch": P((0, -18), (30, 18), (60, -18))}, "eye_r": {"yaw": P((0, 0), (15, -22), (45, 22), (60, 0)), "pitch": P((0, -18), (30, 18), (60, -18))}})),
        # полили: вздрогнул, встряхнулся
        "drink": (48, mix({
            "stem1": {"s": P((0, 1), (8, 0.88), (22, 1.10), (48, 1))}, "stem2": {"pitch": P((0, 4), (8, 12), (22, -10), (48, 4))},
            "head": {"pitch": P((0, 4), (8, 14), (22, -18), (48, 4)), "roll": P((0, 0), (12, 14), (20, -14), (28, 11), (48, 0)), "s": P((0, 1), (8, 0.92), (22, 1.08), (48, 1))},
            **mir("leaf", "roll", P((0, 0), (8, 24), (22, -30), (48, 0)))},
            mouth(P((0, 0.1), (14, 0.8), (34, 0.5), (48, 0.1))), lids(P((0, 14), (6, 76), (30, 70), (48, 14))), brows(P((0, ANGRY), (12, SAD), (34, SAD), (48, ANGRY)), flat(48, 0)),
            crown(P((0, 3), (8, -5), (24, 30), (48, 3)), 3), skirt(P((0, 0), (8, 16), (24, -20), (48, 0)), 3))),
        # зацвёл: сжался, распахнулся, лепестки легли венком
        "bloom": (120, mix({
            "stem1": {"s": P((0, 1), (30, 0.80), (56, 1.14), (74, 0.98), (120, 1))}, "stem2": {"pitch": P((0, 4), (30, 18), (56, -12), (120, 0))},
            "head": {"pitch": P((0, 4), (30, 24), (56, -22), (84, 2), (120, 0)), "yaw": P((0, 0), (30, -30), (62, 14), (120, 0)), "s": P((0, 1), (30, 0.84), (56, 1.14), (74, 0.98), (120, 1))},
            "upper": {"u": P((0, 1), (24, 1), (36, HIDE), (120, HIDE))}, "jaw": {"u": P((0, 1), (24, 1), (36, HIDE), (120, HIDE))}, "smile": {"u": P((0, HIDE), (46, HIDE), (64, 1.1), (120, 1))},
            **mir("leaf", "roll", P((0, 0), (30, 34), (58, -44), (120, -16)))},
            lids(P((0, 14), (24, 78), (56, 78), (72, -30), (120, -26))), brows(P((0, ANGRY), (30, SAD), (120, -8)), P((0, -0.05), (30, 0), (66, 0.14), (120, 0.10))),
            crown(P((0, 3), (30, -9), (58, 74), (76, 54), (120, 58)), 4), skirt(P((0, 0), (30, 22), (58, -34), (120, -20)), 3), roots(P((0, 0), (30, 5), (58, -8), (120, 0)), 3))),
        "calm": (120, mix({
            "stem1": {"roll": P((0, 0), (30, 3), (90, -3), (120, 0))}, "stem2": {"roll": P((0, 0), (36, 4), (96, -4), (120, 0))}, "head": {"roll": P((0, 0), (42, 7), (100, -7), (120, 0)), "s": P((0, 1), (60, 1.025), (120, 1))},
            "upper": {"u": flat(120, HIDE)}, "jaw": {"u": flat(120, HIDE)}, "smile": {"u": P((0, 1), (60, 1.08), (120, 1))}, **mir("leaf", "roll", P((0, -16), (60, -26), (120, -16)))},
            lids(P((0, -26), (70, -26), (74, 60), (78, -26), (120, -26))), brows(flat(120, -8), P((0, 0.10), (60, 0.13), (120, 0.10))),
            crown(P((0, 58), (60, 64), (120, 58)), 5), skirt(P((0, -20), (60, -26), (120, -20)), 4))),
    }
    for _, chans in anims.values():
        for b in chans.values():
            for ch in [c for c, v in b.items() if v is None]:
                del b[ch]
    make_actions(who, arm, anims, rest={"frown": {"u": HIDE}, "smile": {"u": HIDE}, "tongue": {"u": 0.02}})


def root():
    """Корень-стражник: встаёт из пола, срубается одним взмахом."""
    who = "FlowerRoot"
    bones = [("root", (0, 0, 0), None), ("base", (0, 0, 0), "root"), ("mid", (0, 0.05, 0.75), "base"), ("tip", (0, -0.05, 1.4), "mid")]
    arm = armature(who, bones)
    S = Shape()

    def w(v, i):
        a, b = smooth((v.z - 0.5) / 0.5), smooth((v.z - 1.15) / 0.5)
        return {"base": 1 - a, "mid": a * (1 - b), "tip": a * b}
    S.tube([(0, 0, -0.5), (0, 0, 0.1), (0.06, 0.12, 0.7), (-0.05, 0.02, 1.35), (0.0, -0.32, 1.85), (0.05, -0.62, 1.88)], [0.30, 0.29, 0.23, 0.17, 0.10, 0.02], "root", w, 8, k=2)
    for z, a, y in ((0.35, 30, 0.02), (0.7, 200, 0.12), (0.95, 100, 0.10), (1.2, -40, 0.05), (1.5, 170, -0.06)):
        d = turn(a) @ Vector((0, -1, 0))
        S.revolve([(0, -0.02), (0.085, -0.02), (0, 0.32)], 7, "thorn", w, basis(Vector((0, y, z)) + d * 0.17, d + Vector((0, 0, 0.45))), hard=(1,))
    for a in range(0, 360, 60):                       # вздыбленная земля
        d = turn(a + 13) @ Vector((0, -1, 0))
        S.ball(d * 0.42 + Vector((0, 0, 0.02)), (0.22, 0.17, 0.12), "root_d", rigid("root"), 6, 4, (0, 0, a))
    skin(arm, S.make(who + ".Body", [b[0] for b in bones], mat="flower"))
    make_actions(who, arm, {
        "grow": (20, {"base": {"up": P((0, -2.6), (8, 0.25), (13, -0.06), (20, 0)), "sz": P((0, 0.8), (8, 1.2), (13, 0.94), (20, 1))}, "mid": {"pitch": P((0, -20), (9, 16), (20, 0))}, "tip": {"pitch": P((0, -30), (10, 24), (20, 0))}}),
        "idle": (60, {"base": {"roll": P((0, 0), (15, 3), (45, -3), (60, 0))}, "mid": {"roll": P((0, 0), (20, 7), (50, -7), (60, 0))}, "tip": {"pitch": P((0, 0), (30, 14), (60, 0)), "roll": P((0, 0), (26, 9), (56, -9), (60, 0))}}),
        "hit": (14, {"base": {"roll": P((0, 0), (4, 12), (9, -5), (14, 0))}, "mid": {"roll": P((0, 0), (4, 18), (9, -8), (14, 0))}}),
        "leave": (18, {"base": {"up": P((0, 0), (5, 0.15), (18, -2.6))}, "mid": {"pitch": P((0, 0), (18, -20))}}),
    })


def valve():
    """Поливалка оранжереи: стойка, маховик, рожок над ним."""
    who = "FlowerValve"
    bones = [("root", (0, 0, 0), None), ("wheel", (0, -0.34, 1.05), "root"), ("head", (0, 0.05, 2.55), "root")]
    arm = armature(who, bones)
    S = Shape()
    r = rigid("root")
    S.revolve([(0, 0), (0.52, 0), (0.52, 0.12), (0.36, 0.20), (0.22, 0.24), (0, 0.24)], 16, "metal_d", r, hard=(1, 2))
    S.tube([(0, 0, 0.1), (0, 0, 1.2), (0, 0, 2.2), (0, -0.10, 2.52)], [0.13] * 4, "frame", r, 9, k=1)
    for z in (0.62, 1.05, 1.75):
        S.revolve([(0, -0.09), (0.19, -0.09), (0.19, 0.09), (0, 0.09)], 14, "gold", r, Matrix.Translation((0, 0, z)), hard=(1, 2))
    M = basis(Vector((0, -0.34, 1.05)), (0, -1, 0))
    S.revolve([(0, -0.24), (0.07, -0.24), (0.07, 0.04), (0, 0.04)], 10, "metal", rigid("wheel"), M, hard=(1, 2))
    ring = [(0.36 + 0.055 * math.cos(a), 0.055 * math.sin(a)) for a in (2 * math.pi * i / 8 for i in range(8))]
    S.revolve(ring, 22, "gold", rigid("wheel"), M, closed=True)
    for a in range(0, 360, 60):
        d = Vector((math.sin(math.radians(a)), 0, math.cos(math.radians(a))))
        S.tube([Vector((0, -0.34, 1.05)), Vector((0, -0.34, 1.05)) + d * 0.36], [0.035, 0.035], "gold_d", rigid("wheel"), 4, k=1)
    N = basis(Vector((0, -0.08, 2.50)), (0, -1, 0.35))
    S.revolve([(0, 0), (0.12, 0), (0.14, 0.12), (0.32, 0.36), (0.34, 0.42), (0.28, 0.42), (0, 0.38)], 16, ["frame"] * 5 + ["metal_d"], rigid("head"), N, hard=(3, 4, 5))
    skin(arm, S.make(who + ".Body", [b[0] for b in bones], mat="flower"))
    make_actions(who, arm, {
        "idle": (30, {"head": {"pitch": P((0, 0), (30, 0))}}),
        "open": (30, {"wheel": {"roll": P((0, 0), (22, 400), (30, 385))}, "head": {"pitch": P((0, 0), (20, 0), (25, -14), (30, 0))}}),
        "spray": (12, {"head": {"pitch": P((0, 0), (3, 3), (9, -3), (12, 0))}}),
        "close": (30, {"wheel": {"roll": P((0, 385), (30, 0))}}),
    })


def imports():
    for who in G.MONSTERS:
        p = os.path.join(G.OUT, who + ".glb.import")
        if os.path.exists(p):
            continue
        mats = {"flower": RES + "flower_palette.tres", "garden_glow": RES + "flower_glow.tres", "garden_outline": "res://assets/_master/x-ray_mat.tres"}
        sub = '"animations": {\n' + ",\n".join('"%s": {\n"settings/loop_mode": 1\n}' % n for n in G.LOOPS) + '\n},\n"materials": {\n' + ",\n".join(
            '"%s": {\n"use_external/enabled": true,\n"use_external/fallback_path": "%s",\n"use_external/path": "%s"\n}' % (m, q, q) for m, q in mats.items()) + "\n}"
        open(p, "w", encoding="utf-8", newline="\n").write(
            '[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[deps]\n\nsource_file="%s%s.glb"\n\n[params]\n\n'
            'meshes/ensure_tangents=false\nmeshes/generate_lods=false\nanimation/import=true\nanimation/fps=30\n_subresources={\n%s\n}\n' % (RES, who, sub))


def build():
    G.reset_scene()
    palettes()
    flower()
    root()
    valve()
    for who, x in zip(G.MONSTERS, (0, 4, 6)):
        for o in bpy.data.objects:
            if o.name.startswith(who + ".") and o.parent is None:
                o.location.x += x
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 0, 120
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=G.BLEND, relative_remap=True)


if __name__ == "__main__":
    os.makedirs(G.OUT, exist_ok=True)
    G.PALETTE = os.path.join(G.OUT, "flower_palette.png")
    if "--export" not in sys.argv:
        build()
    imports()
    for m_ in G.MONSTERS:
        G.export(m_)
