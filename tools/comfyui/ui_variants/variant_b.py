"""B — «Дневник Тико»: тушь и акварель, HUD на мазках кисти, меню — разворот дневника."""
from common import *

CREAM, INK, RED, OCHRE = "#FBF1DC", "#1C2140", "#E2482F", "#E7A93B"
CSS = f"""
body{{font-family:Caveat;font-weight:700;color:{CREAM}}}
.row{{display:flex;align-items:center}}
.gl{{background:currentColor;-webkit-mask-size:contain;-webkit-mask-repeat:no-repeat;-webkit-mask-position:center}}
.lift{{filter:drop-shadow(0 2px 6px rgba(20,24,52,.35))}}
"""
DEFS = """<svg width=0 height=0 style="position:absolute"><filter id=r x=-10% y=-10% width=120% height=120%><feTurbulence baseFrequency=.045 numOctaves=3 seed=4 />
<feDisplacementMap in=SourceGraphic scale=7 /></filter><filter id=r2 x=-10% y=-10% width=120% height=120%><feTurbulence baseFrequency=.03 numOctaves=4 seed=9 /><feDisplacementMap in=SourceGraphic scale=5 /></filter>
<filter id=w x=-10% y=-10% width=120% height=120%><feTurbulence type=fractalNoise baseFrequency=.02 numOctaves=4 seed=3 result=n /><feColorMatrix in=n values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  1.1 0 0 0 -.45" result=l />
<feComposite in=l in2=SourceGraphic operator=in result=l2 /><feMerge result=m><feMergeNode in=SourceGraphic /><feMergeNode in=l2 /></feMerge><feDisplacementMap in=m in2=n scale=9 /></filter></svg>"""


def im(n, w, extra=""):
    return f'<img src="{src(n + ".webp")}" style="width:{w}px;{extra}">'


def gl(n, s, color="inherit", extra=""):
    return f'<div class=gl style="width:{s}px;height:{s}px;color:{color};-webkit-mask-image:url({src("b_g_" + n + ".webp")});{extra}"></div>'


def heart(on, s=66):
    if on:
        return im("b_heart", s, "filter:brightness(1.22) saturate(1.45)")
    return (f'<svg viewBox="0 0 64 60" width="{s}" height="{s * .94:.0f}" style="filter:url(#r2)"><path d="M32 55C12 40 4 29 6 17C9 4 26 3 32 16C38 3 55 4 58 17C60 29 52 40 32 55Z" '
            f'fill="none" stroke="{CREAM}" stroke-width="4" stroke-linejoin="round" opacity=".75"/></svg>')


INKBG = "linear-gradient(180deg,#262C56,#181C3C)"


def mask(n, extra):
    return f'<div class=abs style="background:{INKBG};-webkit-mask:url({src(n + ".webp")}) center/100% 100% no-repeat;{extra}"></div>'


def stroke(x, y, w, h, extra=""):
    return mask("b_stroke", f"left:{x}px;top:{y}px;width:{w}px;height:{h}px;opacity:.9;{extra}")


def blot(x, y, s, inner, turn=0):
    q = s * .09
    return (f'<div class=abs style="left:{x}px;top:{y}px;width:{s}px;height:{s}px">' + mask("b_blot", f"inset:0;transform:rotate({turn}deg)")
            + f'<div class=abs style="inset:{q}px;border-radius:50%;background:#1F2449"></div><img src="{src("b_blot.webp")}" style="position:absolute;width:100%;height:100%;opacity:.55;transform:rotate({turn}deg)">'
            f'<div style="position:absolute;inset:0;display:grid;place-items:center">{inner}</div></div>')


def clock(night, s=176):
    d, n = rot(DAWN, night), rot(NIGHT, night)
    core = (f'<image href="{src("b_moon.webp")}" x="68" y="66" width="64" height="68"/>' if night else f'<image href="{src("b_sun.webp")}" x="62" y="62" width="76" height="76"/>')
    return f'''<svg viewBox="0 0 200 200" width="{s}" height="{s}" class=lift>
<circle cx="100" cy="100" r="86" fill="{CREAM}" filter="url(#r)"/>
<g filter="url(#w)" fill="none" stroke-width="24"><path d="{arc(100, 100, 67, d + 3, n - 3)}" stroke="{OCHRE}"/><path d="{arc(100, 100, 67, n + 3, d - 3)}" stroke="#343B7C"/></g>{core}
<path d="M100 50L87 9Q100 15 114 8Z" fill="{RED if night else INK}" stroke="{CREAM}" stroke-width="4" stroke-linejoin="round" filter="url(#r2)"/></svg>'''


def key(k):
    return (f'<span style="position:relative;display:inline-grid;place-items:center;width:54px;height:54px;color:{INK};font-size:40px;line-height:50px">'
            f'<svg viewBox="0 0 54 54" style="position:absolute;inset:0;z-index:0;filter:url(#r2)"><rect x="3" y="3" width="48" height="48" rx="5" fill="{CREAM}"/></svg><span style="position:relative">{k}</span></span>')


