"""Общее для генераторов Гоголайцев: палитра, меш, ключи-безье, экспорт."""
import math
import os

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
CHAR_DIR = os.path.join(ROOT, "assets", "models", "characters")
PALETTE_PNG = os.path.join(ROOT, "assets", "_master", "MasterTexture_v2.png")
FPS = 30

# Клетка палитры (колонка, строка сверху), 8 колонок по 52 px
PAL = {
    "mud": (4, 1), "stone": (3, 0), "eye_dark": (2, 0),      # цвета Monstr
    "cream": (1, 3), "mouth": (0, 6), "tongue": (2, 7),
    "slate": (2, 4), "slate_light": (3, 4),
}


def pal_uv(name):
    c, r = PAL[name]
    return ((c * 51.75 + 26) / 1024.0, 1.0 - (r * 51.8 + 26) / 1024.0)


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


# Нижняя часть градиента темнит: зубы, язык и глаз держим светлыми
GRAD_V = {"cream": 0.8, "mouth": 0.62, "tongue": 0.9, "slate_light": 0.8}


class Builder:
    """Собирает части в один меш: цвет = клетка палитры, вес = функция от координаты."""

    def __init__(self):
        self.verts, self.faces, self.cols, self.mats, self.weights = [], [], [], [], []

    def add(self, verts, faces, color, wfn, mat=0):
        """color: имя клетки или список имён по граням. wfn(Vector, i) -> {кость: вес}"""
        base = len(self.verts)
        for i, v in enumerate(verts):
            self.verts.append(Vector(v))
            self.weights.append(wfn(Vector(v), i))
        for k, f in enumerate(faces):
            self.faces.append([base + i for i in f])
            self.cols.append(color if isinstance(color, str) else color[k])
            self.mats.append(mat)

    def loft(self, rings, color, wfn, cap0=True, cap1=True, mat=0):
        """rings: список колец с равным числом точек, снизу вверх, против часовой."""
        n = len(rings[0])
        verts = [p for r in rings for p in r]
        faces = []
        for a in range(len(rings) - 1):
            for i in range(n):
                j = (i + 1) % n
                faces.append((a * n + i, a * n + j, (a + 1) * n + j, (a + 1) * n + i))
        if cap0:
            faces.append(tuple(reversed(range(n))))
        if cap1:
            faces.append(tuple(range((len(rings) - 1) * n, len(rings) * n)))
        self.add(verts, faces, color, wfn, mat)

    def mesh(self, name, height, bones, sharp_deg=None):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in self.verts], [], self.faces)
        uv = me.uv_layers.new(name="UVMap")
        grad = me.uv_layers.new(name="gradient")
        for p in me.polygons:
            p.use_smooth = True
            p.material_index = self.mats[p.index]
            u = pal_uv(self.cols[p.index])
            for li in p.loop_indices:
                co = me.vertices[me.loops[li].vertex_index].co
                uv.data[li].uv = u
                grad.data[li].uv = (0.5 + co.x / height, GRAD_V.get(self.cols[p.index], co.z / height))
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        for b in bones:
            ob.vertex_groups.new(name=b)
        for i, w in enumerate(self.weights):
            tot = sum(w.values())
            for b, x in w.items():
                if x > 0.001:
                    ob.vertex_groups[b].add([i], x / tot, "REPLACE")
        print("MESH", name, "tris", sum(len(p.vertices) - 2 for p in me.polygons), "verts", len(me.vertices))
        return ob


def rigid(b):
    return lambda v, i: {b: 1.0}


def ellipsoid(center, radii, seg, rings, rot=(0, 0, 0)):
    """Замкнутый эллипсоид; полюса по локальной Z."""
    M = Matrix.Translation(Vector(center)) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
    vs = [M @ Vector((0, 0, -radii[2]))]
    for r in range(1, rings):
        a = -math.pi / 2 + math.pi * r / rings
        for i in range(seg):
            b = 2 * math.pi * i / seg
            vs.append(M @ Vector((radii[0] * math.cos(a) * math.cos(b), radii[1] * math.cos(a) * math.sin(b), radii[2] * math.sin(a))))
    vs.append(M @ Vector((0, 0, radii[2])))
    fs = []
    for i in range(seg):
        j = (i + 1) % seg
        fs.append((0, 1 + j, 1 + i))
        for r in range(rings - 2):
            a = 1 + r * seg
            fs.append((a + i, a + j, a + seg + j, a + seg + i))
        t = 1 + (rings - 2) * seg
        fs.append((t + i, t + j, len(vs) - 1))
    return vs, fs


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.fps, sc.render.fps_base, sc.frame_start = FPS, 1.0, 0


