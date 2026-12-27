"""C — «Механизм Хранителя»: весь HUD собран в один предмет — амулет Тико. Латунь, слоновая кость, эмаль."""
from common import *

BONE, BRASS, NIGHTC, DARK = "#F6EAD0", "#E3BE7A", "#3A3F9A", "#142A33"
CSS = f"""
body{{font-family:Pal;color:{BONE}}}
.row{{display:flex;align-items:center}}
.t{{text-shadow:0 0 2px #081620,0 0 5px rgba(8,22,30,.95),0 2px 8px rgba(8,22,30,.8),0 0 22px rgba(8,22,30,.6)}}
.sh{{filter:drop-shadow(0 6px 12px rgba(6,16,22,.5))}}
b,.t{{font-weight:700}}
"""


def im(n, x, y, w, extra="", cls="abs"):
    """Картинка по центру (x, y), ширина w."""
    return f'<img class="{cls}" src="{src(n + ".webp")}" style="left:{x}px;top:{y}px;width:{w}px;transform:translate(-50%,-50%);{extra}">'


def fit(n, x, y, s, extra=""):
    return f'<img class=abs src="{src(n + ".webp")}" style="left:{x}px;top:{y}px;max-width:{s}px;max-height:{s}px;transform:translate(-50%,-50%);{extra}">'


def dial(cx, cy, r, night):
    """Эмалевый диск внутри амулета: кольцо суток крутится под стрелкой."""
    d, n = rot(DAWN, night), rot(NIGHT, night); R = 78
    stars = "".join('<circle cx="{:.1f}" cy="{:.1f}" r="{}" fill="#F6EAD0"/>'.format(*pt(100, 100, R + (k % 3 - 1) * 5, n + 14 * k), 1.6 + k % 2 * .9) for k in range(1, 11))
    if night:
        core = f'<path d="M106 66A35 35 0 1 0 134 112A28 28 0 0 1 106 66Z" fill="#EDEBDD" stroke="#9FA2B8" stroke-width="1.5"/>'
    else:
        core = "".join(f'<path d="M100 48L106 64L94 64Z" transform="rotate({k * 30} 100 100)" fill="{BRASS if k % 2 else "#F4D79A"}"/>' for k in range(12)) + '<circle cx="100" cy="100" r="30" fill="#F2C566" stroke="#A87A34" stroke-width="2"/><path d="M78 88A25 25 0 0 1 112 77" fill="none" stroke="#FFF0C4" stroke-width="4" stroke-linecap="round"/>'
    return f'''<svg class=abs viewBox="0 0 200 200" style="left:{cx - r}px;top:{cy - r}px;width:{2 * r}px;height:{2 * r}px">
<circle cx="100" cy="100" r="99" fill="#10262F"/><circle cx="100" cy="100" r="62" fill="{"#1B2358" if night else "#2E7F8E"}"/>
<g fill="none" stroke-width="26"><path d="{arc(100, 100, R, d, n)}" stroke="#F0B348"/><path d="{arc(100, 100, R, n, d)}" stroke="{NIGHTC}"/></g>{stars}
<g stroke="#8A6A35" stroke-width="3"><circle cx="100" cy="100" r="92" fill="none"/><circle cx="100" cy="100" r="64" fill="none"/>
<path d="M{pt(100, 100, 64, d)[0]:.1f} {pt(100, 100, 64, d)[1]:.1f}L{pt(100, 100, 92, d)[0]:.1f} {pt(100, 100, 92, d)[1]:.1f}M{pt(100, 100, 64, n)[0]:.1f} {pt(100, 100, 64, n)[1]:.1f}L{pt(100, 100, 92, n)[0]:.1f} {pt(100, 100, 92, n)[1]:.1f}"/></g>
{core}<path d="M100 40L87 3L113 3Z" fill="{BONE}" stroke="#4A3618" stroke-width="3" stroke-linejoin="round"/></svg>'''


def heart(x, y, on, s=58):
    return im("c_heart", x, y, s, "" if on else "filter:grayscale(1) brightness(.42) contrast(.9);opacity:.92")


def socket(x, y, s, inner=""):
    return im("c_socket", x, y, s) + inner


def glyph(n, x, y, s, off=0):
    return fit("c_g_" + n, x, y, s, "filter:brightness(.5) saturate(.4)" if off else "filter:brightness(1.12)")


def key(k, w=50):
    return (f'<span style="display:inline-grid;place-items:center;width:{w}px;height:50px;border:2.5px solid {BRASS};border-radius:4px;background:rgba(14,34,42,.82);'
            f'color:{BONE};font:700 30px/44px Pal;text-shadow:none">{k}</span>')


