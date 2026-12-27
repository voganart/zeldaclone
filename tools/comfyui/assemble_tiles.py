"""Сборка регулярных тайлов (плитка, доски) из сгенерированных картинок: период точный по построению.

  python assemble_tiles.py tile in.png out.png
  python assemble_tiles.py wood in.png out.png
"""
import sys
import numpy as np
from PIL import Image

N = 1024


def dark_lines(profile, count):
    """Центры count самых тёмных разделителей."""
    p = np.convolve(profile, np.ones(7) / 7, "same"); p[:6] = p[-6:] = 255
    out = []
    while len(out) < count:
        i = int(p.argmin()); out.append(i); p[max(0, i - 70):i + 70] = 999
    return sorted(out)


def tile(a):
    g = a.mean(-1)
    xs, ys = dark_lines(np.median(g, 0), 3), dark_lines(np.median(g, 1), 3)
    print("grid", xs, ys)
    c = int(np.mean(np.diff(xs + [])) // 1)
    bx, by = [xs[0] - c] + xs, [ys[0] - c] + ys
    def cell(r, k):
        x0, y0 = max(bx[k], 0), max(by[r], 0)
        return Image.fromarray(a[y0:min(by[r] + c, N), x0:min(bx[k] + c, N)].astype("uint8")).resize((256, 256), Image.LANCZOS)
    cream = [cell(*p) for p in ((0, 1), (2, 1), (0, 1), (2, 1))]
    teal = [cell(*p) for p in ((0, 2), (1, 0), (2, 2), (1, 0))]
    o = np.zeros((N, N, 3)); r = np.random.default_rng(4)
    for y in range(4):
        for x in range(4):
            src = (cream if (x + y) % 2 else teal)[r.integers(4)]
            o[y * 256:y * 256 + 256, x * 256:x * 256 + 256] = np.asarray(src, float) * r.uniform(0.95, 1.03)
    # общий шов: одинаковая тёмная линия на всех стыках, включая край тайла
    d = np.abs((np.arange(N) + 128) % 256 - 128)
    k = np.clip(1 - np.minimum.outer(d, d) / 5.0, 0, 1)[..., None] * 0.8
    return o * (1 - k) + np.array([74, 92, 62.]) * k


def wood(a):
    ys = dark_lines(np.median(a[:, 200:800].mean(-1), 1), 6)
    print("planks", ys)
    a = a[ys[0]:ys[-1], 60:964]                         # 5 целых досок, торцы отрезаны
    a = np.asarray(Image.fromarray(a.astype("uint8")).resize((N + 200, N), Image.LANCZOS), float)
    # по горизонтали: перекрытие 200 px со своим сдвигом на каждую доску
    t = np.linspace(0, 1, 200)[None, :, None]; t = t * t * (3 - 2 * t)
    o = a[:, :N].copy(); o[:, :200] = a[:, N:N + 200] * (1 - t) + a[:, :200] * t
    h = N / 5; r = np.random.default_rng(2)
    for i in range(5):
        s = slice(round(i * h), round((i + 1) * h))
        x = int(r.integers(N)); o[s] = np.roll(o[s], x, 1) * r.uniform(0.9, 1.06)
        # стык двух досок в ряду
        j = np.abs(np.arange(N) - int(r.integers(80, 944)))
        o[s] *= (1 - 0.68 * np.clip(1.0 - (j - 2.5) / 2.5, 0, 1))[None, :, None]
    return o


if __name__ == "__main__":
    a = np.asarray(Image.open(sys.argv[2]).convert("RGB").resize((N, N)), float)
    r = np.clip({"tile": tile, "wood": wood}[sys.argv[1]](a), 0, 255).astype("uint8")
    Image.fromarray(r).save(sys.argv[3])
