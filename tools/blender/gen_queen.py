"""Королева Гнезда Ветров: модель, риг, анимации (концепт docs/design/sketches/enemies/queen_approved.png).
  blender.exe -b --factory-startup -P tools/blender/gen_queen.py
-> assets/models/characters/windhive_monsters/Queen.glb + tools/blender/Queen.blend (править анимации там).
ВНИМАНИЕ: повторный запуск перезаписывает Queen.blend. Перёд модели: -Y в Blender, +Z в Godot. Левая сторона +X.
Отсюда же берёт общие функции gen_windhive_monsters.py."""
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Quaternion, Vector
from mathutils.geometry import delaunay_2d_cdt

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gogo_common import ROOT, ellipsoid, finish_action, new_action, reset_scene, smooth, write_curve  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
RES = "res://assets/models/characters/windhive_monsters/"
OUT = os.path.join(ROOT, "assets", "models", "characters", "windhive_monsters")
SCN = "res://entities/enemies/windhive/"
V = Vector
TAU = math.tau

# ------------------------------------------------------------------ палитра
COLORS = {
    "yellow": "ffc928", "yellow_l": "ffd548", "yellow_d": "fcbc26", "navy": "42558a", "navy_l": "50669e", "navy_d": "2a3860",
    "teal": "2cc4a6", "teal_l": "5fdcc0", "teal_d": "1b938c", "wood": "a4683c", "wood_d": "70442a", "wood_l": "c08450",
    "bone": "f6f0e2", "gold": "e8a62c", "gold_d": "b87a1c", "black": "1a1720", "f_teal": "35a596", "f_mint": "8fd6b8",
    "f_blue": "2e78b8", "f_sand": "e3c07a", "f_cream": "f8e6c4", "wing": "9fdcea", "wing_l": "c9f1f4", "vein": "ffffff",
    "hook": "2b2532", "face": "ffe2a8", "blush": "ff9c8c", "violet": "46297a", "violet_l": "6240a0", "crystal": "2ff0dc",
    "crystal_l": "b4fff5", "coral": "ff9376", "coral_l": "ffc0a6", "coral_d": "f0705a", "beak": "ffbe2e", "beak_d": "ef961e",
    "rope": "e6bd6a", "rope_d": "b98d45", "orange": "f78f26", "white": "ffffff", "grey": "d3dbe6", "mouth": "7a2030",
    "green": "4f9440", "green_d": "2f6034", "leaf": "7cc142", "fist": "c4702c", "nut": "ff9a30", "nut_d": "e47f1e",
    "eye_red": "e0241c", "eye_yel": "ffe45a", "thorn": "5a3520",
}
NAMES = list(COLORS)


def rgb(h):
    h = COLORS.get(h, h)
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def save_png(name, arr):
    """arr: [строка сверху][столбец][3], 0..1 sRGB"""
    h, w = arr.shape[:2]
    im = bpy.data.images.new(name, w, h)
    px = np.ones((h, w, 4), np.float32)
    px[..., :3] = np.clip(arr[::-1], 0, 1)
    im.pixels.foreach_set(px.ravel())
    p = os.path.join(OUT, name + ".png")
    im.filepath_raw, im.file_format = p, "PNG"
    im.save()
    bpy.data.images.remove(im)
    return p


def write_palette():
    a = np.ones((256, 256, 3), np.float32)
    for i, n in enumerate(NAMES):
        r, c = divmod(i, 8)
        a[r * 32:r * 32 + 32, c * 32:c * 32 + 32] = rgb(n)
    return save_png("windhive_monsters_palette", a)


def cell_uv(n):
    r, c = divmod(NAMES.index(n), 8)
    return ((c + 0.5) / 8, 1 - (r + 0.5) / 8)


# ------------------------------------------------------------------ кисть для росписи масок
def noise1(n, step, rnd):
    k = np.array([rnd.random() for _ in range(int(n / step) + 3)])
    x = np.arange(n) / step
    i = x.astype(int)
    f = x - i
    f = f * f * (3 - 2 * f)
    return k[i] * (1 - f) + k[i + 1] * f


def brush(img, pts, width, color, seed=0, dry=0.45, taper=0.35):
    """Мазок сухой кистью. pts в 0..1 (x вправо, y вниз), width там же."""
    n = img.shape[0]
    rnd = random.Random(seed)
    P = np.array(pts, float) * n
    w = width * n / 2
    lo, hi = np.maximum(P.min(0) - w - 4, 0).astype(int), np.minimum(P.max(0) + w + 4, n - 1).astype(int)
    if (hi <= lo).any():
        return
    X, Y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
    best, along, side = np.full(X.shape, 1e9), np.zeros(X.shape), np.zeros(X.shape)
    seg = np.linalg.norm(np.diff(P, axis=0), axis=1)
    total, run = seg.sum(), 0.0
    for a, b, L in zip(P, P[1:], seg):
        d = (b - a) / max(L, 1e-6)
        t = np.clip((X - a[0]) * d[0] + (Y - a[1]) * d[1], 0, L)
        dx, dy = X - a[0] - d[0] * t, Y - a[1] - d[1] * t
        dist = np.hypot(dx, dy)
        m = dist < best
        best[m], along[m], side[m] = dist[m], (run + t)[m], (dx * -d[1] + dy * d[0])[m]
        run += L
    q = along / max(total, 1)
    edge = noise1(int(total) + 4, 9, rnd)[along.astype(int)] * 0.22
    half = w * (1 - taper * np.clip((q - 0.55) / 0.45, 0, 1) ** 2 - edge)
    a = np.clip((half - best) / 1.5, 0, 1)
    bristle = noise1(int(2 * w) + 8, 2.6, rnd)[np.clip(side + w, 0, 2 * w + 4).astype(int)]
    a = a * np.where(bristle < dry * np.clip(q * 1.5 - 0.25, 0, 1), 0.12, 1)
    tone = 0.93 + 0.14 * bristle
    c = np.array(rgb(color))
    sub = img[lo[1]:hi[1], lo[0]:hi[0]]
    sub[:] = sub * (1 - a[..., None]) + np.clip(c * tone[..., None], 0, 1) * a[..., None]


def arc(cx, cy, rx, ry, a0, a1, n=14):
    """Градусы: 0 вправо, 90 вверх"""
    return [(cx + rx * math.cos(math.radians(a0 + (a1 - a0) * i / n)), cy - ry * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def wood_base(n, planks, seed, base="f4eddd"):
    """Белёные доски: вертикальные волокна и тёмные щели"""
    rnd = random.Random(seed)
    img = np.ones((n, n, 3)) * np.array(rgb(base))
    Y = np.arange(n)[:, None]
    X = np.arange(n)[None, :]
    wob = (noise1(n, 130, rnd)[:, None] - 0.5) * 26
    g = noise1(n + 64, 5, rnd)[np.clip(X + wob + 20, 0, n + 60).astype(int)]
    img *= (1 - 0.13 * np.clip(g * 1.7 - 0.95, 0, 1))[..., None]
    for x in planks:
        d = np.abs(X - x * n - (noise1(n, 60, rnd)[:, None] - 0.5) * 5)
        img *= (1 - 0.62 * np.clip(1 - d / 3.2, 0, 1))[..., None]
    return img


# ------------------------------------------------------------------ сборка мешей
def rigid(b):
    return lambda v, i: {b: 1.0}


class Part:
    """Меш на костях: гладкая поверхность с явно помеченными жёсткими рёбрами + вторая, целиком гладкая, под белую обводку."""

    def __init__(self):
        self.v, self.w, self.f, self.hard = [], [], [], set()   # f: (индексы, цвет, материал, обводка); hard: жёсткие рёбра

    def add(self, verts, faces, color, w, mat=0, ol=True, sharp=(), keep=False):
        """sharp: "all" — все рёбра жёсткие, иначе список пар вершин; остальное гладко; keep — обход граней уже верный (открытые ленты)"""
        n0 = len(self.v)
        if sharp == "all":
            sharp = [(a, b) for f in faces for a, b in zip(f, tuple(f[1:]) + (f[0],))]
        self.hard |= {frozenset((n0 + a, n0 + b)) for a, b in sharp}
        base = len(self.v)
        w = rigid(w) if isinstance(w, str) else w
        bm = bmesh.new()                             # нормали наружу у каждого куска отдельно
        bv = [bm.verts.new(p) for p in verts]
        lay = bm.faces.layers.int.new("k")
        for k, f in enumerate(faces):
            try:
                bf = bm.faces.new([bv[i] for i in f])
            except ValueError:
                continue
            bf[lay] = k
        bm.verts.index_update()
        if not keep:
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        for bf in bm.faces:
            self.f.append(([base + x.index for x in bf.verts], color if isinstance(color, str) else color[bf[lay]], mat, ol))
        bm.free()
        for i, p in enumerate(verts):
            self.v.append(V(p))
            self.w.append(w(V(p), i))

    def loft(self, rings, color, w, cap0=True, cap1=True, closed=False, lines=(), hard=False, **kw):
        """Торцы жёсткие; lines — номера точек сечения, вдоль которых идёт жёсткое ребро; hard — жёсткое всё"""
        n, m = len(rings[0]), len(rings)
        fs, cs = [], []
        for a in range(m if closed else m - 1):
            for i in range(n):
                j, b = (i + 1) % n, (a + 1) % m
                fs.append((a * n + i, a * n + j, b * n + j, b * n + i))
                cs.append(color if isinstance(color, str) else color[a])
        if not closed:
            if cap0:
                fs.append(tuple(reversed(range(n)))); cs.append(cs[0])
            if cap1:
                fs.append(tuple(range((m - 1) * n, m * n))); cs.append(cs[-2] if cap0 else cs[-1])
        sh = [(a * n + i, (a + 1) % m * n + i) for i in lines for a in range(m if closed else m - 1)]
        if not closed:
            sh += [(a * n + i, a * n + (i + 1) % n) for a, cap in ((0, cap0), (m - 1, cap1)) if cap for i in range(n)]
        self.add([p for r in rings for p in r], fs, cs, w, sharp="all" if hard else sh, **kw)

    def tube(self, pts, radii, color, w, n=9, flat=1.0, up=None, **kw):
        """Гранёная трубка по точкам; w — кость, функция или список костей по точкам"""
        pts = [V(p) for p in pts]
        radii = [radii] * len(pts) if isinstance(radii, (int, float)) else radii
        rings, x = [], None
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if x is None:
                x = (up or V((0, 0, 1)) if abs(d.z) < 0.9 or up else V((1, 0, 0))).cross(d).normalized()
            x = (x - d * x.dot(d)).normalized()
            y = d.cross(x)
            rings.append([p + (x * math.cos(TAU * k / n) + y * math.sin(TAU * k / n) * flat) * radii[i] for k in range(n)])
        if isinstance(w, list):
            names = w
            w = lambda v, i: names[i // n] if isinstance(names[i // n], dict) else {names[i // n]: 1.0}
        self.loft(rings, color, w, **kw)

    def ball(self, c, r, color, w, seg=12, rings=7, rot=(0, 0, 0), **kw):
        r = (r, r, r) if isinstance(r, (int, float)) else r
        vs, fs = ellipsoid(c, r, seg, rings, rot)
        self.add(vs, fs, color, w, **kw)

    def tuft(self, p, d, n, L, width, thick, color, w, bend=0.0):
        """Клок меха: клин с ребром, кончик вдоль d"""
        d, n = d.normalized(), n.normalized()
        s = d.cross(n).normalized()
        n = s.cross(d).normalized()
        m = p + d * L * 0.42 + n * bend * L * 0.35
        t = p + d * L + n * bend * L
        q = [p - s * width * 0.42, p + s * width * 0.42, p + n * thick, m - s * width * 0.5, m + s * width * 0.5, m + n * thick, t]
        self.add(q, [(0, 1, 2), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0), (3, 6, 4), (4, 6, 5), (5, 6, 3)], color, w,
                 sharp=[(0, 1), (1, 2), (2, 0), (0, 3), (1, 4), (3, 6), (4, 6)])   # жёсткий только контур, спинка гладкая

    def leaf(self, prof, place, thick, color, w, ridge=True, **kw):
        """Плоское перо/крыло: prof — [(вдоль, слева, справа)], place(вдоль, вбок, толщина) -> точка"""
        rings = []
        for t, a, b in prof:
            m = (a + b) / 2 if not ridge else 0.0
            rings.append([place(t, a, 0), place(t, m, thick), place(t, b, 0), place(t, m, -thick)])
        self.loft(rings, color, w, lines=(0, 2), **kw)

    def build(self, name, arm, mats, height, uvfn=None, shapes=None):
        """shapes: {шейп-кей: {номер вершины: сдвиг}}; обводка едет вместе с поверхностью"""
        nv = len(self.v)
        faces = [f[0] for f in self.f] + [[i + nv for i in f[0]] for f in self.f if f[3]]
        info = [(f[1], f[2]) for f in self.f] + [None] * (len(faces) - len(self.f))
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(p) for p in self.v] * 2, [], faces)
        uv, gr = me.uv_layers.new(name="UVMap"), me.uv_layers.new(name="gradient")
        for p, k in zip(me.polygons, info):
            p.use_smooth = True
            p.material_index = 1 if k is None else (0 if k[1] == 0 else 2)
            u = (0.5, 0.5) if k is None else cell_uv(k[0])
            for li in p.loop_indices:
                co = me.vertices[me.loops[li].vertex_index].co
                uv.data[li].uv = uvfn(co) if k and k[1] == 2 else u
                gr.data[li].uv = (0.5, 0.5) if k is None else (0.5 + co.x / height / 2, min(max(0.25 + 0.75 * co.z / height, 0), 1))
        for e in me.edges:
            e.use_edge_sharp = frozenset(e.vertices) in self.hard
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        for b in arm.data.bones:
            ob.vertex_groups.new(name=b.name)
        for i, w in enumerate(self.w):
            tot = sum(w.values())
            for b, x in w.items():
                if x > 0.001:
                    ob.vertex_groups[b].add([i, i + nv], x / tot, "REPLACE")
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.delete(bm, geom=[x for x in bm.verts if not x.link_faces], context="VERTS")
        bm.to_mesh(me)
        bm.free()
        if shapes:
            used = sorted({i for f in faces for i in f})
            ob.shape_key_add(name="Basis")
            for n, ds in shapes.items():
                k = ob.shape_key_add(name=n, from_mix=False)
                k.slider_min, k.slider_max = -1.0, 1.5
                for j, i in enumerate(used):
                    if i % nv in ds:
                        k.data[j].co = me.vertices[j].co + ds[i % nv]
        for m in mats:
            me.materials.append(m)
        ob.parent = arm
        ob.modifiers.new("Armature", "ARMATURE").object = arm
        ob["tris"] = sum(len(f[0]) - 2 for f in self.f)
        print("MESH", name, "tris", ob["tris"])
        return ob


