"""A — «Чистый воздух»: тонкая линия, гранёные цветные акценты, ни одной плашки."""
from common import *
from glyphs import svg

IVORY, CYAN, CORAL, GOLD = "#FFFBEF", "#8FF1FA", "#FF6257", "#FFD37A"
CSS = """
body{font-family:Montserrat;color:#FFFBEF}
.sh{filter:drop-shadow(0 0 1.5px rgba(4,40,48,.95)) drop-shadow(0 1px 5px rgba(4,40,48,.7)) drop-shadow(0 0 16px rgba(4,40,48,.45))}
.row{display:flex;align-items:center}
b{font-weight:700}
"""


def heart(full, s=50):
    # 6 плоских граней, свет сверху слева
    p = dict(a=(32, 20), b=(20, 8), c=(5, 16), d=(5, 32), e=(32, 58), f=(59, 32), g=(59, 16), h=(44, 8), m=(20, 30), n=(44, 30))
    P = lambda ks: " ".join(f"{p[k][0]},{p[k][1]}" for k in ks)
    if full:
        t = [("bcm", "#FFA79A"), ("bma", "#FF8478"), ("cdm", "#FF6F63"), ("dem", "#E8463F"), ("mea", "#F2564D"), ("ane", "#E8463F"), ("ahn", "#FF7A6E"), ("hgn", "#FF6257"), ("gfn", "#E04840"), ("fen", "#C2332F")]
        g = "".join(f'<polygon points="{P(k)}" fill="{c}" stroke="{c}" stroke-width=".6"/>' for k, c in t)
    else:
        g = f'<polygon points="{P("abcdefgh")}" fill="rgba(4,40,48,.38)" stroke="{IVORY}" stroke-width="3" stroke-linejoin="round" opacity=".85"/>'
    return f'<svg viewBox="0 0 64 64" width="{s}" height="{s}">{g}</svg>'


def vabo(s=44):
    return (f'<svg viewBox="0 0 48 64" width="{s * .75}" height="{s}"><path d="M24 2L20 34L4 32Z" fill="#E9FEFF"/><path d="M24 2L44 32L20 34Z" fill="#9DF0FA"/>'
            f'<path d="M4 32L20 34L24 62Z" fill="#62DDEE"/><path d="M20 34L44 32L24 62Z" fill="#2BB4D2"/></svg>')


def clock(night, s=124):
    c, R = 74, 54
    d, n = rot(DAWN, night), rot(NIGHT, night)
    if night:
        core = f'<path d="M80 50A25 25 0 1 0 98 82A20 20 0 0 1 80 50Z" fill="{IVORY}"/>'
    else:
        rays = "".join(f'<path d="M74 40L79 50L69 50Z" transform="rotate({k * 45} 74 74)" fill="{GOLD}"/>' for k in range(8))
        core = rays + f'<path d="M74 55L87 61L93 74L87 87L74 93L61 87L55 74L61 61Z" fill="{GOLD}"/><path d="M74 55L87 61L74 74L61 61Z" fill="#FFEBB8"/><path d="M93 74L87 87L74 93L74 74Z" fill="#F0B24A"/>'
    dots = "".join('<circle cx="{:.1f}" cy="{:.1f}" r="1.7" fill="{}"/>'.format(*pt(c, c, R, n + 15 * k), IVORY) for k in range(1, 10))
    return f'''<svg viewBox="8 0 132 140" width="{s}" height="{s * 140 / 132:.0f}">
<path d="{arc(c, c, R, d + 5, n - 5)}" fill="none" stroke="{GOLD}" stroke-width="7" stroke-linecap="round"/>
<path d="{arc(c, c, R, n + 5, d - 5)}" fill="none" stroke="#5C6BD6" stroke-width="7" stroke-linecap="round"/>{dots}{core}
<path d="M74 27L65 7L83 7Z" fill="{IVORY}"/></svg>'''


def sword(s, c=IVORY, w=3):
    return (f'<svg viewBox="0 0 64 64" width="{s}" height="{s}" fill="none" stroke="{c}" stroke-width="{w}" stroke-linejoin="round" stroke-linecap="round">'
            '<path d="M55 9L51 24L27 45L19 37L40 13Z" fill="rgba(4,40,48,.3)"/><path d="M55 9L23 41"/><path d="M14 33L31 50"/><path d="M20 44L10 54"/></svg>')


def pip(on):
    return f'<svg viewBox="0 0 20 20" width="28" height="28"><path d="M10 1L19 10L10 19L1 10Z" fill="{IVORY if on else "rgba(4,40,48,.4)"}" stroke="{IVORY}" stroke-width="2" opacity="{1 if on else .8}"/></svg>'