def palette_material(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(PALETTE_PNG)
    tex.interpolation = "Closest"
    b = nt.nodes["Principled BSDF"]
    nt.links.new(tex.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.9
    return m


def emissive_material(name, color, strength):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Emission Color"].default_value = (*color, 1)
    b.inputs["Emission Strength"].default_value = strength
    return m


def new_action(arm, name):
    """Экшен со слотом объекта: без слота экспортёр glTF 4.5 его пропускает."""
    act = bpy.data.actions.new(name)
    slot = act.slots.new("OBJECT", arm.name)
    act.layers.new("Layer").strips.new(type="KEYFRAME").channelbag(slot, ensure=True)
    arm.animation_data.action = act
    arm.animation_data.action_slot = slot
    return act


def write_curve(act, path, index, group, keys, loop):
    """keys: [(кадр, значение[, 'arc'|'lin'])]. Ключи — только экстремумы; безье,
    на пиках касательная горизонтальна. 'arc' — дуга броска: у земли скорость ненулевая."""
    bag = act.layers[0].strips[0].channelbag(act.slots[0])
    fc = bag.fcurves.new(path, index=index)
    fc.group = bag.groups.get(group) or bag.groups.new(group)
    fc.keyframe_points.add(len(keys))
    for kp, k in zip(fc.keyframe_points, keys):
        kp.co = (k[0], k[1])
        kp.interpolation = "BEZIER"
        kp.handle_left_type = kp.handle_right_type = "AUTO_CLAMPED"
    if loop:
        fc.modifiers.new("CYCLES")
    fc.update()
    tags = [k[2] if len(k) > 2 else "" for k in keys]
    if any(tags):
        pts = fc.keyframe_points
        for kp in pts:
            kp.handle_left_type = kp.handle_right_type = "FREE"
        for a in range(len(pts) - 1):
            p, q = pts[a], pts[a + 1]
            dt, dv = q.co.x - p.co.x, q.co.y - p.co.y
            if tags[a] == "arc":        # взлёт: быстро -> медленно к пику
                p.handle_right = (p.co.x + dt / 3, p.co.y + dv * 2 / 3)
                q.handle_left = (q.co.x - dt / 3, q.co.y)
            elif tags[a + 1] == "arc":  # падение: от пика с ускорением
                p.handle_right = (p.co.x + dt / 3, p.co.y)
                q.handle_left = (q.co.x - dt / 3, q.co.y - dv * 2 / 3)
            elif tags[a] == "lin":          # отрезок до следующего ключа — прямая
                p.handle_right = (p.co.x + dt / 3, p.co.y + dv / 3)
                q.handle_left = (q.co.x - dt / 3, q.co.y - dv / 3)
    return fc


def finish_action(act, length, loop):
    act.use_fake_user = True
    act.use_frame_range = True
    act.frame_start, act.frame_end = 0, length
    act.use_cyclic = loop


def export(name, blend_name):
    blend = os.path.join(os.path.dirname(os.path.abspath(__file__)), blend_name)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=blend, relative_remap=True)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(CHAR_DIR, name + ".glb"), export_format="GLB", use_selection=False,
        export_yup=True, export_apply=False, export_texcoords=True, export_normals=True,
        export_materials="EXPORT", export_image_format="NONE",
        export_skins=True, export_def_bones=True, export_rest_position_armature=True,
        export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True,
        export_frame_range=False, export_anim_slide_to_zero=False,
        export_reset_pose_bones=True, export_anim_single_armature=True,
        export_optimize_animation_size=False)
    print("EXPORTED", name)


MATERIALS = '''"materials": {
"%s": {
"use_external/enabled": true,
"use_external/fallback_path": "res://assets/_master/MasterPalette.tres",
"use_external/path": "uid://c3gmswlr7otco"
}
}'''