def materials(mask_png=None):
    out = []
    for name, png in (("WH_palette", os.path.join(OUT, "windhive_monsters_palette.png")), ("WH_outline", None), ("WH_mask", mask_png)):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Roughness"].default_value = 0.9
        m.use_backface_culling = True
        if png:
            t = m.node_tree.nodes.new("ShaderNodeTexImage")
            t.image = bpy.data.images.load(png)
            m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
        out.append(m)
    return out


# ------------------------------------------------------------------ риг
class Rig:
    """bones: имя -> (голова, хвост|None, родитель, куда смотрит локальная Z). Без хвоста кость вертикальная:
    X — вбок, Y — вверх, Z — вперёд, то есть rot X = наклон вперёд, rot Y = поворот, rot Z = крен."""

    def __init__(self, name, bones):
        ad = bpy.data.armatures.new(name)
        self.arm = bpy.data.objects.new(name, ad)
        bpy.context.scene.collection.objects.link(self.arm)
        bpy.context.view_layer.objects.active = self.arm
        ad.display_type = "STICK"
        bpy.ops.object.mode_set(mode="EDIT")
        for b, (head, tail, parent, z) in bones.items():
            e = ad.edit_bones.new(b)
            e.head = V(head)
            e.tail = V(tail) if tail else V(head) + V((0, 0, 0.25))
            e.align_roll(V(z) if z else V((0, -1, 0)))
            if parent:
                e.parent = ad.edit_bones[parent]
        bpy.ops.object.mode_set(mode="OBJECT")
        for pb in self.arm.pose.bones:
            pb.rotation_mode = "XYZ"
        self.arm.animation_data_create()
        self.bones = bones

    CH = {"side": ("location", 0, 1), "up": ("location", 1, 1), "fwd": ("location", 2, 1),
          "pitch": ("rotation_euler", 0, 0), "yaw": ("rotation_euler", 1, 0), "roll": ("rotation_euler", 2, 0),
          "sx": ("scale", 0, 1), "sz": ("scale", 1, 1), "sy": ("scale", 2, 1)}

    def action(self, name, length, loop, chans, ik=None):
        """chans: {кость: {канал: ключи}}; ik: {лапа: [(кадр, точка)]} — точка кончика, ключи считаются по ней.
        Канал 'flap': (период, ключи) — повтор через модификатор Cycles."""
        for pb in self.arm.pose.bones:
            pb.matrix_basis = Matrix()
        act = new_action(self.arm, name)
        for b, cs in chans.items():
            assert b in self.arm.pose.bones, b
            base = 'pose.bones["%s"].' % b
            for ch, keys in cs.items():
                per = isinstance(keys, tuple)
                cyc, ks = loop or per, list(keys[1] if per else keys)
                if ch == "s":
                    write_curve(act, base + "scale", 1, b, ks, cyc)
                    for i in (0, 2):
                        write_curve(act, base + "scale", i, b, [(k[0], 1 / math.sqrt(k[1])) for k in ks], cyc)
                elif ch == "all":
                    for i in range(3):
                        write_curve(act, base + "scale", i, b, ks, cyc)
                else:
                    path, i, raw = self.CH[ch]
                    write_curve(act, base + path, i, b, [(k[0], k[1] if raw else math.radians(k[1]), *k[2:]) for k in ks], cyc)
        for leg, keys in (ik or {}).items():
            self.solve(act, leg, keys, loop)
        finish_action(act, length, loop)
        return act

    def drop(self, act, bone, keys):
        """Кость, отпущенная в мир: keys — [(кадр, точка, (наклон, поворот, крен))] в осях модели"""
        b, prev, rows = self.arm.data.bones[bone], None, []
        for f, p, (a, y, z) in keys:
            bpy.context.scene.frame_set(int(f))
            par = self.arm.pose.bones[b.parent.name].matrix @ b.parent.matrix_local.inverted() @ b.matrix_local
            R = b.matrix_local.to_3x3() @ Euler([math.radians(q) for q in (a, y, z)]).to_matrix()
            m = par.inverted() @ (Matrix.Translation(V(p)) @ R.to_4x4())
            prev = m.to_euler("XYZ", prev) if prev else m.to_euler("XYZ")
            rows.append((f, m.to_translation(), prev))
        for ax in range(3):
            for i, path in ((1, "location"), (2, "rotation_euler")):
                write_curve(act, 'pose.bones["%s"].%s' % (bone, path), ax, bone, [(q[0], q[i][ax]) for q in rows], False)

    def solve(self, act, leg, keys, loop):
        """Двухзвенная IK только в ключевых позах, запись — обычные кривые вращения трёх костей."""
        B = self.arm.data.bones
        a, b, c = (B["%s_%d" % (leg, i)] for i in (1, 2, 3))
        A0, K0, W0, T0 = a.head_local, b.head_local, c.head_local, c.tail_local
        l1, l2 = (K0 - A0).length, (W0 - K0).length
        rows, prev = [], [None] * 3
        for k in keys:
            f, target, mode = k[0], V(k[1]), (k[2] if len(k) > 2 else 0.0)
            bpy.context.scene.frame_set(int(f), subframe=f - int(f))
            pb = self.arm.pose.bones[a.parent.name]
            D = pb.matrix @ a.parent.matrix_local.inverted()        # сдвиг родителя от позы покоя
            H = D @ A0
            Dr = D.to_quaternion()
            hook = Dr @ (T0 - W0) if mode else (T0 - W0)            # стоя крючок держит наклон, в воздухе — вслед за телом
            if isinstance(mode, tuple):
                hook = V(mode)
            hook = hook.normalized() * (T0 - W0).length
            W = target - hook
            d = W - H
            L = min(max(d.length, abs(l1 - l2) + 0.02), (l1 + l2) * 0.995)
            d.normalize()
            pole = Dr @ (K0 - (A0 + W0) / 2)
            pole = (pole - d * pole.dot(d)).normalized()
            ca = (l1 * l1 + L * L - l2 * l2) / (2 * l1 * L)
            K = H + d * l1 * ca + pole * l1 * math.sqrt(max(0, 1 - ca * ca))
            W = H + d * L
            par, row = Dr, []
            for i, (bone, r, n) in enumerate(((a, K0 - A0, K - H), (b, W0 - K0, W - K), (c, T0 - W0, hook))):
                now = par @ r
                Q = now.rotation_difference(n) @ par                # поворот кости от покоя в осях модели
                R = bone.matrix_local.to_quaternion()
                loc = (par @ R).inverted() @ Q @ R
                e = loc.to_euler("XYZ", prev[i]) if prev[i] else loc.to_euler("XYZ")
                prev[i] = e
                row.append(e)
                par = Q
            rows.append((f, row))
        for i, bone in enumerate((a, b, c)):
            for ax in range(3):
                write_curve(act, 'pose.bones["%s"].rotation_euler' % bone.name, ax, bone.name, [(f, r[i][ax]) for f, r in rows], loop)


def shift(keys, d, k, L, loop, base=0.0):
    """Запаздывание: те же пики на d кадров позже, с множителем k. Цикл остаётся бесшовным."""
    ks = [(f, base + v * k) for f, v in keys]
    if not loop:
        out = [ks[0]] + [(min(f + d, L - 1.5 * (len(ks) - i)), v) for i, (f, v) in enumerate(ks[1:-1], 1)] + [ks[-1]]
        return out
    q = sorted({round((f + d) % L, 2): v for f, v in ks[:-1]}.items())
    if q[0][0] < 1.0:
        q[0] = (0, q[0][1])
        return q + [(L, q[0][1])]
    (f0, v0), (f1, v1) = q[-1], q[0]
    t = smooth((L - f0) / (L - f0 + f1))
    e = v0 + (v1 - v0) * t
    if L - f0 < 1.0:
        q = q[:-1]
        e = v0
    return [(0, e)] + q + [(L, e)]


def guard(name):
    """.blend новее .glb — значит, автор правил анимации руками: не затираем"""
    a, b = os.path.join(HERE, name + ".blend"), os.path.join(OUT, name + ".glb")
    if os.path.exists(a) and os.path.exists(b) and os.path.getmtime(a) > os.path.getmtime(b) and "--force" not in sys.argv:
        raise SystemExit("СТОП: %s.blend правили после генерации. Перезаписать: -- --force" % name)


def export(name, loops, ext):
    """ext: имя материала в glb -> путь к .tres"""
    bpy.context.scene.frame_set(0)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, name + ".blend"), relative_remap=True)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=False, export_yup=True, export_apply=False,
        export_texcoords=True, export_normals=True, export_materials="EXPORT", export_image_format="NONE", export_skins=True,
        export_def_bones=False, export_rest_position_armature=True, export_animations=True, export_animation_mode="ACTIONS",
        export_force_sampling=True, export_frame_range=False, export_anim_slide_to_zero=False, export_reset_pose_bones=True,
        export_anim_single_armature=True, export_optimize_animation_size=False)
    p = os.path.join(OUT, name + ".glb.import")
    own = os.path.exists(p)
    text = open(p if own else os.path.join(ROOT, "assets/models/characters/GogoRunt.glb.import"), encoding="utf-8").read()
    if not own:
        text = "\n".join(x for x in text.split("\n") if not x.startswith(("uid=", "path=", "dest_files=")))
        text = text.replace("res://assets/models/characters/GogoRunt.glb", RES + name + ".glb")
    a = text.index("_subresources=")
    b = text.find("\ngltf/", a)
    anims = ",\n".join('"%s": {\n"settings/loop_mode": 1\n}' % n for n in loops)
    mats = ",\n".join('"%s": {\n"use_external/enabled": true,\n"use_external/fallback_path": "%s",\n"use_external/path": "%s"\n}' % (m, q, q) for m, q in ext.items())
    text = text[:a] + '_subresources={\n"animations": {\n%s\n},\n"materials": {\n%s\n}\n}' % (anims, mats) + (text[b:] if b > 0 else "\n")
    open(p, "w", encoding="utf-8", newline="\n").write(text)
    print("EXPORTED", name, "visible tris", sum(o.get("tris", 0) for o in bpy.data.objects if o.type == "MESH" and "racked" not in o.name))


OUTLINE = "res://assets/_master/x-ray_mat.tres"

# ================================================================== КОРОЛЕВА
H = 4.8
TILT = math.radians(38)
AX = V((0, -math.sin(TILT), math.cos(TILT)))         # от хвоста к шее
FR = V((0, -math.cos(TILT), -math.sin(TILT)))        # к брюху
BC, BA, BR = V((0, 0.30, 1.98)), 1.82, 1.50
HEAD, HR = V((0, -1.02, 2.98)), 0.98
MASK = V((0, -1.86, 2.80))                           # плоскость обода
MW, MH = 0.92, 1.06


