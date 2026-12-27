"""Графика «Дневника Тико» для игры: элементы макета B -> прозрачные PNG в assets/ui/diary/.   python bake.py [имя ...]"""
import subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import numpy as np
from PIL import Image
from common import SRC, page, arc, src
from prep import crop, ink
from shot import EDGE
from variant_b import CREAM, INK, RED, OCHRE, CSS, DEFS, blot, gl, heart, im, mask, stroke

OUT = SRC.parents[3] / "assets/ui/diary"
TMP = Path(tempfile.mkdtemp())


def halo(inner, r):
    """Знак без подложки: тушь тонким контуром вокруг, читается и на небе, и ночью."""
    return (f'<svg width=0 height=0 style="position:absolute"><filter id=h x=-30% y=-30% width=160% height=160%><feMorphology in=SourceAlpha operator=dilate radius={r} result=d /><feGaussianBlur in=d stdDeviation=.8 result=b />'
            f'<feFlood flood-color="{INK}"/><feComposite in2=b operator=in result=o /><feMerge><feMergeNode in=o /><feMergeNode in=SourceGraphic /></feMerge></filter></svg><div style="position:absolute;left:10px;top:10px;filter:url(#h)">{inner}</div>')


def band(w, h, color):  # мазок-кнопка: полупрозрачность уже в текстуре
    return f'<div class=abs style="background:{color};-webkit-mask:url({src("b_stroke.webp")}) center/100% 100% no-repeat;left:0;top:0;width:{w}px;height:{h}px;opacity:.93"></div>'


def dot(on):
    return f'<svg viewBox="0 0 32 32" width=32 height=32 style="filter:url(#r2)"><circle cx=16 cy=16 r=10 fill="{CREAM if on else "none"}" stroke="{CREAM}" stroke-width=3 /></svg>'


def ring(w, h):
    return (f'<svg class=abs viewBox="0 0 300 240" preserveAspectRatio=none style="left:4px;top:4px;width:{w - 8}px;height:{h - 8}px;filter:url(#r)"><path vector-effect=non-scaling-stroke d="M210 16C120 -2 16 30 14 118C12 206 110 232 170 228C256 222 290 170 286 104C282 50 240 26 180 20" '
            f'fill=none stroke="{RED}" stroke-width=5 stroke-linecap=round /></svg>')


def clock_ring():  # час 0 наверху; в игре кольцо поворачивается целиком
    d, n = 5 * 15, 19 * 15
    return (f'<svg viewBox="0 0 200 200" width=176 height=176><circle cx=100 cy=100 r=86 fill="{CREAM}" filter="url(#r)"/><g filter="url(#w)" fill=none stroke-width=24><path d="{arc(100, 100, 67, d + 3, n - 3)}" stroke="{OCHRE}"/>'
            f'<path d="{arc(100, 100, 67, n + 3, d - 3)}" stroke="#343B7C"/></g></svg>')


def arrow(color):
    return f'<svg viewBox="74 0 52 60" width=46 height=53><path d="M100 50L87 9Q100 15 114 8Z" fill="{color}" stroke="{CREAM}" stroke-width=4 stroke-linejoin=round filter="url(#r2)"/></svg>'


def line(w, color, sw):
    return f'<svg viewBox="0 0 {w} 20" width={w} height=20 class=abs style="left:0;top:0;filter:url(#r2)"><path d="M6 10H{w - 6}" stroke="{color}" stroke-width={sw} stroke-linecap=round /></svg>'


