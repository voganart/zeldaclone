"""Сводный лист: три колонки с подписями."""
from common import *

V = [
    ("A", "Чистый воздух", "Montserrat", "700", "Ни одной плашки: тонкая линия, гранёные сердца и Вабо, подсказки рядом с Тико. Пауза — список без кнопок и кристалл с памятью о доме.",
     "Лёгкий и современный, не спорит с миром. Проще всех внедрить.", "Белая линия на светлом небе держится на тени.", ["#FFFBEF", "#8FF1FA", "#FF6257", "#FFD37A", "#0B3B47"]),
    ("B", "Дневник Тико", "Caveat", "700", "Тушь и акварель: HUD лежит на мазках кисти, меню — разворот дневника с рисунками. Выбор обводится красной кистью.",
     "Больше всего характера, картинки рассказывают историю.", "Мазки заметнее в кадре; каждому предмету нужен рисунок.", ["#FBF1DC", "#1F2449", "#E2482F", "#E7A93B", "#5FC3CF"]),
    ("C", "Механизм Хранителя", "Pal", "700", "HUD — один предмет: амулет Тико, в нём часы, вокруг сердца. Лавка — каменное колесо с гнёздами для Вабо.",
     "Связан с сюжетом и руинами, выглядит дороже всех.", "Тяжелее остальных, больше всего графики и работы.", ["#F6EAD0", "#E3BE7A", "#3A3F9A", "#7FF0F8", "#142A33"]),
]


def build(render):
    cols = ""
    for k, name, font, w, idea, plus, minus, pal in V:
        im = lambda n: f'<img src="{(OUT / f"{k}_{n}.png").as_uri()}" style="width:960px;height:540px;margin-top:20px;border-radius:4px">'
        chips = "".join(f'<span style="width:84px;height:46px;background:{c};border:1px solid #ffffff40"></span>' for c in pal)
        cols += f'''<div style="width:960px"><div style="font:{w} {100 if k == "B" else 76}px/110px {font};white-space:nowrap"><span style="color:#8FF1FA">{k}</span>&nbsp;{name}</div>
{im("hud")}{im("hud_night")}{im("menu")}
<p style="margin-top:36px">{idea}</p><p><b>Плюс.</b> {plus}</p><p><b>Риск.</b> {minus}</p><div style="display:flex;margin-top:30px">{chips}</div></div>'''
    html = page("html,body{width:3080px!important;height:2340px!important;background:#152329;color:#F3EFE4;font-family:Montserrat}p{font-size:32px;line-height:46px;margin-top:16px}",
                f'<div style="display:flex;gap:50px;padding:50px">{cols}</div>')
    render(html, "overview", 3080, 2340)
