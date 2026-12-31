# Плотная сетка из tools/comfyui/image_to_3d.py -> tools/blender/guinea_pig_raw/<имя>.npz: длина 1, лапы на нуле, нос к -Y.
#   blender -b --factory-startup -P tools/blender/gen_guinea_pig_raw.py -- форма.glb smooth [форма.glb curl@90 ...]
# curl@90 — довернуть, если форма легла боком. "гладкая.glb+лохматая.glb tuft" — от второй взять только хохолок.
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
args = sys.argv[sys.argv.index("--") + 1:]
os.makedirs(os.path.join(HERE, "guinea_pig_raw"), exist_ok=True)


def load(path, turn=0):
    bpy.ops.import_scene.gltf(filepath=path)
    ob = bpy.context.selected_objects[0]
    ob = next(o for o in [ob, *ob.children_recursive] if o.type == "MESH")
    ob.data.transform(Matrix.Rotation(math.radians(turn), 4, "Z") @ ob.matrix_world)
    ob.parent = None
    ob.matrix_world.identity()
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    left, parts = set(bm.verts), []
    while left:                                                 # оставить самый большой кусок
        stack = [left.pop()]
        part = set(stack)
        while stack:
            for e in stack.pop().link_edges:
                for w in e.verts:
                    if w in left:
                        left.discard(w)
                        part.add(w)
                        stack.append(w)
        parts.append(part)
    parts.sort(key=len, reverse=True)
    bmesh.ops.delete(bm, geom=[v for p in parts[1:] for v in p], context="VERTS")
    xs, ys, zs = zip(*(v.co for v in bm.verts))
    k = 1 / (max(ys) - min(ys))
    low = Vector(((max(xs) + min(xs)) / 2, max(ys), min(zs)))
    for v in bm.verts:
        v.co = (v.co - low) * k
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def remesh(ob, size):
    bpy.context.view_layer.objects.active = ob
    r = ob.modifiers.new("r", "REMESH")                          # ровная закрытая сетка: иначе упрощение рвёт пряди
    r.mode = "VOXEL"
    r.voxel_size = size
    bpy.ops.object.modifier_apply(modifier="r")


for path, name in zip(args[::2], args[1::2]):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    name, _, turn = name.partition("@")
    path, _, crest = path.partition("+")
    ob = load(path, float(turn or 0))
    if crest:
        top = load(crest)
        remesh(top, .0043)
        bm = bmesh.new()
        bm.from_mesh(top.data)
        for co, no in (((.088, 0, 0), (1, 0, 0)), ((-.088, 0, 0), (-1, 0, 0)), ((0, -.86, .505), (0, .16, -1)), ((0, -.47, 0), (0, 1, 0))):
            cut = bmesh.ops.bisect_plane(bm, geom=[*bm.verts, *bm.edges, *bm.faces], plane_co=co, plane_no=no, clear_outer=True)
            bmesh.ops.holes_fill(bm, edges=[e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)])
        bmesh.ops.translate(bm, verts=bm.verts, vec=(0, 0, -.006))
        bm.to_mesh(top.data)
        bm.free()
        bpy.ops.object.select_all(action="DESELECT")
        top.select_set(True)
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.join()
    remesh(ob, .0043)
    ob.modifiers.new("t", "TRIANGULATE")
    bpy.ops.object.modifier_apply(modifier="t")
    me = ob.data
    v = np.empty(len(me.vertices) * 3, "f4")
    me.vertices.foreach_get("co", v)
    v = v.reshape(-1, 3)
    f = np.empty(len(me.polygons) * 3, "i4")
    me.polygons.foreach_get("vertices", f)
    np.savez_compressed(os.path.join(HERE, "guinea_pig_raw", name + ".npz"), v=np.round(v * 30000).astype("i2"), f=f.reshape(-1, 3))
    print("RAW", name, "verts", len(v), "height", v[:, 2].max(), "width", np.ptp(v[:, 0]))