def write_import(name, loops):
    """Настройки импорта Godot: циклы анимаций. UID и путь прежнего файла сохраняются."""
    p = os.path.join(CHAR_DIR, name + ".glb.import")
    src = p if os.path.exists(p) else os.path.join(CHAR_DIR, "GogoRunt.glb.import")
    text = open(src, encoding="utf-8").read()
    if src != p:
        text = "\n".join(l for l in text.split("\n") if not l.startswith(("uid=", "path=", "dest_files=")))
        text = text.replace("GogoRunt", name)
    a = text.index("_subresources=")
    b = text.find("\ngltf/", a)
    anims = ",\n".join('"%s": {\n"settings/loop_mode": 1\n}' % n for n in loops)
    text = text[:a] + '_subresources={\n"animations": {\n' + anims + "\n},\n" + MATERIALS % (name + "_palette") + "\n}" + (text[b:] if b > 0 else "\n")
    open(p, "w", encoding="utf-8", newline="\n").write(text)


# ---------------------------------------------------------------- прореживание чужих кривых
def _hermite_rows(times, frames, loop):
    """Матрица: значения и касательные в ключах -> значения на кадрах."""
    import numpy as np
    n = len(times)
    A = np.zeros((len(frames), 2 * n))
    for r, f in enumerate(frames):
        k = max(i for i in range(n - 1) if times[i] <= f)
        d = times[k + 1] - times[k]
        t = (f - times[k]) / d
        A[r, k] += 2 * t**3 - 3 * t**2 + 1
        A[r, k + 1] += -2 * t**3 + 3 * t**2
        A[r, n + k] += d * (t**3 - 2 * t**2 + t)
        A[r, n + k + 1] += d * (t**3 - t**2)
    if loop:  # последний ключ = первый: бесшовно и по значению, и по скорости
        A[:, 0] += A[:, n - 1]
        A[:, n] += A[:, 2 * n - 1]
        A = np.delete(A, [n - 1, 2 * n - 1], axis=1)
    return A


def sparse_fit(samples, loop, inner):
    """samples: [кадр][канал]. Ищет до `inner` кадров-поз между краями с наименьшей ошибкой.
    -> (кадры, значения[ключ][канал], касательные[ключ][канал], СКО)"""
    import numpy as np
    Y = np.asarray(samples, float)
    F = list(range(len(Y)))

    def solve(ts):
        A = _hermite_rows(ts, F, loop)
        X, *_ = np.linalg.lstsq(A, Y, rcond=None)
        return X, float(np.sqrt(((A @ X - Y) ** 2).mean()))
    ts = [0, F[-1]]
    for _ in range(inner):
        ts = sorted(min(((solve(sorted(ts + [c]))[1], c) for c in F if all(abs(c - t) > 1 for t in ts)))[1:] + tuple(ts))
        for i in range(1, len(ts) - 1):
            best = min((solve(ts[:i] + [c] + ts[i + 1:])[1], c) for c in range(ts[i - 1] + 2, ts[i + 1] - 1))
            ts[i] = best[1]
    X, err = solve(ts)
    n = len(ts)
    if loop:
        V, T = X[:n - 1], X[n - 1:]
        V, T = np.vstack([V, V[:1]]), np.vstack([T, T[:1]])
    else:
        V, T = X[:n], X[n:]
    return ts, V, T, err


def write_hermite(act, path, index, group, times, vals, tans, scale=1.0):
    bag = act.layers[0].strips[0].channelbag(act.slots[0])
    fc = bag.fcurves.new(path, index=index)
    fc.group = bag.groups.get(group) or bag.groups.new(group)
    fc.keyframe_points.add(len(times))
    for i, kp in enumerate(fc.keyframe_points):
        kp.co = (times[i] * scale, vals[i])
        kp.interpolation = "BEZIER"
        kp.handle_left_type = kp.handle_right_type = "FREE"
        a = (times[i] - times[i - 1]) / 3 if i else 1.0
        b = (times[i + 1] - times[i]) / 3 if i < len(times) - 1 else 1.0
        kp.handle_left = ((times[i] - a) * scale, vals[i] - tans[i] * a)
        kp.handle_right = ((times[i] + b) * scale, vals[i] + tans[i] * b)
        kp.handle_left_type = kp.handle_right_type = "ALIGNED"
