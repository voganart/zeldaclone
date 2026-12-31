# Скелет, веса и анимации морской свинки. Вызывается из gen_guinea_pig.py, один на все виды шерсти.
# Меры те же: длина тела 1, q — к носу, z — вверх, +x — левый бок свинки.
# Все кости, кроме leg_*, стоят вертикально: оси кости = оси мира. Лапы paw_* привязаны к root и стоят на земле сами,
# leg_* тянутся от тела к лапе. Каналы: side/up/fwd — сдвиг; pitch (+ нос вниз), yaw (+ влево), roll (+ левый бок вверх) — градусы;
# s — высота (глаз: 0.1 = зажмурен). Ключи только на пиках, между ними безье.
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector as V

FPS = 30
# имя: (x, q, z), родитель
BONES = [
    ("root", (0, .45, 0), None), ("hips", (0, .27, .22), "root"), ("spine", (0, .40, .25), "hips"), ("chest", (0, .54, .26), "spine"),
    ("neck", (0, .65, .30), "chest"), ("head", (0, .72, .34), "neck"), ("nose", (0, .95, .345), "head"),
]
for s, k in (("L", 1), ("R", -1)):
    BONES += [("ear." + s, (.115 * k, .745, .525), "head"), ("eye." + s, (.135 * k, .86, .455), "head"),
              ("paw_f." + s, (.115 * k, .725, .035), "root"), ("paw_b." + s, (.150 * k, .225, .035), "root")]
LEGS = [("leg_f", (.105, .70, .17), "chest", "paw_f"), ("leg_b", (.150, .26, .19), "hips", "paw_b")]
REST = {n: V((x, -q, z)) for n, (x, q, z), _ in BONES}


def ss(a, b, x):
    k = np.clip((x - a) / (b - a), 0, 1)
    return k * k * (3 - 2 * k)


def weights(s, tags, faces):
    """s — Skin точек, tags — готовая кость для глаз, носа и рта (или None)"""
    n = len(tags)
    names = [b[0] for b in BONES] + ["leg_f.L", "leg_f.R", "leg_b.L", "leg_b.R"]
    w = {b: np.zeros(n) for b in names}
    a, b, c = ss(.28, .46, s.q), ss(.42, .60, s.q), ss(.56, .72, s.q)
    w["hips"], w["spine"], w["chest"] = 1 - a, a - b, b
    neck = c * ss(.16, .34, s.h) * .75
    for k in ("hips", "spine", "chest"):
        w[k] *= 1 - neck
    w["neck"] = neck
    head = ss(-.045, .035, s.head())
    left = (s.x > 0).astype(float)
    body = 1 - head
    for k in ("hips", "spine", "chest", "neck"):
        w[k] *= body
    ear = ss(-.012, .030, s.ear) * head
    w["head"] = head - ear
    w["ear.L"], w["ear.R"] = ear * left, ear * (1 - left)
    side = 1 - ss(.17, .21, s.W) if s.sh.get("feet") else 1
    f = ss(.58, .68, s.q) * (1 - ss(.80, .88, s.q)) * ss(.035, .075, s.W) * (1 - ss(.07, .20, s.z)) * side
    h = (1 - ss(.32, .44, s.q)) * ss(.05, .11, s.W) * (1 - ss(.07, .30, s.z)) * ss(.02, .12, s.q) * side
    f, h = f * (1 - head), h * (1 - head)
    paw = ss(-.022, .012, s.foot())
    fp, hp = paw * (s.q > .45), paw * (s.q <= .45)
    for k in names:
        w[k] = w[k] * (1 - np.maximum(f, h)) * (1 - paw)
    for t, m, p in (("f", f, fp), ("b", h, hp)):
        for d, on in (("L", left), ("R", 1 - left)):
            w["leg_%s.%s" % (t, d)] = m * (1 - paw) * on
            w["paw_%s.%s" % (t, d)] = p * on
    m = np.stack([w[k] for k in names], 1)
    e = np.unique(np.sort(np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]]), 1), axis=0)
    fixed = np.array([t is not None for t in tags])
    deg = np.maximum(np.bincount(e.ravel(), minlength=n), 1)[:, None]
    for _ in range(3):
        add = np.zeros_like(m)
        np.add.at(add, e[:, 0], m[e[:, 1]])
        np.add.at(add, e[:, 1], m[e[:, 0]])
        m = m * .5 + add / deg * .5
    m[fixed] = 0
    for i, t in enumerate(tags):
        if t:
            m[i, names.index(t)] = 1
    keep = np.argsort(m, 1)[:, :-4]                               # не больше четырёх костей
    np.put_along_axis(m, keep, 0, 1)
    m[m < .02] = 0
    return names, m / m.sum(1, keepdims=True)


