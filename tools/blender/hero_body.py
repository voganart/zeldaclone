"""Готовит тело героя под новую голову: убирает из character.glb старые голову, волосы и лицо
и добавляет блендшейп cape_flap: накидка на спине отгибается козырьком, под который заходит плащ. Без плаща она прилегает к спине.
Анимации, кости и число вершин не меняются.
  python tools/blender/hero_body.py [исходник.glb] [выход.glb]
Исходник — docs/design/hero_variants/character_old_head.glb (герой со старой головой)."""
import json
import os
import struct
import sys

import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "docs/design/hero_variants/character_old_head.glb")
OUT = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "assets/models/characters/character.glb")
HEAD_FROM = 1.13  # Куски, которые целиком выше, — голова, волосы, уши и лицо
SCARF = (5, 8)
# Точка накидки -> куда её отогнуть (правая половина, левая зеркально); Y вверх, спина в -Z
FLAP = {(0.0, 0.87, -0.26): (0.0, 0.885, -0.375), (0.16, 0.96, -0.24): (0.20, 0.925, -0.345), (0.24, 1.08, -0.15): (0.295, 1.035, -0.205),
        (0.0, 1.03, -0.28): (0.0, 1.050, -0.315), (0.14, 1.10, -0.23): (0.165, 1.090, -0.270), (0.25, 1.09, -0.01): (0.275, 1.075, -0.02)}
# Та же точка -> глубина Z без плаща: край лежит на спине с зазором около 2 см
FIT = {(0.0, 0.87, -0.26): -0.237, (0.16, 0.96, -0.24): -0.226, (0.0, 1.03, -0.28): -0.247, (0.14, 1.10, -0.23): -0.207}
TYPES = {5123: np.uint16, 5125: np.uint32, 5126: np.float32}
SIZES = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

raw = bytearray(open(SRC, "rb").read())
size = struct.unpack_from("<I", raw, 12)[0]
doc = json.loads(raw[20:20 + size])
start = 20 + size + 8
prim = doc["meshes"][0]["primitives"][0]


def view(index):
    a = doc["accessors"][index]
    v = doc["bufferViews"][a["bufferView"]]
    n = SIZES[a["type"]]
    return np.frombuffer(raw, TYPES[a["componentType"]], a["count"] * n, start + v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, n)


pos, nor, uv = (view(prim["attributes"][k]) for k in ("POSITION", "NORMAL", "TEXCOORD_0"))
tris = view(prim["indices"]).reshape(-1, 3)
ids = {}
weld = np.array([ids.setdefault(tuple(np.round(p, 4)), len(ids)) for p in pos])
parent = list(range(len(ids)))


def find(x):
    while parent[x] != x:
        x = parent[x]
    return x


for a, b, c in weld[tris]:
    parent[find(b)] = find(a)
    parent[find(c)] = find(a)
part = np.array([find(weld[t[0]]) for t in tris])
removed = 0
for k in set(part):
    if pos[tris[part == k].ravel()][:, 1].min() > HEAD_FROM:
        tris[part == k] = tris[part == k][:, :1]  # Треугольник схлопнут в точку: размер файла прежний
        removed += 1

cell = np.floor(uv * 1024 / [51.7, 51.8]).astype(int)
scarf = np.where((cell[:, 0] == SCARF[0]) & (cell[:, 1] == SCARF[1]) & (pos[:, 1] > 0.8))[0]
moved = 0
flat_pos, flat_nor = pos.copy(), nor.copy()
for i in scarf:
    for old, depth in FIT.items():
        if np.abs(np.array([abs(pos[i][0]), pos[i][1], pos[i][2]]) - old).max() < 0.0075:
            flat_pos[i][2] = depth
for i in scarf:
    p = pos[i].copy()
    for old, new in FLAP.items():
        if np.abs(np.array([abs(p[0]), p[1], p[2]]) - old).max() < 0.0075:
            pos[i] = [np.sign(p[0]) * new[0] if old[0] else p[0], new[1], new[2]]
            moved += 1
inside = np.isin(tris, scarf).all(axis=1) & (tris[:, 0] != tris[:, 1])
total = {}
keys = {i: (weld[i], tuple(np.round(nor[i], 2))) for i in scarf}
for t in tris[inside]:
    n = np.cross(pos[t[1]] - pos[t[0]], pos[t[2]] - pos[t[0]])
    for i in t:
        total[keys[i]] = total.get(keys[i], 0) + n
for i in scarf:
    n = total.get(keys[i])
    if n is not None and np.linalg.norm(n) > 1e-9:
        nor[i] = n / np.linalg.norm(n)
lift = [(pos - flat_pos).astype(np.float32), (nor - flat_nor).astype(np.float32)]
pos[:], nor[:] = flat_pos, flat_nor
body = bytes(raw[start:start + doc["buffers"][0]["byteLength"]])
target = {}
for name, delta in zip(("POSITION", "NORMAL"), lift):
    body += b"\0" * (-len(body) % 4)
    doc["bufferViews"].append({"buffer": 0, "byteOffset": len(body), "byteLength": delta.nbytes})
    accessor = {"bufferView": len(doc["bufferViews"]) - 1, "componentType": 5126, "count": len(delta), "type": "VEC3"}
    if name == "POSITION":
        accessor.update(min=delta.min(0).tolist(), max=delta.max(0).tolist())
    doc["accessors"].append(accessor)
    target[name] = len(doc["accessors"]) - 1
    body += delta.tobytes()
prim["targets"] = [target]
doc["meshes"][0].update(weights=[0.0], extras={"targetNames": ["cape_flap"]})
doc["buffers"][0]["byteLength"] = len(body)
head = json.dumps(doc, ensure_ascii=False, separators=(",", ":")).encode()
head += b" " * (-len(head) % 4)
body += b"\0" * (-len(body) % 4)
with open(OUT, "wb") as out:
    out.write(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(body)))
    out.write(struct.pack("<I4s", len(head), b"JSON") + head + struct.pack("<I4s", len(body), b"BIN\0") + body)
print("убрано кусков", removed, "отогнуто вершин", moved)
