"""Чинит задранные носки в экспорте героя. Анимации в character.glb были сняты со старой
версии рига: ступня повёрнута на ~15° вверх, щиколотка выше на ~2 см. В character.blend всё ровно,
после свежего экспорта из Блендера скрипт не нужен (ровную стойку он не меняет).
Запуск: python tools/blender/fix_hero_feet.py <вход.glb> <выход.glb>"""
import json
import struct
import sys

import numpy as np

CLIPS = ["Boy_idle", "Boy_walk", "Boy_run", "Boy_stopping", "Boy_hit", "Boy_death", "Boy_jump_start", "Boy_jump_mid",
         "Boy_jump_end", "Boy_roll", "Boy_roll_loop", "Boy_roll_crouch", "Boy_roll_crouch_loop"]
FPS = 30
SHIFT = np.array([0.0, 0.035, 0.003])  # смещение щиколотки в осях ступни, снято с character.blend


def mat(q):
    x, y, z, w = q / np.linalg.norm(q)
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def quat(m):
    k = np.array([[m[0, 0] - m[1, 1] - m[2, 2], 0, 0, 0], [m[0, 1] + m[1, 0], m[1, 1] - m[0, 0] - m[2, 2], 0, 0],
                  [m[0, 2] + m[2, 0], m[1, 2] + m[2, 1], m[2, 2] - m[0, 0] - m[1, 1], 0],
                  [m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1], np.trace(m)]]) / 3
    return np.linalg.eigh(k)[1][:, -1]


def orth(m):
    u, _, v = np.linalg.svd(m[:3, :3])
    return u @ v


def swing(a, b):
    """Кратчайший поворот направления a в b"""
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    v, c = np.cross(a, b), a @ b
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)


data = open(sys.argv[1], "rb").read()
n = struct.unpack("<I", data[12:16])[0]
gltf, blob = json.loads(data[20:20 + n]), bytearray(data[28 + n:])
nodes = gltf["nodes"]
parent = {c: i for i, nd in enumerate(nodes) for c in nd.get("children", [])}
ids = {nd["name"]: i for i, nd in enumerate(nodes)}
DEFAULT = {"translation": [0, 0, 0], "rotation": [0, 0, 0, 1], "scale": [1, 1, 1]}


def read(i):
    a = gltf["accessors"][i]
    v = gltf["bufferViews"][a["bufferView"]]
    size = {"SCALAR": 1, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
    return np.frombuffer(blob, "<f4", a["count"] * size, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, size).astype(float)


def write(values, bounds=False):
    values = np.asarray(values, "<f4")
    while len(blob) % 4:
        blob.append(0)
    gltf["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": values.nbytes})
    blob.extend(values.tobytes())
    a = {"bufferView": len(gltf["bufferViews"]) - 1, "componentType": 5126, "count": len(values), "type": {1: "SCALAR", 3: "VEC3", 4: "VEC4"}[values.shape[1]]}
    if bounds:
        a["min"], a["max"] = values.min(0).tolist(), values.max(0).tolist()
    gltf["accessors"].append(a)
    return len(gltf["accessors"]) - 1


bind = gltf["skins"][0]
rest = {nodes[j]["name"]: np.linalg.inv(m.reshape(4, 4).T) for j, m in zip(bind["joints"], read(bind["inverseBindMatrices"]))}


class Clip:
    def __init__(self, anim):
        self.anim, self.tracks = anim, {}
        for c in anim["channels"]:
            s = anim["samplers"][c["sampler"]]
            self.tracks[(c["target"]["node"], c["target"]["path"])] = (read(s["input"])[:, 0], read(s["output"]))
        self.length = max(t[-1] for t, _ in self.tracks.values())

    def value(self, i, path, t):
        if (i, path) not in self.tracks:
            return np.array(nodes[i].get(path, DEFAULT[path]), float)
        times, vals = self.tracks[(i, path)]
        k = np.searchsorted(times, t - 1e-4)
        if k == 0 or k >= len(times):
            return vals[min(k, len(times) - 1)]
        u = min((t - times[k - 1]) / (times[k] - times[k - 1]), 1.0)
        a, b = vals[k - 1], vals[k]
        if path == "rotation" and a @ b < 0:
            b = -b
        v = a + (b - a) * u
        return v / np.linalg.norm(v) if path == "rotation" else v

    def world(self, i, t):
        m = np.eye(4)
        m[:3, :3] = mat(self.value(i, "rotation", t)) * self.value(i, "scale", t)
        m[:3, 3] = self.value(i, "translation", t)
        return self.world(parent[i], t) @ m if i in parent else m


