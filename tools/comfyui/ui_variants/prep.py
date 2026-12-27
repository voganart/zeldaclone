"""Сырые картинки из ComfyUI -> сжатые вырезанные элементы в src/.   python prep.py <папка raw>"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image
import edit
from common import SRC

RAW = Path(sys.argv[1] if len(sys.argv) > 1 else "raw"); SRC.mkdir(exist_ok=True)


def crop(im, pad=6):
    a = np.asarray(im)[..., 3] > 12
    ys, xs = np.where(a.any(1))[0], np.where(a.any(0))[0]
    return im.crop((max(xs[0] - pad, 0), max(ys[0] - pad, 0), xs[-1] + pad, ys[-1] + pad))


def save(im, name, size):
    im = crop(im); im.thumbnail((size, size), Image.LANCZOS); im.save(SRC / f"{name}.webp", quality=88)


def ink(im, lo=0.04):
    """Белая бумага -> прозрачность, цвет краски восстановлен."""
    f = np.asarray(im.convert("RGB"), float) / 255
    a = np.clip((1 - f.min(-1) - lo) / (1 - lo), 0, 1)
    c = np.where(a[..., None] > .01, (f - (1 - a[..., None])) / np.maximum(a[..., None], .01), 0)
    return Image.fromarray((np.dstack([np.clip(c, 0, 1), a]) * 255).astype("uint8"), "RGBA")


def matte(name):
    out = RAW / f"{name}_cut.png"
    if not out.exists():
        edit.matte(RAW / f"{name}.png", out)
    return Image.open(out)


if __name__ == "__main__":
    for n in ("bg_calm", "bg_lake", "bg_shore", "bg_night"):
        if (RAW / f"{n}.png").exists(): Image.open(RAW / f"{n}.png").convert("RGB").save(SRC / f"{n}.jpg", quality=90)
    for n in ("b_stroke", "b_blot"):
        save(ink(Image.open(RAW / f"{n}.png")), n, 1100)
    names = ["roll", "jump", "dash", "slam", "eye", "eye_off"]
    for k in "bc":
        g = Image.open(RAW / f"{k}_glyphs.png").convert("RGB")
        if k == "c":
            f = np.asarray(g, float); a = np.clip((f.max(-1) - 14) / 40, 0, 1) * 255
            g = Image.fromarray(np.dstack([f, a]).astype("uint8"), "RGBA")
        else:
            g = ink(g)
        for i, n in enumerate(names):
            x, y = i % 3 * 512, i // 3 * 512
            save(g.crop((x, y, x + 512, y + 512)), f"{k}_g_{n}", 256)
    sm, gd = Image.open(RAW / "b_sunmoon.png"), Image.open(RAW / "b_goods.png")
    save(ink(sm.crop((768, 0, 1536, 1024))), "b_moon", 300)
    save(ink(Image.open(RAW / "b_sun.png")), "b_sun", 300)
    for i, n in enumerate(("heart", "fist", "feather")):
        save(ink(gd.crop((i * 512, 0, i * 512 + 512, 512))), "b_goods_" + n, 400)
    if not (RAW / "b_sword.png").exists():
        Image.open(RAW / "b_weapons.png").crop((0, 0, 768, 1024)).save(RAW / "b_sword.png")
    for n, s in dict(b_sword=600, b_heart=400, b_vabo=500, b_mace=600, b_stone=600, b_trader=1100, b_paper=1920,
                     c_amulet=1000, c_socket=500, c_heart=400, c_crystal=500, c_sword=700, c_mechanism=1200, c_merchant=1200, a_crystal=1200).items():
        if (RAW / f"{n}.png").exists():
            im = matte(n)
            if n == "c_mechanism":  # диск сплошной: закрыть дыры маски
                from scipy import ndimage as nd
                a = nd.binary_fill_holes(nd.binary_closing(np.asarray(im)[..., 3] > 127, iterations=3))
                im.putalpha(Image.fromarray((nd.gaussian_filter(a.astype(float), 1) * 255).astype("uint8")))
            save(im, n, s)