def hud(night=False):
    dabs = "".join(f'<circle cx="{16 + i * 30}" cy="16" r="10" fill="{CREAM if i < 2 else "none"}" stroke="{CREAM}" stroke-width="3"/>' for i in range(3))
    _, label, t = STATE[night]
    act = "" if night else stroke(660, 914, 600, 96) + f'<div class="abs row" style="left:0;width:1920px;top:934px;justify-content:center;gap:20px;font-size:46px;line-height:56px">{key("E")}Взаимодействовать</div>'
    eye = (blot(64, 896, 120, gl("eye", 78, "#FF7A5C"), 40) + stroke(150, 916, 300, 80) + f'<div class=abs style="left:206px;top:928px;font-size:42px;color:#FF9A80">замечают!</div>' if night
           else blot(64, 896, 120, gl("eye_off", 74), 40))
    return page(CSS, f'''{DEFS}<img class=bg src="{src("bg_night.jpg" if night else "bg_calm.jpg")}">
{stroke(-90, 34, 560, 100)}<div class="abs row" style="left:52px;top:52px;gap:8px">{"".join(heart(i < 3) for i in range(5))}</div>
{stroke(-90, 142, 330, 78)}<div class="abs row" style="left:62px;top:152px;gap:16px;font-size:50px;line-height:64px">{im("b_vabo", 40, "filter:saturate(2) brightness(1.06)")}128</div>
{stroke(1350, 82, 500, 92) if night else stroke(1440, 84, 400, 88)}<div class=abs style="right:240px;top:98px;font-size:44px;line-height:60px">{label} {t}</div>
<div class=abs style="right:44px;top:36px">{clock(night)}</div>{eye}{act}
{blot(1330, 900, 108, gl("roll", 66), 0)}{stroke(1310, 1004, 148, 46)}<svg class=abs viewBox="0 0 92 32" style="left:1338px;top:1011px;width:92px;filter:url(#r2)">{dabs}</svg>
{blot(1452, 900, 108, gl("jump", 62), 70)}{blot(1574, 900, 108, gl("dash", 66), 150)}{blot(1574, 780, 96, gl("slam", 56, "#7F84A8"), 220)}
{blot(1692, 868, 172, im("b_sword", 118), 300)}''')


GOODS = [("b_goods_heart", "Сердце Амуриши", "+1 сердце", 60), ("b_goods_fist", "Крепкий кулак", "бьёт сильнее", 45), ("b_goods_feather", "Перо ветра", "рывок дальше", 40),
         ("b_mace", "Булава", "тяжёлое оружие", 150), ("b_stone", "Камень Ткакамча", "шире волна удара", 75), ("b_sword", "Меч", "уже твой", 0)]


def menu():
    cards = ""
    for i, (p, n, d, c) in enumerate(GOODS):
        x, y = 1012 + i % 3 * 258, 232 + i // 3 * 316
        price = f'<div class=row style="justify-content:center;gap:10px;font-size:42px;line-height:48px;color:{INK if c <= 128 else "#A9432F"}">{im("b_vabo", 26)}{c}</div>' if c else f'<div style="font-size:38px;line-height:48px;opacity:.6">куплено</div>'
        cards += (f'<div class=abs style="left:{x}px;top:{y}px;width:252px;text-align:center;{"" if c else "opacity:.7"}"><div style="height:176px;display:grid;place-items:center">'
                  f'<img src="{src(p + ".webp")}" style="max-width:170px;max-height:168px;mix-blend-mode:multiply"></div><div style="font-size:38px;line-height:44px;white-space:nowrap">{n}</div>{price}</div>')
    ring = (f'<svg class=abs viewBox="0 0 300 240" style="left:1246px;top:214px;width:300px;height:212px;filter:url(#r)"><path d="M210 22C120 -2 26 40 26 118C26 200 110 224 170 218C246 210 284 160 274 100C268 58 236 34 188 26" fill="none" stroke="{RED}" stroke-width="7" stroke-linecap="round"/></svg>')
    return page(CSS + f".ink{{color:{INK}}}", f'''{DEFS}<img class=bg src="{src("bg_shore.jpg")}" style="filter:blur(7px) brightness(.62) saturate(.8);transform:scale(1.03)">
<div class=bg style="background:rgba(24,30,62,.42)"></div>
<img class=abs src="{src("b_paper.webp")}" style="left:60px;top:28px;width:1800px;height:1024px;filter:drop-shadow(0 18px 40px rgba(10,14,36,.55))">
<div class=ink><img class=abs src="{src("b_trader.webp")}" style="left:322px;top:92px;height:668px;mix-blend-mode:multiply">
<div class=abs style="left:160px;top:772px;width:720px;text-align:center"><div style="font-size:64px;line-height:70px">Хранитель Памяти</div>
<div style="font-size:40px;line-height:46px;opacity:.9;margin-top:8px">«Собери осколки Квантубикеи. Но знай: цена может быть выше, чем ты думаешь»</div></div>
<div class=abs style="left:1020px;top:112px;font-size:76px;line-height:90px">Лавка памяти</div>
<div class="abs row" style="right:176px;top:122px;gap:14px;font-size:56px;line-height:70px">{im("b_vabo", 44)}128</div>
{cards}{ring}
<div class=abs style="left:1020px;top:876px;font-size:40px;line-height:46px"><span style="color:{RED}">Крепкий кулак</span>: каждый удар на четверть сильнее</div>
<div class="abs row" style="left:1020px;top:930px;gap:14px;font-size:40px">{key2("E")}Купить<span style="width:34px"></span>{key2("Esc", 78)}Закрыть</div></div>''')


def key2(k, w=52):
    return (f'<span style="position:relative;display:inline-grid;place-items:center;width:{w}px;height:52px;font-size:36px;line-height:48px"><svg viewBox="0 0 {w} 52" style="position:absolute;inset:0;filter:url(#r2)">'
            f'<rect x="3" y="3" width="{w - 6}" height="46" rx="6" fill="none" stroke="{INK}" stroke-width="3.5"/></svg>{k}</span>')
