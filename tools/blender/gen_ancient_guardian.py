"""Древний Страж — каменный Гоголаец, босс уровня 1. Скелет и движения семьи Monstr,
свои пропорции, меш и четыре новых действия (slam, sweep, roar, stagger).
blender -b --python tools/blender/gen_ancient_guardian.py
-> assets/models/characters/AncientGuardian.glb + tools/blender/AncientGuardian.blend"""
import math
import os
import random
import sys

import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gogo_common import *  # noqa

H = 3.4
KL = 1.75        # масштаб ног и сдвигов таза относительно Monstr
WEIGHT = 1.35    # чужие движения медленнее: масса
SRC = os.path.join(CHAR_DIR, "Monstr.glb")

HEADS = {
    "c_traj": (0, 0, 0), "root.x": (0, 0, 0.84), "spine_01.x": (0, -0.04, 1.30),
    "neck.x": (0, -0.18, 2.42), "head.x": (0, -0.30, 2.48),
    "shoulder.l": (0.35, 0.03, 2.44), "arm_stretch.l": (1.02, 0.03, 2.36),
    "thigh_stretch.l": (0.42, 0.016, 0.80),
}
LIMB = {"arm_stretch": 0.88, "forearm_stretch": 0.62, "hand": 0.35, "thigh_stretch": 0.32, "leg_stretch": 0.27, "foot": 0.21, "toes_01": 0.22}
CHAIN = ["c_traj", "root.x", "spine_01.x", "neck.x", "head.x"] + [b + s for s in (".l", ".r") for b in (
    "shoulder", "arm_stretch", "forearm_stretch", "hand", "thigh_stretch", "leg_stretch", "foot")]


def load_source():
    """Скелет Monstr: ориентации костей и позы по кадрам для всех действий."""
    bpy.context.scene.render.fps = FPS
    bpy.ops.import_scene.gltf(filepath=SRC)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    rest = {b.name: b.matrix_local.copy() for b in arm.data.bones}
    parents = {b.name: b.parent.name if b.parent else None for b in arm.data.bones}
    lens = {b.name: b.length for b in arm.data.bones}
    acts = {}
    for act in list(bpy.data.actions):
        arm.animation_data.action = act
        arm.animation_data.action_slot = act.slots[0]
        n = round(act.frame_range[1])
        fr = []
        for f in range(n + 1):
            bpy.context.scene.frame_set(f)
            fr.append({pb.name: (pb.matrix_basis.to_quaternion(), pb.matrix_basis.to_translation(), pb.matrix.copy()) for pb in arm.pose.bones})
        acts[act.name] = fr
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)
    bpy.ops.outliner.orphans_purge(do_recursive=True)
    return rest, parents, lens, acts


def armature(rest, parents, lens):
    pos = {k: Vector(v) for k, v in HEADS.items()}
    for b in list(pos):
        if b.endswith(".l"):
            pos[b[:-1] + "r"] = Vector((-pos[b].x, pos[b].y, pos[b].z))

    def axis(b):
        return (rest[b].to_3x3() @ Vector((0, 1, 0))).normalized()
    for s in (".l", ".r"):
        for a, b in (("arm_stretch", "forearm_stretch"), ("forearm_stretch", "hand"), ("thigh_stretch", "leg_stretch"), ("leg_stretch", "foot")):
            pos[b + s] = pos[a + s] + axis(a + s) * LIMB[a]
    ad = bpy.data.armatures.new("root")
    arm = bpy.data.objects.new("root", ad)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for b in CHAIN:
        eb = ad.edit_bones.new(b)
        L = LIMB.get(b[:-2], lens[b] * KL)
        eb.head, eb.tail = (0, 0, 0), (0, L, 0)
        eb.matrix = Matrix.Translation(pos[b]) @ rest[b].to_3x3().to_4x4()
        if parents[b]:
            eb.parent = ad.edit_bones[parents[b]]
    for s in (".l", ".r"):          # цели IK: стопа стоит, пока таз приседает
        eb = ad.edit_bones.new("ik_foot" + s)
        eb.head, eb.tail = (0, 0, 0), (0, 0.3, 0)
        eb.matrix = ad.edit_bones["foot" + s].matrix.copy()
        ctl = ad.edit_bones.new("ctl_foot" + s)     # вертикальная: Y = вверх, Z = вперёд
        ctl.head, ctl.tail = eb.head, eb.head + Vector((0, 0, 0.4))
        ctl.roll = 0
        ctl.parent = ad.edit_bones["c_traj"]
        eb.parent = ctl
        eb.use_deform = ctl.use_deform = False
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    for s in (".l", ".r"):
        pb = arm.pose.bones["leg_stretch" + s]
        pb.lock_ik_y = pb.lock_ik_z = True
        ik = pb.constraints.new("IK")
        ik.target, ik.subtarget, ik.chain_count = arm, "ik_foot" + s, 2
        cr = arm.pose.bones["foot" + s].constraints.new("COPY_ROTATION")
        cr.target, cr.subtarget = arm, "ik_foot" + s
    return arm, pos