def bind(ob, arm, names, m):
    for i, k in enumerate(names):
        if m[:, i].any():
            g = ob.vertex_groups.new(name=k)
            for v in np.flatnonzero(m[:, i]):
                g.add([int(v)], float(m[v, i]), "REPLACE")
    ob.parent = arm
    ob.modifiers.new("Armature", "ARMATURE").object = arm


def armature(place):
    ad = bpy.data.armatures.new("GuineaPigRig")
    arm = bpy.data.objects.new("GuineaPigRig", ad)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, _, parent in BONES:
        eb = ad.edit_bones.new(name)
        eb.head = place @ REST[name]
        eb.tail = eb.head + V((0, 0, .07))
        eb.roll = 0
        if parent:
            eb.parent = ad.edit_bones[parent]
    for leg, (x, q, z), parent, paw in LEGS:
        for d, k in (("L", 1), ("R", -1)):
            eb = ad.edit_bones.new("%s.%s" % (leg, d))
            eb.head, eb.tail = place @ V((x * k, -q, z)), place @ REST["%s.%s" % (paw, d)]
            eb.parent = ad.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"
    for leg, _, _, paw in LEGS:
        for d in "LR":
            pb = arm.pose.bones["%s.%s" % (leg, d)]
            c = pb.constraints.new("STRETCH_TO")
            c.target, c.subtarget = arm, "%s.%s" % (paw, d)
            c.rest_length = pb.bone.length
            c.volume, c.keep_axis = "NO_VOLUME", "SWING_Y"
    arm.animation_data_create()
    return arm


CH = {"side": ("location", 0), "up": ("location", 1), "fwd": ("location", 2), "pitch": ("rotation_euler", 0), "yaw": ("rotation_euler", 1), "roll": ("rotation_euler", 2), "s": ("scale", 1)}
LOOPS = {"idle", "walk", "run", "sniff", "dig"}


