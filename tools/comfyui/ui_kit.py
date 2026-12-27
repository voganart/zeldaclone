"""Рисует UI-кит (кнопки, панели, иконки HUD) из сгенерированного камня.

Запуск: Python312/python.exe tools/comfyui/ui_kit.py   (нужны numpy, scipy, Pillow)
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as nd

ROOT = Path(__file__).resolve().parents[2]
SRC = Path(__file__).parent / "src"
KIT = ROOT / "assets/ui/kit"
ICONS = ROOT / "assets/textures/ui"
SS = 4  # суперсэмплинг

NAVY = (13, 34, 51)
STONE = (240, 243, 244)
SLATE = (30, 62, 82)
CYAN = (63, 227, 242)
CYAN_L = (196, 252, 255)
CYAN_D = (18, 134, 170)
MOSS = (92, 168, 62)
LIGHT = np.array([-0.45, -0.75, 0.62]); LIGHT = LIGHT / np.linalg.norm(LIGHT)


def tex(name, w, h, strength):
    """Множитель вокруг 1.0 из картинки камня."""
    im = Image.open(SRC / name).convert("L").resize((1024, 1024)).crop((130, 480, 880, 860))  # без сколотых краёв плиты
    a = np.asarray(im, float)
    a = a - nd.gaussian_filter(a, 60, mode="reflect")
    a = np.block([[a, a[:, ::-1]], [a[::-1], a[::-1, ::-1]]])
    a = np.tile(a, (h // a.shape[0] + 1, w // a.shape[1] + 1))[:h, :w]
    return 1.0 + a / 255.0 * strength


def poly_mask(w, h, pts):
    im = Image.new("L", (w, h), 0)
    ImageDraw.Draw(im).polygon([(x, y) for x, y in pts], fill=255)
    return np.asarray(im) > 127


def cut_rect(x0, y0, x1, y1, c, jit=0.0, seed=0):
    """Прямоугольник со срезанными неровными углами."""
    r = np.random.default_rng(seed)
    j = lambda: c * (1 + r.uniform(-jit, jit))
    return [(x0 + j(), y0), (x1 - j(), y0), (x1, y0 + j()), (x1, y1 - j()),
            (x1 - j(), y1), (x0 + j(), y1), (x0, y1 - j()), (x0, y0 + j())]


def rounded(mask, r):
    return nd.gaussian_filter(mask.astype(float), r) > 0.5


def over(dst, rgb, a):
    """dst — float RGBA (premultiplied), rgb 0..255."""
    a = np.clip(a, 0, 1)[..., None]
    rgb = np.broadcast_to(np.asarray(rgb, float), dst.shape[:2] + (3,))
    dst[..., :3] = rgb * a + dst[..., :3] * (1 - a)
    dst[..., 3:] = a + dst[..., 3:] * (1 - a)


def bevel(mask, width, depth=1.0):
    """Освещение фаски: 1.0 на плоскости, светлее сверху-слева, темнее снизу."""
    d = nd.distance_transform_edt(mask)
    t = np.clip(d / width, 0, 1)
    hgt = np.sin(t * np.pi / 2) * width * depth
    hgt = nd.gaussian_filter(hgt, width * 0.18)
    gy, gx = np.gradient(hgt)
    n = np.stack([-gx, -gy, np.ones_like(gx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return (n @ LIGHT) / LIGHT[2]


def stone(dst, mask, color, width, texture=1.0, depth=0.9, shade=(96, 128, 160)):
    lit = bevel(mask, width, depth)
    lit = np.clip(lit, 0.35, 1.28)
    c = np.asarray(color, float)
    k = np.clip((1 - lit) / 0.65, 0, 1)[..., None]
    rgb = c * (1 - k) + c * np.asarray(shade, float) / 200.0 * k      # тень уходит в синий
    rgb = rgb + np.clip(lit - 1, 0, 1)[..., None] * (255 - rgb) * 2.2
    over(dst, np.clip(rgb * np.asarray(texture)[..., None] if np.ndim(texture) else rgb, 0, 255), mask)


def crystal(dst, cx, cy, w, h, glow=0.0):
    """Гранёный Вабо: 4 плоских грани, тёмный контур."""
    H, W = dst.shape[:2]
    T, B, L, R = (cx, cy - h), (cx, cy + h), (cx - w, cy), (cx + w, cy)
    M = (cx - w * 0.18, cy + h * 0.10)
    m = poly_mask(W, H, [T, R, B, L])
    if glow:
        over(dst, CYAN, nd.gaussian_filter(m.astype(float), glow) * 0.9)
    d = nd.distance_transform_edt(~m)
    over(dst, NAVY, np.clip(1 - (d - 2.0 * SS), 0, 1))
    for pts, col in (((T, M, L), CYAN_L), ((T, R, M), CYAN), ((L, M, B), CYAN), ((M, R, B), CYAN_D)):
        over(dst, col, poly_mask(W, H, pts))


def canvas(w, h):
    return np.zeros((h * SS, w * SS, 4))


def save(dst, path):
    a = dst.copy()
    al = np.maximum(a[..., 3:], 1e-6)
    # уменьшение в premultiplied, чтобы не было тёмной каймы
    H, W = a.shape[0] // SS, a.shape[1] // SS
    s = a.reshape(H, SS, W, SS, 4).mean((1, 3))
    al = s[..., 3:]
    rgb = np.where(al > 1e-4, s[..., :3] / np.maximum(al, 1e-4), NAVY)
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.concatenate([np.clip(rgb, 0, 255), al * 255], -1).round().astype("uint8"), "RGBA").save(path)


def outline(dst, mask, px, color=NAVY, dy=0, alpha=1.0):
    d = nd.distance_transform_edt(~mask)
    a = np.clip(px * SS + 0.5 - d, 0, 1) * alpha
    over(dst, color, nd.shift(a, (dy * SS, 0), order=0) if dy else a)


# ---------- кнопка 360x68, поля 44/22 ----------
def button(state):
    W, H = 360, 68
    d = canvas(W, H); w, h = W * SS, H * SS
    m = 8 * SS
    press = state == "pressed"
    top = m + (3 * SS if press else 0)
    body = rounded(poly_mask(w, h, cut_rect(m, top, w - m, h - m - 4 * SS + (3 * SS if press else 0), 12 * SS, 0.25, 3)), 3 * SS)
    a = 0.45 if state == "disabled" else 1.0
    if state == "hover":
        over(d, CYAN, nd.gaussian_filter(body.astype(float), 4 * SS) * 0.75)
    outline(d, body, 3, NAVY, dy=0 if press else 2)
    outline(d, body, 3)
    base = {"normal": STONE, "hover": (255, 255, 255), "pressed": (190, 214, 222), "disabled": (150, 162, 170)}[state]
    stone(d, body, base, 8 * SS, tex("ui_stone.png", w, h, 0.9))
    # швы блоков: только в неизменяемых полях nine-patch
    for x in (33, W - 33):
        yy, xx = np.mgrid[0:h, 0:w]
        line = np.abs(xx - x * SS - np.sin(yy / (9 * SS)) * 0.9 * SS)
        over(d, (86, 112, 134), np.clip(1.6 * SS - line, 0, SS) / SS * body * 0.85)
        over(d, (255, 255, 255), np.clip(1.1 * SS - np.abs(line - 2.3 * SS), 0, SS) / SS * body * 0.45 * (xx > x * SS))
    if state == "hover":
        inner = nd.distance_transform_edt(body)
        over(d, CYAN, np.clip(1 - np.abs(inner - 2 * SS) / (1.4 * SS), 0, 1) * 0.9)
    d *= a
    save(d, KIT / f"button_{state}.png")


def button_focus():
    """Рисуется поверх кнопки: толстая циановая рамка и кристаллы по бокам."""
    W, H = 360, 68
    d = canvas(W, H); w, h = W * SS, H * SS
    m = 8 * SS
    body = rounded(poly_mask(w, h, cut_rect(m, m, w - m, h - m - 4 * SS, 12 * SS, 0.25, 3)), 3 * SS)
    out = nd.distance_transform_edt(~body); ins = nd.distance_transform_edt(body)
    sd = np.where(body, -ins, out)
    over(d, CYAN, np.exp(-(np.clip(sd, 0, None) / (4.6 * SS)) ** 2) * ~body)
    over(d, NAVY, np.clip(4.0 * SS - np.abs(sd - 0.5 * SS), 0, SS) / SS)
    over(d, CYAN, np.clip(3.0 * SS - np.abs(sd - 0.5 * SS), 0, SS) / SS)
    for x in (13, W - 13):
        crystal(d, x * SS, (H / 2 - 2) * SS, 10 * SS, 18 * SS, 2.5 * SS)
    save(d, KIT / "button_focus.png")


# ---------- панели ----------
def panel_big():
    N = 256; d = canvas(N, N); n = N * SS; m = 10 * SS; t = 17 * SS
    outer = rounded(poly_mask(n, n, cut_rect(m, m, n - m, n - m, 24 * SS, 0.12, 5)), 4 * SS)
    inner = rounded(poly_mask(n, n, cut_rect(m + t, m + t, n - m - t, n - m - t, 14 * SS, 0.12, 6)), 3 * SS)
    outline(d, outer, 3, NAVY, dy=3); outline(d, outer, 3)
    stone(d, outer & ~inner, STONE, 8 * SS, tex("ui_stone.png", n, n, 0.9))
    yy, xx = np.mgrid[0:n, 0:n]
    ring = outer & ~inner
    for q in (60, N - 60):  # швы у углов, внутри полей
        for u, v in ((xx, yy), (yy, xx)):
            l = np.abs(u - q * SS - np.sin(v / (6 * SS)) * SS)
            over(d, (86, 112, 134), np.clip(1.6 * SS - l, 0, SS) / SS * ring * 0.85)
    fill = np.asarray(SLATE, float) * (1.05 - 0.35 * yy[..., None] / n) * tex("ui_slate.png", n, n, 0.5)[..., None]
    over(d, np.clip(fill, 0, 255), inner * 0.95)
    di = nd.distance_transform_edt(inner)
    over(d, NAVY, np.clip(1 - di / (10 * SS), 0, 1) * inner * 0.75)
    over(d, NAVY, np.clip(2 * SS - np.abs(di - SS), 0, SS) / SS * inner)
    for x in (27, N - 27):
        for y in (27, N - 27):
            crystal(d, x * SS, y * SS, 9 * SS, 14 * SS, 2 * SS)
    save(d, KIT / "panel.png")


def panel_small():
    """Плашка подсказок и счётчиков: сланец с тонким каменным кантом."""
    W, H = 128, 72; d = canvas(W, H); w, h = W * SS, H * SS; m = 6 * SS
    outer = rounded(poly_mask(w, h, cut_rect(m, m, w - m, h - m, 12 * SS, 0.1, 8)), 3 * SS)
    outline(d, outer, 2, NAVY, dy=2); outline(d, outer, 2)
    stone(d, outer, STONE, 3 * SS)
    di = nd.distance_transform_edt(outer); inner = di > 4 * SS
    yy = np.mgrid[0:h, 0:w][0]
    over(d, NAVY, inner)
    over(d, np.clip(np.asarray(SLATE, float) * (1.1 - 0.4 * yy[..., None] / h), 0, 255), np.clip((di - 6 * SS) / SS, 0, 1) * 1.0)
    save(d, KIT / "panel_small.png")


# ---------- иконки HUD: силуэты прежние, 128x128 ----------
def glyph(name, size, n, smooth):
    im = Image.open(ICONS / f"{name}.png").convert("RGBA").getchannel("A")
    bb = im.getbbox(); im = im.crop(bb)
    k = size * SS / max(im.size)
    im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    o = np.zeros((n, n)); a = np.asarray(im, float) / 255
    y, x = (n - a.shape[0]) // 2, (n - a.shape[1]) // 2
    o[y:y + a.shape[0], x:x + a.shape[1]] = a
    return nd.gaussian_filter(o, smooth * SS) > 0.5


def badge(name, out, size=70):
    N = 128; d = canvas(N, N); n = N * SS; c = n / 2
    ang = np.radians(np.arange(8) * 45 + 22.5)
    disc = rounded(poly_mask(n, n, [(c + np.cos(a) * 58 * SS, c + np.sin(a) * 58 * SS) for a in ang]), 4 * SS)
    outline(d, disc, 4)
    stone(d, disc, STONE, 7 * SS, tex("ui_stone.png", n, n, 0.7))
    di = nd.distance_transform_edt(disc); inner = di > 9 * SS
    over(d, NAVY, inner)
    yy = np.mgrid[0:n, 0:n][0]
    over(d, np.clip(np.asarray(SLATE, float) * (1.25 - 0.6 * yy[..., None] / n), 0, 255), np.clip((di - 12 * SS) / SS, 0, 1))
    g = glyph(name, size, n, 0.7)
    outline(d, g, 3.5)
    lit = np.where((yy < c + 4 * SS)[..., None], np.asarray((255, 255, 255.)), np.asarray((190, 240, 248.)))
    over(d, lit, g)
    save(d, ICONS / "kit" / f"{out}.png")


def heart():
    """Белое сердце: HUD красит его через modulate, поэтому контур и блик — оттенками серого."""
    N = 128; d = canvas(N, N); n = N * SS
    g = glyph("Heart", 100, n, 2.0)
    outline(d, g, 8, (28, 28, 34)); 
    lit = np.clip(bevel(g, 26 * SS, 0.8), 0.45, 1.0)[..., None]
    over(d, np.asarray((255, 255, 255.)) * (0.25 + 0.75 * lit), g)
    hl = poly_mask(n, n, [(p[0] * SS, p[1] * SS) for p in ((30, 48), (37, 35), (52, 32), (47, 41), (39, 45), (36, 55))])
    over(d, (255, 255, 255), rounded(hl, 1.5 * SS))
    save(d, ICONS / "kit/heart.png")


def vabo():
    N = 128; d = canvas(N, N)
    crystal(d, 64 * SS, 64 * SS, 34 * SS, 54 * SS, 3 * SS)
    save(d, ICONS / "kit/vabo.png")


def divider():
    """Линия с кристаллом под названием игры."""
    W, H = 420, 28; d = canvas(W, H); w, h = W * SS, H * SS
    line = poly_mask(w, h, [(4 * SS, h / 2), (34 * SS, h / 2 - 2.5 * SS), (w - 160 * SS, h / 2 - 2.5 * SS), (w - 4 * SS, h / 2), (w - 160 * SS, h / 2 + 2.5 * SS), (34 * SS, h / 2 + 2.5 * SS)])
    outline(d, line, 2.5); over(d, STONE, line)
    crystal(d, 60 * SS, h / 2, 7 * SS, 11 * SS, 2 * SS)
    save(d, KIT / "divider.png")


def mote():
    N = 32; d = canvas(N, N); n = N * SS
    yy, xx = np.mgrid[0:n, 0:n] - n / 2 + 0.5
    r = np.hypot(xx, yy) / (n / 2)
    over(d, (120, 240, 255), np.clip(1 - r, 0, 1) ** 2 * 0.55)
    over(d, (235, 255, 255), (np.abs(xx) / 0.55 + np.abs(yy)) < n * 0.17)
    save(d, KIT / "mote.png")


if __name__ == "__main__":
    for s in ("normal", "hover", "pressed", "disabled"): button(s)
    button_focus(); panel_big(); panel_small(); divider(); mote(); heart(); vabo()
    for src, dst in (("Roll", "roll"), ("GroundSlam", "ground_slam"), ("DoubleJump", "double_jump"), ("AirDash", "air_dash"), ("Combo3Hit", "combo")):
        badge(src, dst)