# ------------------------------------------------------------------ меш
def oct_ring(c, ax, ay, hx, hy, bevel=0.42, twist=0.0):
    """Восьмиугольник со срезанными углами: крупные плоскости, как у Monstr."""
    k = 1 - bevel
    pts = ((1, -k), (1, k), (k, 1), (-k, 1), (-1, k), (-1, -k), (-k, -1), (k, -1))
    return [Vector(c) + ax * (x * hx) + ay * (y * hy) for x, y in pts]


X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


def plate(B, center, normal, up, w, h, thick, wfn, color="slate", seed=1, taper=0.62):
    """Каменная плита: неровный шестиугольник, утоплен в тело, лицо скошено."""
    rnd = random.Random(seed)
    n = Vector(normal).normalized()
    u = (Vector(up) - n * Vector(up).dot(n)).normalized()
    r = u.cross(n)
    c = Vector(center)
    ang = [math.pi / 6 + math.pi / 3 * k + rnd.uniform(-0.16, 0.16) for k in range(6)]
    rad = [rnd.uniform(0.88, 1.12) for _ in range(6)]
    tilt = (rnd.uniform(-0.12, 0.12), rnd.uniform(-0.12, 0.12))
    rings = []
    for t, k in ((-0.5, 0.86), (0.15, 1.0), (0.5, taper)):
        ring = []
        for a, q in zip(ang, rad):
            x, y = math.cos(a) * q * k, math.sin(a) * q * k
            ring.append(c + r * (x * w / 2) + u * (y * h / 2) + n * (thick * (t + (tilt[0] * x + tilt[1] * y if t > 0 else 0))))
        rings.append(ring)
    B.loft(rings, color, wfn)