class Clip:
    def __init__(c, arm, name, length, size):
        c.arm, c.name, c.n, c.size, c.loop = arm, name, length, size, name in LOOPS
        for pb in arm.pose.bones:                               # поза прошлого клипа не должна протечь в этот
            pb.matrix_basis = Matrix()
        c.act = bpy.data.actions.new(name)
        c.slot = c.act.slots.new("OBJECT", arm.name)
        c.bag = c.act.layers.new("Layer").strips.new(type="KEYFRAME").channelbag(c.slot, ensure=True)
        arm.animation_data.action = c.act
        arm.animation_data.action_slot = c.slot
        c.act.use_fake_user = c.act.use_frame_range = True
        c.act.frame_start, c.act.frame_end, c.act.use_cyclic = 0, length, c.loop

    def key(c, bone, **chans):
        """Канал: [(кадр, значение), ...]. Крайние ключи добавятся сами"""
        for ch, keys in chans.items():
            keys = sorted(keys)
            rest = 1 if ch == "s" else 0
            if keys[0][0] > 0:
                keys.insert(0, (0, keys[-1][1] if c.loop and keys[-1][0] == c.n else rest))
            if keys[-1][0] < c.n:
                keys.append((c.n, keys[0][1] if c.loop else rest))
            path, index = CH[ch]
            f = c.bag.fcurves.new('pose.bones["%s"].%s' % (bone, path), index=index)
            f.group = c.bag.groups.get(bone) or c.bag.groups.new(bone)
            f.keyframe_points.add(len(keys))
            for kp, (t, v) in zip(f.keyframe_points, keys):
                kp.co = (t, v * c.size if path == "location" else math.radians(v) if path == "rotation_euler" else v)
                kp.interpolation = "BEZIER"
                kp.handle_left_type = kp.handle_right_type = "AUTO_CLAMPED"
            if c.loop:
                f.modifiers.new("CYCLES")
            f.update()

    def wave(c, bone, ch, amp, times, base=0.0, phase=0.0):
        """Повторы туда-сюда целое число раз за клип: ключ на каждом пике"""
        step = c.n / times
        keys = [((i / 2 + phase) * step, base + (amp if i % 2 == 0 else -amp)) for i in range(-2, times * 2 + 3)]
        keys = [(round(t, 2), v) for t, v in keys if 0 <= t <= c.n]
        if phase % .5:                                          # края цикла — между пиками, на общей волне
            v = base + amp * math.cos(2 * math.pi * -phase)
            keys = [(0, v)] + [k for k in keys if 0 < k[0] < c.n] + [(c.n, v)]
        c.key(bone, **{ch: keys})

    def touch(c, paw, keys, bone="head"):
        """Лапа у тела: (кадр, точка запястья (x, q, z), куда пальцы, куда ладонь) в позе покоя кости bone
        или (кадр, None) — на земле. Тело к этому времени уже анимировано"""
        out = {k: [] for k in ("side", "up", "fwd", "pitch", "yaw", "roll")}
        turn = Matrix.Identity(3).to_euler()
        for t, p, *hand in keys:
            d = V((0, 0, 0))
            e = Matrix.Identity(3).to_euler()
            if p is not None:
                bpy.context.scene.frame_set(int(t))
                bpy.context.view_layer.update()
                pb = c.arm.pose.bones[bone]
                go = pb.matrix @ c.arm.data.bones[bone].matrix_local.inverted()
                d = (go @ (c.place @ V((p[0], -p[1], p[2]))) - c.arm.data.bones[paw].head_local) / c.size
                if hand:                                        # оси лапы: x — вбок, y — вверх от ладони, z — к пальцам
                    toe, palm = [(go.to_3x3() @ V((h[0], -h[1], h[2]))).normalized() for h in hand]
                    toe, palm = V((toe.x, toe.z, -toe.y)), V((palm.x, palm.z, -palm.y))
                    y = (-palm - toe * -palm.dot(toe)).normalized()
                    e = Matrix((y.cross(toe), y, toe)).transposed().to_euler("XYZ", turn)
            turn = e
            for ch, val in (("side", d.x), ("up", d.z), ("fwd", -d.y), ("pitch", math.degrees(e.x)), ("yaw", math.degrees(e.y)), ("roll", math.degrees(e.z))):
                out[ch].append((t, val))
        c.key(paw, **out)


def blink(c, *at):
    for e in ("eye.L", "eye.R"):
        c.key(e, s=[k for t in at for k in ((t - 3, 1), (t, .12), (t + 3, 1))])


