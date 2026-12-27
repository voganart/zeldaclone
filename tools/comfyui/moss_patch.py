"""Закрывает стыки кладки кустиками мха, вырезанными из этой же текстуры (с заворотом через край тайла).

  Python312 moss_patch.py in.png out.png --auto 14          стык идёт по краю тайла (сырая картинка)
  Python312 moss_patch.py in.png out.png --at 880,350 ...   закрыть конкретные места
"""
import argparse
import numpy as np
from PIL import Image
from scipy import ndimage as nd

q = argparse.ArgumentParser(); q.add_argument("src"); q.add_argument("out")
q.add_argument("--auto", type=int, default=0); q.add_argument("--at", nargs="*", default=[])
q.add_argument("--sat", type=float, default=55, help="порог зелёного: G - max(R, B) + запас"); q.add_argument("--seed", type=int, default=3)
q.add_argument("--min", type=int, default=1500); q.add_argument("--max", type=int, default=30000)
o = q.parse_args()
a = np.asarray(Image.open(o.src).convert("RGB"), float); N = a.shape[0]; src = a.copy()
rng = np.random.default_rng(o.seed)

# спрайты: связные яркие кустики целиком внутри картинки
green = (src[..., 1] - src[..., 2] > o.sat) & (src[..., 1] > src[..., 0])
green = nd.binary_opening(green, iterations=3)
lab, n = nd.label(green); spr = []
for i, s in enumerate(nd.find_objects(lab), 1):
    m = lab[s] == i; h, w = m.shape
    if o.min < m.sum() < o.max and s[0].start > 6 and s[1].start > 6 and s[0].stop < N - 6 and s[1].stop < N - 6 and m.mean() > 0.38:
        m = nd.binary_dilation(np.pad(nd.binary_fill_holes(m), 6), iterations=2)
        c = src[s[0].start - 6:s[0].stop + 6, s[1].start - 6:s[1].stop + 6]
        if c.shape[:2] == m.shape: spr.append((c, nd.gaussian_filter(m.astype(float), 1.0)))
print("sprites", [(x[0].shape[1], x[0].shape[0]) for x in spr])


def paste(cx, cy, want_wide=None):
    k = [i for i, x in enumerate(spr) if want_wide is None or (x[0].shape[1] >= x[0].shape[0]) == want_wide] or range(len(spr))
    c, m = spr[rng.choice(list(k))]
    h, w = m.shape
    sh = nd.shift(m, (5, 0), order=1) * 0.35                       # тень под кустиком, как у остальных
    ys, xs = (np.arange(h) + int(cy) - h // 2) % N, (np.arange(w) + int(cx) - w // 2) % N
    ix = np.ix_(ys, xs); b = a[ix] * (1 - sh[..., None]) + np.array([38, 62, 40.]) * sh[..., None]
    a[ix] = c * m[..., None] + b * (1 - m[..., None])


if o.auto:
    for ax in (0, 1):                                              # тонкая линия стыка: мост между строками +-W
        W = 5; t = a if ax == 0 else a.transpose(1, 0, 2)
        up, dn = t[-W - 1].copy(), t[W].copy()
        for i in range(-W, W):
            f = (i + W + 0.5) / (2 * W); f = f * f * (3 - 2 * f); t[i % N] = up * (1 - f) + dn * f
    for ax in (0, 1):
        t = src if ax == 0 else src.transpose(1, 0, 2)
        d = nd.gaussian_filter1d(np.abs(t[9] - t[-10]).sum(-1), 12, mode="wrap")
        for _ in range(o.auto):
            i = int(d.argmax())
            if d[i] <= 0: break
            paste(i, 0, True) if ax == 0 else paste(0, i, False)
            d[np.arange(i - 42, i + 42) % N] = 0
for p in o.at: paste(*map(int, p.split(",")))
Image.fromarray(np.clip(a, 0, 255).astype("uint8")).save(o.out)