clips = {a["name"]: Clip(a) for a in gltf["animations"]}


def pitch(m):
    d = orth(m)[:, 1]
    return np.degrees(np.arcsin(np.clip(d[1], -1, 1)))


excess = pitch(clips["Boy_idle"].world(ids["foot.l"], 0.0)) - pitch(rest["foot.l"])
print("Лишний наклон ступни в стойке: %.1f°" % excess)
if excess < 3:
    sys.exit("Ступни уже ровные, менять нечего")
a = np.radians(excess)
FIX = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])

for name in CLIPS:
    if name not in clips:
        continue
    clip = clips[name]
    times = np.arange(int(round(clip.length * FPS)) + 1) / FPS
    for side in "lr":
        hip, knee, foot = (ids[b + side] for b in ("thigh_stretch.", "leg_stretch.", "foot."))
        keys = {(hip, "rotation"): [], (knee, "rotation"): [], (foot, "rotation"): [], (foot, "translation"): []}
        for t in times:
            base, th, sh, ft = clip.world(parent[hip], t), clip.world(hip, t), clip.world(knee, t), clip.world(foot, t)
            target = ft[:3, 3] + orth(ft) @ SHIFT
            foot_rot = orth(ft) @ FIX
            h, k = th[:3, 3], sh[:3, 3]
            up, low = np.linalg.norm(k - h), np.linalg.norm(ft[:3, 3] - k)
            reach = np.linalg.norm(target - h)
            axis = (target - h) / reach
            reach = np.clip(reach, abs(up - low) + 1e-3, up + low - 1e-4)
            pole = (k - h) - axis * ((k - h) @ axis)
            if np.linalg.norm(pole) < 1e-3:
                pole = np.array([0, 0, 1.0]) - axis * axis[2]
            pole /= np.linalg.norm(pole)
            along = (up * up - low * low + reach * reach) / (2 * reach)
            new_knee = h + axis * along + pole * np.sqrt(max(up * up - along * along, 0))
            r1 = swing(k - h, new_knee - h)
            thigh = th.copy()
            thigh[:3, :3] = r1 @ th[:3, :3]
            shin = r1 @ sh[:3, :3]
            r2 = swing(r1 @ (ft[:3, 3] - k), target - new_knee)
            shin4 = np.eye(4)
            shin4[:3, :3], shin4[:3, 3] = r2 @ shin, new_knee
            keys[(hip, "rotation")].append(quat(orth(base).T @ orth(thigh)))
            keys[(knee, "rotation")].append(quat(orth(thigh).T @ orth(shin4)))
            keys[(foot, "rotation")].append(quat(orth(shin4).T @ foot_rot))
            keys[(foot, "translation")].append((np.linalg.inv(shin4) @ np.r_[target, 1])[:3])
        stamp = write(times[:, None], True)
        for (node, path), vals in keys.items():
            vals = np.array(vals)
            if path == "rotation":
                for i in range(1, len(vals)):
                    if vals[i] @ vals[i - 1] < 0:
                        vals[i] *= -1
            clip.anim["samplers"].append({"input": stamp, "output": write(vals), "interpolation": "LINEAR"})
            channel = next((c for c in clip.anim["channels"] if c["target"] == {"node": node, "path": path}), None)
            if channel is None:
                channel = {"target": {"node": node, "path": path}}
                clip.anim["channels"].append(channel)
            channel["sampler"] = len(clip.anim["samplers"]) - 1

while len(blob) % 4:
    blob.append(0)
gltf["buffers"][0]["byteLength"] = len(blob)
text = json.dumps(gltf, separators=(",", ":"), ensure_ascii=False).encode()
text += b" " * (-len(text) % 4)
with open(sys.argv[2], "wb") as f:
    f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)))
    f.write(struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(blob), b"BIN\0") + blob)
print("Готово:", sys.argv[2])