def build(pos):
    B = Builder()

    def torso_w(v, i):
        k = smooth((v.z - 0.95) / 0.45)
        return {"root.x": 1 - k, "spine_01.x": k}
    rings = [oct_ring((0, y, z), X, Y, hx, hy) for z, hx, hy, y in (
        (0.62, 0.42, 0.32, 0.02), (0.84, 0.72, 0.46, 0.0), (1.22, 0.70, 0.50, -0.02), (1.78, 0.94, 0.64, 0.0),
        (2.24, 1.08, 0.70, 0.05), (2.58, 0.88, 0.58, 0.12), (2.78, 0.46, 0.34, 0.16))]
    B.loft(rings, "mud", torso_w)

    for s, sx in ((".l", 1), (".r", -1)):
        a0, a1, a2 = pos["arm_stretch" + s], pos["forearm_stretch" + s], pos["hand" + s]
        d = (a2 - a1).normalized()
        far = a2 + d * 0.72

        def arm_w(v, i, a0=a0, a1=a1, a2=a2, s=s):
            z = v.z
            if z > a1.z:
                k = smooth((z - a1.z) / 0.22) * 0.5 + 0.5
                j = smooth((z - (a0.z + 0.05)) / 0.4) * 0.5
                return {"arm_stretch" + s: k * (1 - j), "forearm_stretch" + s: 1 - k, "shoulder" + s: k * j}
            if z > a2.z - 0.02:
                k = smooth((a1.z - z) / 0.22) * 0.5 + 0.5
                return {"forearm_stretch" + s: k, "arm_stretch" + s: 1 - k}
            k = smooth((a2.z - z) / 0.12)
            return {"hand" + s: k, "forearm_stretch" + s: 1 - k}
        sec = [(a0 + Z * 0.28 - X * 0.12 * sx, 0.22, 0.26), (a0 + Z * 0.06, 0.40, 0.42), (a0.lerp(a1, 0.42), 0.34, 0.38), (a1 + Z * 0.03, 0.21, 0.24),
               (a1.lerp(a2, 0.30), 0.35, 0.40), (a1.lerp(a2, 0.72), 0.38, 0.42), (a2 - Z * 0.02, 0.29, 0.33), (a2 - Z * 0.18, 0.44, 0.52), (a2 - Z * 0.46, 0.46, 0.54), (far, 0.30, 0.36)]
        B.loft([oct_ring(c, X, Y, hx, hy, 0.38) for c, hx, hy in reversed(sec)], "mud", arm_w)
        th = a2 + Vector((-0.30 * sx, -0.44, -0.24))       # большой палец одним блоком
        B.loft([oct_ring(th + Z * z + X * z * 0.35 * sx, X, Y, r, r * 1.1, 0.4) for z, r in ((-0.26, 0.12), (-0.12, 0.18), (0.14, 0.13))], "mud", rigid("hand" + s))

        h0, k0, f0 = pos["thigh_stretch" + s], pos["leg_stretch" + s], pos["foot" + s]

        def leg_w(v, i, k0=k0, f0=f0, s=s):
            if v.z > k0.z:
                k = smooth((v.z - k0.z) / 0.16) * 0.5 + 0.5
                return {"thigh_stretch" + s: k, "leg_stretch" + s: 1 - k}
            k = smooth((k0.z - v.z) / 0.14) * 0.5 + 0.5
            return {"leg_stretch" + s: k, "thigh_stretch" + s: 1 - k}
        B.loft([oct_ring(c, X, Y, hx, hy) for c, hx, hy in ((f0 - Z * 0.10, 0.30, 0.31), (f0 + Z * 0.10, 0.31, 0.32), (k0, 0.32, 0.34), (h0 + Z * 0.02, 0.33, 0.36), (h0 + Z * 0.20, 0.22, 0.26))], "mud", leg_w)
        fx = f0.x
        B.loft([oct_ring((fx, -0.10, z), X, Y, hx, hy, 0.34) for z, hx, hy in ((0.0, 0.33, 0.44), (0.16, 0.35, 0.45), (0.30, 0.25, 0.30))], "stone", rigid("foot" + s))

    # голова маленькая, утоплена между плечами
    hw = rigid("head.x")
    hc = pos["head.x"] + Vector((0, -0.12, 0))
    B.loft([oct_ring(hc + Vector((0, y, z)), X, Y, hx, hy, 0.36) for z, hx, hy, y in (
        (-0.20, 0.26, 0.24, -0.02), (0.0, 0.38, 0.36, -0.02), (0.34, 0.39, 0.38, 0.0), (0.60, 0.33, 0.34, 0.03))], "mud", hw)
    for sx in (-1, 1):
        c = hc + Vector((0.17 * sx, -0.385, 0.13))
        vs, fs = ellipsoid(c, (0.10, 0.05, 0.075), 8, 4)
        B.add(vs, fs, "cream", hw, mat=1)
        # тяжёлая бровь-глыба, внутренний край опущен
        R = Matrix.Rotation(math.radians(-17 * sx), 3, "Y")
        bc = hc + Vector((0.20 * sx, -0.40, 0.285))
        B.loft([[bc + R @ (p - bc) for p in oct_ring(bc + X * x, Y, Z, a, b, 0.4)] for x, a, b in ((-0.23, 0.08, 0.07), (-0.16, 0.13, 0.105), (0.16, 0.13, 0.105), (0.23, 0.08, 0.07))], "slate", hw)
    plate(B, hc + Vector((0.0, 0.06, 0.62)), (0, 0.10, 1), (0, 1, 0), 0.86, 0.86, 0.34, hw, seed=4, taper=0.55)

    sp = rigid("spine_01.x")
    # наплечники: разные по размеру — силуэт не симметричный
    plate(B, pos["arm_stretch.r"] + Vector((-0.08, 0.02, 0.40)), (-0.55, 0.02, 1), (0, 1, 0.1), 1.20, 1.22, 0.46, rigid("shoulder.r"), seed=11)
    plate(B, pos["arm_stretch.l"] + Vector((0.08, 0.02, 0.33)), (0.7, 0.0, 1), (0, 1, 0.1), 0.98, 1.02, 0.38, rigid("shoulder.l"), seed=12)
    # спинной горб из двух глыб
    plate(B, (-0.34, 0.66, 2.28), (-0.15, 1, 0.35), (0, 0, 1), 1.02, 1.24, 0.46, sp, seed=21)
    plate(B, (0.48, 0.60, 1.80), (0.3, 1, 0.1), (0, 0, 1), 0.80, 0.94, 0.38, sp, seed=22)
    # грудные плиты по сторонам от ядра
    plate(B, (0.52, -0.56, 2.05), (0.35, -1, 0.15), (0.15, 0, 1), 0.70, 0.88, 0.28, sp, seed=31)
    plate(B, (-0.52, -0.56, 2.05), (-0.35, -1, 0.15), (-0.15, 0, 1), 0.70, 0.88, 0.28, sp, seed=33)
    plate(B, (0.0, -0.46, 1.28), (0, -1, 0), (0, 0, 1), 0.80, 0.52, 0.24, torso_w, color="stone", seed=34)
    # каменные наручи
    for s, sx in ((".l", 1), (".r", -1)):
        m = pos["forearm_stretch" + s].lerp(pos["hand" + s], 0.75)
        plate(B, m + Vector((0.30 * sx, -0.02, 0)), (sx, -0.15, 0.05), (0, 0, 1), 0.82, 0.92, 0.30, rigid("forearm_stretch" + s), seed=41 + sx)
    # ядро: вертикальный разлом, широкий в середине
    pts = [(0.03, 0.50), (0.05, 0.26), (0.15, 0.10), (0.13, -0.10), (0.05, -0.24), (0.05, -0.38), (-0.06, -0.26), (-0.15, -0.06), (-0.11, 0.12), (-0.04, 0.24)]
    c = Vector((0, -0.62, 1.94))
    ring = lambda k, y: [c + Vector((x * k, y - z * 0.10, z * (0.6 + 0.4 * k))) for x, z in reversed(pts)]
    B.loft([ring(1.25, 0.14), ring(1.1, -0.02), ring(0.45, -0.12)], "cream", sp, mat=1)
    return B


