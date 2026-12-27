"""Малый Гоголаец — круглый кусака-слайм: шар, глаз, бровь, пасть, язык, пять тупых зубов.
blender -b --python tools/blender/gen_gogo_runt.py
-> assets/models/characters/GogoRunt.glb + tools/blender/GogoRunt.blend (редактируемый)"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gogo_common import *  # noqa

H = 0.84
HINGE = Vector((0, 0.20, 0.34))
EYE = Vector((0, -0.375, 0.615))
BROW = Vector((0, -0.365, 0.722))
# имя, голова кости, родитель. Все кости вертикальные: локальная Y = мировая Z.
BONES = [("root", (0, 0, 0), None), ("body", (0, 0, 0), "root"),
         ("jaw_up", HINGE, "body"), ("jaw_low", HINGE, "body"),
         ("eye", EYE, "jaw_up"), ("brow", BROW, "jaw_up")]

# ------------------------------------------------------------------ меш
N = 16           # граней по кругу
CORNER = 4       # уголки пасти: ±4 из 16 = ±90 градусов
PROFILE_LOW = [(0.0, 0.33), (0.07, 0.445), (0.20, 0.49)]
PROFILE_UP = [(0.47, 0.475), (0.60, 0.415), (0.725, 0.29), (0.795, 0.14)]
LIP_R = 0.495


def pt(i, r, z, k=1.0):
    a = 2 * math.pi * i / N
    # чуть «квадратный» шар: крупные скошенные плоскости, как у Monstr
    f = 1.0 + 0.035 * math.cos(4 * a)
    return Vector((math.sin(a) * r * f * k, -math.cos(a) * r * 0.94 * f * k, z))


def lip_z(i):
    return 0.315 + 0.11 * (abs(i) / CORNER) ** 2


def up_w(v):
    """Верх крепится к верхней челюсти, у загривка плавно к телу."""
    return smooth((0.40 - v.y) / 0.42)


def low_w(v):
    return smooth((0.12 - v.y) / 0.42) * smooth((v.z + 0.02) / 0.14)


def build():
    B = Builder()
    V, W, F, C = [], [], [], []

    def add(p, w):
        V.append(p)
        W.append(w)
        return len(V) - 1

    def wu(p):
        w = up_w(p)
        return {"jaw_up": w, "body": 1 - w}

    def wl(p):
        w = low_w(p)
        return {"jaw_low": w, "body": 1 - w}

    def quad(a, b, c, d, col):
        f = []
        for x in (a, b, c, d):
            if x not in f:
                f.append(x)
        if len(f) > 2:
            F.append(tuple(f))
            C.append(col)

    idx = list(range(-N // 2, N // 2))
    low = [[add(pt(i, r, z), None) for i in idx] for z, r in PROFILE_LOW]
    for ring in low:
        for k in ring:
            W[k] = wl(V[k])
    # линия пасти: спереди две губы, в уголках и сзади — одна точка
    lo, up = [], []
    for i in idx:
        if abs(i) < CORNER:
            a = add(pt(i, LIP_R, lip_z(i) - 0.001), None)
            b = add(pt(i, LIP_R, lip_z(i) + 0.001), None)
            W[a], W[b] = wl(V[a]), wu(V[b])
        else:
            z = lip_z(CORNER) - 0.05 * (abs(i) - CORNER) / 4
            a = b = add(pt(i, 0.495, z), None)
            u, l = up_w(V[a]), low_w(V[a])
            W[a] = {"jaw_up": u * 0.5, "jaw_low": l * 0.5, "body": 1 - (u + l) * 0.5}
        lo.append(a)
        up.append(b)
    ups = []
    for q, (z, r) in enumerate(PROFILE_UP):
        ups.append([add(pt(i, r, z), None) for i in idx])
        for k in ups[-1]:
            W[k] = wu(V[k])
    top = add(Vector((0, 0.0, 0.815)), {"jaw_up": 0.8, "body": 0.2})
    bot = add(Vector((0, 0, 0.0)), {"body": 1})
    outer = low + [lo], [up] + ups
    for rows in outer:
        for r0, r1 in zip(rows, rows[1:]):
            for i in range(N):
                j = (i + 1) % N
                quad(r0[i], r0[j], r1[j], r1[i], "mud")
    for i in range(N):
        j = (i + 1) % N
        F.append((low[0][j], low[0][i], bot)); C.append("mud")
        F.append((ups[-1][i], ups[-1][j], top)); C.append("mud")
    # полость пасти: губа -> нёбо -> горло -> дно -> губа, в уголках сходится в точку
    # свои вершины уголков: иначе нормали полости усредняются с наружными и блестят
    inner_corner = {n: add(V[lo[n]].copy(), dict(W[lo[n]])) for n, i in enumerate(idx) if abs(i) == CORNER}

    def cav(k, dz, wf):
        row = []
        for n, i in enumerate(idx):
            if abs(i) > CORNER:
                row.append(None)
            elif abs(i) == CORNER:
                row.append(inner_corner[n])
            else:
                p = pt(i, LIP_R, lip_z(i) + dz * math.cos(math.pi * i / 2 / CORNER) ** 0.5, k)
                p.y += (1 - k) * 0.10
                x = add(p, None)
                W[x] = wf(p)
                row.append(x)
        return row
    rows = [up, cav(0.88, 0.035, lambda p: {"jaw_up": 1}), cav(0.60, 0.13, lambda p: {"jaw_up": 1}),
            cav(0.28, 0.02, lambda p: {"body": 1}),
            cav(0.60, -0.15, lambda p: {"jaw_low": 1}), cav(0.88, -0.035, lambda p: {"jaw_low": 1}), lo]
    rows[0] = [inner_corner.get(n, x) for n, x in enumerate(up)]
    rows[-1] = [inner_corner.get(n, x) for n, x in enumerate(lo)]
    for q, (r0, r1) in enumerate(zip(rows, rows[1:])):
        for n, i in enumerate(idx):
            if -CORNER <= i < CORNER:
                quad(r0[n], r0[n + 1], r1[n + 1], r1[n], "mud" if q in (0, 5) else "mouth")
    B.add(V, F, C, lambda v, i: W[i])

    # глаз: крупный купол, тёмный зрачок; бровь — один тяжёлый брусок
    vs, fs = ellipsoid(EYE, (0.165, 0.155, 0.085), 12, 6, (58, 0, 0))
    B.add(vs, fs, "cream", rigid("eye"))
    n = Matrix.Rotation(math.radians(58), 3, "X") @ Vector((0, 0, 1))
    vs, fs = ellipsoid(EYE + n * 0.062, (0.075, 0.095, 0.045), 10, 4, (58, 0, 0))
    B.add(vs, fs, "eye_dark", rigid("eye"))
    ring = []
    for x, dz, w, h in ((-0.225, 0.030, 0.045, 0.04), (-0.195, 0.022, 0.075, 0.062), (0.0, -0.022, 0.09, 0.068),
                        (0.195, 0.022, 0.075, 0.062), (0.225, 0.030, 0.045, 0.04)):
        c = BROW + Vector((x, abs(x) * 0.36, dz))
        q = []
        for a, b in ((-0.6, -1), (0.6, -1), (1, -0.4), (1, 0.4), (0.6, 1), (-0.6, 1), (-1, 0.4), (-1, -0.4)):
            q.append(c + Matrix.Rotation(math.radians(-32), 3, "X") @ Vector((0, a * w, b * h)))
        ring.append(q)
    B.loft(ring, "stone", rigid("brow"))
    # одна каменная плита на загривке
    c = Vector((0.05, 0.36, 0.555))
    R = Matrix.Rotation(math.radians(-62), 3, "X") @ Matrix.Rotation(math.radians(14), 3, "Y")
    prof = [(-0.03, 0.10), (0.02, 0.17), (0.09, 0.13), (0.125, 0.05)]
    rr = []
    for z, r in prof:
        rr.append([c + R @ Vector((math.cos(a) * r * (1.15 if k % 2 else 0.92), math.sin(a) * r * 1.05, z))
                   for k, a in enumerate(2 * math.pi * t / 6 + 0.3 for t in range(6))])
    B.loft(rr, "stone", lambda v, i: {"jaw_up": 0.15, "body": 0.85})
    # язык
    tr = []
    for y, w, h, z in ((-0.02, 0.11, 0.04, 0.235), (-0.16, 0.175, 0.065, 0.245), (-0.30, 0.16, 0.06, 0.25), (-0.385, 0.08, 0.035, 0.255)):
        tr.append([Vector((w * a, y, z + h * b)) for a, b in ((-1, 0), (-0.6, -0.8), (0.6, -0.8), (1, 0), (0.55, 0.9), (-0.55, 0.9))])
    B.loft(tr, "tongue", rigid("jaw_low"))

    # тупые зубы: три сверху, два снизу
    def tooth(i, up_side, w, h):
        a = 2 * math.pi * i / N
        z = lip_z(i)
        s = -1 if up_side else 1
        rot = Matrix.Rotation(a, 3, "Z")
        rings = []
        for t, k in ((-0.35, 1.0), (0.55, 0.86), (1.0, 0.45)):
            q = [rot @ Vector((x * w * k, y * w * 0.62 * k, 0)) for x, y in ((-1, -0.6), (-0.6, -1), (0.6, -1), (1, -0.6), (1, 1), (-1, 1))]
            base = pt(i, LIP_R - 0.075, z + s * h * t)
            rings.append([base + v for v in q])
        if up_side:
            rings.reverse()
        B.loft(rings, "cream", rigid("jaw_up" if up_side else "jaw_low"))
    for i in (-1.75, 0, 1.75):
        tooth(i, True, 0.062, 0.12)
    for i in (-0.95, 0.95):
        tooth(i, False, 0.066, 0.115)
    return B


def armature():
    ad = bpy.data.armatures.new("root")
    arm = bpy.data.objects.new("root", ad)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, head, parent in BONES:
        eb = ad.edit_bones.new(name)
        eb.head = Vector(head)
        eb.tail = Vector(head) + Vector((0, 0, 0.18))
        eb.roll = 0
        if parent:
            eb.parent = ad.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"
    return arm


# ------------------------------------------------------------------ анимации
# Каналы в мировых осях: up/fwd/side — сдвиг, pitch(+ нос вниз)/roll/yaw — градусы,
# s — сжатие с сохранением объёма, sx/sy/sz — прямой масштаб.
def loop_keys(*k):
    return list(k)


HOP_LEN = 24
def hop(h, stretch, flat, lean):
    """Фазы общие для шага и бега: присед 0-5, полёт 5-17, приземление 17-24 (см. gogo_runt.gd)."""
    return (HOP_LEN, True, {
        "root": {"up": [(0, 0), (5, 0, "arc"), (11, h), (17, 0, "arc"), (24, 0)]},
        "body": {"s": [(0, 0.97), (4, 0.74), (8, stretch), (12, 1.0), (16, 1.1), (19, flat), (22, 1.06), (24, 0.97)],
                 "pitch": [(0, 0), (4, lean * 0.7), (8, -lean), (16, lean), (24, 0)]},
        "jaw_up": {"pitch": [(0, 0), (11, -16), (19, 2), (24, 0)]},
        "brow": {"up": [(0, 0), (8, -0.02), (18, 0.035), (24, 0)]},
    })


ANIMS = {
    "Monstr_idle": (60, True, {
        "body": {"s": [(0, 1.0), (30, 0.93), (60, 1.0)], "roll": [(0, 0), (15, 2), (45, -2), (60, 0)]},
        "eye": {"side": [(0, 0), (12, 0.03), (26, 0.03), (38, -0.03), (50, -0.03), (60, 0)],
                "sz": [(0, 1), (30, 1), (32, 0.12), (35, 1), (60, 1)]},
        "brow": {"up": [(0, 0), (30, 0), (32, -0.055), (36, 0), (60, 0)]},
    }),
    "Monstr_attack_idle": (30, True, {
        "body": {"s": [(0, 1.0), (15, 0.90), (30, 1.0)], "pitch": [(0, 4), (15, 7), (30, 4)]},
        "jaw_up": {"pitch": [(0, -8), (15, -20), (30, -8)]},
        "brow": {"up": [(0, -0.035), (15, -0.02), (30, -0.035)]},
    }),
    "Monstr_walk": hop(0.32, 1.17, 0.70, 7),
    "Monstr_run": hop(0.46, 1.26, 0.60, 12),
    # Укус вперёд: присел назад, распахнул пасть, рывок, захлопнул. Удар — кадр 19.
    "Monstr_attack_1": (34, False, {
        "root": {"up": [(0, 0), (14, 0, "arc"), (17, 0.20), (20, 0, "arc"), (34, 0)],
                 "fwd": [(0, 0), (9, -0.12), (14, -0.14), (20, 0.18), (34, 0)]},
        "body": {"s": [(0, 1.0), (4, 0.78), (12, 1.08), (17, 1.16), (21, 0.68), (26, 1.08), (34, 1.0)],
                 "pitch": [(0, 4), (10, -12), (19, 16), (26, -3), (34, 4)]},
        "jaw_up": {"pitch": [(0, -8), (4, 2), (11, -70), (16, -76), (19, 5), (23, -14), (34, -8)],
                   "sz": [(0, 1), (12, 1.12), (16, 1.12), (19, 1), (34, 1)], "sx": [(0, 1), (12, 1.14), (16, 1.14), (19, 1), (34, 1)]},
        "jaw_low": {"pitch": [(0, 0), (12, 14), (16, 16), (19, -3), (34, 0)],
                    "sx": [(0, 1), (12, 1.14), (16, 1.14), (19, 1), (34, 1)]},
        "brow": {"up": [(0, -0.035), (12, 0.02), (19, -0.06), (34, -0.035)]},
    }),
    # Укус сверху: глубокий присед, высокий прыжок, пасть вниз. Удар — кадр 22.
    "Monstr_attack_2": (36, False, {
        "root": {"up": [(0, 0), (9, 0, "arc"), (15, 0.80), (22, 0, "arc"), (36, 0)]},
        "body": {"s": [(0, 1.0), (7, 0.62), (11, 1.26), (16, 1.0), (20, 1.10), (23, 0.60), (28, 1.10), (36, 1.0)],
                 "pitch": [(0, 4), (7, 10), (13, -18), (21, 26), (28, 0), (36, 4)]},
        "jaw_up": {"pitch": [(0, -8), (7, 2), (15, -72), (19, -76), (22, 5), (27, -14), (36, -8)],
                   "sx": [(0, 1), (15, 1.14), (19, 1.14), (22, 1), (36, 1)]},
        "jaw_low": {"pitch": [(0, 0), (15, 20), (19, 22), (22, -3), (36, 0)],
                    "sx": [(0, 1), (15, 1.14), (19, 1.14), (22, 1), (36, 1)]},
        "brow": {"up": [(0, -0.035), (15, 0.02), (22, -0.06), (36, -0.035)]},
    }),
    "Monstr_hit": (14, False, {
        "body": {"s": [(0, 1.0), (3, 0.72), (6, 1.16), (10, 0.93), (14, 1.0)], "roll": [(0, 0), (3, 13), (8, -7), (14, 0)],
                 "pitch": [(0, 0), (3, -14), (9, 4), (14, 0)]},
        "eye": {"sz": [(0, 1), (3, 0.2), (8, 0.3), (14, 1)]},
        "brow": {"up": [(0, 0), (3, -0.05), (14, 0)]},
        "jaw_up": {"pitch": [(0, 0), (4, -18), (14, 0)]},
    }),
    "Monstr_knockdown": (18, False, {
        "body": {"s": [(0, 1.0), (3, 0.58), (7, 1.24), (11, 0.86), (15, 1.05), (18, 1.0)], "roll": [(0, 0), (4, -18), (10, 10), (18, 0)],
                 "pitch": [(0, 0), (4, -28), (11, 8), (18, 0)]},
        "eye": {"sz": [(0, 1), (3, 0.15), (12, 0.2), (18, 1)]},
        "brow": {"up": [(0, 0), (3, -0.055), (18, 0)]},
        "jaw_up": {"pitch": [(0, 0), (6, -40), (18, 0)]},
    }),
    # Злится на месте: два подскока за цикл, клацает
    "Monstr_angry": (40, True, {
        "root": {"up": [(0, 0), (4, 0, "arc"), (9, 0.22), (14, 0, "arc"), (24, 0, "arc"), (29, 0.22), (34, 0, "arc"), (40, 0)]},
        "body": {"s": [(0, 0.80), (7, 1.15), (17, 0.76), (27, 1.15), (37, 0.76), (40, 0.80)],
                 "roll": [(0, 0), (9, 8), (29, -8), (40, 0)]},
        "jaw_up": {"pitch": [(0, 0), (9, -45), (16, 0), (29, -45), (36, 0), (40, 0)]},
        "brow": {"up": [(0, -0.05), (20, -0.03), (40, -0.05)]},
    }),
    # Вздулся и шлёпнулся лужей
    "Monstr_death": (26, False, {
        "body": {"sz": [(0, 1.0), (8, 1.24), (12, 0.12), (16, 0.19), (22, 0.13), (26, 0.13)],
                 "sx": [(0, 1.0), (8, 1.20), (12, 1.62), (16, 1.50), (22, 1.58), (26, 1.58)],
                 "sy": [(0, 1.0), (8, 1.20), (12, 1.62), (16, 1.50), (22, 1.58), (26, 1.58)]},
        "eye": {"sz": [(0, 1), (8, 1.15), (12, 0.35), (26, 0.35)]},
        "brow": {"up": [(0, 0), (8, 0.05), (12, -0.02), (26, -0.02)]},
        "jaw_up": {"pitch": [(0, 0), (8, -12), (12, 0), (26, 0)]},
    }),
}

LOC = {"side": (0, 1), "up": (1, 1), "fwd": (2, 1)}     # локальные оси вертикальной кости
ROT = {"pitch": (0, 1), "yaw": (1, 1), "roll": (2, 1)}
SCL = {"sx": 0, "sz": 1, "sy": 2}


def make_actions(arm):
    arm.animation_data_create()
    for name, (length, loop, bones) in ANIMS.items():
        act = new_action(arm, name)
        for b, chans in bones.items():
            base = 'pose.bones["%s"].' % b
            for ch, keys in chans.items():
                if ch in LOC:
                    i, k = LOC[ch]
                    write_curve(act, base + "location", i, b, [(q[0], q[1] * k, *q[2:]) for q in keys], loop)
                elif ch in ROT:
                    i, k = ROT[ch]
                    write_curve(act, base + "rotation_euler", i, b, [(q[0], math.radians(q[1]) * k) for q in keys], loop)
                elif ch == "s":
                    write_curve(act, base + "scale", 1, b, keys, loop)
                    for i in (0, 2):
                        write_curve(act, base + "scale", i, b, [(f, 1 / math.sqrt(v)) for f, v in keys], loop)
                else:
                    write_curve(act, base + "scale", SCL[ch], b, keys, loop)
        finish_action(act, length, loop)
    arm.animation_data.action = bpy.data.actions["Monstr_idle"]
    arm.animation_data.action_slot = arm.animation_data.action.slots[0]


def main():
    reset_scene()
    arm = armature()
    ob = build().mesh("Monstr", H, [b[0] for b in BONES])
    ob.data.materials.append(palette_material("GogoRunt_palette"))
    ob.parent = arm
    ob.modifiers.new("Armature", "ARMATURE").object = arm
    make_actions(arm)
    export("GogoRunt", "GogoRunt.blend")
    write_import("GogoRunt", [n for n in ANIMS if ANIMS[n][1]])


main()