def hud(night=False):
    cx, cy = 208, 866
    hs = "".join(heart(*pt(cx, cy + 14, 184, a), i < 3) for i, a in enumerate((-40, -20, 0, 20, 40)))
    wx, wy = 1764, 922
    ab = ""
    for a, n in zip((-104, -67, -30, 7), ("roll", "jump", "dash", "slam")):
        x, y = pt(wx, wy, 172, a)
        ab += socket(x, y, 102, glyph(n, x, y, 56, n == "slam"))
        if n == "roll":
            for k in range(3):
                bx, by = pt(x, y, 67, -128 + k * 33 - 10)
                ab += (f'<svg class=abs viewBox="0 0 30 30" style="left:{bx - 15:.0f}px;top:{by - 15:.0f}px;width:30px;height:30px"><circle cx="15" cy="15" r="11.5" fill="{"#7FF0F8" if k < 2 else DARK}" stroke="{BRASS}" stroke-width="4"/>'
                       + ('<circle cx="12" cy="11" r="3" fill="#fff"/>' if k < 2 else "") + "</svg>")
    _, label, t = STATE[night]
    act = "" if night else f'<div class="abs row t" style="left:0;width:1920px;top:930px;justify-content:center;gap:18px;font-size:36px">{key("E")}Взаимодействовать</div>'
    return page(CSS, f'''<img class=bg src="{src("bg_night.jpg" if night else "bg_calm.jpg")}">
<div class=bg style="background:radial-gradient(760px 420px at 0 100%,rgba(8,26,34,.72),transparent),radial-gradient(620px 420px at 100% 100%,rgba(8,26,34,.5),transparent)"></div>{"" if night else PAD}
<div class=sh style="position:absolute;inset:0">{im("c_amulet", cx, cy, 300, AMU)}{dial(cx, cy + 14, 98, night)}{hs}
{im("c_crystal", 414, 890, 46)}{socket(wx, wy, 196)}{fit("c_sword", wx, wy, 134)}{ab}
{im("c_g_eye" if night else "c_g_eye_off", 960, 84, 92, "filter:brightness(.8) sepia(1) hue-rotate(-52deg) saturate(5)" if night else "")}</div>
<div class="abs t" style="left:452px;top:858px;font-size:50px;line-height:62px"><b>128</b></div>
<div class="abs t" style="left:396px;top:938px;font-size:34px;line-height:42px">{label} <b>{t}</b></div>{act}''')


PAD = '<div class=abs style="left:620px;top:900px;width:680px;height:112px;background:radial-gradient(closest-side,rgba(8,26,34,.7),transparent)"></div>'
AMU = "clip-path:inset(14.8% 0 0 0);filter:brightness(1.3) saturate(1.15)"
M_A = [0, 45, 90, 135, 180, 225, 270, 315]


def menu():
    cx, cy, S = 470, 556, 980
    items = [("heart", 1), ("roll", 1), ("dash", 1), ("slam", 0), ("sword", 1), ("jump", 1), ("eye", 0), ("crystal", 1)]
    ic = ""
    for a, (n, on) in zip(M_A, items):
        x, y = pt(cx, cy, 341 if a % 180 == 0 else 356 if a % 90 == 0 else 350, a)
        if n == "dash":
            ic += f'<div class=abs style="left:{x - 66}px;top:{y - 66}px;width:132px;height:132px;border-radius:50%;border:5px solid #8CF3FA;box-shadow:0 0 26px 4px rgba(90,235,250,.75),inset 0 0 18px rgba(90,235,250,.5)"></div>'
        ic += (glyph(n, x, y, 66, not on) if n in ("roll", "dash", "slam", "jump", "eye") else fit("c_" + n, x, y, 70))
    beads = "".join(f'<svg viewBox="0 0 34 34" width="34" height="34"><circle cx="17" cy="17" r="13" fill="{"#7FF0F8" if k < 1 else DARK}" stroke="{BRASS}" stroke-width="4"/></svg>' for k in range(3))
    return page(CSS, f'''<img class=bg src="{src("bg_shore.jpg")}" style="filter:blur(10px) brightness(.4) saturate(.7);transform:scale(1.04)">
<div class=bg style="background:linear-gradient(90deg,rgba(9,28,36,.55),rgba(9,28,36,.86) 55%,rgba(9,28,36,.7))"></div>
<img class=abs src="{src("c_merchant.webp")}" style="left:1420px;top:96px;height:1180px;filter:brightness(1.25);-webkit-mask:linear-gradient(#000 62%,transparent 84%)">
<div class=sh style="position:absolute;inset:0">{im("c_mechanism", cx, cy, S)}{ic}{fit("c_g_dash", cx, cy - 26, 210)}</div>
<div class="abs row" style="left:{cx - 63}px;top:{cy + 74}px;gap:12px">{beads}</div>
<div class=abs style="left:1010px;top:190px;width:430px"><div style="font-size:32px;color:{BRASS}">Амулет Хранителя</div>
<div style="font-size:92px;line-height:108px;margin:8px 0 26px"><b>Рывок</b></div>
<div style="font-size:34px;line-height:48px">На треть дальше: хватит, чтобы перелететь широкий провал.</div>
<div class=row style="gap:18px;margin-top:44px;font-size:54px"><img src="{src("c_crystal.webp")}" style="height:62px"><b>40</b><span style="font-size:32px;opacity:.8;margin-left:8px">из 128 Вабо</span></div>
<div class=row style="gap:18px;margin-top:48px;font-size:36px">{key("E")}<b>Вложить</b></div>
<div class=row style="gap:18px;margin-top:22px;font-size:36px;opacity:.85">{key("Esc", 78)}Уйти</div></div>
<div class=abs style="left:1010px;top:900px;width:480px;font-size:30px;line-height:42px;opacity:.85">«Память мёртвых становится<br>силой живых»</div>''')