# ------------------------------------------------------------------ действия
WALK_LEN, STANCE_END, STEP, LIFT = 26, 15, 0.30, 0.24   # опора линейна: скорость = 2*STEP/(15/30 с) = 1.2 м/с


def walk_feet(act, left_first):
    """Стопы шага: на опоре едут назад с постоянной скоростью тела — не скользят."""
    a = ([(0, STEP, "lin"), (STANCE_END, -STEP), (WALK_LEN, STEP)],
         [(0, 0), (STANCE_END, 0), (20, LIFT), (WALK_LEN, 0)])
    h, e = WALK_LEN / 2, STANCE_END - WALK_LEN / 2
    y0 = STEP - 2 * STEP * h / STANCE_END
    b = ([(0, y0, "lin"), (e, -STEP), (h, STEP, "lin"), (WALK_LEN, y0)],
         [(0, 0), (e, 0), (e + 5, LIFT), (h, 0), (WALK_LEN, 0)])
    for s, (fwd, up) in ((".l", a if left_first else b), (".r", b if left_first else a)):
        path = 'pose.bones["ctl_foot%s"].location' % s
        write_curve(act, path, 2, "ctl_foot" + s, fwd, True)
        write_curve(act, path, 1, "ctl_foot" + s, up, True)


TRANSFER = {  # имя: (цикл, поз между краями)
    "Monstr_idle": (True, 2), "Monstr_attack_idle": (True, 2), "Monstr_walk": (True, 4), "Monstr_run": (True, 4),
    "Monstr_walk_strafe_l": (True, 4), "Monstr_walk_strafe_r": (True, 4), "Monstr_angry": (True, 4),
    "Monstr_attack_1": (False, 4), "Monstr_attack_2": (False, 4), "Monstr_hit": (False, 2), "Monstr_knockdown": (False, 2), "Monstr_death": (False, 4),
}


