"""Иконка парения для дневника: раскрытый плащ и два порыва ветра. Круг и мазки — как у gen_lantern_icon.py."""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

D = "assets/ui/diary/"
K = 4
N = 216
rng = np.random.default_rng(7)

# Круг берём у двойного прыжка: светлый знак закрашиваем цветом круга
card = np.asarray(Image.open(D + "double_jump.png").convert("RGBA")).astype(float)
bright = card[..., :3].max(-1) > 82
grow = np.asarray(Image.fromarray(bright).convert("L").filter(ImageFilter.MaxFilter(9))) > 0
inside = np.hypot(*(np.mgrid[:N, :N] - N / 2)) < 78
fill = grow & inside
base = np.median(card[inside & ~grow], axis=0)
card[fill] = base
soft = np.asarray(Image.fromarray(card.astype("uint8")).filter(ImageFilter.GaussianBlur(3)))
card[fill] = soft[fill]
out = Image.fromarray(card.astype("uint8")).resize((N * K, N * K), Image.LANCZOS)

ink = Image.new("L", out.size, 0)


def stroke(points, width):
    """Мазок: пучок волосков, к концу часть из них обрывается"""
    draw = ImageDraw.Draw(ink)
    p = np.array(points, float) * K
    seg = np.hypot(*np.diff(p, axis=0).T)
    at = np.r_[0, seg.cumsum()] / seg.sum()
    t = np.linspace(0, 1, 90)
    line = np.stack([np.interp(t, at, p[:, i]) for i in (0, 1)], 1)
    side = np.gradient(line, axis=0)
    side = np.stack([-side[:, 1], side[:, 0]], 1) / np.maximum(np.hypot(*side.T), 1e-6)[:, None]
    for off in np.linspace(-0.5, 0.5, 26):
        end = int(90 * (1 - 0.13 * rng.random() ** 2))
        start = int(5 * rng.random() ** 2)
        hair = line[start:end] + side[start:end] * off * width * K
        draw.line([tuple(q) for q in hair], fill=255, width=int(width * K / 13))


arc = lambda cx, cy, rx, ry, a, b: [(cx + rx * np.cos(x), cy + ry * np.sin(x)) for x in np.linspace(np.radians(a), np.radians(b), 24)]
stroke(arc(108, 104, 50, 40, 190, 350), 15)  # купол плаща
stroke(arc(83, 98, 25, 15, 180, 350), 7)     # фестоны снизу
stroke(arc(133, 98, 25, 15, 190, 360), 7)
stroke([(108, 66), (108, 124)], 8)           # фигурка
stroke([(108, 122), (99, 140)], 6)
stroke([(108, 122), (118, 140)], 6)
stroke([(66, 134), (74, 128), (84, 134)], 5) # ветер
stroke([(132, 134), (142, 128), (152, 134)], 5)
out.paste((226, 218, 202, 255), mask=ink.filter(ImageFilter.GaussianBlur(1)))
out.resize((N, N), Image.LANCZOS).save(D + "glide.png")
