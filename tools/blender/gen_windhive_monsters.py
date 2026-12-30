"""Мелкие монстры Гнезда Ветров: Жужулаец, Надувала, Жёлудь (концепты zhuzhulaec_A, blower_A, cone.png вариант B).
  blender.exe -b --factory-startup -P tools/blender/gen_windhive_monsters.py
-> assets/models/characters/windhive_monsters/{Zhuzhulaec,Blower,Acorn}.glb + tools/blender/<имя>.blend (править анимации там).
ВНИМАНИЕ: повторный запуск перезаписывает .blend. Кости вертикальные: X вбок, Y вверх, Z вперёд (pitch, yaw, roll — в осях модели).
Летуны стоят лапами на нуле: высоту полёта даёт код."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_queen import *  # noqa: E402,F403
from gen_queen import mir  # noqa: E402

PALETTE = SCN + "windhive_monster_palette.tres"


def finish(name, rig, start, ext=None):
    act = bpy.data.actions[start]
    rig.arm.animation_data.action, rig.arm.animation_data.action_slot = act, act.slots[0]
    export(name, [a.name for a in bpy.data.actions if a.use_cyclic], {"WH_palette": PALETTE, "WH_outline": OUTLINE, **(ext or {})})


def shape_curves(ob, anims, start):
    """Кривые шейп-кеев: второй слот (Key) в том же экшене, что и кости. anims: {экшен: {шейп: ключи}}.
    Экспортёр берёт экшены шейп-кеев только из NLA, поэтому каждый лежит в своей заглушённой дорожке."""
    key = ob.data.shape_keys
    ad = key.animation_data_create()
    slots = {}
    for name, cs in anims.items():
        act = bpy.data.actions[name]
        slot = slots[name] = act.slots.new("KEY", key.name)
        bag = act.layers[0].strips[0].channelbag(slot, ensure=True)
        for sh, ks in cs.items():
            shake = ks[1] if isinstance(ks, tuple) else None
            fc = bag.fcurves.new('key_blocks["%s"].value' % sh)
            fc.keyframe_points.add(len(ks[0] if shake else ks))
            for kp, (f, v) in zip(fc.keyframe_points, ks[0] if shake else ks):
                kp.co, kp.interpolation = (f, v), "BEZIER"
                kp.handle_left_type = kp.handle_right_type = "AUTO_CLAMPED"
            if act.use_cyclic:
                fc.modifiers.new("CYCLES")
            if shake:                                # дрожь: синус поверх ключей, только на отрезке
                f0, f1, amp, per = shake
                m = fc.modifiers.new("FNGENERATOR")
                m.function_type, m.use_additive, m.amplitude, m.phase_multiplier = "SIN", True, amp, TAU / per
                m.use_restricted_range, m.frame_start, m.frame_end, m.blend_in, m.blend_out = True, f0, f1, 3, 6
            fc.update()
        tr = ad.nla_tracks.new()
        tr.name = name
        st = tr.strips.new(name, 0, act)
        st.action_slot = slot
        tr.mute = True
    ad.action = bpy.data.actions[start]
    ad.action_slot = slots[start]


def fine(prof, k=3):
    """Профиль (z, r) гладко через те же точки"""
    out = []
    for i in range(len(prof) - 1):
        p = [V(prof[min(max(j, 0), len(prof) - 1)]) for j in (i - 1, i, i + 1, i + 2)]
        for q in range(k):
            t = q / k
            out.append(0.5 * (2 * p[1] + (p[2] - p[0]) * t + (2 * p[0] - 5 * p[1] + 4 * p[2] - p[3]) * t * t + (3 * p[1] - p[0] - 3 * p[2] + p[3]) * t ** 3))
    return [tuple(q) for q in out] + [tuple(prof[-1])]


def start(name, bones):
    guard(name)
    reset_scene()
    write_palette()
    rig = Rig(name, bones)
    rig.arm.animation_data.action = None
    return rig


def both(b, ch, keys, sign=-1):
    """Одно движение на две стороны; roll, yaw, side зеркалятся"""
    r = {}
    for s, g in (("L", 1), ("R", sign if ch in ("roll", "yaw", "side") else 1)):
        r[b.replace("*", s)] = {ch: (keys[0], [(k[0], k[1] * g, *k[2:]) for k in keys[1]]) if isinstance(keys, tuple) else [(k[0], k[1] * g, *k[2:]) for k in keys]}
    return r


def buzz(names, per, a, b):
    """Жужжание: три ключа и модификатор Cycles; + вверх"""
    return merge(*[both(n, "roll", (per, [(0, a), (per / 2, b), (per, a)])) for n in names])


# ================================================================== ЖУЖУЛАЕЦ
def zhu():
    C, A, R, T = V((0, 0.06, 0.60)), 0.55, 0.47, math.radians(42)
    ax, fr = V((0, -math.sin(T), math.cos(T))), V((0, -math.cos(T), -math.sin(T)))

    def egg(phi, az):
        p, a = math.radians(phi), math.radians(az)
        return C + ax * A * math.sin(p) + (fr * math.cos(a) + V((1, 0, 0)) * math.sin(a)) * R * math.cos(p) * (1 - 0.06 * math.sin(p))

    pts = [egg(p, a) for p in range(-88, 90, 3) for a in range(0, 360, 4)]
    on = lambda x, z: min((q for q in pts if q.y < 0), key=lambda q: (q.x - x) ** 2 + (q.z - z) ** 2).y
    MB = V((0, -0.525, 0.80))
    bones = {"root": ((0, 0, 0), None, None, None), "body": ((0, 0.06, 0.55), None, "root", None), "belly": ((0, 0.12, 0.45), None, "body", None),
             "mask": (MB, None, "body", None), "mouth": ((0, -0.5, 0.66), None, "body", None)}
    for s, m in (("L", V), ("R", mir)):
        bones.update({"ant_%s1" % s: (m((0.13, -0.18, 1.08)), None, "body", None), "ant_%s2" % s: (m((0.17, -0.26, 1.30)), None, "ant_%s1" % s, None),
                      "arm_%s1" % s: (m((0.38, -0.20, 0.52)), None, "body", None), "arm_%s2" % s: (m((0.46, -0.46, 0.40)), None, "arm_%s1" % s, None),
                      "leg_" + s: (m((0.20, 0.02, 0.18)), None, "belly", None), "eye_" + s: (m((0.17, -0.45, 0.86)), None, "body", None),
                      "wing_" + s: (m((0.20, 0.36, 0.88)), None, "body", None), "wing2_" + s: (m((0.22, 0.46, 0.66)), None, "body", None)})
    bones["crystal"] = ((0, -0.66, 0.38), None, "arm_R2", None)    # кристалл едет за правой лапой
    rig = start("Zhuzhulaec", bones)
    A_, L = rig.action, 40
    hum = buzz(["wing_*", "wing2_*"], 4, 32, -30)
    # правая лапа занесена с кристаллом, как с камнем: углы двух костей из желаемых точек локтя и лапы
    S0, E0, T0 = (V(q) for q in ((-0.38, -0.20, 0.52), (-0.46, -0.46, 0.40), (-0.185, -0.665, 0.38)))
    E1 = S0 + (V((-0.66, -0.12, 0.66)) - S0).normalized() * (E0 - S0).length
    T1 = E1 + V((0.03, -0.10, 0.34)).normalized() * (T0 - E0).length
    Rb = rig.arm.data.bones["arm_R1"].matrix_local.to_quaternion()
    Q1 = (E0 - S0).rotation_difference(E1 - S0)
    Q2 = (Q1 @ (T0 - E0)).rotation_difference(T1 - E1)
    up1, up2 = ([math.degrees(q) for q in e.to_euler("XYZ")] for e in (Rb.inverted() @ Q1 @ Rb, Rb.inverted() @ Q1.inverted() @ Q2 @ Q1 @ Rb))

    def rock(keys):
        """Занесённая лапа: (кадр, 1 занёс … 0 у груди); больше 1 — замах"""
        return {b: {ch: [(f, u[i] * v) for f, v in keys] for i, ch in enumerate(("pitch", "yaw", "roll"))} for b, u in (("arm_R1", up1), ("arm_R2", up2))}

    def left(ch, keys, b="arm_L1"):
        return {b: {ch: keys}}


    def ants(L, loop, keys, k=1.0, base=0.0):
        return merge(*[{"ant_%s%d" % (s, i): {"pitch": shift(keys, 2 * i, -k * (0.7 + 0.5 * i), L, loop, base)} for i in (1, 2)} for s in "LR"])

    bob = [(0, 0), (10, -5), (30, 5), (40, 0)]
    A_("fly_idle", L, True, merge(hum, {"body": {"up": [(0, 0), (20, 0.09), (40, 0)], "pitch": [(0, 2), (22, -4), (40, 2)], "roll": [(0, 0), (10, 4), (30, -4), (40, 0)]},
        "belly": {"s": [(0, 0.97), (22, 1.04), (40, 0.97)], "pitch": [(0, -4), (24, 5), (40, -4)]}, },
        rock([(0, 1), (22, 1.06), (40, 1)]), both("leg_*", "pitch", [(0, -8), (24, 10), (40, -8)]), ants(L, True, bob, 1.6)))
    L = 24
    A_("fly", L, True, merge(hum, {"body": {"up": [(0, 0), (12, 0.06), (24, 0)], "pitch": [(0, 17), (12, 21), (24, 17)], "roll": [(0, 0), (6, 5), (18, -5), (24, 0)]},
        "belly": {"pitch": [(0, -8), (14, -3), (24, -8)]}}, rock([(0, 1), (12, 1.05), (24, 1)]), both("leg_*", "pitch", [(0, 30), (12, 40), (24, 30)]), ants(L, True, [(0, 0), (12, 6), (24, 0)], 1.4, -20)))
    # хватает: нырок вниз, лапки раскрылись, сомкнулись на кадре 14, дёрнул вверх
    L = 34
    A_("grab", L, False, merge(hum, {"body": {"up": [(0, 0), (6, 0.12), (14, -0.12), (22, 0.16), (34, 0)], "pitch": [(0, 2), (6, -14), (14, 32), (22, -12), (34, 2)]},
        "belly": {"s": [(0, 0.97), (6, 1.06), (15, 0.90), (23, 1.06), (34, 0.97)]}, "crystal": {"all": [(0, 0.01), (13, 0.01), (17, 1.15), (21, 1), (34, 1)], "fwd": [(0, -0.45), (13, -0.45), (16, 0), (34, 0)]}},
        left("yaw", [(0, 0), (7, 48), (11, 48), (14, -4), (34, 0)]), left("pitch", [(0, 0), (7, -24), (14, 16), (24, -5), (34, 0)]), left("yaw", [(0, 0), (8, 45), (14, -4), (34, 0)], "arm_L2"),
        rock([(0, 1), (7, 0.65), (14, 0), (18, 0), (28, 1.12), (34, 1)]),
        both("leg_*", "pitch", [(0, -8), (14, 35), (24, -20), (34, -8)]), ants(L, False, [(0, 0), (6, -14), (14, 18), (22, -10), (34, 0)], 1.6)))
    # замахнулся кристаллом, рывок и удар сверху. Удар — кадр 17
    L = 34
    A_("attack", L, False, merge(hum, {"root": {"fwd": [(0, 0), (12, -0.35), (17, 0.50), (34, 0)]}, "body": {"up": [(0, 0), (12, 0.14), (17, -0.02), (34, 0)], "pitch": [(0, 2), (12, -28), (17, 30), (24, 6), (34, 2)]},
        "belly": {"s": [(0, 0.97), (12, 1.08), (18, 0.86), (24, 1.05), (34, 0.97)]}, "mask": {"pitch": [(0, 0), (12, -6), (18, 12), (24, -5), (34, 0)]}},
        rock([(0, 1), (12, 1.25), (17, 0.05), (22, 0.05), (34, 1)]), both("leg_*", "pitch", [(0, -8), (12, -35), (18, 45), (34, -8)]), ants(L, False, [(0, 0), (12, -18), (18, 24), (26, -8), (34, 0)], 1.7)))
    L = 16
    A_("hit", L, False, merge(hum, {"root": {"fwd": [(0, 0), (4, -0.22), (16, 0)]}, "body": {"pitch": [(0, 2), (4, -26), (10, 8), (16, 2)], "roll": [(0, 0), (4, 14), (10, -6), (16, 0)]},
        "belly": {"s": [(0, 0.97), (3, 0.82), (8, 1.08), (16, 0.97)]}, "mask": {"roll": [(0, 0), (4, -9), (9, 5), (16, 0)]}}, rock([(0, 1), (4, 1.2), (10, 0.9), (16, 1)]), ants(L, False, [(0, 0), (4, -20), (10, 10), (16, 0)], 1.8)))
    # маска слетела: кувырок доски, растерянно хлопает глазами
    L = 44
    act = A_("mask_off", L, False, merge(hum, {"body": {"pitch": [(0, 2), (4, -26), (13, 8), (24, 0), (44, 0)], "up": [(0, 0), (5, 0.12), (15, -0.06), (30, 0.05), (44, 0)], "roll": [(0, 0), (20, 8), (32, -8), (44, 0)]},
        "belly": {"s": [(0, 0.97), (4, 0.84), (10, 1.07), (44, 0.97)]}, "mouth": {"all": [(0, 1), (8, 2.2), (30, 1.8), (44, 1)]}}, blink((20, 27), L), ants(L, False, [(0, 0), (4, -22), (14, 14), (28, -4), (44, 0)], 1.6),
        left("pitch", [(0, 0), (6, -30), (16, 5), (44, 0)]), rock([(0, 1), (5, 1.1), (16, 0), (44, 0)])))
    rig.drop(act, "mask", [(0, MB, (0, 0, 0)), (3, MB + V((0, -0.06, 0.03)), (-15, 0, 0)), (10, (0.12, -0.95, 1.25), (-130, 0, 14)), (17, (0.2, -1.2, 0.75), (-255, 0, 22)), (23, (0.26, -1.35, 0.06), (-360, 0, 8)), (28, (0.27, -1.42, 0.20), (-420, 0, 0)), (34, (0.28, -1.46, 0.05), (-450, 0, 0)), (44, (0.28, -1.46, 0.05), (-450, 0, 0))])
    # удирает: лапки вперёд, озирается
    L = 16
    A_("flee", L, True, merge(buzz(["wing_*", "wing2_*"], 4, 42, -38), {"body": {"up": [(0, 0), (4, 0.06), (12, -0.06), (16, 0)], "pitch": [(0, 30), (8, 36), (16, 30)], "roll": [(0, 0), (4, 10), (12, -10), (16, 0)]},
        "belly": {"yaw": [(0, 0), (5, -12), (13, 12), (16, 0)]}, "mouth": {"all": [(0, 2), (8, 2.4), (16, 2)]}}, {"arm_L1": {"pitch": [(0, -55), (8, -15), (16, -55)]}, "arm_R1": {"pitch": [(0, -15), (8, -55), (16, -15)]}},
        {"leg_L": {"pitch": [(0, 50), (8, 10), (16, 50)]}, "leg_R": {"pitch": [(0, 10), (8, 50), (16, 10)]}}, ants(L, True, [(0, 0), (8, 10), (16, 0)], 1.4, -35)))

    # ---- роспись: злая рожа детской мазнёй
    n = 512
    img = wood_base(n, [0.34, 0.67], 9, "efe0c2")
    ink, red = "1d1416", "d2261c"
    for g, x in ((1, lambda q: q), (-1, lambda q: 1 - q)):
        k = 0 if g > 0 else 40
        brush(img, [(x(0.10), 0.25), (x(0.25), 0.36), (x(0.43), 0.47)], 0.24, ink, 1 + k, 0.05, 0.45)          # чёрная глазница
        brush(img, [(x(0.17), 0.345), (x(0.27), 0.40), (x(0.37), 0.455)], 0.125, "ffd21f", 2 + k, 0, 0.3)       # жёлтый злой глаз
        spiral = [(x(0.285) + math.cos(t) * q, 0.405 + math.sin(t) * q) for t, q in ((i * 0.6, 0.004 + 0.0030 * i) for i in range(13))]
        brush(img, spiral, 0.030, red, 3 + k, 0, 0)                                                          # красный зрачок-спираль
        brush(img, [(x(0.04), 0.10), (x(0.22), 0.20), (x(0.47), 0.37)], 0.105, red, 4 + k, 0.45, 0.2)           # бровь
        for q in range(2):                           # боевые полосы на щеках
            brush(img, [(x(0.03), 0.56 + 0.09 * q), (x(0.17 - 0.03 * q), 0.60 + 0.08 * q)], 0.045, red, 6 + q + k, 0.4)
    top = [(0.14, 0.73), (0.32, 0.665), (0.5, 0.65), (0.68, 0.665), (0.86, 0.73)]
    for q in range(4):                               # пасть углами вниз
        brush(img, [(a + (0.5 - a) * 0.05 * q, b + 0.062 * q * (1 - abs(a - 0.5) * 0.9)) for a, b in top], 0.10, ink, 60 + q, 0.05, 0.1)
    rnd = random.Random(5)
    for up, cnt in ((True, 6), (False, 5)):          # кривые зубы
        for i in range(cnt):
            a = 0.21 + 0.58 * (i + 0.5) / cnt + rnd.uniform(-0.012, 0.012)
            bow = 0.075 * (abs(a - 0.5) / 0.36) ** 2
            y0, y1 = (0.625 + bow, 0.775 + bow * 0.6) if up else (0.905 - bow * 0.3, 0.80 + bow * 0.2)
            Y, X = np.mgrid[0:n, 0:n] / n
            t = (Y - y0) / (y1 - y0)
            img[(t >= 0) & (t <= 1) & (np.abs(X - a) < 0.043 * (1 - t) + 0.004)] = rgb("fffbe8")
    mats = materials(save_png("zhuzhulaec_mask", img))

    # ---- меш
    B = Part()
    lat, seg = [-90, -82, -74, -66, -58, -50, -42, -33, -24, -15, -6, 2, 10, 19, 28, 37, 46, 55, 64, 72, 81, 90], 28
    col = lambda p: "violet" if p < -58 else "yellow" if p < -42 else "violet" if p < -24 else "yellow" if p < 10 else "violet" if p < 28 else "yellow"
    vs = [egg(-90, 0)] + [egg(p, 360 * i / seg) for p in lat[1:-1] for i in range(seg)] + [egg(90, 0)]
    fs, cs = [], []
    for i in range(seg):
        j = (i + 1) % seg
        fs.append((0, 1 + j, 1 + i)); cs.append(col(-80))
        for r in range(len(lat) - 3):
            a = 1 + r * seg
            fs.append((a + i, a + j, a + seg + j, a + seg + i)); cs.append(col(lat[r + 1] + 1))
        fs.append((1 + (len(lat) - 3) * seg + i, 1 + (len(lat) - 3) * seg + j, len(vs) - 1)); cs.append("yellow")
    B.add(vs, fs, cs, lambda v, i: (lambda k: {"body": k, "belly": 1 - k})(smooth(((v - C).dot(ax) + 0.30) / 0.45)))
    for s, m, g in (("L", V, 1), ("R", mir, -1)):
        a1, a2 = "ant_%s1" % s, "ant_%s2" % s
        B.tube([m((0.13, -0.16, 1.02)), m((0.17, -0.26, 1.30)), m((0.20, -0.36, 1.36))], 0.030, "wood", [a1, {a1: 0.5, a2: 0.5}, a2], 9)
        B.tube([m((0.195, -0.34, 1.36)), m((0.20, -0.39, 1.355)), m((0.21, -0.48, 1.30)), m((0.21, -0.51, 1.28))], [0.035, 0.065, 0.065, 0.035], "wood_l", a2, 11)
        b1, b2 = "arm_%s1" % s, "arm_%s2" % s
        B.tube([m((0.33, -0.10, 0.54)), m((0.40, -0.26, 0.50)), m((0.46, -0.46, 0.40)), m((0.35, -0.60, 0.37)), m((0.235, -0.655, 0.375)), m((0.185, -0.665, 0.38))], [0.03, 0.082, 0.070, 0.066, 0.070, 0.04], "violet_l", [b1, b1, {b1: 0.5, b2: 0.5}, b2, b2, b2], 11)
        B.ball(m((0.38, -0.20, 0.52)), 0.088, "violet_l", b1, 14, 8)
        B.tube([m((0.19, 0.04, 0.24)), m((0.21, 0.0, 0.12)), m((0.22, -0.05, 0.035)), m((0.22, -0.08, 0.0))], [0.085, 0.095, 0.085, 0.04], "violet_l", "leg_" + s, 11)
        for nm, p, d, Ln, w in (("wing_", (0.18, 0.34, 0.88), (0.80, 0.42, 0.52), 0.80, 0.15), ("wing2_", (0.20, 0.44, 0.66), (0.88, 0.45, -0.12), 0.48, 0.11)):
            p, d = m(p), m(d).normalized()
            nrm = V((0, -1, 0.35)); x = d.cross(nrm).normalized(); nrm = x.cross(d)
            B.leaf([(0, -0.02, 0.02), (0.45 * Ln, -w, w), (0.78 * Ln, -w * 0.9, w * 0.85), (Ln, -0.015, 0.015)], lambda t, q, z: p + d * t + x * q + nrm * z, 0.022, "wing", nm + s)
        y = on(0.17, 0.86)                           # личико под маской
        B.ball(m((0.17, y + 0.005, 0.86)), (0.095, 0.035, 0.115), "black", "eye_" + s, 18, 10, ol=False)
        B.ball(m((0.17, y + 0.005, 0.86)) + V((0.028, -0.030, 0.045)), (0.030, 0.014, 0.034), "white", "eye_" + s, 10, 6, ol=False)
        B.ball(m((0.29, on(0.29, 0.72), 0.72)), (0.06, 0.025, 0.035), "blush", "body", 14, 6, (0, 0, g * 40), ol=False)
    y = on(0, 0.66)
    B.ball((0, y - 0.002, 0.68), (0.035, 0.02, 0.026), "mouth", "mouth", 14, 6, ol=False)
    st = egg(-90, 0)                                 # жало
    B.tube([st + ax * 0.05, st - ax * 0.05, st - ax * 0.16 + V((0, 0, -0.01)), st - ax * 0.30 + V((0, 0, 0.03))], [0.085, 0.075, 0.042, 0.004], "hook", "belly", 11)
    B.build("Body", rig.arm, mats, 1.35)
    M = Part()                                       # доска
    w, h, tilt = 0.345, 0.315, math.radians(-7)
    R3 = Matrix.Rotation(tilt, 3, "X")
    c = lambda x, y, z: MB + R3 @ V((x, y, z))
    q = [(-w, -h * 0.98), (w * 0.99, -h), (w, h * 0.97), (-w * 0.97, h)]
    M.add([c(x, -0.045, z) for x, z in q] + [c(x, 0.045, z) for x, z in q], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], ["bone", "wood_d", "wood_l", "wood", "wood_l", "wood"], "mask", sharp="all")
    M.f[0] = (M.f[0][0], "bone", 2, True)
    M.build("Mask", rig.arm, mats, 1.35, lambda co: (0.5 + co.x / (2 * w), 0.5 + (co.z - MB.z) / (2 * h * math.cos(tilt))))
    K = Part()                                       # кристалл
    kc = V((0, -0.66, 0.38))
    rr = [[kc + V((math.cos(TAU * i / 7 + o) * r, math.sin(TAU * i / 7 + o) * r, z)) for i in range(7)] for z, r, o in ((-0.19, 0.015, 0), (0.03, 0.165, 0), (0.13, 0.105, 0.2))]
    K.loft(rr, ["crystal", "crystal_l", "crystal_l"], "crystal", hard=True)
    K.build("Crystal", rig.arm, mats, 1.35)
    finish("Zhuzhulaec", rig, "fly_idle", {"WH_mask": SCN + "zhuzhulaec_mask.tres"})


# ================================================================== НАДУВАЛА
def blower():
    prof = [(0.18, 0.20), (0.25, 0.38), (0.40, 0.53), (0.60, 0.60), (0.80, 0.59), (1.00, 0.53), (1.18, 0.42), (1.32, 0.28), (1.40, 0.13)]
    CH, BEAK = V((0.33, -0.36, 0.80)), V((0, -0.46, 0.87))
    EYES = {"L": (V((0.205, -0.31, 1.24)), 0.200, V((0.50, -0.82, 0.28)), -72), "R": (V((-0.195, -0.31, 1.20)), 0.170, V((-0.42, -0.84, -0.34)), -52)}   # центр, радиус, взгляд, веко
    bones = {"root": ((0, 0, 0), None, None, None), "hover": ((0, 0, 0.75), None, "root", None), "body": ((0, 0, 0.55), None, "hover", None), "belly": ((0, 0, 0.55), None, "body", None), "head": ((0, 0, 0.95), None, "body", None),
             "beak_up": (BEAK, None, "head", None), "beak_low": ((0, -0.42, 0.88), None, "head", None), "tail": ((0, 0.54, 0.52), None, "body", None), "knot": ((0.0, -0.62, 0.50), None, "belly", None)}
    for i, x in enumerate((-0.10, 0.02, 0.10)):
        bones["tuft_%d" % (i + 1)] = ((x, 0.02, 1.36), None, "head", None)
    for s, m in (("L", V), ("R", mir)):
        bones.update({"cheek_" + s: (m(CH + V((-0.10, 0.12, 0))), None, "head", None), "brow_" + s: (EYES[s][0], None, "head", None), "eye_" + s: (EYES[s][0], None, "head", None),
                      "wing_%s1" % s: (m((0.48, 0.12, 0.88)), None, "hover", None), "wing_%s2" % s: (m((0.72, 0.16, 0.98)), None, "wing_%s1" % s, None), "leg_" + s: (m((0.22, 0.02, 0.28)), None, "hover", None)})
    rig = start("Blower", bones)
    shapes = {}

    def A(name, L, loop, chans, body, cheeks, flare):
        shapes[name] = {"body_puff": body, "cheeks_puff": cheeks, "beak_flare": flare}
        return rig.action(name, L, loop, chans)

    li = lambda x, q: float(np.interp(x, [a for a, _ in q], [b for _, b in q]))

    def puffed(p):
        """Сдвиг точки туловища при body_puff = 1: шар почти вдвое шире"""
        k = li(p.z, [(0.18, 0.25), (0.40, 0.50), (0.70, 0.58), (1.00, 0.52), (1.20, 0.48), (1.40, 0.42)])
        return V((p.x * k, p.y * k, li(p.z, [(0.18, -0.04), (0.50, 0.0), (1.00, 0.16), (1.40, 0.32)])))

    def puff(keys):
        """Кости только едут вслед за поверхностью (крылья, лапы, глаза, веки, раструб); само тело дуют шейп-кеи"""
        mv = lambda a: [(f, a * v) for f, v in keys]
        ride = lambda p: (lambda d: {"side": mv(d.x), "up": mv(d.z), "fwd": mv(-d.y)})(puffed(p))
        r = {}
        for s, g in (("L", 1), ("R", -1)):
            r["wing_%s1" % s] = {"side": mv(g * 0.30), "up": mv(0.08)}
            r["leg_" + s] = {"side": mv(g * 0.08), "up": mv(-0.03)}
            r["eye_" + s] = r["brow_" + s] = ride(EYES[s][0])
        r["beak_up"] = ride(BEAK)
        return r

    def lids(L, keys, a=1.0):
        """Веки: + закрыть, градусы"""
        return merge(both("brow_*", "pitch", keys), {"brow_R": {"pitch": [(f, v * a) for f, v in keys]}})

    def bulge(keys):
        return merge(both("eye_*", "all", keys), both("brow_*", "all", keys))

    def flutter(per, a, b):
        r = buzz(["wing_*1"], per, a, b)
        return merge(r, both("wing_*2", "roll", (per, [(-per / 4, (a - b) * 0.3), (per / 4, (b - a) * 0.3), (per * 3 / 4, (a - b) * 0.3)])))

    def tuft(L, loop, keys, k=1.0, base=0.0):
        return {"tuft_%d" % i: {"pitch": shift(keys, 1 + 1.5 * i, -k * (0.8 + 0.2 * i), L, loop, base)} for i in (1, 2, 3)}

    still = lambda L, v=0: [(0, v), (L, v)]
    L = 40
    k = [(0, 0), (22, 0.07), (40, 0)]
    A("fly_idle", L, True, merge(puff(k), flutter(5, 40, -30), {"hover": {"up": [(0, 0), (10, -0.06), (30, 0.06), (40, 0)], "roll": [(0, 0), (12, 5), (32, -5), (40, 0)], "pitch": [(0, 0), (20, 3), (40, 0)]}, "head": {"yaw": [(0, 0), (12, 10), (30, -10), (40, 0)]}},
        both("leg_*", "pitch", [(0, -10), (20, 14), (40, -10)]), {"brow_L": {"pitch": [(0, 0), (11, 0), (14, 95), (18, 0), (40, 0)]}, "brow_R": {"pitch": [(0, 0), (17, 0), (21, 80), (25, 0), (40, 0)]}, "eye_L": {"yaw": [(0, 0), (16, -14), (32, 6), (40, 0)]}, "eye_R": {"pitch": [(0, 0), (20, -16), (40, 0)]}},
        tuft(L, True, [(0, 0), (10, 6), (30, -6), (40, 0)], 1.6), {"knot": {"pitch": [(0, -6), (22, 8), (40, -6)]}}), k, [(0, 0), (12, 0.12), (28, -0.05), (40, 0)], [(0, 0), (20, 0.15), (40, 0)])
    L = 20
    A("fly", L, True, merge(puff(still(L)), flutter(4, 48, -38), {"hover": {"up": [(0, 0), (5, -0.05), (15, 0.05), (20, 0)], "pitch": [(0, 14), (10, 18), (20, 14)], "roll": [(0, 0), (5, 6), (15, -6), (20, 0)]}, "head": {"pitch": [(0, -8), (10, -12), (20, -8)]}},
        both("leg_*", "pitch", [(0, 34), (10, 44), (20, 34)]), tuft(L, True, [(0, 0), (10, 8), (20, 0)], 1.4, -16), {"knot": {"pitch": [(0, 14), (10, 22), (20, 14)]}}), still(L), [(0, 0), (10, 0.15), (20, 0)], [(0, 0), (10, 0.2), (20, 0)])
    # вдох в три приёма, щёки до предела; последняя поза держится
    L = 42
    k = [(0, 0), (12, 0.42), (17, 0.34), (28, 0.78), (32, 0.70), (42, 1)]
    A("inhale", L, False, merge(puff(k), flutter(5, 40, -30), {"hover": {"up": [(0, 0), (12, 0.06), (17, 0.02), (28, 0.14), (42, 0.20)], "pitch": [(0, 0), (12, -10), (17, -6), (28, -12), (42, -8)]}, "beak_up": {"pitch": [(0, 0), (12, -4), (28, -3), (42, 0)]}},
        lids(L, [(0, 0), (28, -8), (42, -20)]), bulge([(0, 1), (30, 1.08), (42, 1.22)]), both("leg_*", "roll", [(0, 0), (42, 24)]), tuft(L, False, [(0, 0), (12, -8), (28, 6), (42, -4)], 1.8)),
        k, [(0, 0), (12, 0.25), (17, 0.18), (28, 0.60), (32, 0.52), (42, 1)], [(0, 0), (8, 0.35), (28, 0.15), (42, -0.45)])
    # выдох: дует кадры 8–40, раструб распахнут и дрожит, потом её саму закручивает
    L = 72
    k = [(0, 1), (6, 1.08), (24, 0.45), (42, -0.35), (50, -0.52), (72, -0.45)]
    A("blow", L, False, merge(puff(k), flutter(6, 30, -24), {"root": {"fwd": [(0, 0), (6, 0.08), (40, -0.55), (72, -0.55)]},
        "hover": {"up": [(0, 0.20), (6, 0.24), (40, 0.05), (52, 0.18), (72, -0.12)], "pitch": [(0, -8), (6, -14), (12, 12), (38, 8), (54, -10), (72, 6)], "yaw": [(0, 0), (34, 0), (68, 720), (72, 720)], "roll": [(0, 0), (12, 3), (20, -3), (28, 3), (50, 18), (72, 6)]},
        "beak_up": {"pitch": [(0, 0), (6, 6), (10, -8), (38, -4), (72, 16)], "roll": [(0, 0), (12, 6), (22, -6), (32, 6), (44, 0), (72, 0)]}, "eye_L": {"roll": [(0, 0), (34, 0), (68, 360), (72, 360)]}, "eye_R": {"roll": [(0, 0), (34, 0), (68, -360), (72, -360)]}},
        lids(L, [(0, -20), (9, 12), (38, 4), (46, -20), (72, 16)], 0.8), bulge([(0, 1.22), (9, 1), (44, 1.15), (72, 1)]), both("leg_*", "pitch", [(0, 0), (12, -40), (38, -30), (54, 10), (72, 0)]), both("leg_*", "roll", [(0, 24), (12, 5), (54, 45), (72, 8)]),
        tuft(L, False, [(0, -4), (12, 28), (38, 22), (54, -20), (72, 0)], 1.2)),
        k, [(0, 1), (7, 1.18), (24, 0.55), (42, -0.45), (72, -0.6)], ([(0, -0.45), (6, -0.5), (10, 1.0), (36, 0.8), (46, 0), (72, -0.25)], (9, 42, 0.22, 4)))
    # сдутая: висит тряпочкой, пыхтит, глаза в кучу
    L = 48
    k = [(0, -0.45), (12, -0.34), (24, -0.45), (36, -0.34), (48, -0.45)]
    A("deflated", L, True, merge(puff(k), flutter(8, 24, -20), {"hover": {"up": [(0, -0.12), (24, -0.20), (48, -0.12)], "pitch": [(0, 6), (24, 10), (48, 6)], "roll": [(0, 6), (24, -6), (48, 6)]},
        "head": {"pitch": [(0, 6), (12, -2), (24, 8), (36, -2), (48, 6)], "roll": [(0, 6), (24, -8), (48, 6)]}, "beak_up": {"pitch": [(0, 16), (24, 22), (48, 16)]}, "eye_L": {"roll": (48, [(0, 0, "lin"), (48, 360)])}, "eye_R": {"roll": (48, [(0, 0, "lin"), (48, -360)])}},
        lids(L, [(0, 16), (24, 26), (48, 16)], 0.8), both("leg_*", "roll", [(0, 8), (24, 4), (48, 8)]), tuft(L, True, [(0, 0), (24, 8), (48, 0)], 1.2, 42)),
        k, [(0, -0.6), (12, -0.3), (24, -0.6), (36, -0.3), (48, -0.6)], [(0, -0.25), (12, 0.25), (24, -0.25), (36, 0.25), (48, -0.25)])
    L = 16
    k = [(0, 0), (3, -0.30), (7, 0.24), (16, 0)]
    A("hit", L, False, merge(puff(k), flutter(4, 45, -35), {"root": {"fwd": [(0, 0), (4, -0.28), (16, 0)]}, "hover": {"pitch": [(0, 0), (4, -24), (10, 8), (16, 0)], "roll": [(0, 0), (4, 14), (10, -7), (16, 0)]}, "beak_up": {"pitch": [(0, 0), (4, -18), (16, 0)]}},
        lids(L, [(0, 0), (3, 85), (9, 70), (16, 0)]), tuft(L, False, [(0, 0), (4, -24), (10, 14), (16, 0)], 1.6)), k, [(0, 0), (3, 0.6), (8, -0.2), (16, 0)], [(0, 0), (3, 0.8), (9, -0.2), (16, 0)])
    # лопнула, как шарик: вихляет по спирали и шлёпается тряпочкой на спину
    L = 56
    k = [(0, 0), (6, 0.85), (34, -0.45), (40, -0.62), (56, -0.58)]
    A("death", L, False, merge(puff(k), flutter(6, 30, -26),
        {"root": {"side": [(0, 0), (6, 0), (15, 0.45), (25, -0.40), (36, 0.1), (56, 0.1)], "up": [(0, 0), (6, 0.1), (17, 0.75), (28, 0.45), (37, -0.08, "arc"), (56, -0.08)]},
         "hover": {"yaw": [(0, 0), (6, 0, "lin"), (36, 1010, "lin"), (44, 1080), (56, 1080)], "pitch": [(0, 0), (6, 15), (20, -35), (37, -70), (43, -80), (56, -78)]}, "beak_up": {"pitch": [(0, 0), (8, -12), (36, 10), (56, 24)]}, "eye_L": {"roll": [(0, 0), (56, 500)]}, "eye_R": {"roll": [(0, 0), (56, -430)]}},
        bulge([(0, 1), (6, 1.25), (36, 1), (56, 1)]), lids(L, [(0, 0), (6, -20), (36, 20), (48, 62), (56, 60)]), both("leg_*", "roll", [(0, 0), (20, 45), (38, 60), (56, 50)]), tuft(L, False, [(0, 0), (6, -10), (20, 25), (38, -20), (56, 0)], 1.4)),
        k, [(0, 0), (6, 0.8), (34, -0.5), (56, -0.7)], ([(0, 0), (8, 1.0), (32, 0.7), (42, -0.2), (56, -0.3)], (8, 36, 0.2, 4)))

    mats = materials()
    B = Part()
    sh = {"cheeks_puff": {}, "body_puff": {}, "beak_flare": {}}
    def mark(n0, anchor=None, bone=False, **more):
        """Кусок с вершины n0: с телом (anchor=None), целиком за точкой крепления или bone — его везёт кость; more — другие шейп-кеи"""
        d = V() if bone else puffed(V(anchor)) if anchor is not None else None
        for i in range(n0, len(B.v)):
            sh["body_puff"][i] = puffed(B.v[i]) if d is None else d
            for n, fn in more.items():
                sh[n][i] = fn(B.v[i])

    bw = lambda v, i=0: (lambda k: {"head": k, "belly": 1 - k})(smooth((v.z - 0.62) / 0.40))
    ring = lambda z, r, n=28: [V((math.sin(TAU * i / n) * r, -math.cos(TAU * i / n) * r * 0.96, z)) for i in range(n)]
    B.loft([ring(z, r) for z, r in fine(prof + [(1.425, 0.05)], 2)], "coral", bw, cap1=True)
    mark(0)
    n0 = len(B.v)
    # верёвка, узел, концы
    B.loft([[V((math.sin(a) * (0.60 + q), -math.cos(a) * (0.58 + q), 0.50 + z)) for q, z in ((-0.03, -0.04), (0.035, -0.035), (0.055, 0.0), (0.035, 0.035), (-0.03, 0.04))] for a in (TAU * i / 32 for i in range(32))], "rope", "belly", closed=True)
    mark(n0)
    n0 = len(B.v)
    B.ball((0, -0.65, 0.50), (0.085, 0.065, 0.07), "rope", "knot", 14, 8)
    for g in (-1, 1):
        B.loft([[V((g * 0.02 + g * t * 0.10 + x * (0.035 + 0.045 * t), -0.67 - 0.03 * t + y, 0.47 - 0.28 * t)) for x, y in ((-1, -0.02), (1, -0.02), (1, 0.025), (-1, 0.025))] for t in (0, 1)], "rope", "knot", hard=True)
    mark(n0, (0, -0.6, 0.5))
    # клюв — раструб граммофона: узкий у морды, широкий на конце, внутри тёмный
    n0 = len(B.v)
    horn = [(-0.40, 0.955, 0.10), (-0.52, 0.93, 0.082), (-0.66, 0.905, 0.082), (-0.79, 0.90, 0.102), (-0.90, 0.915, 0.145), (-0.98, 0.94, 0.205), (-1.025, 0.96, 0.262), (-1.04, 0.965, 0.272), (-1.045, 0.965, 0.255), (-0.99, 0.94, 0.180), (-0.90, 0.915, 0.115), (-0.76, 0.90, 0.070)]
    B.loft([[V((math.sin(TAU * i / 26) * q, y + math.cos(TAU * i / 26) * q * 0.22 * (1 if q > 0.12 else 0), z - 0.07 + math.cos(TAU * i / 26) * q)) for i in range(26)] for y, z, q in horn], ["beak"] * 6 + ["beak_d"] * 2 + ["mouth"] * 3, "beak_up")

    def flare(p):
        t = min(max((-0.50 - p.y) / 0.55, 0), 1) ** 1.4
        return V((p.x * 0.62 * t, -0.07 * t, (p.z - 0.87) * 0.62 * t))
    mark(n0, bone=True, beak_flare=flare)

    def cap(c, d, R, a0, color, bone, seg=20, rings=5):
        """Шапочка на шаре: зрачок или веко; a0 — половина угла"""
        d = d.normalized(); x = d.cross(V((0, 0, 1)) if abs(d.z) < 0.9 else V((1, 0, 0))).normalized(); y = d.cross(x)
        vs = [c + d * R] + [c + (d * math.cos(a) + (x * math.cos(b) + y * math.sin(b)) * math.sin(a)) * R for a in (math.radians(a0) * (q + 1) / rings for q in range(rings)) for b in (TAU * i / seg for i in range(seg))]
        fs = [(0, 1 + i, 1 + (i + 1) % seg) for i in range(seg)] + [(1 + q * seg + i, 1 + q * seg + (i + 1) % seg, 1 + (q + 1) * seg + (i + 1) % seg, 1 + (q + 1) * seg + i) for q in range(rings - 1) for i in range(seg)]
        k = 1 + (rings - 1) * seg
        B.add(vs, fs + [tuple(range(k, k + seg))], color, bone, ol=a0 > 60, sharp=[(k + i, k + (i + 1) % seg) for i in range(seg)])

    for s, m, g in (("L", V, 1), ("R", mir, -1)):
        n0 = len(B.v)
        c = m(CH)
        B.ball(c, (0.215, 0.20, 0.20), "coral_l", "cheek_" + s, 24, 14)
        mark(n0, c, cheeks_puff=lambda p: (p - c) * 0.95 + V((g * 0.17, -0.10, -0.03)))
        n0 = len(B.v)
        c, R, look, lid = EYES[s]                    # глаза навыкате, разного размера, смотрят врозь
        B.ball(c, R, "white", "eye_" + s, 24, 14)
        cap(c, look, R * 1.025, 21, "black", "eye_" + s)
        cap(c, look + V((0.16, 0, 0.18)), R * 1.05, 6, "white", "eye_" + s, 10, 2)
        a = math.radians(lid - 45)                        # веко сидит на темени, на глаз наезжает поворотом кости brow
        cap(c, V((0, -math.sin(a), math.cos(a))), R * 1.09, 135, "coral_d", "brow_" + s, 24, 10)
        mark(n0, bone=True)
        # крылышки белые, с зубцами
        w1, w2 = "wing_%s1" % s, "wing_%s2" % s
        pr = [(0.0, -0.09, 0.07), (0.14, -0.15, 0.09), (0.17, -0.12, 0.09), (0.28, -0.16, 0.09), (0.31, -0.10, 0.085), (0.42, -0.12, 0.07), (0.45, -0.05, 0.06), (0.58, -0.01, 0.03)]
        p, d = m((0.44, 0.10, 0.88)), m((0.86, 0.10, 0.42)).normalized()
        nr = V((0, -1, 0)); x = nr.cross(d).normalized() * g; x = x if x.z > 0 else -x
        B.leaf(pr, lambda t, k, z: p + d * t + x * k + nr * z, 0.030, "white", lambda v, i: (lambda k: {w1: 1 - k, w2: k})(smooth(((v - p).dot(d) - 0.18) / 0.2)))
        # лапы: короткие, широкие лопатки
        lg = "leg_" + s
        B.tube([m((0.22, 0.02, 0.34)), m((0.23, 0.0, 0.08))], [0.065, 0.055], "orange", lg, 11)
        f = [(-0.06, 0.09), (0.06, 0.09), (0.16, -0.17), (0.075, -0.15), (0.0, -0.23), (-0.075, -0.15), (-0.16, -0.17)]
        B.add([m((0.23 + x, y, 0)) for x, y in f] + [m((0.23 + x * 0.8, y * 0.85, 0.075 if y > -0.1 else 0.035)) for x, y in f], [tuple(range(7)), tuple(range(13, 6, -1))] + [(i, (i + 1) % 7, (i + 1) % 7 + 7, i + 7) for i in range(7)], "orange", lg, sharp="all")
    # хохолок и хвост
    nt = len(B.v)
    for i, (px, d, Ln, w) in enumerate(((-0.10, (-0.35, 0.05, 1), 0.24, 0.05), (0.0, (0.28, 0.12, 1), 0.46, 0.095), (0.08, (0.95, 0.15, 0.62), 0.44, 0.09))):
        d = V(d).normalized(); fr = V((0, -1, 0)); x = d.cross(fr).normalized(); p = V((px, 0.02, 1.34))
        B.leaf([(0, -0.5 * w, 0.5 * w), (0.45 * Ln, -w, w), (0.62 * Ln, -w * 1.05, w * 0.95), (0.65 * Ln, -w, w * 0.5), (0.85 * Ln, -w * 0.9, w * 0.55), (0.88 * Ln, -w * 0.85, w * 0.2), (Ln, -w * 0.8, w * 0.1)],
               lambda t, k, z: p + d * t + x * (k + 0.25 * t * t) + fr * z, 0.030, "coral", "tuft_%d" % (i + 1))
    mark(nt, (0, 0.02, 1.34))
    n0 = len(B.v)
    for a, z in ((-0.35, 0.10), (0, 0.0), (0.35, -0.10)):
        B.tuft(V((0, 0.50, 0.52)), V((0, 0.8, a + 0.1)), V((1, 0, 0)), 0.30, 0.14, 0.05, "coral_d", "tail")
        B.tuft(V((0, 0.50, 0.52)), V((0, 0.8, a + 0.1)), V((-1, 0, 0)), 0.30, 0.14, 0.05, "coral_d", "tail")
    mark(n0, (0, 0.50, 0.52))
    ob = B.build("Body", rig.arm, mats, 1.7, shapes=sh)
    shape_curves(ob, shapes, "fly_idle")
    finish("Blower", rig, "fly_idle")


# ================================================================== ЖЁЛУДЬ
def acorn():
    PV = 0.50                                        # центр шара в свёрнутом виде
    bones = {"root": ((0, 0, 0), None, None, None), "spin": ((0, 0, PV), None, "root", None), "body": ((0, 0, 0.55), None, "spin", None), "cap": ((0, 0.02, 0.88), None, "body", None), "nut": ((0, 0, 0.17), None, "body", None),
             "leaf": ((0.05, 0.02, 1.24), None, "cap", None), "mouth": ((0, -0.42, 0.60), None, "nut", None)}
    for s, m in (("L", V), ("R", mir)):
        bones.update({"eye_" + s: (m((0.18, -0.38, 0.76)), None, "nut", None), "arm_%s1" % s: (m((0.40, 0.0, 0.72)), None, "body", None), "arm_%s2" % s: (m((0.60, -0.02, 0.58)), None, "arm_%s1" % s, None),
                      "leg_" + s: (m((0.17, 0.0, 0.26)), None, "spin", None)})
    rig = start("Acorn", bones)
    A = rig.action

    def tucked(keys):
        """0 — стоит, 1 — свёрнут в шар под шляпкой"""
        ln = lambda a: [(f, a * v) for f, v in keys]
        sc = lambda hi: [(f, 1 + (hi - 1) * v) for f, v in keys]
        return merge({"body": {"up": ln(-0.07)}, "nut": {"sx": sc(1.04), "sy": sc(1.04), "sz": sc(0.68)}, "cap": {"up": ln(-0.31), "sz": sc(1.12)}, "leaf": {"all": sc(0.55)}, "mouth": {"all": sc(0.05)}},
                     both("arm_*1", "all", sc(0.12)), both("arm_*1", "side", ln(-0.16)), both("leg_*", "all", sc(0.10)), both("leg_*", "up", ln(0.12)))

    lf = lambda L, loop, k, a=1.6: {"leaf": {"pitch": shift(k, 3, -a, L, loop)}}
    L = 56
    A("idle", L, True, merge({"body": {"s": [(0, 1), (28, 0.955), (56, 1)], "roll": [(0, 0), (14, 2.5), (42, -2.5), (56, 0)]}, "cap": {"up": [(0, 0), (31, -0.02), (56, 0)], "roll": [(0, 0), (18, -2), (46, 2), (56, 0)]}},
        both("arm_*1", "roll", [(0, 0), (28, -7), (56, 0)]), both("arm_*2", "roll", [(0, 0), (32, 8), (56, 0)]), lf(L, True, [(0, 0), (28, 6), (56, 0)]), {"eye_L": {"sz": [(0, 1), (40, 1), (43, 0.1), (46, 1), (56, 1)]}, "eye_R": {"sz": [(0, 1), (40, 1), (43, 0.1), (46, 1), (56, 1)]}}))
    L = 24                                           # боксёрская раскачка, кулаки тяжёлые
    leg = lambda p: [((f + p) % L, *v) for f, *v in ((0, 0.18, 0), (12, -0.18, 0), (18, 0.0, 0.11))]
    ch = {}
    for s, p in (("L", 0), ("R", 12)):
        q = sorted(leg(p))
        ch["leg_" + s] = {"fwd": q0(q, 1, L), "up": q0(q, 2, L), "pitch": [(0, -10 if p else 14), (12, 14 if p else -10), (24, -10 if p else 14)]}
    A("walk", L, True, merge(ch, {"body": {"up": [(0, -0.03), (6, 0.05), (12, -0.03), (18, 0.05), (24, -0.03)], "roll": [(0, 0), (6, -8), (18, 8), (24, 0)], "yaw": [(0, -10), (12, 10), (24, -10)], "s": [(0, 0.95), (6, 1.03), (12, 0.95), (18, 1.03), (24, 0.95)]},
        "cap": {"roll": [(0, 0), (9, 6), (21, -6), (24, -4)][:3] + [(24, 0)], "up": [(0, 0), (8, 0.02), (14, -0.015), (20, 0.02), (24, 0)]}, "arm_L1": {"pitch": [(0, 28), (12, -38), (24, 28)]}, "arm_R1": {"pitch": [(0, -38), (12, 28), (24, -38)]},
        "arm_L2": {"pitch": [(0, -10), (15, -30), (24, -10)]}, "arm_R2": {"pitch": [(0, -30), (3, -30), (15, -10), (24, -30)]}}, lf(L, True, [(0, 0), (6, 8), (12, 0), (18, 8), (24, 0)])))
    L = 22                                           # присел, подпрыгнул, шляпка — хлоп
    A("tuck", L, False, merge(tucked([(0, 0), (6, -0.12), (14, 1.06), (22, 1)]), {"root": {"up": [(0, 0), (5, 0, "arc"), (11, 0.34), (17, -0.03, "arc"), (22, -0.03)]}, "eye_L": {"sz": [(0, 1), (5, 1.2), (11, 0.1), (22, 0.1)]}, "eye_R": {"sz": [(0, 1), (5, 1.2), (11, 0.1), (22, 0.1)]}}))
    L = 20                                           # один оборот за 0,67 с: около 4,6 м/с
    A("roll", L, True, merge(tucked([(0, 1), (20, 1)]), {"spin": {"pitch": [(0, 0, "lin"), (20, 360)]}, "root": {"up": [(0, -0.03), (5, 0.03), (10, -0.03), (15, 0.03), (20, -0.03)]}, "eye_L": {"sz": [(0, 0.1), (20, 0.1)]}, "eye_R": {"sz": [(0, 0.1), (20, 0.1)]}}))
    # врезался: сплющило, отскочил, вывалился, шляпка набекрень, голова кругом. Удар — кадр 0–3
    L = 84
    c = tucked([(0, 1), (12, 1), (20, -0.12), (28, 0), (84, 0)])
    c["cap"].update({"roll": [(0, 0), (12, 0), (22, 30), (30, 23), (62, 26), (72, -6), (84, 0)], "yaw": [(0, 0), (22, 35), (62, 30), (72, 0), (84, 0)], "side": [(0, 0), (12, 0), (22, -0.10), (62, -0.09), (72, 0), (84, 0)]})
    c2 = merge(c, {"root": {"up": [(0, -0.03), (4, 0.0, "arc"), (11, 0.42), (19, 0, "arc"), (84, 0)], "fwd": [(0, 0), (3, 0.06), (20, -0.75), (84, -0.75)]},
        "spin": {"pitch": [(0, 0), (4, 12), (19, -20), (27, 6), (36, -7), (52, 8), (84, 0)], "sy": [(0, 1), (3, 0.62), (8, 1.12), (14, 1), (84, 1)], "roll": [(0, 0), (22, 0), (32, 10), (46, -10), (60, 8), (84, 0)]}, "mouth": {"all": [(0, 0.05), (12, 0.05), (20, 1.25), (60, 1.15), (84, 1)]}},
        both("eye_*", "sz", [(0, 0.1), (14, 0.1), (20, 1.25), (30, 0.7), (62, 0.7), (84, 1)]), both("leg_*", "roll", [(0, 0), (20, 20), (60, 12), (84, 0)]), lf(L, False, [(0, 0), (20, -30), (36, 14), (60, -8), (84, 0)]))
    for s, g in (("L", 1), ("R", -1)):
        c2["arm_%s1" % s]["roll"] = [(0, 0), (20, g * 45), (40, g * 30), (62, g * 32), (84, 0)]
    A("crash", L, False, c2)
    # правый хук с разворота. Удар — кадр 16
    L = 34
    A("attack", L, False, merge({"root": {"fwd": [(0, 0), (11, -0.10), (16, 0.24), (34, 0)]}, "body": {"yaw": [(0, 0), (11, -38), (16, 42), (22, 36), (34, 0)], "pitch": [(0, 0), (11, -7), (16, 12), (34, 0)], "s": [(0, 1), (11, 0.92), (16, 1.06), (34, 1)]},
        "arm_R1": {"pitch": [(0, 0), (11, 26), (16, -82), (22, -76), (34, 0)], "roll": [(0, 0), (11, -28), (16, 4), (34, 0)]}, "arm_R2": {"pitch": [(0, 0), (11, -20), (16, -14), (34, 0)], "all": [(0, 1), (11, 1.05), (16, 1.35), (24, 1.1), (34, 1)]}, "arm_L1": {"pitch": [(0, 0), (11, -45), (16, 30), (34, 0)]},
        "cap": {"yaw": [(0, 0), (13, 12), (20, -16), (28, 5), (34, 0)]}, "mouth": {"all": [(0, 1), (11, 0.85), (16, 1.3), (34, 1)]}, "leg_R": {"fwd": [(0, 0), (11, -0.10), (16, 0.10), (34, 0)]}}, lf(L, False, [(0, 0), (11, -12), (17, 26), (26, -8), (34, 0)])))
    L = 16
    A("hit", L, False, merge({"root": {"fwd": [(0, 0), (4, -0.2), (16, 0)]}, "body": {"pitch": [(0, 0), (4, -22), (10, 7), (16, 0)], "s": [(0, 1), (3, 0.82), (8, 1.08), (16, 1)]}, "cap": {"up": [(0, 0), (4, 0.10), (9, -0.03), (16, 0)], "roll": [(0, 0), (4, 12), (10, -6), (16, 0)]}, "mouth": {"all": [(0, 1), (4, 1.25), (16, 1)]}},
        both("arm_*1", "roll", [(0, 0), (4, 35), (10, -5), (16, 0)]), both("eye_*", "sz", [(0, 1), (3, 0.25), (9, 0.4), (16, 1)]), lf(L, False, [(0, 0), (4, -24), (10, 14), (16, 0)])))
    # упал навзничь, шляпка подлетела и накрыла лицо
    L = 48
    A("death", L, False, merge({"root": {"up": [(0, 0), (4, 0, "arc"), (10, 0.22), (18, -0.08, "arc"), (23, 0.02), (28, -0.08), (48, -0.08)], "fwd": [(0, 0), (18, -0.40), (48, -0.42)]}, "spin": {"pitch": [(0, 0), (5, 10), (18, -88), (23, -80), (28, -88), (48, -88)]},
        "body": {"s": [(0, 1), (4, 0.84), (11, 1.06), (19, 0.92), (26, 1), (48, 1)]}, "cap": {"up": [(0, 0), (5, 0, "arc"), (15, 0.42), (27, 0.0, "arc"), (48, 0.0)], "pitch": [(0, 0), (15, 30), (27, 24), (48, 24)], "fwd": [(0, 0), (15, 0.05), (27, 0.12), (48, 0.12)]}},
        both("arm_*1", "roll", [(0, 0), (12, 60), (22, 25), (28, 32), (48, 30)]), both("leg_*", "pitch", [(0, 0), (14, -50), (24, 10), (34, -8), (48, 0)]), both("eye_*", "sz", [(0, 1), (6, 1.2), (20, 0.12), (48, 0.12)]), lf(L, False, [(0, 0), (12, 25), (28, -20), (38, 8), (48, 0)])))

    mats = materials()
    B = Part()
    n = 26
    prof = [(0.17, 0.035), (0.24, 0.16), (0.38, 0.30), (0.58, 0.41), (0.78, 0.45), (0.98, 0.42), (1.10, 0.30)]
    prof = fine(prof, 2)
    ring = lambda z, r: [V((math.sin(TAU * (i + 0.5) / n) * r, -math.cos(TAU * (i + 0.5) / n) * r, z)) for i in range(n)]
    li = lambda z: float(np.interp(z, [a for a, _ in prof], [b for _, b in prof]))
    vs = [p for z, r in prof for p in ring(z, r)]
    fs = [(a * n + i, a * n + (i + 1) % n, (a + 1) * n + (i + 1) % n, (a + 1) * n + i) for a in range(len(prof) - 1) for i in range(n)]
    B.add(vs, fs + [tuple(range(n)), tuple(range(len(vs) - n, len(vs)))], "nut", "nut")
    onb = lambda x, z, off=0.0: V((x, -math.sqrt(max(li(z) ** 2 - x * x, 0.0)) - off, z))
    # зубастый оскал: тёмная пасть по дуге и клыки
    W = 0.235
    top, bot = (lambda x: 0.600 + 0.075 * (x / W) ** 2), (lambda x: 0.675 - 0.205 * math.sqrt(max(1 - (x / W) ** 2, 0)))
    xs = [W * math.sin(math.radians(a)) for a in range(-88, 89, 11)]
    B.loft([[onb(x, top(x), 0.012), onb(x, bot(x), 0.012), onb(x, bot(x), -0.03), onb(x, top(x), -0.03)] for x in xs], "mouth", "mouth", lines=(0, 1), ol=False)
    for up, cnt, w0 in ((True, 6, 0.185), (False, 5, 0.150)):
        for i in range(cnt):
            x = w0 * (2 * (i + 0.5) / cnt - 1); h = w0 / cnt * 0.92
            e, q = (top, bot) if up else (bot, top)
            tip = e(x) + (q(x) - e(x)) * (0.66 if up else 0.52)
            B.add([onb(x - h, e(x - h), 0.010), onb(x + h, e(x + h), 0.010), onb(x, tip, 0.022), onb(x, e(x), 0.040)], [(0, 1, 2), (0, 1, 3), (1, 2, 3), (2, 0, 3)], "bone", "mouth", ol=False, sharp="all")
    for s, m, g in (("L", V, 1), ("R", mir, -1)):
        # прищур: узкий жёлтый глаз внутренним краем вниз, красный зрачок, тяжёлая бровь
        B.ball(m((0.180, -0.395, 0.765)), (0.128, 0.060, 0.072), "eye_yel", "eye_" + s, 20, 11, (0, -g * 20, g * 24), ol=False)
        B.ball(m((0.160, -0.452, 0.757)), (0.030, 0.016, 0.050), "eye_red", "eye_" + s, 14, 8, (0, 0, g * 20), ol=False)
        B.ball(m((0.160, -0.466, 0.757)), (0.011, 0.007, 0.036), "black", "eye_" + s, 8, 6, (0, 0, g * 20), ol=False)
        B.ball(m((0.175, -0.415, 0.830)), (0.165, 0.070, 0.036), "fist", "eye_" + s, 18, 9, (0, -g * 24, g * 24), ol=False)
        a1, a2 = "arm_%s1" % s, "arm_%s2" % s
        B.tube([m((0.36, 0.0, 0.76)), m((0.50, 0.0, 0.74)), m((0.60, -0.02, 0.62)), m((0.60, -0.04, 0.50))], [0.055, 0.06, 0.055, 0.06], "nut", [a1, a1, {a1: 0.5, a2: 0.5}, a2], 11)
        B.ball(m((0.60, -0.08, 0.40)), (0.165, 0.185, 0.165), "fist", a2, 18, 11, (0, 0, 22))
        B.ball(m((0.49, -0.20, 0.43)), (0.055, 0.085, 0.060), "fist", a2, 12, 7, (20, 0, g * 25))
        fc = V((0.60, -0.08, 0.40))                  # сучки-шипы на костяшках
        for q, (d, Ln) in enumerate((((-0.30, -0.95, 0.10), 0.13), ((0.25, -0.90, 0.35), 0.15), ((0.80, -0.50, 0.15), 0.14), ((0.35, -0.35, 0.85), 0.12), ((0.45, -0.70, -0.50), 0.12))):
            d = V(d).normalized(); a = fc + V((d.x * 0.145, d.y * 0.165, d.z * 0.145)); kink = V((0.02, 0, 0.02 if q % 2 else -0.02))
            B.tube([m(a), m(a + d * Ln * 0.55 + kink), m(a + d * Ln * 1.05)], [0.040, 0.027, 0.005], "thorn", a2, 8)
        B.tube([m((0.16, 0.0, 0.32)), m((0.18, 0.0, 0.10))], [0.075, 0.07], "fist", "leg_" + s, 11)
        B.loft([[m((0.19 + x * w, y, z)) for x, z in ((-1, 0), (1, 0), (0.75, h), (-0.75, h))] for y, w, h in ((0.09, 0.075, 0.10), (-0.06, 0.095, 0.115), (-0.19, 0.07, 0.055))], "fist", "leg_" + s, lines=(0, 1, 2, 3))
    # шляпка: тёмный купол, сверху ромбы-чешуйки
    cap = [(0.90, 0.40), (0.86, 0.51), (0.93, 0.545), (1.06, 0.50), (1.18, 0.37), (1.255, 0.20), (1.285, 0.07)]
    tilt = Matrix.Rotation(math.radians(6), 3, "X")
    ct = lambda p: V((0, 0.02, 0.88)) + tilt @ (V(p) - V((0, 0, 0.88)))
    k = 14
    B.loft([[ct((math.sin(TAU * i / 28) * r, -math.cos(TAU * i / 28) * r, z)) for i in range(28)] for z, r in cap], "green_d", "cap", lines=())

    def dome(a, t):                                  # t 0..1 от края к макушке
        x = t * (len(cap) - 2) + 1
        i = min(int(x), len(cap) - 2)
        z, r = (cap[i][q] + (cap[i + 1][q] - cap[i][q]) * (x - i) for q in (0, 1))
        return V((math.sin(a) * r, -math.cos(a) * r, z))
    rows = [0.0, 0.22, 0.42, 0.60, 0.76, 0.90]
    for j in range(1, 5):
        for i in range(k):
            a, h = TAU * (i + 0.5 * (j % 2)) / k, TAU / k / 2
            q = [dome(a, rows[j - 1]), dome(a + h, rows[j]), dome(a, rows[j + 1]), dome(a - h, rows[j])]
            c0 = sum(q, V()) / 4
            nn = (q[2] - q[0]).cross(q[3] - q[1]); nn = nn.normalized() if nn.dot(c0 - V((0, 0, 0.8))) > 0 else -nn.normalized()
            top = [ct(c0 + (p - c0) * 0.80 + nn * 0.042) for p in q]
            B.add([ct(c0 + (p - c0) * 0.88 - nn * 0.02) for p in q] + top + [ct(c0 + nn * 0.062)], [(4, 5, 8), (5, 6, 8), (6, 7, 8), (7, 4, 8), (3, 2, 1, 0), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], "green", "cap", sharp=[(4, 5), (5, 6), (6, 7), (7, 4)])
    B.tube([(0.02, 0.02, 1.24), (0.05, 0.02, 1.36), (0.08, 0.02, 1.44)], [0.04, 0.032, 0.025], "wood", "leaf", 9)
    d, x, fr = V((0.75, -0.1, 0.62)).normalized(), V((-0.62, 0, 0.75)), V((0, -1, 0))
    B.leaf([(0, -0.01, 0.01), (0.09, -0.075, 0.075), (0.18, -0.08, 0.07), (0.28, 0.0, 0.01)], lambda t, q, z: V((0.06, 0.02, 1.39)) + d * t + x * q + fr * z, 0.018, "leaf", "leaf")
    B.build("Body", rig.arm, mats, 1.45)
    finish("Acorn", rig, "idle")


def q0(q, i, L):
    """Ключи цикла по несортированным фазам: добавляет одинаковые края"""
    ks = [(k[0], k[i]) for k in q]
    return ks + [(L, ks[0][1])] if ks[0][0] == 0 else shift([(0, ks[-1][1])] + ks + [(L, ks[-1][1])], 0, 1, L, True)


if __name__ == "__main__":
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["zhu", "blower", "acorn"]
    for w in want:
        globals()[w]()