def transfer(arm, pos, rest, acts):
    fk = [b for b in CHAIN if not b.startswith(("thigh", "leg", "foot", "c_traj"))]
    for name, (loop, inner) in TRANSFER.items():
        fr = acts[name]
        cols, rows, prev = [], [[] for _ in fr], {}
        for b in fk:
            cols += [(b, "rotation_quaternion", i) for i in range(4)]
        cols += [("root.x", "location", i) for i in range(3)]
        for s in (".l", ".r"):
            cols += [("ik_foot" + s, "location", i) for i in range(3)] + [("ik_foot" + s, "rotation_quaternion", i) for i in range(4)]

        def cont(key, q):
            if key in prev and prev[key].dot(q) < 0:
                q = -q
            prev[key] = q
            return list(q)
        for r, pose in zip(rows, fr):
            for b in fk:
                r += cont(b, pose[b][0].copy())
            r += list(pose["root.x"][1] * KL)
            for s in (".l", ".r"):
                R0, M = rest["foot" + s], pose["foot" + s][2]
                dq = R0.to_quaternion().inverted() @ M.to_quaternion()
                dl = R0.to_3x3().inverted() @ (M.to_translation() - R0.to_translation()) * KL
                r += list(dl) + cont("ik" + s, dq)
        ts, V, T, err = sparse_fit(rows, loop, inner)
        act = new_action(arm, name)
        k = WALK_LEN / ts[-1] if name == "Monstr_walk" else WEIGHT
        if name == "Monstr_walk":
            walk_feet(act, fr[0]["foot.l"][2].to_translation().y < fr[0]["foot.r"][2].to_translation().y)
        if name == "Monstr_death":      # тело толще, чем у Monstr: лежит выше
            j = next(q for q, (b, path, _) in enumerate(cols) if b == "root.x" and path == "location")
            up = rest["root.x"].to_3x3().inverted() @ Vector((0, 0, 1))
            for q, t in enumerate(ts):
                V[q, j:j + 3] += [x * 0.38 * smooth((t - 7) / 7) for x in up]
        if name == "Monstr_walk":       # короткие ноги: таз ниже, иначе шаг не достаёт
            j = next(q for q, (b, path, _) in enumerate(cols) if b == "root.x" and path == "location")
            V[:, j:j + 3] *= 0.4
            T[:, j:j + 3] *= 0.4
            V[:, j:j + 3] += list(rest["root.x"].to_3x3().inverted() @ Vector((0, 0, -0.15)))
        for c, (b, path, i) in enumerate(cols):
            if name == "Monstr_walk" and b.startswith("ik_foot"):
                continue
            if max(abs(V[:, c] - (1 if path[0] == "r" and i == 0 else 0))) < 1e-4 and max(abs(T[:, c])) < 1e-4:
                continue
            write_hermite(act, 'pose.bones["%s"].%s' % (b, path), i, b, ts, V[:, c], T[:, c], k)
        finish_action(act, ts[-1] * k, loop)
        print("FIT %-22s keys %s  rms %.4f" % (name, ts, err))


def merge(*ps):
    out = {}
    for p in ps:
        for b, d in p.items():
            out.setdefault(b, {}).update(d)
    return out


# Позы: r — поворот вокруг мировых осей (градусы), l — сдвиг в метрах. -Y = вперёд.
STANCE = {"root.x": dict(l=(0, 0, -0.06), r=(6, 0, 0)), "spine_01.x": dict(r=(8, 0, 0)), "head.x": dict(r=(-10, 0, 0)),
          "arm_stretch.l": dict(r=(-14, -14, 0)), "arm_stretch.r": dict(r=(-14, 14, 0)),
          "forearm_stretch.l": dict(r=(-26, 0, 0)), "forearm_stretch.r": dict(r=(-26, 0, 0)),
          "ik_foot.l": dict(l=(0.06, -0.10, 0)), "ik_foot.r": dict(l=(-0.06, 0.10, 0))}
UP = merge(STANCE, {"root.x": dict(l=(0, 0.10, 0.02), r=(-10, 0, 0)), "spine_01.x": dict(r=(-20, 0, 0)), "head.x": dict(r=(6, 0, 0)),
                    "shoulder.l": dict(r=(0, -16, 0)), "shoulder.r": dict(r=(0, 16, 0)),
                    "arm_stretch.l": dict(r=(-168, 12, 0)), "arm_stretch.r": dict(r=(-168, -12, 0)),
                    "forearm_stretch.l": dict(r=(-34, 0, 0)), "forearm_stretch.r": dict(r=(-34, 0, 0))})
DOWN = merge(STANCE, {"root.x": dict(l=(0, -0.22, -0.26), r=(34, 0, 0)), "spine_01.x": dict(r=(34, 0, 0)), "head.x": dict(r=(-34, 0, 0)),
                      "arm_stretch.l": dict(r=(-86, 6, 0)), "arm_stretch.r": dict(r=(-86, -6, 0)),
                      "forearm_stretch.l": dict(r=(-14, 0, 0)), "forearm_stretch.r": dict(r=(-14, 0, 0)),
                      "ik_foot.l": dict(l=(0.10, -0.30, 0)), "ik_foot.r": dict(l=(-0.10, 0.14, 0))})