FIST = f'<img src="{src("b_fist.png")}" style="width:136px;filter:brightness(1.12) saturate(.72)">'
# имя: (ширина, высота, масштаб, разметка). Масштаб 1 — для рамок, которые тянет StyleBox
ITEMS = {
    "roll": (108, 108, 2, blot(0, 0, 108, gl("roll", 66), 0)), "double_jump": (108, 108, 2, blot(0, 0, 108, gl("jump", 62), 70)),
    "air_dash": (108, 108, 2, blot(0, 0, 108, gl("dash", 66), 150)), "ground_slam": (108, 108, 2, blot(0, 0, 108, gl("slam", 62), 220)),
    "fists": (172, 172, 2, blot(0, 0, 172, FIST, 300)),
    "heart": (66, 66, 2, heart(True)), "heart_empty": (66, 66, 2, heart(False)), "vabo": (48, 60, 2, im("b_vabo", 40, "margin:2px 4px;filter:saturate(2) brightness(1.06)")),
    "stroke": (420, 88, 1, band(420, 88, "linear-gradient(180deg,#262C56,#181C3C)")), "stroke_red": (420, 88, 1, band(420, 88, "linear-gradient(180deg,#EE5A3E,#C93A24)")),
    "stroke_dark": (420, 88, 1, band(420, 88, "#11142E")), "stroke_pale": (420, 88, 1, band(420, 88, "#5B6080")),
    "dot": (32, 32, 2, dot(True)), "dot_empty": (32, 32, 2, dot(False)), "ring": (420, 88, 1, ring(420, 88)), "ring_card": (300, 300, 1, ring(300, 300)),
    "clock_ring": (176, 176, 2, clock_ring()), "sun": (66, 66, 2, im("b_sun", 66)), "moon": (58, 62, 2, im("b_moon", 56)),
    "arrow": (46, 53, 2, arrow(INK)), "arrow_red": (46, 53, 2, arrow(RED)),
    "eye_closed": (110, 110, 2, halo(gl("eye_off", 90, CREAM), 3)), "eye_open": (110, 110, 2, halo(gl("eye", 90, "#FFFFFF"), 3)),
    "grabber": (44, 52, 1, im("b_vabo", 32, "margin:2px 6px;filter:saturate(2) brightness(1.06)")), "grabber_focus": (44, 52, 1, ring(44, 52).replace("stroke-width=5", "stroke-width=4") + im("b_vabo", 26, "position:relative;margin:8px 9px;filter:saturate(2) brightness(1.06)")),
    "line": (400, 20, 1, line(400, INK, 5)), "line_red": (400, 20, 1, line(400, RED, 6)),
    "cross": (52, 52, 2, f'<svg viewBox="0 0 52 52" width=52 height=52 style="filter:url(#r2)"><circle cx=26 cy=26 r=21 fill="{RED}" stroke="{CREAM}" stroke-width=3 /><path d="M18 18L34 34M34 18L18 34" stroke="{CREAM}" stroke-width=5.5 stroke-linecap=round /></svg>'),
    "key": (54, 54, 2, f'<svg viewBox="0 0 54 54" width=54 height=54 style="filter:url(#r2)"><rect x=3 y=3 width=48 height=48 rx=5 fill="{CREAM}"/></svg>'),
}


def bake(name):
    w, h, k, body = ITEMS[name]
    html, raw = TMP / f"{name}.html", TMP / f"{name}.png"
    css = CSS + f"html,body{{background:transparent!important;width:{w}px!important;height:{h}px!important}}"
    html.write_text(page(css, DEFS + body), encoding="utf8")
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as prof:
        subprocess.run([EDGE, "--headless=new", f"--user-data-dir={prof}", "--no-first-run", "--disable-extensions", "--hide-scrollbars", "--allow-file-access-from-files", f"--force-device-scale-factor={k}",
                        "--default-background-color=00000000", "--virtual-time-budget=3000", "--window-size=700,500", f"--screenshot={raw}", html.as_uri()], check=True, capture_output=True, timeout=60)
    Image.open(raw).convert("RGBA").crop((0, 0, w * k, h * k)).save(OUT / f"{name}.png", optimize=True)


def paper():
    book = Image.open(SRC / "b_paper.webp").convert("RGBA"); book.save(OUT / "book.png", optimize=True)
    # Одна страница без сгиба: левый край левой страницы плавно переходит в правый край правой
    a = np.asarray(book, float); w = a.shape[1]; half, mix = 460, 120
    left, right = a[:, :half + mix], a[:, w - half - mix:]
    t = np.linspace(0, 1, 2 * mix)[None, :, None]
    mid = left[:, half - mix:half + mix] * (1 - t) + right[:, :2 * mix] * t
    Image.fromarray(np.concatenate([left[:, :half - mix], mid, right[:, 2 * mix:]], 1).clip(0, 255).astype("uint8"), "RGBA").save(OUT / "page.png", optimize=True)


def drawings():
    for n, size in (("b_tiko", 1000), ("b_tiko_plain", 1000)):
        i = crop(ink(Image.open(SRC / f"{n}.png"))); i.thumbnail((size, size), Image.LANCZOS); i.save(OUT / f"{n[2:]}.png", optimize=True)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    names = sys.argv[1:] or list(ITEMS)
    with ThreadPoolExecutor(6) as pool:
        list(pool.map(bake, names))
    if not sys.argv[1:]:
        paper(); drawings()