def skin(phi, az, off=0.0):
    """Точка яйца-туловища. phi: -90 хвост … 90 шея, az: 0 брюхо, 90 левый бок, 180 спина"""
    p, a = math.radians(phi), math.radians(az)
    r = BR * math.cos(p) * (1 - 0.12 * math.sin(p))
    q = BC + AX * BA * math.sin(p) + (FR * math.cos(a) + V((1.02, 0, 0)) * math.sin(a)) * r
    if off:
        n = (AX * math.sin(p) / BA + (FR * math.cos(a) + V((1, 0, 0)) * math.sin(a)) * math.cos(p) / BR).normalized()
        q = q + n * off
    return q


def skin_n(phi, az):
    return (skin(phi, az, 0.1) - skin(phi, az)).normalized()


def body_w(v, i=0):
    """Брюхо и грудь: плавный переход вдоль оси"""
    c = smooth(((v - BC).dot(AX) + 0.55) / 1.1)
    return {"chest": c, "belly": 1 - c}


def neck_w(v, i=0):
    h = smooth((v - BC).dot(AX) * 0.9 - 0.35 - (v.y + 0.9) * 0.6)
    w = body_w(v)
    return {"head": h, "chest": w["chest"] * (1 - h), "belly": w["belly"] * (1 - h)}


# пластины панциря: (угол от хребта, phi). Правая сторона зеркалится
PLATES = {
    "1": [(1.6, 50), (28, 53), (54, 50), (78, 41), (75, 31), (79, 22), (62, 26), (54, 17), (45, 21), (30, 17), (17, 21), (1.6, 15)],
    "2": [(83, 40), (102, 29), (114, 10), (113, -8), (103, -23), (87, -30), (75, -25), (67, -8), (70, 2), (61, 9), (67, 22), (80, 18)],
    "3": [(1.6, 11), (17, 17), (30, 13), (44, 17), (57, 7), (65, 1), (62, -8), (70, -26), (58, -40), (34, -50), (1.6, -53)],
}
HIP = {"leg2": ((1.10, -0.30, 1.20), (1.98, -0.78, 1.52), (2.16, -1.02, 0.42), (2.10, -1.30, 0.0)),
       "leg3": ((1.12, 0.78, 1.12), (1.98, 1.30, 1.46), (2.16, 1.52, 0.42), (2.14, 1.30, 0.0)),
       "leg1": ((1.12, -0.92, 2.02), (1.92, -1.20, 1.60), (1.80, -2.10, 1.24), (1.50, -2.38, 0.95))}
ANT = [(0.24, -1.42, 3.80), (0.34, -1.52, 4.28), (0.50, -1.72, 4.68), (0.60, -2.04, 4.84)]
WING = [(0.80, 0.62, 3.05), (1.95, 1.10, 3.75), (3.25, 1.62, 4.42)]
WING_N = V((0.42, -0.72, 0.30))
FEATHERS = [  # x, длина, ширина, наклон вбок°, назад°, цвет
    (0.0, 1.12, 0.26, 2, 12, "f_sand"), (0.17, 1.02, 0.24, 14, 20, "f_blue"), (-0.17, 1.10, 0.25, -12, 16, "f_teal"),
    (0.33, 1.08, 0.27, 27, 14, "f_sand"), (-0.33, 0.88, 0.24, -27, 20, "f_sand"), (0.48, 1.18, 0.30, 42, 18, "f_teal"),
    (-0.48, 0.98, 0.28, -42, 16, "f_teal"), (0.62, 0.98, 0.27, 62, 22, "f_mint"), (-0.62, 0.86, 0.26, -62, 22, "f_mint")]


def mir(p):
    return V((-p[0], p[1], p[2]))


def queen_bones():
    b = {"root": ((0, 0, 0), None, None, None), "pelvis": ((0, 0.3, 1.1), None, "root", None),
         "belly": ((0, 0.45, 1.6), None, "pelvis", None), "chest": ((0, 0.0, 2.0), None, "pelvis", None),
         "head": (HEAD + V((0, 0.35, -0.25)), None, "chest", None), "mask": (MASK, None, "head", None),
         "face_mouth": ((0, -1.95, 2.52), None, "head", None),
         "muzzle": ((0, -2.40, 2.42), None, "head", None)}   # отсюда вылетает ком пыльцы
    for s, m in (("L", V), ("R", mir)):
        b["ball_" + s] = (m((0.40, -2.16, 3.10)), None, "mask", None)
        b["strap_" + s] = (m((0.98, -1.72, 2.95)), None, "mask", None)
        b["eye_" + s] = (m((0.36, -1.84, 2.94)), None, "head", None)
        par = "head"
        for i in range(3):
            b["ant_%s%d" % (s, i + 1)] = (m(ANT[i]), m(ANT[i + 1]), par, (0, -1, 0.2))
            par = "ant_%s%d" % (s, i + 1)
        for leg, q in HIP.items():
            par = "chest" if leg == "leg1" else "pelvis"
            for i in range(3):
                n = "%s%s_%d" % (leg, s, i + 1)
                b[n] = (m(q[i]), m(q[i + 1]), par, (0, -1, 0) if i < 2 else (0, 0, 1))
                par = n
        b["wing_%s1" % s] = (m(WING[0]), m(WING[1]), "chest", m(WING_N))
        b["wing_%s2" % s] = (m(WING[1]), m(WING[2]), "wing_%s1" % s, m(WING_N))
        for k, poly in PLATES.items():
            az = sum(p[0] for p in poly) / len(poly)
            ph = sum(p[1] for p in poly) / len(poly)
            b["shell_%s%s" % (s, k)] = (m(skin(ph, 180 - az, 0.1)), None, "chest", None)
    for i, (x, L, w, side, back, c) in enumerate(FEATHERS):
        p, d = feather_axis(x, side, back)
        b["feather_%d" % (i + 1)] = (p, p + d * L, "head", (0, -1, 0))
    return b


def feather_axis(x, side, back):
    a, e = math.radians(side), math.radians(back)
    p = V((x * 1.02, -1.28 + abs(x) * 0.25, 2.98 + math.sqrt(max(0.96 ** 2 - (x * 1.02) ** 2, 0)) * 0.93))
    return p, V((math.sin(a) * math.cos(e), math.sin(e), math.cos(a) * math.cos(e))).normalized()


def queen_mask_png():
    n = 1024
    img = wood_base(n, [0.18, 0.335, 0.5, 0.665, 0.82], 4)
    T, D = "3aa79c", "27807f"
    B = lambda pts, w, c, s, dry=0.5: brush(img, pts, w, c, s, dry)
    # дуги по краю
    B(arc(0.5, 0.5, 0.43, 0.445, 30, -22), 0.022, T, 1); B(arc(0.5, 0.5, 0.405, 0.42, 20, -14), 0.014, T, 2)
    B(arc(0.5, 0.5, 0.43, 0.445, 152, 196), 0.022, T, 3); B(arc(0.5, 0.5, 0.405, 0.42, 160, 190), 0.012, T, 4)
    # брови-кляксы
    B([(0.60, 0.075), (0.68, 0.068), (0.76, 0.10), (0.81, 0.135)], 0.065, T, 5); B([(0.62, 0.105), (0.70, 0.11), (0.77, 0.145)], 0.039, D, 6)
    B([(0.40, 0.080), (0.32, 0.075), (0.24, 0.11), (0.20, 0.14)], 0.060, T, 7); B([(0.38, 0.108), (0.30, 0.115), (0.24, 0.15)], 0.034, D, 8)
    # штрихи под глазами и на щеках
    B([(0.55, 0.455), (0.62, 0.475), (0.70, 0.480)], 0.052, T, 9); B([(0.58, 0.49), (0.66, 0.51)], 0.026, D, 10)
    B([(0.45, 0.455), (0.38, 0.475), (0.30, 0.480)], 0.052, T, 11); B([(0.42, 0.49), (0.34, 0.51)], 0.026, D, 12)
    B([(0.80, 0.56), (0.86, 0.60), (0.92, 0.57)], 0.039, T, 13); B([(0.20, 0.56), (0.14, 0.60), (0.08, 0.57)], 0.039, T, 14)
    B([(0.62, 0.745), (0.70, 0.725), (0.76, 0.735)], 0.044, T, 15); B([(0.38, 0.745), (0.30, 0.725), (0.24, 0.735)], 0.044, T, 16)
    # подбородок
    B([(0.24, 0.80), (0.33, 0.865), (0.42, 0.845), (0.50, 0.895), (0.60, 0.850), (0.68, 0.870), (0.77, 0.80)], 0.047, T, 17, 0.6)
    B([(0.34, 0.905), (0.45, 0.925), (0.57, 0.92), (0.66, 0.90)], 0.031, D, 18, 0.6)
    # красные уголки к улыбке
    R = "e02a2a"
    B([(0.965, 0.475), (0.86, 0.53), (0.735, 0.615)], 0.075, R, 19, 0.12); B([(0.735, 0.60), (0.80, 0.685), (0.885, 0.775)], 0.075, R, 20, 0.12)
    B([(0.035, 0.475), (0.14, 0.53), (0.265, 0.615)], 0.075, R, 21, 0.12); B([(0.265, 0.60), (0.20, 0.685), (0.115, 0.775)], 0.075, R, 22, 0.12)
    # улыбка-прорезь
    B(arc(0.5, 0.44, 0.27, 0.225, 216, 324, 24), 0.042, "2a1512", 23, 0.0)
    B([(0.275, 0.565), (0.29, 0.592)], 0.020, "2a1512", 24, 0.0); B([(0.725, 0.565), (0.71, 0.592)], 0.020, "2a1512", 25, 0.0)
    return save_png("queen_mask", img)


def mask_uv(co):
    return (0.5 + (co.x - MASK.x) / (2 * MW), 0.5 + (co.z - MASK.z) / (2 * MH))


def mask_y(x, z, bulge=0.46):
    return -bulge * max(0.0, 1 - (x / MW / 1.12) ** 2 - (z / MH / 1.12) ** 2) ** 0.8


def queen_mask():
    P = Part()
    xs = [-0.95, -0.89, -0.80, -0.70, -0.60, -0.49, -0.37, -0.25, -0.125, 0, 0.125, 0.25, 0.37, 0.49, 0.60, 0.70, 0.80, 0.89, 0.95]
    nr = 18

    def edge(x):
        return MH * (1 - (abs(x) ** 2.5)) ** (1 / 2.5)
    rows = [[], []]
    for side in (0, 1):
        for x in xs:
            for r in range(nr + 1):
                z = edge(x) * (-1 + 2 * r / nr)
                rows[side].append(MASK + V((x * MW, mask_y(x * MW, z) + (0.09 if side else 0), z)))
    nc, k = len(xs), nr + 1
    fr = [(a * k + r, (a + 1) * k + r, (a + 1) * k + r + 1, a * k + r + 1) for a in range(nc - 1) for r in range(nr)]
    n = nc * k
    loop = [r for r in range(k)] + [a * k + nr for a in range(1, nc)] + [(nc - 1) * k + r for r in range(nr - 1, -1, -1)] + [a * k for a in range(nc - 2, 0, -1)]
    bridge = [(a, b, b + n, a + n) for a, b in zip(loop, loop[1:] + loop[:1])]
    fs = fr + [tuple(reversed([i + n for i in f])) for f in fr] + bridge
    # лицо маски — своя текстура, изнанка и торец — тёмное дерево
    P.add(rows[0] + rows[1], fs, "wood_d", "mask", sharp=[e for a, b in zip(loop, loop[1:] + loop[:1]) for e in ((a, b), (a + n, b + n))])
    cnt = len(P.f)
    for i in range(cnt - len(fs), cnt):
        idx, c, m, ol = P.f[i]
        if all(j < n for j in idx):
            P.f[i] = (idx, "bone", 2, ol)
    # обод из шести-восьми досок: гранёный профиль
    ring, m = [], 40
    for i in range(m):
        a = TAU * (i + 0.5) / m
        c, s = math.cos(a), math.sin(a)
        x, z = (abs(c) ** 0.80) * math.copysign(1, c) * MW, (abs(s) ** 0.80) * math.copysign(1, s) * MH
        q = []
        for k2, y in ((0.95, -0.05), (1.03, -0.09), (1.085, 0.0), (1.07, 0.20), (0.95, 0.22)):
            q.append(MASK + V((x * k2, y, z * k2)))
        ring.append(q)
    P.loft(ring, "wood", "mask", closed=True, lines=(0, 2, 3, 4))
    # глаза: белое кольцо, золотой шар, зрачок
    for s, sg in (("L", 1), ("R", -1)):
        c = MASK + V((sg * 0.40, mask_y(0.40, 0.30) - 0.0, 0.30))
        q = []
        for i in range(30):
            a = TAU * i / 30
            wob = 1 + 0.018 * math.sin(a * 3 + sg)
            q.append([c + V((math.cos(a) * r * wob, y + 0.10 * (math.cos(a) * sg), math.sin(a) * r * 1.04 * wob))
                      for r, y in ((0.27, 0.12), (0.29, -0.08), (0.325, -0.115), (0.375, -0.07), (0.395, 0.16))])
        P.loft(q, "bone", "mask", closed=True)
        P.ball(c + V((0, 0.03, 0)), (0.30, 0.31, 0.25), "gold", "ball_" + s, 24, 14, (90, 0, 0))
        # P.ball полюсом вперёд: зрачок кладём шапкой
        P.ball(c + V((-sg * 0.03, -0.185, -0.01)), (0.125, 0.135, 0.055), "black", "ball_" + s, 20, 6, (90, 0, 0), ol=False)
        P.ball(c + V((0.10, -0.175, 0.13)), (0.040, 0.040, 0.03), "white", "ball_" + s, 10, 6, (90, 0, 0), ol=False)
        # ремень и пряжка
        b = "strap_" + s
        pts = [(0.99, -1.80), (1.14, -1.45), (1.24, -1.05), (1.30, -0.62), (1.34, -0.30)]
        rr = []
        for i, (x, y) in enumerate(pts):
            d = (V((*pts[min(i + 1, 4)], 0)) - V((*pts[max(i - 1, 0)], 0))).normalized()
            o = V((d.y, -d.x, 0)) * -1
            z = 2.98 + 0.02 * i
            rr.append([V((sg * (x + o.x * t), y + o.y * t, z + h)) for t, h in ((0, -0.095), (0.055, -0.095), (0.055, 0.095), (0, 0.095))])
        P.loft(rr, "wood", b, lines=(0, 1, 2, 3))
        P.add([V((sg * (1.075 + dx * 0.36 + t * 0.92), -1.62 + dx * 0.92 - t * 0.36, 2.985 + dz)) for t in (0.05, 0.12) for dx, dz in ((-0.075, -0.13), (0.075, -0.13), (0.075, 0.13), (-0.075, 0.13))],
              [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], "wood_l", b, sharp="all")
    return P