WIND = merge(STANCE, {"root.x": dict(l=(-0.08, 0.06, -0.10), r=(4, 0, -22)), "spine_01.x": dict(r=(6, 0, -42)), "head.x": dict(r=(-4, 0, 44)),
                      "arm_stretch.r": dict(r=(-40, 78, -30)), "forearm_stretch.r": dict(r=(-24, 10, 0)),
                      "arm_stretch.l": dict(r=(-52, -18, 0)), "forearm_stretch.l": dict(r=(-60, 0, 0)),
                      "ik_foot.l": dict(l=(0.10, -0.24, 0)), "ik_foot.r": dict(l=(-0.14, 0.18, 0))})
SWUNG = merge(STANCE, {"root.x": dict(l=(0.10, -0.12, -0.16), r=(12, 0, 26)), "spine_01.x": dict(r=(14, 0, 50)), "head.x": dict(r=(-12, 0, -40)),
                       "arm_stretch.r": dict(r=(-64, 50, 12)), "forearm_stretch.r": dict(r=(-8, 0, 0)),
                       "arm_stretch.l": dict(r=(18, -44, 0)), "forearm_stretch.l": dict(r=(-24, 0, 0)),
                       "ik_foot.l": dict(l=(0.10, -0.24, 0)), "ik_foot.r": dict(l=(-0.14, 0.18, 0))})
ROAR = merge(STANCE, {"root.x": dict(l=(0, 0.04, -0.04), r=(-8, 0, 0)), "spine_01.x": dict(r=(-24, 0, 0)), "head.x": dict(r=(-20, 0, 0)),
                      "arm_stretch.l": dict(r=(-10, -62, 0)), "arm_stretch.r": dict(r=(-10, 62, 0)),
                      "forearm_stretch.l": dict(r=(-62, 0, 0)), "forearm_stretch.r": dict(r=(-62, 0, 0)),
                      "ik_foot.l": dict(l=(0.14, -0.12, 0)), "ik_foot.r": dict(l=(-0.14, 0.12, 0))})
CURL = merge(STANCE, {"root.x": dict(l=(0, 0.04, -0.24), r=(20, 0, 0)), "spine_01.x": dict(r=(34, 0, 0)), "head.x": dict(r=(14, 0, 0)),
                      "arm_stretch.l": dict(r=(-46, 10, 0)), "arm_stretch.r": dict(r=(-46, -10, 0)),
                      "forearm_stretch.l": dict(r=(-70, 0, 0)), "forearm_stretch.r": dict(r=(-70, 0, 0))})
REEL = merge(STANCE, {"root.x": dict(l=(0, 0.26, -0.10), r=(-16, 0, 8)), "spine_01.x": dict(r=(-22, 0, 10)), "head.x": dict(r=(-24, 0, 8)),
                      "arm_stretch.l": dict(r=(-66, -40, 0)), "arm_stretch.r": dict(r=(-46, 52, 0)),
                      "ik_foot.r": dict(l=(-0.10, 0.44, 0.0)), "ik_foot.l": dict(l=(0.08, 0.02, 0))})
KNEEL = merge(STANCE, {"root.x": dict(l=(0, 0.14, -0.30), r=(24, 0, -6)), "spine_01.x": dict(r=(30, 0, -6)), "head.x": dict(r=(22, 0, 0)),
                       "arm_stretch.l": dict(r=(-44, 0, 0)), "arm_stretch.r": dict(r=(-62, 4, 0)), "forearm_stretch.l": dict(r=(-10, 0, 0)), "forearm_stretch.r": dict(r=(-16, 0, 0)),
                       "ik_foot.r": dict(l=(-0.10, 0.44, 0.0)), "ik_foot.l": dict(l=(0.08, 0.02, 0))})


def lerp_pose(a, b, t):
    out = {}
    for n in set(a) | set(b):
        out[n] = {k: tuple(x + (y - x) * t for x, y in zip(a.get(n, {}).get(k, (0, 0, 0)), b.get(n, {}).get(k, (0, 0, 0)))) for k in ("r", "l")}
    return out