def clips(arm, size, place):
    Clip.place = place
    new = lambda name, n: Clip(arm, name, n, size)

    c = new("idle", 90)                                         # дышит, водит носом, дёргает ухом
    c.wave("spine", "s", .018, 2, 1.0)
    c.wave("chest", "up", .004, 2)
    c.key("head", pitch=[(0, 0), (30, 3), (58, -2), (90, 0)], yaw=[(0, 0), (40, 5), (70, -4), (90, 0)])
    c.key("nose", pitch=[(8, 0), (11, -14), (14, 8), (17, -14), (20, 0), (52, 0), (55, -14), (58, 8), (61, -14), (64, 0)])
    c.key("ear.L", roll=[(66, 0), (69, 22), (73, -6), (78, 0)])
    blink(c, 34, 80)

    c = new("look", 100)                                        # замерла, оглянулась влево и вправо
    c.key("neck", yaw=[(6, 0), (16, 24), (40, 24), (54, -26), (80, -26), (94, 0)], pitch=[(6, 0), (14, -10), (84, -10), (96, 0)])
    c.key("head", yaw=[(4, 0), (14, 30), (26, 26), (40, 30), (52, -32), (66, -27), (80, -32), (92, 0)], roll=[(14, 0), (22, 9), (40, 0), (54, 0), (64, -9), (80, 0)])
    c.key("chest", yaw=[(8, 0), (20, 9), (40, 9), (58, -10), (80, -10), (96, 0)], up=[(6, 0), (14, .012), (84, .012), (96, 0)])
    for e, k in (("ear.L", 1), ("ear.R", -1)):
        c.key(e, roll=[(4, 0), (10, 20 * k), (84, 14 * k), (96, 0)])
    c.key("nose", pitch=[(22, 0), (25, -14), (28, 6), (31, -14), (34, 0), (62, 0), (65, -14), (68, 6), (71, -14), (74, 0)])
    blink(c, 46, 86)

    def step(paw, n, at, reach, lift, air):
        """Лапа: назад по земле ровно, вперёд по воздуху. at — кадр касания впереди, air — доля в воздухе"""
        back = at + n * (1 - air)
        top = at + n * (1 - air / 2)
        pts = []
        for turn in (-2, -1, 0, 1, 2):
            pts += [(at + turn * n, reach, 0, 0), (back + turn * n, -reach, 0, 22), (top + turn * n, 0, lift, 34)]
        f = lambda i: [(t, p[i]) for p in pts for t in [round(p[0], 2)]]
        val = lambda i, t: next(a[1] + (b[1] - a[1]) * (t - a[0]) / (b[0] - a[0]) for a, b in zip(sorted(f(i)), sorted(f(i))[1:]) if a[0] <= t <= b[0])
        for ch, i in (("fwd", 1), ("up", 2), ("pitch", 3)):
            edge = val(i, 0)
            c.key(paw, **{ch: [(0, edge)] + [k for k in f(i) if .6 < k[0] < n - .6] + [(n, edge)]})

    c = new("walk", 20)                                         # семенит: мелко, часто, крупом виляет
    for paw, at in (("paw_f.L", 0), ("paw_b.R", 1), ("paw_f.R", 10), ("paw_b.L", 11)):
        step(paw, 20, at, .055, .035, .42)
    c.wave("hips", "up", .007, 2)
    c.wave("hips", "yaw", 5, 1, 0, .25)
    c.wave("hips", "roll", 3, 1)
    c.wave("chest", "yaw", 6, 1, 0, .75)
    c.wave("head", "pitch", 3, 2, 2, .25)
    c.wave("ear.L", "roll", 6, 2)
    c.wave("ear.R", "roll", -6, 2)

    c = new("run", 10)                                          # бежит: быстро перебирает лапками крест-накрест, спина ровная
    for paw, at in (("paw_f.L", 0), ("paw_b.R", .7), ("paw_f.R", 5), ("paw_b.L", 5.7)):
        step(paw, 10, at, .085, .045, .52)
    c.key("hips", pitch=[(0, 2), (10, 2)])
    c.wave("hips", "up", .008, 2, .008, .25)
    c.wave("hips", "yaw", 5, 1, 0, .25)
    c.wave("hips", "roll", 3, 1)
    c.wave("chest", "yaw", 5, 1, 0, .75)
    c.wave("head", "pitch", 2, 2, -3, .25)
    c.key("ear.L", roll=[(0, 14), (2.5, 20), (5, 14), (7.5, 20), (10, 14)], pitch=[(0, -10), (10, -10)])
    c.key("ear.R", roll=[(0, -14), (2.5, -20), (5, -14), (7.5, -20), (10, -14)], pitch=[(0, -10), (10, -10)])

    c = new("sniff", 80)                                        # нос у земли, ведёт его дугой, круп приподнят
    c.key("hips", pitch=[(0, 7), (80, 7)], up=[(0, .012), (40, .020), (80, .012)])
    c.key("chest", pitch=[(0, 13), (80, 13)], yaw=[(0, -8), (40, 8), (80, -8)])
    c.key("neck", pitch=[(0, 17), (20, 21), (40, 17), (60, 21), (80, 17)], yaw=[(0, -20), (40, 20), (80, -20)])
    c.key("head", pitch=[(0, 6), (20, 11), (40, 6), (60, 11), (80, 6)], yaw=[(0, -17), (10, -11), (18, -13), (40, 17), (50, 11), (58, 13), (80, -17)])
    c.wave("nose", "pitch", 13, 16)
    c.wave("ear.L", "roll", 5, 4, 6)
    c.wave("ear.R", "roll", -5, 4, -6)
    blink(c, 30)

    c = new("dig", 16)                                          # роет под себя по очереди, быстро
    c.key("hips", pitch=[(0, 4), (16, 4)], up=[(0, .045), (4, .058), (8, .045), (12, .058), (16, .045)])
    c.key("chest", roll=[(0, 6), (8, -6), (16, 6)], pitch=[(0, 3), (16, 3)])
    c.key("neck", pitch=[(0, 8), (16, 8)])
    c.key("head", pitch=[(0, 8), (4, 14), (8, 8), (12, 14), (16, 8)], roll=[(0, -7), (8, 7), (16, -7)])
    for paw, at in (("paw_f.L", 0), ("paw_f.R", 8)):
        w = lambda *k: sorted(((t + at) % 16, v) for t, v in k)
        close = lambda k: k + [(16, k[0][1])]
        c.key(paw, fwd=close(w((0, .20), (4, .10), (8, -.13), (12, .05))), up=close(w((0, .11), (4, -.015), (8, .02), (12, .12))), pitch=close(w((0, -35), (4, 25), (8, 75), (12, 0))))
    for paw, k in (("paw_b.L", 1), ("paw_b.R", -1)):
        c.key(paw, side=[(0, .025 * k), (16, .025 * k)], fwd=[(0, -.03), (16, -.03)])
    for e, k in (("ear.L", 1), ("ear.R", -1)):
        c.wave(e, "roll", 9 * k, 2, 4 * k)
        c.key(e.replace("ear", "eye"), s=[(0, .55), (16, .55)])

    c = new("wash_paw", 100)                                    # согнутая левая лапка трёт левый глаз, голова клонится к ней
    c.key("hips", pitch=[(12, -6), (86, -6)], roll=[(12, 3), (86, 3)])
    c.key("chest", pitch=[(12, 4), (86, 4)], roll=[(12, 4), (86, 4)])
    rubs = [22, 34, 46, 58, 70]                                 # лапка вверху; через 6 кадров — внизу
    c.key("neck", pitch=[(16, 20), (82, 20)], yaw=[(16, 10), (82, 10)], roll=[(16, -10), (82, -10)])
    c.key("head", pitch=[k for t in rubs for k in ((t, 20), (t + 6, 14))], roll=[(18, -20), (80, -20)], yaw=[k for t in rubs for k in ((t, 6), (t + 6, 11))])
    toe, palm = (-.15, .35, 1), (-1, .1, 0)
    c.touch("paw_f.L", [(6, None), (14, (.225, .86, .26), toe, palm)] + [k for t in rubs for k in ((t, (.200, .845, .375), toe, palm), (t + 6, (.195, .885, .325), toe, palm))] + [(84, (.225, .86, .26), toe, palm), (94, None)])
    c.key("paw_f.R", side=[(12, .03), (88, .03)])
    c.key("eye.L", s=[(15, 1), (20, .12), (80, .12), (86, 1)])
    c.key("eye.R", s=[(17, 1), (24, .5), (78, .5), (86, 1)])
    c.key("ear.L", roll=[k for t in rubs for k in ((t, -12), (t + 6, 4))])

    c = new("wash", 120)                                        # села на попу комочком и быстро трёт носик двумя лапками
    c.key("hips", pitch=[(4, 3), (18, -26), (102, -26), (116, 0)], up=[(18, -.02), (102, -.02)], fwd=[(18, .05), (102, .05)])
    c.key("spine", pitch=[(18, 14), (102, 14)])
    c.key("chest", pitch=[(18, 16), (102, 16)])
    rubs = [24, 32, 40, 48, 64, 72, 80, 88]                     # две серии по четыре, между ними пауза
    c.key("neck", pitch=[(18, 20), (102, 20)])
    c.key("head", pitch=[k for t in rubs for k in ((t, 20), (t + 4, 13))] + [(100, 16)], roll=[(24, 0), (32, 5), (44, -5), (56, 0), (72, 5), (84, -5), (94, 0)])
    for d, k in (("L", 1), ("R", -1)):
        toe, palm = (-.25 * k, .35, 1), (-1 * k, -.35, .1)
        hi, lo = (.085 * k, .985, .250), (.080 * k, .965, .195)
        c.touch("paw_f." + d, [(3, None), (14, lo, toe, palm)] + [k2 for t in rubs for k2 in ((t, hi, toe, palm), (t + 4, lo, toe, palm))] + [(102, lo, toe, palm), (117, None)])
        c.key("ear." + d, roll=[k2 for t in rubs for k2 in ((t, -7 * k), (t + 4, 5 * k))])
        c.key("eye." + d, s=[(20, 1), (26, .35), (52, .35), (56, 1), (60, 1), (65, .35), (90, .35), (96, 1)])
        c.key("paw_b." + d, side=[(18, .03 * k), (102, .03 * k)], fwd=[(18, .05), (102, .05)])

    c = new("groom", 130)                                       # сложилась вбок и моет бок мордой: вверх-вниз по шерсти
    a, b = 18, 108
    c.key("hips", yaw=[(a, 6), (b, 6)], roll=[(a, -9), (b, -9)], side=[(a, -.02), (b, -.02)])
    c.key("spine", yaw=[(a, 34), (b, 34)], roll=[(a, -5), (b, -5)])
    c.key("chest", yaw=[(a, 40), (b, 40)])
    rub = [24, 34, 44, 54, 64, 74, 84, 94]
    c.key("neck", yaw=[(a, 36)] + [(t, 40 if i % 2 else 32) for i, t in enumerate(rub)] + [(b, 34)], pitch=[(a, 10)] + [(t, 20 if i % 2 else 2) for i, t in enumerate(rub)] + [(b, 8)])
    c.key("head", yaw=[(a, 34)] + [(t, 42 if i % 2 else 28) for i, t in enumerate(rub)] + [(b, 30)], pitch=[(a, 8)] + [(t, 26 if i % 2 else -8) for i, t in enumerate(rub)] + [(b, 6)], roll=[(a, -10), (b, -10)])
    flat = ((.82, .57, 0), (0, 0, -1))                          # лапы стоят, развёрнуты за телом
    c.touch("paw_f.L", [(2, None), (12, (.16, .60, .035), *flat), (b, (.16, .60, .035), *flat), (122, None)], "root")
    c.touch("paw_f.R", [(6, None), (16, (.02, .70, .035), *flat), (b + 4, (.02, .70, .035), *flat), (126, None)], "root")
    for d in "LR":
        c.key("eye." + d, s=[(a, 1), (a + 5, .3), (b - 6, .3), (b, 1)])
    c.wave("nose", "pitch", 10, 14)

    act = bpy.data.actions["idle"]
    arm.animation_data.action = act
    arm.animation_data.action_slot = act.slots[0]
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix()
    bpy.context.scene.frame_set(0)


def export(path):
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", export_yup=True, export_texcoords=True, export_normals=True,
        export_materials="EXPORT", export_image_format="NONE", export_skins=True, export_def_bones=False, export_rest_position_armature=True,
        export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True, export_frame_range=False,
        export_anim_slide_to_zero=False, export_reset_pose_bones=True, export_anim_single_armature=True, export_optimize_animation_size=False)