def plate_solid(P, poly, sg, color, w, lift=0.15, thick=0.09, shards=0, seed=0):
    """Выпуклая пластина по контуру в (угол, phi); shards — расколотый вид"""
    pts = []
    for a, b in zip(poly, poly[1:] + poly[:1]):
        n = max(1, round((V(a) - V(b)).length / 9))
        pts += [V(a).lerp(V(b), i / n) for i in range(n)]
    n = len(pts)
    edge = [(V(a), V(b)) for a, b in zip(pts, pts[1:] + pts[:1])]

    def rim(q):
        best = 1e9
        for a, b in edge:
            t = min(max((q - a).dot(b - a) / (b - a).length_squared, 0), 1)
            best = min(best, (a + (b - a) * t - q).length)
        return best
    rnd = random.Random(seed)
    x0, x1 = min(p.x for p in pts), max(p.x for p in pts)
    y0, y1 = min(p.y for p in pts), max(p.y for p in pts)
    grid = []
    step, jit = (9.5, 1.5) if shards else (6.0, 0.0)
    for i in range(int((x1 - x0) / step) + 1):
        for j in range(int((y1 - y0) / step) + 1):
            q = V((x0 + (i + 0.5 * (j % 2)) * step + rnd.uniform(-jit, jit), y0 + (j + 0.4) * step + rnd.uniform(-jit, jit)))
            grid.append(q)
    inner = []
    for q in grid:                                   # внутри контура и не вплотную к краю
        odd = False
        for a, b in edge:
            if (a.y > q.y) != (b.y > q.y) and q.x < a.x + (q.y - a.y) / (b.y - a.y) * (b.x - a.x):
                odd = not odd
        if odd and rim(q) > 4:
            inner.append(q)
    vs, _, fs, *_ = delaunay_2d_cdt(pts + inner, [(i, (i + 1) % n) for i in range(n)], [], 1, 1e-4)
    depth = [rim(q) for q in vs]

    def pos(i, off):
        q = vs[i]
        return skin(q.y, 180 - q.x * sg, off + lift * (0.45 + 0.55 * (1 - (1 - min(depth[i] / 15, 1)) ** 2)) if off >= 0 else lift * 0.45 + off + 0.02)

    groups = [(fs, None)]
    if shards:
        seeds = [vs[i] for i in rnd.sample(range(len(vs)), shards)]
        g = {}
        for f in fs:
            c = (vs[f[0]] + vs[f[1]] + vs[f[2]]) / 3
            g.setdefault(min(range(shards), key=lambda k: (seeds[k] - c).length), []).append(f)
        groups = [(x, k) for k, x in g.items()]
    for faces, k in groups:
        used = sorted({i for f in faces for i in f})
        idx = {i: j for j, i in enumerate(used)}
        m = len(used)
        top, bot = [pos(i, 0) for i in used], [pos(i, -thick) for i in used]
        if k is not None:                            # осколок чуть меньше, сдвинут и повёрнут
            c = sum(top, V()) / m
            R = Euler([rnd.uniform(-0.09, 0.09) for _ in range(3)]).to_matrix()
            o = (c - BC).normalized() * rnd.uniform(-0.03, 0.06)
            top, bot = ([c + R @ (p - c) * 0.93 + o for p in q] for q in (top, bot))
        cnt = {}
        for f in faces:
            for a, b in zip(f, f[1:] + f[:1]):
                cnt[(a, b)] = 1
        rimf = [(idx[a], idx[b], idx[b] + m, idx[a] + m) for a, b in cnt if (b, a) not in cnt]
        F = [tuple(idx[i] for i in f) for f in faces]
        cols = [color[0]] * len(F) + [color[1]] * (len(F) + len(rimf))
        P.add(top + bot, F + [tuple(reversed([i + m for i in f])) for f in F] + rimf, cols, w, sharp=[e for a, b, c, d in rimf for e in ((a, b), (c, d))])


def queen_leg(P, name, s, m, rnd):
    q = [m(p) for p in HIP[name]]
    n = [name + s + "_%d" % i for i in (1, 2, 3)]
    arm = name == "leg1"
    par = "chest" if arm else "belly"
    r0, r1 = (0.20, 0.15) if arm else (0.17, 0.145)
    root = q[0].lerp(q[1], -0.25)
    P.tube([root, q[0].lerp(q[1], 0.15), q[0].lerp(q[1], 0.55), q[0].lerp(q[1], 0.86)], [r0 * 1.1, r0 * 1.15, r0, r1 * 0.85], "navy" if arm else "yellow", [{par: 0.5, n[0]: 0.5}, n[0], n[0], n[0]], 11)
    P.ball(q[1], r1 * 0.88, "navy_d", n[1], 12, 8)
    P.tube([q[1].lerp(q[2], t) for t in (0.10, 0.28, 0.65, 0.90)], [r1 * 0.80, r1 * 1.12, r1 * 0.98, r1 * 0.66], "yellow", n[1], 11)
    P.ball(q[2], r1 * 0.72, "navy_d", n[2], 12, 8)
    # один тупой крючок
    d = q[3] - q[2]
    fwd = V((0, -1, 0)) if not arm else V((-0.75 if s == "L" else 0.75, -0.25, -0.5))
    if name == "leg3":
        fwd = V((0, -1, 0))
    P.tube([q[2] - d * 0.05, q[2] + d * 0.38 - fwd * 0.07, q[2] + d * 0.78 - fwd * 0.03, q[2] + d * 0.98 + fwd * 0.08],
           [r1 * 0.62, r1 * 0.80, r1 * 0.62, r1 * 0.36], "hook", n[2], 10)
    # меховые манжеты из клиньев
    for a, b, at, L, r, bone, col in ((q[0], q[1], 0.50 if arm else 0.02, 0.40 if arm else 0.34, r0 * (1.0 if arm else 1.15), n[0], "yellow"),
                                      (q[1], q[2], 0.60, 0.24, r1 * 0.98, n[1], "yellow_l"), (q[1], q[2], 0.22, 0.24, r1 * 1.08, n[1], "yellow")):
        d = (b - a).normalized()
        x = d.orthogonal().normalized()
        y = d.cross(x)
        k = 7
        for i in range(k):
            t = TAU * i / k + at
            o = x * math.cos(t) + y * math.sin(t)
            P.tuft(a.lerp(b, at) + o * r * 0.86, d + o * 0.10, o, L * rnd.uniform(0.85, 1.1), r * 1.25, r * 0.30, col, bone, 0.10)


