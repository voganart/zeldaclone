"""Иконка меча для дневника: мазки кисти на том же круге, что у остальных способностей."""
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


stroke([(76, 140), (140, 72)], 15)           # клинок
stroke([(132, 82), (152, 58)], 8)
stroke([(66, 124), (92, 150)], 9)            # гарда
stroke([(78, 138), (62, 155)], 8)            # рукоять
gem = Image.new("L", out.size, 0)
ImageDraw.Draw(gem).polygon([(x * K, y * K) for x, y in [(59, 148), (67, 157), (58, 168), (48, 159)]], fill=255)
glow = gem.filter(ImageFilter.GaussianBlur(30)).point(lambda v: min(int(v * 1.1), 160))
out.paste((70, 220, 255, 255), mask=glow)
out.paste((226, 218, 202, 255), mask=ink.filter(ImageFilter.GaussianBlur(1)))
out.paste((120, 235, 255, 255), mask=gem.filter(ImageFilter.GaussianBlur(2)))
out.resize((N, N), Image.LANCZOS).save(D + "sword.png")
