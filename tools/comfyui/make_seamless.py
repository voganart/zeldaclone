"""Делает картинку бесшовной без GPU: нахлёст краёв + разрез минимальной цены (image quilting).

  Python312 make_seamless.py in.png out.png [--preview 3x3.png] [--widths 120:361:20]
Перебирает ширину нахлёста и берёт самый незаметный разрез.
"""
import argparse
import numpy as np
from PIL import Image
from scipy import ndimage as nd

N = 1024


def cut_cost(A, B):
    """Цена по пикселям: разница цвета + разница рисунка (градиентов)."""
    c = np.abs(A - B).sum(-1)
    for ax in (0, 1):
        c += 1.5 * np.abs(np.gradient(A.mean(-1), axis=ax) - np.gradient(B.mean(-1), axis=ax))
    return nd.gaussian_filter(c, 1.0) ** 1.5


def closed_path(c):
    """Самый дешёвый путь сверху вниз, у которого начало и конец в одном столбце."""
    H, W = c.shape
    def solve(col=None):
        d = np.full((H, W), 1e18); f = np.zeros((H, W), int)
        d[0] = c[0] if col is None else np.where(np.arange(W) == col, c[0], 1e18)
        for y in range(1, H):
            p = np.pad(d[y - 1], 2, constant_values=1e18)
            s = np.stack([p[k:k + W] for k in range(5)]); j = s.argmin(0)
            d[y] = c[y] + s[j, np.arange(W)]; f[y] = np.arange(W) + j - 2
        return d, f
    d, _ = solve()
    best = None
    for col in np.argsort(d[-1])[::max(1, W // 24)][:12]:
        d2, f = solve(int(col))
        if best is None or d2[-1, col] < best[0]:
            path = [int(col)]
            for y in range(H - 1, 0, -1): path.append(int(f[y, path[-1]]))
            best = (d2[-1, col], np.array(path[::-1]))
    return best


def wrap_x(a, widths, soft=2.0):
    """Замыкает по горизонтали; картинка становится уже на ширину нахлёста."""
    best = None
    for ov in widths:
        W = a.shape[1]
        L, R = a[:, :ov], a[:, W - ov:]                # R уходит под левый край следующего тайла
        cost, path = closed_path(cut_cost(L, R))
        if best is None or cost < best[0]: best = (cost, ov, path)
    cost, ov, path = best
    W = a.shape[1]; L, R = a[:, :ov], a[:, W - ov:]
    x = np.arange(ov)[None]; m = 1 / (1 + np.exp(-(x - path[:, None]) / soft))      # 0 - R, 1 - L
    m = np.clip((m - 0.02) / 0.96, 0, 1)[..., None]
    print("overlap", ov, "cost/px %.1f" % (cost / a.shape[0]))
    return np.concatenate([R * (1 - m) + L * m, a[:, ov:W - ov]], 1)


def seamless(a, widths):
    low = np.stack([nd.gaussian_filter(a[..., c], 170, mode="reflect") for c in range(3)], -1)
    a = np.clip(a - (low - low.mean((0, 1))) * 0.85, 0, 255)       # убираем перепад яркости по тайлу
    a = wrap_x(a, widths)
    a = wrap_x(a.transpose(1, 0, 2), widths).transpose(1, 0, 2)
    p = np.pad(a, ((32, 32), (32, 32), (0, 0)), "wrap")            # масштабируем с заворотом, чтобы край не поплыл
    sy, sx = N / a.shape[0], N / a.shape[1]
    r = Image.fromarray(np.clip(p, 0, 255).astype("uint8")).resize((N, N), Image.LANCZOS, box=(32, 32, 32 + N / sx, 32 + N / sy))
    return np.asarray(r)


if __name__ == "__main__":
    q = argparse.ArgumentParser(); q.add_argument("src"); q.add_argument("out"); q.add_argument("--preview")
    q.add_argument("--widths", default="120:361:20", help="перебор нахлёста; для кладки, где край картинки уже идёт по швам, 14:60:4")
    o = q.parse_args()
    r = seamless(np.asarray(Image.open(o.src).convert("RGB").resize((N, N), Image.LANCZOS), float), range(*map(int, o.widths.split(":"))))
    Image.fromarray(r).save(o.out)
    if o.preview:
        Image.fromarray(np.tile(r, (3, 3, 1))).resize((N, N), Image.LANCZOS).save(o.preview)