def queen_body():
    P = Part()
    rnd = random.Random(7)
    # яйцо с полосами
    bands = [(-90, "yellow"), (-66, "navy"), (-54, "yellow"), (-36, "navy"), (-18, "yellow"), (-3, "navy"), (32, "yellow"), (90, None)]
    lat = sorted({-90, -82, -74, -66, -60, -54, -45, -36, -27, -18, -10, -3, 8, 20, 32, 42, 52, 62, 71, 80})
    seg = 40
    rings = [[skin(p + 0.001, 360 * i / seg) for i in range(seg)] for p in lat[1:]]
    vs = [skin(-90, 0)] + [p for r in rings for p in r] + [skin(89.9, 0)]
    fs, cs = [], []
    col = lambda p: [c for b, c in bands if p >= b][-1]
    for i in range(seg):
        j = (i + 1) % seg
        fs.append((0, 1 + j, 1 + i)); cs.append("yellow")
        for r in range(len(rings) - 1):
            a = 1 + r * seg
            fs.append((a + i, a + j, a + seg + j, a + seg + i))
            mid = 360 * (i + 0.5) / seg
            bare = abs(180 - mid) < 104 and -46 < lat[r + 1] < 47
            cs.append("navy_d" if bare else col(lat[r + 1] + 0.1))
        a = 1 + (len(rings) - 1) * seg
        fs.append((a + i, a + j, len(vs) - 1)); cs.append("yellow")
    P.add(vs, fs, cs, body_w)
    # зубчатый низ жёлтых полос; на спине прячется под панцирь
    for phi, L, n, c in ((-16, 0.26, 24, "yellow"), (-52, 0.22, 20, "yellow")):
        for i in range(n):
            az = 360 * (i + rnd.uniform(-0.12, 0.12)) / n
            if abs(180 - az % 360) < 78:
                continue
            p, d = skin(phi, az, -0.02), skin(phi - 9, az) - skin(phi, az)
            P.tuft(p, d, skin_n(phi, az), L * rnd.uniform(0.8, 1.35), 0.42 * math.cos(math.radians(phi)) + 0.05, 0.05, c, body_w, 0.05)
    # воротник: ряды клочьев от шеи вниз
    for row, (phi, L, n, c, fl) in enumerate(((31, 0.58, 17, "yellow_d", 0.05), (39, 0.58, 16, "yellow", 0.10), (48, 0.56, 14, "yellow_l", 0.14), (58, 0.52, 12, "yellow", 0.18), (68, 0.5, 9, "yellow_l", 0.2))):
        for i in range(n):
            az = 360 * (i + 0.5 * (row % 2) + rnd.uniform(-0.13, 0.13)) / n
            back = abs(180 - az % 360)
            if phi < 50 and back < 74:
                continue
            p, d = skin(phi, az, 0.0), skin(phi - 9, az) - skin(phi, az)
            P.tuft(p, d, skin_n(phi, az), L * rnd.uniform(0.82, 1.2), 0.70 * math.cos(math.radians(phi)) + 0.16, 0.065, (rnd.random(), c)[1], neck_w, fl)
    # хвост: клочья из-под панциря
    for row, (phi, L, c) in enumerate(((-40, 0.50, "yellow_d"), (-50, 0.50, "yellow"), (-61, 0.46, "yellow_l"))):
        for i in range(9):
            az = 180 + (i - 4 + 0.5 * (row % 2)) * 17 + rnd.uniform(-3, 3)
            p, d = skin(phi, az, 0.0), skin(phi - 9, az) - skin(phi, az)
            P.tuft(p, d, skin_n(phi, az), L * rnd.uniform(0.8, 1.25), 0.42, 0.09, c, body_w, 0.30)
    # голова: шар и мех вокруг лица
    P.ball(HEAD, (HR, HR * 0.98, HR * 0.86), "yellow", "head", 24, 14, (90, 0, 0))
    for row, (th, L, n, c, fl) in enumerate(((56, 0.50, 17, "yellow_l", 0.34), (74, 0.60, 17, "yellow", 0.26), (94, 0.62, 17, "yellow_l", 0.20), (114, 0.60, 13, "yellow", 0.16))):
        for i in range(n):
            a = TAU * (i + 0.5 * (row % 2) + rnd.uniform(-0.12, 0.12)) / n
            t = math.radians(th)
            o = V((math.cos(a), 0, math.sin(a)))
            nn = o * math.sin(t) + V((0, -math.cos(t), 0))
            d = o * math.cos(t) + V((0, math.sin(t), 0))
            p = HEAD + V((nn.x * HR, nn.y * HR * 0.86, nn.z * HR * 0.98)) * 0.97
            P.tuft(p, d + V((0, 0, -0.28)), nn, L * rnd.uniform(0.85, 1.2), 0.46, 0.065, c, "head", fl)
    # личико под маской: светлая мордочка, чёрные глаза, румянец, ротик, крошечный нос
    P.ball(V((0, -1.40, 2.86)), (0.78, 0.84, 0.51), "face", "head", 26, 14, (90, 0, 0), ol=False)
    for s, sg in (("L", 1), ("R", -1)):
        e = "eye_" + s
        P.ball(V((sg * 0.35, -1.76, 2.92)), (0.205, 0.10, 0.25), "black", e, 18, 11, ol=False)
        P.ball(V((sg * 0.35 + 0.055, -1.852, 3.02)), (0.062, 0.025, 0.07), "white", e, 12, 7, ol=False)
        P.ball(V((sg * 0.35 - 0.06, -1.852, 2.83)), (0.030, 0.018, 0.034), "white", e, 8, 5, ol=False)
        P.ball(V((sg * 0.50, -1.70, 2.60)), (0.13, 0.05, 0.075), "blush", "head", 14, 7, (0, 0, sg * 30), ol=False)
        P.tube([V((sg * 0.24, -1.76, 3.27)), V((sg * 0.35, -1.75, 3.33)), V((sg * 0.47, -1.66, 3.27))], [0.022, 0.034, 0.02], "yellow_d", "head", 5, ol=False)
    P.ball(V((0, -1.90, 2.74)), (0.06, 0.05, 0.045), "yellow_d", "head", 10, 6, ol=False)
    P.tube([V((-0.085, -1.875, 2.575)), V((0, -1.895, 2.545)), V((0.085, -1.875, 2.575))], [0.016, 0.026, 0.016], "wood_d", "face_mouth", 5, ol=False)
    # усики
    for s, m in (("L", V), ("R", mir)):
        q = [m(p) for p in ANT]
        b = ["ant_%s%d" % (s, i) for i in (1, 2, 3)]
        P.tube([q[0] + V((0, 0.08, -0.25)), q[0], q[1], q[2], q[3]], [0.075, 0.07, 0.062, 0.06, 0.06], "wood",
               ["head", {"head": 0.5, b[0]: 0.5}, {b[0]: 0.5, b[1]: 0.5}, {b[1]: 0.5, b[2]: 0.5}, b[2]], 10)
        d = (q[3] - q[2]).normalized()
        P.tube([q[3] - d * 0.10, q[3] - d * 0.03, q[3] + d * 0.10, q[3] + d * 0.17], [0.065, 0.105, 0.105, 0.07], "wood_l", b[2], 10)
        queen_leg(P, "leg1", s, m, rnd)
        queen_leg(P, "leg2", s, m, rnd)
        queen_leg(P, "leg3", s, m, rnd)
        wing(P, s, m)
    # корона
    for i, (x, L, w, side, back, c) in enumerate(FEATHERS):
        p, d = feather_axis(x, side, back)
        feather(P, p, d, L, w, c, "feather_%d" % (i + 1))
        if i % 2 == 0:                               # короткие пёрышки между большими
            c2 = ("f_cream", "f_mint", "f_cream", "f_sand", "f_cream")[i // 2]
            p2, d2 = feather_axis(x + (0.09 if x >= 0 else -0.09), side + 7, back - 14)
            feather(P, p2, d2, L * 0.60, w * 0.8, c2, "feather_%d" % (i + 1))
    return P


def feather(P, p, d, L, w, c, bone):
    f = V((0, -1, 0))
    s = d.cross(f).normalized()
    f = s.cross(d).normalized()
    w, L = w * 1.42, L * 1.15
    h = w / 2
    prof = [(0, -0.12, 0.12), (0.14, -0.42, 0.46), (0.40, -0.92, 1.0), (0.52, -1.0, 0.96), (0.55, -0.72, 0.95), (0.68, -0.86, 0.82), (0.71, -0.80, 0.58), (0.86, -0.46, 0.44), (1.0, -0.03, 0.03)]
    P.leaf([(t * L, a * h, b * h) for t, a, b in prof], lambda t, x, z: p - d * 0.12 + d * t + s * x + f * (z - 0.10 * L * (t / L) ** 2), 0.028, c, bone)
    P.tube([p + d * L * 0.05 + f * 0.035, p + d * L * 0.55 + f * (0.03 - 0.03 * L) + f * 0.012, p + d * L * 0.85 - f * 0.045 * L], [0.014, 0.012, 0.005], "f_cream", bone, 3, ol=False)


def wing(P, s, m):
    a, e = m(WING[0]), m(WING[2])
    d = (e - a).normalized()
    L = (e - a).length
    n = m(WING_N)
    n = (n - d * n.dot(d)).normalized()
    x = d.cross(n).normalized() * (1 if s == "L" else -1)     # к задней кромке вниз
    if x.z > 0:
        x = -x
    b1, b2 = "wing_%s1" % s, "wing_%s2" % s
    at = lambda t, k, z=0.0: a + d * t * L + x * k + n * z
    w = lambda v, i: (lambda k: {b1: 1 - k, b2: k})(smooth(((v - a).dot(d) / L - 0.36) / 0.28))
    # контур: узкое основание, широкий скошенный конец
    prof = [(-0.05, -0.05, 0.07), (0.10, -0.10, 0.20), (0.30, -0.28, 0.42), (0.50, -0.43, 0.56), (0.70, -0.52, 0.60), (0.88, -0.50, 0.50), (1.0, -0.40, 0.20)]
    rings = [[at(t, p), at(t, p * 0.3, 0.035), at(t, q), at(t, p * 0.3, -0.035)] for t, p, q in prof]
    P.loft(rings, "wing", w, lines=(0, 2))
    veins = [[(-0.02, 0.0), (0.30, 0.02), (0.52, 0.03), (0.74, -0.02), (0.97, -0.10)], [(0.30, 0.02), (0.52, -0.22), (0.72, -0.50)], [(0.52, 0.03), (0.68, 0.26), (0.72, 0.58)],
             [(0.68, 0.26), (0.95, 0.24)], [(0.62, -0.36), (0.80, -0.28), (0.98, -0.34)], [(0.30, 0.02), (0.44, 0.28), (0.50, 0.54)]]

    def wv(p, i):
        t = (p - a).dot(d) / L
        for (t0, _, _), (t1, _, _) in zip(prof, prof[1:]):
            if t <= t1:
                break
        u = min(max((t - t0) / (t1 - t0), 0), 1)
        k = smooth((t0 - 0.36) / 0.28) * (1 - u) + smooth((t1 - 0.36) / 0.28) * u
        return {b1: 1 - k, b2: k}

    for side in (1, -1):
        for v in veins:
            # плоская лента с низким гребнем: у трубки боковая грань тоньше пикселя мерцала пунктиром
            # точки на сечениях крыла и веса, линейные между ними: при сгибе жилка не тонет в крыле
            v = sorted(v + [(t, k0 + (k1 - k0) * (t - t0) / (t1 - t0)) for t, _, _ in prof for (t0, k0), (t1, k1) in zip(v, v[1:]) if t0 < t < t1])
            c = [at(t, k) for t, k in v]
            vs, fs = [], []
            for i, p in enumerate(c):
                y = (c[min(i + 1, len(c) - 1)] - c[max(i - 1, 0)]).normalized().cross(n).normalized() * (0.030 if i else 0.036)
                vs += [p + y + n * side * 0.041, p + n * side * 0.048, p - y + n * side * 0.041]
            for i in range(len(c) - 1):
                for q in (0, 1):
                    f = (3 * i + q, 3 * i + q + 1, 3 * i + q + 4, 3 * i + q + 3)
                    fn = (vs[f[1]] - vs[f[0]]).cross(vs[f[3]] - vs[f[0]])
                    fs.append(f if fn.dot(n) * side > 0 else f[::-1])
            P.add(vs, fs, "vein", wv, ol=False, keep=True)


# ------------------------------------------------------------------ анимации Королевы
def foot(name, dx=0.0, dy=0.0, dz=0.0):
    """leg2L + сдвиг наружу/назад/вверх"""
    p = HIP[name[:4]][3]
    q = V((p[0] + dx, p[1] + dy, p[2] + dz))
    return q if name[4] == "L" else mir(q)


LEGS = ["leg2L", "leg2R", "leg3L", "leg3R"]
ARMS = ["leg1L", "leg1R"]


def stay(frames, legs=LEGS, **kw):
    return {n: [(f, foot(n, **kw)) for f in frames] for n in legs}


def dangle(frames, up, sw=0.0, loop=True):
    """Лапы висят под летящим телом; up — высота тела в кадрах"""
    out = {}
    for k, n in enumerate(LEGS):
        out[n] = [(f, foot(n, -0.62, 0.12 + (sw if (i + k) % 2 else -sw), u - 0.18 + (0.05 if (i + k) % 2 else -0.05)), 1.0) for i, (f, u) in enumerate(zip(frames, up))]
        if frames[0] == 0 and up[0] == up[-1]:
            out[n][-1] = (frames[-1], *out[n][0][1:])      # цикл без шва
    return out


def arms(keys, both=True, side=None):
    """keys: (кадр, наружу, вперёд, вверх[, крючок]) от позы покоя; вперёд = -Y"""
    out = {}
    for n in ([side] if side else ARMS):
        ks = []
        for k in keys:
            t = [k[0], foot(n, k[1], -k[2], k[3]), 1.0]
            if len(k) > 4:
                h = V(k[4])
                t[2] = tuple(h if n[4] == "L" else mir(h))
            ks.append(tuple(t))
        out[n] = ks
    return out


def soft(L, loop, pitch=None, side=None, k=1.0, base=0.0, droop=0.0, ramp=None):
    """Запаздывание усиков, перьев и ремней за головой: pitch/side — ключи головы (градусы)"""
    out = {}
    pitch, side = pitch or [(0, 0), (L, 0)], side or [(0, 0), (L, 0)]
    for s in "LR":
        for i in (1, 2, 3):
            q = 1 if s == "L" else 0.9
            out["ant_%s%d" % (s, i)] = {"pitch": shift(pitch, 1.5 + 2 * i, -k * q * (0.5 + 0.35 * i), L, loop, base * (0.7 + 0.2 * i)),
                                        "roll": shift(side, 1.5 + 2 * i, -k * (0.4 + 0.3 * i), L, loop)}
    for i, f in enumerate(FEATHERS):
        b = "feather_%d" % (i + 1)
        out[b] = {"pitch": shift(pitch, 2 + 0.6 * i, -k * (0.75 + 0.05 * i), L, loop, base * 0.5 - droop * (0.5 + 0.06 * i)),
                  "roll": shift(side, 2.5 + 0.5 * i, -k * 0.6, L, loop, -math.copysign(droop * 0.55, f[0]) if f[0] else 0)}
    for s in "LR":
        out["strap_" + s] = {"yaw": shift(pitch, 3, 0.12 * k, L, loop)}
    if ramp:                                         # плавно прийти к обвисшим усикам или уйти от них: (было, стало) в долях
        for b, c in out.items():
            e = 20 * (0.7 + 0.2 * int(b[-1])) if b.startswith("ant") else 9.0 if b.startswith("feather") else 0
            ks = c.get("pitch")
            if ks and e:
                c["pitch"] = [(f, v + e * (ramp[0] + (ramp[1] - ramp[0]) * f / L)) for f, v in ks]
    return out


def fold(L, out=0.0, keys=None):
    """Крылья сложены; keys — подёргивание [(кадр, градусы)]"""
    keys = keys or [(0, 0), (L, 0)]
    r = {}
    for s, g in (("L", 1), ("R", -1)):
        r["wing_%s1" % s] = {"pitch": [(f, v) for f, v in keys], "roll": [(0, g * out), (L, g * out)]}
        r["wing_%s2" % s] = {"pitch": shift(keys, 2, 0.6, L, False)}
    return r


def flap(per, a, b, L=None, sweep=0.0):
    """Взмахи: три ключа и модификатор Cycles, конец крыла отстаёт"""
    r = {}
    for s, g in (("L", 1), ("R", -1)):
        r["wing_%s1" % s] = {"pitch": (per, [(0, a), (per / 2, b), (per, a)]), "roll": [(0, g * sweep), (L, g * sweep)]}
        r["wing_%s2" % s] = {"pitch": (per, [(-per / 4, (a - b) * 0.42), (per / 4, (b - a) * 0.42), (per * 3 / 4, (a - b) * 0.42)])}
    return r


def eyes(L, keys, both=None):
    """Деревянные глаза маски: (кадр, поворот вбок, вверх)"""
    return {"ball_" + s: {"yaw": [(f, x) for f, x, y in keys], "pitch": [(f, -y) for f, x, y in keys]} for s in "LR"}


def blink(frames, L, low=0.1):
    ks = [(0, 1)]
    for f in frames:
        ks += [(f - 3, 1), (f, low), (f + 3, 1)]
    return {"eye_" + s: {"sz": ks + [(L, 1)]} for s in "LR"}


def merge(*ds):
    r = {}
    for d in ds:
        for b, c in d.items():
            r.setdefault(b, {}).update(c)
    return r


FLY = 1.25       # на столько тело поднято в позах полёта, выше поднимает код

# поза «застряла»: лицом в пол, хвост кверху
STUCK = dict(up=0.0, fwd=0.55, pitch=52)


def queen_anims(rig):
    A = rig.action
    # ---- покой: дышит брюхом, косится, усики доигрывают
    L = 80
    hp, hs = [(0, 0), (22, 3), (44, -2), (62, 2), (80, 0)], [(0, 0), (26, 6), (56, -5), (80, 0)]
    A("idle", L, True, merge({
        "pelvis": {"up": [(0, 0), (40, -0.07), (80, 0)], "roll": [(0, 0), (20, 1.4), (60, -1.4), (80, 0)]},
        "belly": {"sx": [(0, 1), (44, 1.045), (80, 1)], "sy": [(0, 1), (44, 1.05), (80, 1)], "sz": [(0, 1), (42, 0.975), (80, 1)]},
        "chest": {"pitch": [(0, 0), (36, 2.5), (80, 0)]},
        "head": {"pitch": hp, "roll": hs, "yaw": [(0, 0), (18, 9), (34, 9), (58, -10), (80, 0)]},
    }, soft(L, True, hp, hs, 1.5), fold(L, 0, [(0, 0), (30, 4), (34, -7), (38, 5), (80, 0)]),
        eyes(L, [(0, 0, 0), (14, 14, 3), (32, 14, 3), (50, -16, -2), (68, -16, -2), (80, 0, 0)])),
      {**stay((0, 40, 80)), **arms([(0, 0, 0, 0), (24, 0.04, 0.05, 0.10), (56, -0.05, 0.03, -0.05), (80, 0, 0, 0)], side="leg1L"),
       **arms([(0, 0, 0, 0), (32, -0.05, 0.02, -0.04), (62, 0.04, 0.06, 0.11), (80, 0, 0, 0)], side="leg1R")})

    # ---- шаг: переваливается, брюхо и голова отстают
    L = 40
    roll = [(0, 0), (10, 6), (30, -6), (40, 0)]
    hp = [(0, 3), (10, -3), (20, 3), (30, -3), (40, 3)]
    ik = {}
    for n, ph in (("leg2L", 0), ("leg3R", 0), ("leg2R", 20), ("leg3L", 20)):
        st, up = 0.42, 0.50
        if ph == 0:   # перенос 0..20, опора 20..40
            ks = [(0, 0, 0.42, 0), (5, 0.12, 0.10, 0.42), (15, 0.12, -0.34, 0.46), (20, 0, -0.42, 0), (30, 0, 0, 0), (40, 0, 0.42, 0)]
        else:
            ks = [(0, 0, -0.42, 0), (10, 0, 0, 0), (20, 0, 0.42, 0), (25, 0.12, 0.10, 0.42), (35, 0.12, -0.34, 0.46), (40, 0, -0.42, 0)]
        ik[n] = [(f, foot(n, x, y, z)) for f, x, y, z in ks]
    A("walk", L, True, merge({
        "pelvis": {"up": [(0, -0.09), (10, 0.05), (20, -0.09), (30, 0.05), (40, -0.09)], "roll": roll, "yaw": [(0, 4), (20, -4), (40, 4)], "side": [(0, 0), (10, -0.09), (30, 0.09), (40, 0)]},
        "belly": {"s": [(0, 0.955), (11, 1.03), (20, 0.955), (31, 1.03), (40, 0.955)], "roll": shift(roll, 4, -0.8, L, True), "yaw": shift([(0, 4), (20, -4), (40, 4)], 5, -0.9, L, True)},
        "chest": {"pitch": [(0, 3), (10, 0), (20, 3), (30, 0), (40, 3)], "roll": shift(roll, 2, -0.3, L, True)},
        "head": {"pitch": shift(hp, 3, 1, L, True), "roll": shift(roll, 4, -0.9, L, True)},
    }, soft(L, True, hp, roll, 2.0), fold(L, 0, [(0, 3), (10, -4), (20, 3), (30, -4), (40, 3)]), eyes(L, [(0, 0, 0), (10, 5, 4), (30, -5, 4), (40, 0, 0)])),
      {**ik, **arms([(0, 0, 0.16, 0.06), (20, 0.03, -0.20, 0.0), (40, 0, 0.16, 0.06)], side="leg1L"), **arms([(0, 0.03, -0.20, 0.0), (20, 0, 0.16, 0.06), (40, 0.03, -0.20, 0.0)], side="leg1R")})

    # ---- удар левой передней лапой: долгий замах вверх-назад, хлёсткий мах через низ. Удар — кадр 24
    L = 48
    hp, hs = [(0, 0), (14, -10), (24, 12), (32, -3), (48, 0)], [(0, 0), (14, -9), (25, 11), (48, 0)]
    A("swipe", L, False, merge({
        "pelvis": {"up": [(0, 0), (14, 0.10), (24, -0.22), (32, -0.06), (48, 0)], "yaw": [(0, 0), (15, 17), (24, -17), (31, -14), (48, 0)], "roll": [(0, 0), (15, 6), (24, -7), (48, 0)],
                   "pitch": [(0, 0), (15, -9), (24, 9), (34, 2), (48, 0)], "fwd": [(0, 0), (15, -0.18), (24, 0.24), (48, 0)]},
        "chest": {"yaw": [(0, 0), (15, 12), (24, -15), (32, -10), (48, 0)], "pitch": [(0, 0), (15, -7), (24, 9), (48, 0)]},
        "belly": {"yaw": [(0, 0), (18, -9), (28, 13), (36, -5), (48, 0)], "s": [(0, 1), (14, 1.05), (26, 0.91), (34, 1.04), (48, 1)]},
        "head": {"pitch": hp, "roll": hs, "yaw": [(0, 0), (15, -22), (24, 10), (48, 0)]},
    }, soft(L, False, hp, hs, 2.0), fold(L, 0, [(0, 0), (14, -16), (24, 20), (34, -5), (48, 0)]), eyes(L, [(0, 0, 0), (12, -4, 6), (24, -10, -10), (48, 0, 0)])),
      {**stay((0, 15, 24, 32, 48)),
       **arms([(0, 0, 0, 0), (8, 0.70, -0.30, 1.1), (15, 0.45, -0.60, 2.75, (-0.25, 0.25, 1)), (19, 0.48, -0.68, 2.82, (-0.2, 0.35, 1)), (22, 0.55, 0.75, 0.9, (0, -1, 0.1)), (24, -0.35, 1.0, -0.55, (-0.5, -0.7, -0.6)), (28, -1.55, 0.55, -0.45, (-1, -0.2, -0.3)), (48, 0, 0, 0)], side="leg1L"),
       **arms([(0, 0, 0, 0), (15, 0.10, 0.12, -0.10), (24, 0.35, -0.30, 0.15), (48, 0, 0, 0)], side="leg1R")})

    # ---- зовёт жужулайцев: вдох, привстала, лапы вверх, трясётся
    L = 72
    hp = [(0, 0), (12, 12), (24, -24), (50, -22), (72, 0)]
    A("call", L, False, merge({
        "pelvis": {"up": [(0, 0), (12, -0.24), (24, 0.20), (50, 0.17), (60, -0.08), (72, 0)], "pitch": [(0, 0), (12, 6), (24, -13), (50, -12), (72, 0)]},
        "belly": {"s": [(0, 1), (12, 0.93), (24, 1.06), (50, 1.04), (60, 0.95), (72, 1)]},
        "chest": {"pitch": [(0, 0), (12, 6), (24, -9), (50, -9), (72, 0)], "roll": [(0, 0), (30, 4), (38, -4), (46, 4), (54, 0), (72, 0)]},
        "head": {"pitch": hp, "roll": [(0, 0), (28, 9), (36, -9), (44, 9), (52, -5), (72, 0)]},
    }, soft(L, False, hp, [(0, 0), (28, 9), (36, -9), (44, 9), (52, -5), (72, 0)], 1.6), flap(8, 14, -14, L, 0), eyes(L, [(0, 0, 0), (12, 0, -8), (24, 0, 16), (50, 0, 16), (72, 0, 0)])),
      {**stay((0, 12, 24, 50, 60, 72)),
       **arms([(0, 0, 0, 0), (12, -0.20, 0.10, -0.15), (24, 0.75, 0.05, 2.0, (0.2, -0.2, 1)), (34, 0.40, 0.25, 2.1, (-0.3, -0.3, 1)), (44, 0.80, 0.0, 1.95, (0.3, -0.2, 1)), (54, 0.45, 0.2, 1.9, (-0.2, -0.3, 1)), (72, 0, 0, 0)])})

    # ---- взлёт
    L = 44
    hp = [(0, 0), (12, 9), (21, -14), (32, 5), (44, 0)]
    up = [(0, 0), (12, -0.42), (15, -0.42), (28, FLY + 0.28), (44, FLY)]
    A("takeoff", L, False, merge({
        "pelvis": {"up": up, "pitch": [(0, 0), (12, 7), (20, -12), (32, 4), (44, 6)]},
        "belly": {"s": [(0, 1), (12, 0.86), (20, 1.14), (32, 0.95), (44, 1)], "pitch": [(0, 0), (14, 0), (24, -12), (34, 7), (44, 0)]},
        "head": {"pitch": hp},
    }, soft(L, False, hp, None, 2.2), flap(6, 34, -38, L, -6), eyes(L, [(0, 0, 0), (12, 0, 14), (30, 0, 8), (44, 0, 0)])),
      {**{n: [(0, foot(n)), (12, foot(n)), (18, foot(n, -0.05, 0, 0.0)), (28, foot(n, -0.55, 0.30, FLY - 0.10), 1.0), (44, foot(n, -0.62, 0.12, FLY - 0.18), 1.0)] for n in LEGS},
       **arms([(0, 0, 0, 0), (12, 0.12, -0.15, -0.35), (22, 0.35, 0.0, 0.2), (32, 0.05, 0.05, FLY + 0.10), (44, 0, 0, FLY - 0.05)])})

    # ---- висит в воздухе: тяжёлая, проваливается и подтягивается
    L = 48
    hp, hs = [(0, 0), (14, 5), (36, -4), (48, 0)], [(0, 0), (12, 4), (36, -4), (48, 0)]
    u = [(0, FLY), (12, FLY - 0.15), (36, FLY + 0.15), (48, FLY)]
    A("fly_idle", L, True, merge({
        "pelvis": {"up": u, "pitch": [(0, 6), (24, 8), (48, 6)], "roll": [(0, 0), (12, 3), (36, -3), (48, 0)]},
        "belly": {"s": [(0, 1), (16, 0.95), (40, 1.05), (48, 1)], "pitch": [(0, -2), (18, -7), (42, 4), (48, -2)]},
        "chest": {"pitch": [(0, -3), (24, -5), (48, -3)]},
        "head": {"pitch": hp, "roll": hs},
    }, soft(L, True, hp, hs, 1.9), flap(6, 34, -38, L, -6), eyes(L, [(0, 0, -4), (12, 8, -8), (36, -8, -8), (48, 0, -4)])),
      {**dangle((0, 12, 36, 48), (FLY, FLY - 0.15, FLY + 0.15, FLY), 0.05), **{k: [q for q in v] for k, v in arms([(0, 0, 0, FLY - 0.05), (16, 0.05, 0.05, FLY - 0.22), (38, -0.04, 0, FLY + 0.12), (48, 0, 0, FLY - 0.05)]).items()}})

    # ---- прицел: задрала хвост, смотрит вниз, дрожит от нетерпения
    L = 36
    hs = [(0, 0), (9, 5), (27, -5), (36, 0)]
    A("dive_aim", L, True, merge({
        "pelvis": {"up": [(0, FLY + 0.25), (18, FLY + 0.36), (36, FLY + 0.25)], "pitch": [(0, 34), (18, 38), (36, 34)], "roll": [(0, 0), (9, 3), (27, -3), (36, 0)]},
        "belly": {"s": [(0, 1.03), (9, 0.98), (18, 1.03), (27, 0.98), (36, 1.03)], "yaw": [(0, 0), (9, 9), (27, -9), (36, 0)]},
        "head": {"pitch": [(0, 8), (18, 12), (36, 8)], "roll": hs},
    }, soft(L, True, [(0, 0), (18, 4), (36, 0)], hs, 1.6, base=-14), flap(4, 28, -30, L, -10), eyes(L, [(0, -3, -12), (18, 3, -16), (36, -3, -12)])),
      {**dangle((0, 18, 36), (FLY + 0.45, FLY + 0.55, FLY + 0.45), 0.0),
       **arms([(0, -0.15, 0.28, FLY - 0.62), (18, -0.25, 0.32, FLY - 0.52), (36, -0.15, 0.28, FLY - 0.62)])})

    # ---- прыжок вниз: подтянулась вверх и рухнула. Удар — кадр 13
    L = 24
    S = STUCK
    hp = [(0, 8), (6, -8), (12, 18), (15, -16), (24, -8)]
    A("dive", L, False, merge({
        "pelvis": {"up": [(0, FLY + 0.25), (7, FLY + 0.85), (13, S["up"], "arc"), (16, S["up"] + 0.10), (24, S["up"])], "pitch": [(0, 34), (7, 12), (13, 60), (24, S["pitch"])], "fwd": [(0, 0), (7, -0.25), (13, S["fwd"]), (24, S["fwd"])]},
        "belly": {"s": [(0, 1.03), (7, 0.92), (12, 1.16), (15, 0.80), (19, 1.09), (24, 1)], "pitch": [(0, 0), (12, -8), (16, 16), (20, -7), (24, 0)]},
        "chest": {"s": [(0, 1), (12, 1.06), (15, 0.90), (24, 1)]},
        "head": {"pitch": hp, "s": [(0, 1), (12, 1.06), (14, 0.84), (18, 1.05), (24, 1)]},
    }, soft(L, False, hp, None, 2.4), {"wing_L1": {"pitch": [(0, 28), (7, 42), (13, -46), (18, 12), (24, -8)], "roll": [(0, -10), (13, 20), (24, 0)]}, "wing_R1": {"pitch": [(0, 28), (7, 42), (13, -46), (18, 12), (24, -8)], "roll": [(0, 10), (13, -20), (24, 0)]},
                                        "wing_L2": {"pitch": [(0, 0), (9, 24), (15, -34), (20, 14), (24, 0)]}, "wing_R2": {"pitch": [(0, 0), (9, 24), (15, -34), (20, 14), (24, 0)]}}),
      {**{n: [(0, foot(n, -0.62, 0.12, FLY + 0.27), 1.0), (7, foot(n, -0.5, 0.0, FLY + 0.75), 1.0), (13, foot(n, -0.2, 0.9, 1.35), 1.0), (17, foot(n, 0.15, 0.7, 1.05), 1.0), (24, foot(n, 0.05, 0.75, 1.25), 1.0)] for n in LEGS},
       **arms([(0, -0.15, 0.28, FLY - 0.62), (7, 0.2, 0.1, FLY + 0.7), (13, 0.55, 0.35, -0.85), (24, 0.75, 0.20, -0.92)])})

    # ---- застряла: лапы болтаются, дёргается, пытается вытащить голову
    L = 60
    hs = [(0, 0), (12, 5), (24, -5), (36, 5), (60, 0)]
    kick = {}
    for k, n in enumerate(LEGS):
        g = 1 if k in (0, 3) else -1
        kick[n] = [(0, foot(n, 0.05, 0.75, 1.25), 1.0), (12, foot(n, 0.15, 0.75 + 0.32 * g, 1.40 + 0.18 * g), 1.0), (24, foot(n, 0.0, 0.75 - 0.32 * g, 1.40 - 0.18 * g), 1.0), (36, foot(n, 0.15, 0.75 + 0.32 * g, 1.40 + 0.18 * g), 1.0), (50, foot(n, 0.0, 0.70 - 0.2 * g, 1.2), 1.0), (60, foot(n, 0.05, 0.75, 1.25), 1.0)]
    A("stuck", L, True, merge({
        "pelvis": {"up": [(0, S["up"]), (34, S["up"] + 0.02), (44, S["up"] + 0.22), (50, S["up"] - 0.04), (60, S["up"])], "fwd": [(0, S["fwd"]), (60, S["fwd"])], "pitch": [(0, S["pitch"]), (30, S["pitch"] + 3), (44, S["pitch"] - 9), (51, S["pitch"] + 3), (60, S["pitch"])],
                   "roll": [(0, 0), (12, 6), (24, -6), (36, 5), (60, 0)]},
        "belly": {"yaw": [(0, 0), (15, -11), (27, 11), (39, -9), (60, 0)], "s": [(0, 1), (30, 0.97), (44, 1.08), (51, 0.90), (60, 1)]},
        "head": {"pitch": [(0, -8), (44, 4), (51, -12), (60, -8)]},
    }, soft(L, True, [(0, 0), (30, 2), (44, -8), (51, 6), (60, 0)], hs, 1.8), fold(L, 0, [(0, -8), (12, 12), (24, -14), (36, 12), (48, -20), (60, -8)]), eyes(L, [(0, 0, 0), (12, 16, 8), (24, -16, 8), (36, 16, 8), (60, 0, 0)])),
      {**kick, **arms([(0, 0.75, 0.20, -0.92), (30, 0.70, 0.20, -0.92), (44, 0.60, 0.15, -0.92), (60, 0.75, 0.20, -0.92)])})

    # ---- получила удар
    L = 18
    hp, hs = [(0, 0), (4, -17), (10, 6), (18, 0)], [(0, 0), (4, 9), (10, -4), (18, 0)]
    A("hit", L, False, merge({
        "pelvis": {"fwd": [(0, 0), (4, -0.26), (18, 0)], "up": [(0, 0), (4, -0.10), (10, 0.03), (18, 0)], "pitch": [(0, 0), (4, -8), (11, 2), (18, 0)]},
        "belly": {"s": [(0, 1), (4, 0.90), (9, 1.07), (18, 1)], "pitch": [(0, 0), (6, 8), (12, -4), (18, 0)]}, "head": {"pitch": hp, "roll": hs},
    }, soft(L, False, hp, hs, 1.7), fold(L, 0, [(0, 0), (4, 24), (10, -8), (18, 0)]), eyes(L, [(0, 0, 0), (3, 12, 12), (18, 0, 0)])),
      {**stay((0, 4, 10, 18)), **arms([(0, 0, 0, 0), (4, 0.30, 0.25, 0.35), (11, -0.05, 0, -0.05), (18, 0, 0, 0)])})

    # ---- оглушена: сидит, голова ходит по кругу, глаза вращаются
    L = 60
    hp, hs = [(0, 16), (15, 7), (30, -3), (45, 7), (60, 16)], [(0, 0), (15, 13), (45, -13), (60, 0)]
    A("stun", L, True, merge({
        "pelvis": {"up": [(0, -0.42), (30, -0.47), (60, -0.42)], "roll": [(0, 0), (18, 4), (48, -4), (60, 0)], "pitch": [(0, 3), (30, -2), (60, 3)]},
        "belly": {"sx": [(0, 1.08), (30, 1.11), (60, 1.08)], "sy": [(0, 1.06), (30, 1.09), (60, 1.06)], "sz": [(0, 0.93), (30, 0.91), (60, 0.93)]},
        "head": {"pitch": hp, "roll": hs},
        "ball_L": {"yaw": [(0, 0), (15, 26), (45, -26), (60, 0)], "pitch": [(0, 22), (30, -22), (60, 22)]}, "ball_R": {"yaw": [(0, 0), (15, -26), (45, 26), (60, 0)], "pitch": [(0, 22), (30, -22), (60, 22)]},
    }, soft(L, True, hp, hs, 1.4, base=20, droop=14), fold(L, 0, [(0, -30), (30, -34), (60, -30)])),
      {**stay((0, 30, 60), dx=0.22), **arms([(0, 0.05, -0.05, -0.85), (30, 0.10, 0.0, -0.90), (60, 0.05, -0.05, -0.85)])})

    # ---- выстрел в полёте: надула брюхо, запрокинулась, ком идёт волной вверх, плевок. Выстрел — кадр 24, кость muzzle
    L = 42
    hp = [(0, 0), (16, -27), (24, 21), (31, -5), (42, 0)]
    A("fly_shoot", L, False, merge({
        "pelvis": {"up": [(0, FLY), (16, FLY + 0.22), (24, FLY - 0.10), (31, FLY + 0.06), (42, FLY)], "pitch": [(0, 6), (16, -16), (24, 17), (32, 3), (42, 6)], "fwd": [(0, 0), (16, -0.28), (24, 0.18), (30, -0.22), (42, 0)]},
        "belly": {"s": [(0, 1), (13, 0.84), (22, 1.15), (31, 0.96), (42, 1)], "pitch": [(0, -2), (16, 6), (26, -12), (42, -2)]},
        "chest": {"pitch": [(0, -3), (16, -9), (24, 6), (42, -3)], "s": [(0, 1), (14, 0.97), (19, 0.90), (25, 1.05), (42, 1)]},
        "head": {"pitch": hp, "all": [(0, 1), (17, 0.97), (22, 1.09), (26, 0.96), (42, 1)]},
    }, soft(L, False, hp, None, 1.7), flap(6, 34, -38, L, -6), eyes(L, [(0, 0, -4), (15, 0, 18), (24, 0, -14), (42, 0, -4)])),
      {**dangle((0, 16, 24, 42), (FLY, FLY + 0.30, FLY - 0.05, FLY), 0.0),
       **arms([(0, 0, 0, FLY - 0.05), (16, 0.42, -0.10, FLY + 0.55), (24, 0.15, -0.35, FLY - 0.25), (42, 0, 0, FLY - 0.05)])})

    # ---- шишка по панцирю сверху: сплющило, лапы и крылья вскинуло, зависла на миг. Удар — кадр 3
    L = 20
    hp, hs = [(0, 0), (5, -26), (11, 9), (20, -6)], [(0, 0), (6, 10), (20, 4)]
    A("cone_hit", L, False, merge({
        "pelvis": {"up": [(0, FLY), (5, FLY - 0.62), (13, FLY - 0.30), (20, FLY - 0.34)], "pitch": [(0, 6), (5, -5), (20, -8)], "roll": [(0, 0), (6, -7), (20, -4)]},
        "belly": {"s": [(0, 1), (4, 0.76), (9, 1.12), (14, 0.97), (20, 1)]}, "chest": {"s": [(0, 1), (3, 0.80), (8, 1.08), (20, 1)]},
        "head": {"pitch": hp, "roll": hs},
    }, soft(L, False, hp, hs, 1.9), {b + str(i): c for b, g in (("wing_L", 1), ("wing_R", -1)) for i, c in ((1, {"pitch": [(0, 34), (5, 62), (12, 40), (20, 52)], "roll": [(0, -6 * g), (20, 8 * g)]}), (2, {"pitch": [(0, 0), (6, 38), (13, 8), (20, 20)]}))},
        eyes(L, [(0, 0, -4), (4, 14, 18), (20, -12, 14)])),
      {**{n: [(0, foot(n, -0.62, 0.12, FLY - 0.18), 1.0), (5, foot(n, 0.05, 0.10, FLY + 0.35), 1.0), (20, foot(n, -0.10, 0.10, FLY + 0.12), 1.0)] for n in LEGS},
       **arms([(0, 0, 0, FLY - 0.05), (5, 0.75, 0.05, FLY + 0.75), (20, 0.60, 0.05, FLY + 0.60)])})

    # ---- рушится плашмя, подпрыгивает, оседает в позу stun. Удар об пол — кадр 9
    L = 34
    hp, hs = [(0, -6), (8, -16), (13, 26), (20, 2), (34, 16)], [(0, 4), (13, -6), (22, 7), (34, 0)]
    A("fall", L, False, merge({
        "pelvis": {"up": [(0, FLY - 0.34), (9, -0.62, "arc"), (16, -0.22), (22, -0.50), (34, -0.42)], "pitch": [(0, -8), (9, 5), (16, -4), (34, 3)], "roll": [(0, -4), (10, 5), (20, -3), (34, 0)]},
        "belly": {"sz": [(0, 1.06), (8, 1.10), (11, 0.72), (17, 1.06), (23, 0.88), (34, 0.93)], "sx": [(0, 0.97), (8, 0.95), (11, 1.20), (17, 0.98), (23, 1.12), (34, 1.08)], "sy": [(0, 0.97), (8, 0.95), (11, 1.18), (17, 0.98), (23, 1.10), (34, 1.06)]},
        "chest": {"s": [(0, 1), (8, 1.05), (11, 0.84), (18, 1.05), (34, 1)]}, "head": {"pitch": hp, "roll": hs},
    }, soft(L, False, [(f, v + 6 if f == 0 else v - 16 if f == L else v) for f, v in hp], hs, 1.3, ramp=(0, 1)),
        {b + str(i): c for b, g in (("wing_L", 1), ("wing_R", -1)) for i, c in ((1, {"pitch": [(0, 52), (8, 70), (13, -44), (20, -14), (34, -30)], "roll": [(0, 8 * g), (34, 0)]}), (2, {"pitch": [(0, 20), (9, 34), (15, -30), (22, 8), (34, -18)]}))},
        eyes(L, [(0, -12, 14), (12, 10, -20), (34, 0, -22)])),
      {**{n: [(0, foot(n, -0.10, 0.10, FLY + 0.12), 1.0), (9, foot(n, 0.36, 0.05, 0.42), 1.0), (16, foot(n, 0.34, 0.0, 0.30)), (24, foot(n, 0.22)), (34, foot(n, 0.22))] for n in LEGS},
       **arms([(0, 0.60, 0.05, FLY + 0.60), (9, 0.70, 0.0, 0.70), (17, 0.35, 0.15, -0.60), (34, 0.05, -0.05, -0.85)])})

    # ---- встаёт: мотнула головой, упёрлась, поднялась, отряхнулась
    L = 54
    hp, hs = [(0, 16), (12, 22), (26, -8), (40, 3), (54, 0)], [(0, 0), (22, 0), (28, 13), (34, -13), (40, 9), (54, 0)]
    A("get_up", L, False, merge({
        "pelvis": {"up": [(0, -0.42), (11, -0.55), (25, 0.12), (36, -0.05), (54, 0)], "pitch": [(0, 3), (11, 9), (24, -7), (54, 0)], "yaw": [(0, 0), (22, 0), (28, 6), (34, -6), (40, 4), (54, 0)]},
        "belly": {"sz": [(0, 0.93), (11, 0.86), (25, 1.07), (54, 1)], "sx": [(0, 1.08), (11, 1.12), (25, 0.97), (54, 1)], "sy": [(0, 1.06), (11, 1.10), (25, 0.97), (54, 1)], "yaw": [(0, 0), (24, 0), (31, -11), (37, 11), (43, -6), (54, 0)]},
        "head": {"pitch": hp, "roll": hs},
    }, soft(L, False, [(f, v - 16 if f == 0 else v) for f, v in hp], hs, 1.5, ramp=(1, 0)), fold(L, 0, [(0, -30), (12, -34), (26, 26), (34, -10), (54, 0)]), eyes(L, [(0, 0, -22), (12, 0, 0), (30, 10, 6), (54, 0, 0)])),
      {**{n: [(0, foot(n, 0.22)), (11, foot(n, 0.22)), (14 + 5 * k, foot(n, 0.12, 0, 0.32 if k else 0.0)), (24 + 3 * k, foot(n)), (54, foot(n))] for k, n in ((0, "leg2L"), (0, "leg3R"), (1, "leg2R"), (1, "leg3L"))},
       **arms([(0, 0.05, -0.05, -0.85), (11, 0.15, 0.10, -0.92), (25, 0.40, 0.0, 0.30), (38, 0.0, 0.08, -0.05), (54, 0, 0, 0)])})

    # ---- панцирь раскололся: сжалась, вздыбилась, пластины разлетелись
    L = 44
    hp = [(0, 0), (4, 14), (13, -20), (26, 5), (44, 0)]
    ch = {}
    for s, g in (("L", 1), ("R", -1)):
        for k, (out, bk, hi, t) in {"1": (1.9, 0.6, 1.5, 0), "2": (2.4, 0.1, 0.9, 1), "3": (1.3, 2.2, 1.2, 2)}.items():
            z = queen_plate_z[s + k]
            ch["shell_%s%s" % (s, k)] = {"up": [(0, 0), (4 + t, 0, "arc"), (15 + t, hi), (31 + t, 0.22 - z, "arc"), (44, 0.22 - z)], "side": [(0, 0), (4 + t, 0, "lin"), (31 + t, g * out, "lin"), (44, g * (out + 0.1))],
                                         "fwd": [(0, 0), (4 + t, 0, "lin"), (31 + t, -bk, "lin"), (44, -bk - 0.1)], "roll": [(0, 0), (4 + t, 0, "lin"), (31 + t, -g * 200, "lin"), (44, -g * 205)], "pitch": [(0, 0), (4 + t, 0, "lin"), (31 + t, -110, "lin"), (44, -114)]}
    A("shell_break", L, False, merge({
        "pelvis": {"up": [(0, 0), (4, -0.30), (13, 0.18), (26, -0.10), (44, 0)], "pitch": [(0, 0), (4, 10), (13, -14), (26, 3), (44, 0)]},
        "belly": {"s": [(0, 1), (4, 0.86), (12, 1.12), (24, 0.96), (44, 1)]}, "chest": {"pitch": [(0, 0), (4, 9), (13, -9), (44, 0)]}, "head": {"pitch": hp},
    }, soft(L, False, hp, None, 1.8), fold(L, 0, [(0, 0), (4, -26), (12, 36), (24, -10), (44, 0)]), eyes(L, [(0, 0, 0), (6, 10, 16), (24, -10, 8), (44, 0, 0)]), ch),
      {**stay((0, 4, 13, 26, 44)), **arms([(0, 0, 0, 0), (4, -0.25, 0.05, 0.05), (13, 0.75, 0.05, 1.25, (0.6, -0.3, 0.7)), (26, 0.15, 0.05, 0.10), (44, 0, 0, 0)])})

    # ---- маска слетела: удар, маска катится, под ней застенчивая мордочка, прячется за лапами
    SHY = dict(up=-0.30)
    L = 76
    hp, hs = [(0, 0), (5, -24), (18, 8), (34, 18), (62, 12), (76, 12)], [(0, 0), (5, 8), (18, -5), (34, 7), (76, 6)]
    hide = [(0, 0, 0, 0), (5, 0.45, 0.10, 0.70), (18, 0.20, 0.20, 0.25), (30, -0.72, 0.40, 1.40, (-0.5, 0, 1)), (48, -0.70, 0.40, 1.42, (-0.5, 0, 1)), (62, -0.62, 0.32, 0.62, (-0.6, 0, 0.8)), (76, -0.62, 0.32, 0.58, (-0.6, 0, 0.8))]
    act = A("mask_off", L, False, merge({
        "pelvis": {"up": [(0, 0), (5, 0.06), (18, -0.12), (36, SHY["up"]), (76, SHY["up"])], "fwd": [(0, 0), (6, -0.25), (30, -0.20), (76, -0.12)], "pitch": [(0, 0), (5, -9), (18, 3), (76, 0)]},
        "belly": {"s": [(0, 1), (6, 1.06), (18, 0.95), (36, 0.95), (76, 0.97)]}, "head": {"pitch": hp, "roll": hs, "yaw": [(0, 0), (34, -8), (48, 8), (62, 0), (76, 0)]},
        "face_mouth": {"all": [(0, 1), (10, 1.7), (34, 0.7), (76, 0.8)]},
    }, blink((20, 44, 66), L), soft(L, False, hp, hs, 1.2, droop=0), fold(L, 0, [(0, 0), (5, 26), (20, -16), (36, -30), (76, -30)]),
        {"strap_L": {"yaw": [(0, 0), (6, -50), (18, -20), (30, -88), (76, -88)]}, "strap_R": {"yaw": [(0, 0), (6, 50), (18, 20), (30, 88), (76, 88)]}}),
      {**stay((0, 5, 18, 36, 76), dx=0.12), **arms(hide)})
    G = (0.95, -3.75)
    rig.drop(act, "mask", [(0, MASK, (0, 0, 0)), (3, MASK + V((0, -0.10, 0)), (-8, 0, 0)), (9, (0.25, -2.60, 3.90), (-120, 0, 10)), (14, (0.45, -2.95, 3.85), (-230, 0, 20)), (21, (0.72, -3.35, 2.30), (-360, 0, 20)),
                           (27, (*G, 0.62), (-455, 0, 8)), (31, (*G, 0.85), (-425, 0, -4)), (36, (*G, 0.27), (-452, 0, 2)), (48, (*G, 0.26), (-450, 0, 0)), (62, (*G, 0.26), (-450, 0, 0)), (76, (*G, 0.26), (-450, 0, 0))])

    # ---- закрывает собой гнездо: припала, крылья куполом вперёд, дрожит. Последняя поза держится
    L = 60
    hp, hs = [(0, 0), (12, -8), (26, 20), (60, 17)], [(0, 0), (26, 5), (60, 4)]
    ch = {}
    for s, g in (("L", 1), ("R", -1)):
        ch["wing_%s1" % s] = {"pitch": [(0, 0), (12, -32), (27, 96), (34, 88), (60, 90)], "yaw": [(0, 0), (12, 0), (27, g * WY), (60, g * WY)], "roll": [(0, 0), (12, g * -14), (27, g * WR), (60, g * WR)], "all": [(0, 1), (14, 1.0), (28, 1.32), (60, 1.28)]}
        ch["wing_%s2" % s] = {"pitch": [(0, 0), (14, -20), (30, 30), (38, 22), (60, 24)]}
    A("protect", L, False, merge({
        "pelvis": {"up": [(0, 0), (12, 0.14), (26, -0.52), (34, -0.44), (60, -0.46)], "pitch": [(0, 0), (12, -8), (26, 13), (60, 11)], "fwd": [(0, 0), (12, -0.15), (26, 0.25), (60, 0.22)], "side": [(0, 0), (40, 0.02), (46, -0.02), (52, 0.02), (60, 0)]},
        "belly": {"s": [(0, 1), (12, 1.05), (28, 0.90), (36, 0.96), (60, 0.95)]}, "chest": {"pitch": [(0, 0), (12, -5), (26, 9), (60, 8)]}, "head": {"pitch": hp, "roll": hs, "yaw": [(0, 0), (40, -7), (60, 0)]},
    }, blink((30, 50), L), soft(L, False, hp, hs, 1.2, droop=0), ch),
      {**stay((0, 12, 26, 34, 60), dx=0.10), **arms([(0, 0, 0, 0), (12, 0.45, 0.0, 0.45), (26, 0.30, 0.42, -0.62, (-0.5, -0.8, 0.1)), (60, 0.28, 0.42, -0.62, (-0.5, -0.8, 0.1))])})

    # ---- успокоилась: сидит, медленно дышит, моргает, покачивает лапками
    L = 100
    hp, hs = [(0, 6), (50, 10), (100, 6)], [(0, 5), (28, 9), (72, -3), (100, 5)]
    A("calm", L, True, merge({
        "pelvis": {"up": [(0, -0.40), (50, -0.47), (100, -0.40)], "roll": [(0, 0), (25, 1.5), (75, -1.5), (100, 0)]},
        "belly": {"sx": [(0, 1.04), (54, 1.095), (100, 1.04)], "sy": [(0, 1.03), (54, 1.085), (100, 1.03)], "sz": [(0, 0.96), (52, 0.93), (100, 0.96)]},
        "head": {"pitch": hp, "roll": hs, "yaw": [(0, 0), (35, 6), (75, -6), (100, 0)]}, "face_mouth": {"sx": [(0, 1.3), (50, 1.55), (100, 1.3)]},
    }, blink((30, 78), L), soft(L, True, [(0, -2), (50, 2), (100, -2)], hs, 1.3, base=6, droop=6), fold(L, 0, [(0, -24), (50, -30), (100, -24)])),
      {**stay((0, 50, 100), dx=0.20), **arms([(0, -0.55, 0.18, -0.18), (30, -0.50, 0.20, -0.10), (70, -0.58, 0.16, -0.24), (100, -0.55, 0.18, -0.18)])})


WY, WR = 0, 40
queen_plate_z = {}


def queen():
    guard("Queen")
    reset_scene()
    write_palette()
    mask = queen_mask_png()
    bones = queen_bones()
    for s in "LR":
        for k in PLATES:
            queen_plate_z[s + k] = V(bones["shell_%s%s" % (s, k)][0]).z
    rig = Rig("Queen", bones)
    rig.arm.animation_data.action = None
    queen_anims(rig)
    mats = materials(mask)
    queen_body().build("Body", rig.arm, mats, H)
    queen_mask().build("Mask", rig.arm, mats, H, mask_uv)
    for s, g in (("L", 1), ("R", -1)):
        for i, (k, poly) in enumerate(PLATES.items()):
            for shards, suf in ((0, ""), (5, "_cracked")):
                P = Part()
                plate_solid(P, poly, g, ("teal", "teal_d"), "shell_%s%s" % (s, k), shards=shards, seed=i * 7 + (3 if g > 0 else 5))
                ob = P.build("Shell_%s%s%s" % (s, k, suf), rig.arm, mats, H)
                ob.hide_render = bool(shards)
                ob.hide_set(bool(shards))
    act = bpy.data.actions["idle"]
    rig.arm.animation_data.action, rig.arm.animation_data.action_slot = act, act.slots[0]
    for o in bpy.data.objects:
        o.hide_set(False)                            # скрытые меши экспорт пропускает
    export("Queen", [a.name for a in bpy.data.actions if a.use_cyclic], {"WH_palette": SCN + "windhive_monster_palette.tres", "WH_mask": SCN + "queen_mask.tres", "WH_outline": OUTLINE})


if __name__ == "__main__":
    queen()
