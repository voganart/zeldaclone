"""Пиранья: круглая зубастая рыбка. Два меша: Body и Jaw (ось челюсти — её начало координат).
Нос смотрит в -Y (в Godot +Z). Запуск: blender -b -P tools/blender/gen_piranha.py"""
import math
import os
import sys

import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gogo_common import ROOT, ellipsoid, reset_scene  # noqa: E402

OUT = os.path.join(ROOT, "assets", "models", "characters", "piranha", "Piranha.glb")
BACK, SIDE, BELLY = (0.05, 0.16, 0.27), (0.10, 0.36, 0.46), (0.95, 0.27, 0.12)
FIN, TOOTH, MOUTH = (0.80, 0.16, 0.10), (1.0, 0.96, 0.84), (0.33, 0.03, 0.07)
EYE, PUPIL = (1.0, 0.86, 0.20), (0.03, 0.02, 0.04)
HINGE = Vector((0, -0.05, -0.05))


class Part:
    def __init__(self):
        self.v, self.f, self.c = [], [], []

    def add(self, vs, fs, col):
        b = len(self.v)
        self.v += [Vector(x) for x in vs]
        for f in fs:
            self.f.append([b + i for i in f])
            mid = sum((Vector(vs[i]) for i in f), Vector()) / len(f)
            self.c.append(col(mid) if callable(col) else col)

    def cone(self, base, tip, r, col, n=4):
        base, tip = Vector(base), Vector(tip)
        z = (tip - base).normalized()
        x = z.orthogonal().normalized()
        y = z.cross(x)
        vs = [base + (x * math.cos(2 * math.pi * i / n) + y * math.sin(2 * math.pi * i / n)) * r for i in range(n)] + [tip]
        self.add(vs, [(i, (i + 1) % n, n) for i in range(n)] + [tuple(reversed(range(n)))], col)

    def fin(self, pts, thick, col):
        """Плоский плавник: контур в плоскости YZ, толщина по X."""
        n = len(pts)
        vs = [(-thick, y, z) for y, z in pts] + [(thick, y, z) for y, z in pts]
        fs = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))]
        fs += [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
        self.add(vs, fs, col)

    def build(self, name, origin=Vector()):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v - origin) for v in self.v], [], self.f)
        ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        for p in me.polygons:
            p.use_smooth = True
            for li in p.loop_indices:
                ca.data[li].color = (*self.c[p.index], 1)
        me.set_sharp_from_angle(angle=math.radians(50))
        ob = bpy.data.objects.new(name, me)
        ob.location = origin
        bpy.context.scene.collection.objects.link(ob)
        ob.data.materials.append(MAT)
        return ob


reset_scene()
MAT = bpy.data.materials.new("Piranha")

skin = lambda p: BELLY if p.z < -0.05 else (SIDE if p.z < 0.09 else BACK)
body = Part()
vs, fs = ellipsoid((0, 0.03, 0.03), (0.155, 0.25, 0.20), 14, 10)
# Нижний передний угол срезан под челюсть
vs = [Vector((v.x, v.y, max(v.z, -0.02 - 0.55 * max(v.y + 0.05, 0))) if v.y < 0.02 else v) for v in vs]
body.add(vs, fs, lambda p: MOUTH if (p.z < -0.005 and p.y < -0.02) else skin(p))
for s in (-1, 1):
    e, f = ellipsoid((s * 0.115, -0.10, 0.10), (0.05, 0.058, 0.058), 10, 7)
    body.add(e, f, EYE)
    e, f = ellipsoid((s * 0.15, -0.125, 0.095), (0.022, 0.026, 0.032), 8, 5)
    body.add(e, f, PUPIL)
    # Злая бровь
    M = Matrix.Translation((s * 0.125, -0.11, 0.155)) @ Euler((math.radians(24), math.radians(-s * 14), 0)).to_matrix().to_4x4()
    b = [M @ Vector((x * 0.05, y * 0.075, z * 0.018)) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
    body.add(b, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], BACK)
    # Боковой плавник
    body.add([(s * 0.14, 0.02, -0.03), (s * 0.15, 0.10, 0.0), (s * 0.27, 0.15, -0.09), (s * 0.14, 0.06, -0.035)],
             [(0, 1, 2), (2, 1, 0), (0, 2, 3), (3, 2, 0)], FIN)
for i in range(7):  # Верхние зубы по дуге
    a = math.radians(-66 + 22 * i)
    x, y = 0.115 * math.sin(a), -0.015 - 0.165 * math.cos(a)
    body.cone((x, y, 0.0), (x * 1.02, y * 1.03, -0.062), 0.021, TOOTH)
body.fin([(-0.06, 0.20), (0.02, 0.33), (0.10, 0.30), (0.17, 0.17), (0.05, 0.17)], 0.014, FIN)
body.fin([(0.24, 0.05), (0.42, 0.22), (0.38, 0.04), (0.43, -0.13), (0.24, 0.0)], 0.016, FIN)
body.build("Body")

jaw = Part()
vs, fs = ellipsoid((0, -0.09, -0.055), (0.135, 0.165, 0.10), 14, 8)
vs = [Vector((v.x, v.y, min(v.z, -0.045))) for v in vs]
jaw.add(vs, fs, lambda p: MOUTH if p.z > -0.052 else BELLY)
for i in range(6):
    a = math.radians(-60 + 24 * i)
    x, y = 0.115 * math.sin(a), -0.075 - 0.145 * math.cos(a)
    jaw.cone((x, y, -0.05), (x, y * 1.03, 0.03), 0.022, TOOTH)
jaw.build("Jaw", HINGE)

bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_vertex_color="ACTIVE", export_all_vertex_colors=True, export_materials="EXPORT")
print("PIRANHA", {o.name: len(o.data.polygons) for o in bpy.data.objects})
