"""Рисует следы: подошва Тико (снята снизу с модели), лапа Гоголайца, пятна слизня. Запуск: python tools/gen_footprints.py"""
import json
import os
import struct

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "vfx", "footprints")
S = 512
COLOR = (38, 28, 30)


def save(name, shapes):
    mask = Image.new("L", (S, S), 0)
    draw = ImageDraw.Draw(mask)
    for box in shapes:
        draw.ellipse([v * S for v in box], fill=255)
    write(name, mask.filter(ImageFilter.GaussianBlur(S * 0.018)))


def write(name, mask):
    mask = mask.resize((128, 128), Image.LANCZOS)
    image = Image.new("RGBA", (128, 128), COLOR + (0,))
    image.putalpha(mask)
    image.save(os.path.join(OUT, name))


HERO = os.path.join(os.path.dirname(__file__), "..", "assets", "models", "characters", "character.glb")
SOLE_HEIGHT = 0.03


def boot():
    """Контур левой подошвы из character.glb. Печатает размер стопы: он нужен в SIZES у footprints.gd"""
    data = open(HERO, "rb").read()
    head = struct.unpack("<I", data[12:16])[0]
    gltf, blob = json.loads(data[20:20 + head]), data[28 + head:]
    types = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8}
    sizes = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

    def read(index):
        accessor = gltf["accessors"][index]
        view = gltf["bufferViews"][accessor["bufferView"]]
        width = sizes[accessor["type"]]
        start = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        return np.frombuffer(blob, types[accessor["componentType"]], width * accessor["count"], start).reshape(-1, width)

    part = gltf["meshes"][0]["primitives"][0]
    bones = [gltf["nodes"][i]["name"] for i in gltf["skins"][0]["joints"]]
    foot = [bones.index("foot.l"), bones.index("toes_01.l")]
    points = read(part["attributes"]["POSITION"])
    weight = (read(part["attributes"]["WEIGHTS_0"]) * np.isin(read(part["attributes"]["JOINTS_0"]), foot)).sum(1)
    sole = (weight > 0.5) & (points[:, 1] < SOLE_HEIGHT)
    faces = read(part["indices"]).reshape(-1, 3)
    faces = faces[sole[faces].all(1)]
    low, high = points[sole].min(0), points[sole].max(0)
    print("BOOT size", high[0] - low[0], high[2] - low[2], "faces", len(faces))
    mask = Image.new("L", (S, S), 0)
    draw = ImageDraw.Draw(mask)
    # Снизу левая стопа видна зеркально, а на земле она остаётся как сверху: +X модели — влево
    place = lambda v: (S * (0.94 - 0.88 * (v[0] - low[0]) / (high[0] - low[0])), S * (0.94 - 0.88 * (v[2] - low[2]) / (high[2] - low[2])))
    for face in faces:
        draw.polygon([place(points[i]) for i in face], fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(S * 0.03)).point(lambda v: min(255, max(0, (v - 90) * 3)))
    mask = mask.filter(ImageFilter.GaussianBlur(S * 0.012))
    write("boot.png", mask)
    write("boot_right.png", mask.transpose(Image.FLIP_LEFT_RIGHT))


# Верх картинки — вперёд
boot()
save("paw.png", [(0.22, 0.38, 0.78, 0.92), (0.10, 0.16, 0.32, 0.42), (0.38, 0.05, 0.62, 0.34), (0.68, 0.16, 0.90, 0.42)])
save("blob.png", [(0.10, 0.16, 0.90, 0.86), (0.04, 0.60, 0.22, 0.78), (0.76, 0.08, 0.92, 0.22)])