def hud(night=False):
    ab = "".join(f'<div style="width:64px;text-align:center{";opacity:.62" if o else ""}">{svg(n, IVORY, 4.4, size=60)}</div>' for n, o in (("jump", 0), ("dash", 0), ("slam", 1)))
    eye = (f'<div class="abs sh row" style="left:0;width:1920px;top:676px;justify-content:center">{svg("eye", CORAL, 5, size=64)}</div>' if night
           else f'<div class="abs sh" style="left:938px;top:480px">{svg("eye_off", IVORY, 5, size=52)}</div>')
    act = "" if night else (f'<div class="abs sh row" style="left:1072px;top:626px;gap:16px"><span style="width:48px;height:48px;border:2.5px solid {IVORY};border-radius:5px;'
                            f'font:700 28px/43px Montserrat;text-align:center;background:rgba(4,40,48,.35)">E</span><span style="font-size:30px">Взаимодействовать</span></div>')
    body = f'''<img class=bg src="{src("bg_night.jpg" if night else "bg_calm.jpg")}">
<div class=bg style="background:radial-gradient(520px 300px at 0 0,rgba(4,46,54,.42),transparent),radial-gradient(520px 300px at 100% 0,rgba(4,46,54,.34),transparent),radial-gradient(800px 330px at 100% 100%,rgba(4,46,54,.5),transparent)"></div>
<div class="abs sh" style="left:64px;top:56px">
  <div class=row style="gap:10px">{"".join(heart(i < 3) for i in range(5))}</div>
  <div class=row style="gap:14px;margin:20px 0 0 8px">{vabo(44)}<b style="font-size:34px;letter-spacing:.02em">128</b></div></div>
<div class="abs sh row" style="right:56px;top:44px;gap:18px;text-align:right"><div style="font-size:28px;line-height:38px">{STATE[night][1]}<br><b style="font-size:34px">{STATE[night][2]}</b></div>{clock(night)}</div>
{eye}{act}
<div class="abs sh row" style="right:64px;bottom:56px;gap:34px;align-items:flex-end">
  <div style="width:80px">{svg("roll", IVORY, 4.4, size=64)}<div class=row style="gap:2px;margin:10px 0 0 -8px">{pip(1)}{pip(1)}{pip(0)}</div></div>
  <div class=row style="gap:30px;margin-bottom:30px">{ab}</div>
  <svg viewBox="0 0 132 132" width="132" height="132"><path d="M66 3L129 66L66 129L3 66Z" fill="rgba(4,40,48,.34)" stroke="{IVORY}" stroke-width="2.5"/><g transform="translate(30 30)">{sword(72)}</g></svg>
</div>'''
    return page(CSS, body)


def menu():
    items = ["Продолжить", "С контрольной точки", "Настройки", "В главное меню"]
    li = "".join(f'<div class=row style="height:78px;gap:24px;margin-left:{0 if i else -46}px;font-size:{38 if i else 48}px;opacity:{.82 if i else 1}">'
                 + ("" if i else f'<svg viewBox="0 0 20 20" width="22" height="22"><path d="M10 0L20 10L10 20L0 10Z" fill="{CYAN}"/></svg>')
                 + (f"<b>{t}</b>" if not i else t) + "</div>" for i, t in enumerate(items))
    stat = lambda v, l: f'<div><div style="font-size:52px;line-height:60px"><b>{v}</b></div><div style="font-size:28px;opacity:.82;margin-top:4px">{l}</div></div>'
    body = f'''<img class=bg src="{src("bg_lake.jpg")}" style="filter:blur(14px) saturate(.75) brightness(.8);transform:scale(1.05)">
<div class=bg style="background:linear-gradient(100deg,rgba(5,48,60,.93) 0%,rgba(6,58,70,.8) 48%,rgba(8,76,88,.42) 100%)"></div>
<div class=abs style="left:176px;top:132px">
  <div style="font-size:30px;color:{CYAN}">Затонувшие сады</div>
  <div style="font-size:104px;line-height:120px;margin:6px 0 62px -6px;letter-spacing:-.01em"><b>Пауза</b></div>{li}</div>
<div class="abs row" style="left:176px;bottom:104px;gap:84px;align-items:flex-start">
  <div>{"".join(heart(i < 3, 44) for i in range(5))}<div style="font-size:28px;opacity:.82;margin-top:20px">Амуриша</div></div>
  {stat("128", "Вабо")}{stat("4 из 11", "осколки")}</div>
<style>.abs svg{{vertical-align:top}}</style>
<img class=abs src="{src("a_crystal.webp")}" style="right:172px;top:64px;height:790px;filter:drop-shadow(0 0 60px rgba(120,235,250,.35))">
<div class=abs style="left:1194px;bottom:104px;width:720px;text-align:center;font-size:30px;line-height:42px;opacity:.95">«Ты — последний из нашего рода»<br><span style="opacity:.75;font-size:28px">Кристалл Вабиты</span></div>'''
    return page(CSS, body)