def authored():
    return {
        # Удар двумя кулаками. Удар — кадр 34 (1.13 с): замах виден с 6-го, застрял до 62-го.
        "Boss_slam": (80, {0: STANCE, 20: UP, 29: lerp_pose(STANCE, UP, 1.08), 34: DOWN, 58: lerp_pose(STANCE, DOWN, 0.90), 80: STANCE}),
        # Мах правой рукой. Активен кадры 25-31 (0.83-1.03 с).
        "Boss_sweep": (62, {0: STANCE, 17: WIND, 24: lerp_pose(STANCE, WIND, 1.10), 31: SWUNG, 36: lerp_pose(STANCE, SWUNG, 1.08), 62: STANCE}),
        "Boss_roar": (70, {0: STANCE, 14: CURL, 24: ROAR, 48: lerp_pose(STANCE, ROAR, 1.10), 70: STANCE}),
        "Boss_stagger": (48, {0: STANCE, 6: REEL, 17: KNEEL, 32: lerp_pose(STANCE, KNEEL, 0.94), 48: STANCE}),
    }


def apply_pose(arm, pose):
    for pb in arm.pose.bones:
        d = pose.get(pb.name, {})
        R = pb.bone.matrix_local.to_quaternion()
        pb.rotation_quaternion = R.inverted() @ Euler([math.radians(a) for a in d.get("r", (0, 0, 0))], "XYZ").to_quaternion() @ R
        pb.location = R.inverted() @ Vector(d.get("l", (0, 0, 0)))


def ground_hands(arm, ob, pose, target):
    """Поднимает руки, пока кулаки не лягут на землю (target — допустимое погружение)."""
    names = {g.index: g.name for g in ob.vertex_groups}
    for s in (".l", ".r"):
        idx = [v.index for v in ob.data.vertices if names[max(v.groups, key=lambda g: g.weight).group] in ("hand" + s, "forearm_stretch" + s)]
        for _ in range(60):
            apply_pose(arm, pose)
            ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
            me = ev.to_mesh()
            low = min(me.vertices[i].co.z for i in idx)
            ev.to_mesh_clear()
            if low >= target:
                break
            x, y, z = pose["arm_stretch" + s]["r"]
            pose["arm_stretch" + s]["r"] = (x - 2, y, z)
        print("GROUND", s, round(low, 2), pose["arm_stretch" + s]["r"])
    apply_pose(arm, {})


def author(arm):
    bones = arm.data.bones
    for name, (length, keys) in authored().items():
        act = new_action(arm, name)
        used = sorted({b for p in keys.values() for b in p})
        for b in used:
            R = bones[b].matrix_local.to_quaternion()
            Ri = R.inverted()
            qs, ls = [], []
            for f in sorted(keys):
                d = keys[f].get(b, {})
                q = Ri @ Euler([math.radians(a) for a in d.get("r", (0, 0, 0))], "XYZ").to_quaternion() @ R
                if qs and qs[-1][1].dot(q) < 0:
                    q = -q
                qs.append((f, q))
                ls.append((f, Ri @ Vector(d.get("l", (0, 0, 0)))))
            for i in range(4):
                write_curve(act, 'pose.bones["%s"].rotation_quaternion' % b, i, b, [(f, q[i]) for f, q in qs], False)
            if any(l.length > 1e-5 for _, l in ls):
                for i in range(3):
                    write_curve(act, 'pose.bones["%s"].location' % b, i, b, [(f, l[i]) for f, l in ls], False)
        finish_action(act, length, False)


def main():
    reset_scene()
    rest, parents, lens, acts = load_source()
    arm, pos = armature(rest, parents, lens)
    ob = build(pos).mesh("Monstr", H, CHAIN)
    ob.data.materials.append(palette_material("AncientGuardian_palette"))
    ob.data.materials.append(emissive_material("AncientGuardian_core", (1.0, 0.45, 0.08), 3.0))
    ob.parent = arm
    ob.modifiers.new("Armature", "ARMATURE").object = arm
    arm.animation_data_create()
    transfer(arm, pos, rest, acts)
    ground_hands(arm, ob, DOWN, -0.10)
    ground_hands(arm, ob, KNEEL, -0.08)
    author(arm)
    arm.animation_data.action = bpy.data.actions["Monstr_idle"]
    arm.animation_data.action_slot = arm.animation_data.action.slots[0]
    export("AncientGuardian", "AncientGuardian.blend")
    write_import("AncientGuardian", [n for n in TRANSFER if TRANSFER[n][0]])


main()
