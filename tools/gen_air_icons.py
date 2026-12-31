"""Кружки ударов с воздуха для экрана: рисунок из лавки на тёмном круге, как у кулака и клубка.

Рисунки: tools/comfyui/gen_bestiary.py bake air_fists air_sword air_yarn -> assets/ui/shop/
Запуск: python tools/gen_air_icons.py -> assets/ui/diary/ground_slam.png, plunge.png, yarn_storm.png
"""
import numpy as np
from PIL import Image, ImageFilter

SHOP, DIARY = "assets/ui/shop/", "assets/ui/diary/"
N = 344
# Чистый круг: у кулака закрашиваем середину тоном самого круга
card = np.asarray(Image.open(DIARY + "fists.png").convert("RGBA")).astype(float)
y, x = np.mgrid[:N, :N] - N / 2
away = np.hypot(x, y)
ring = (away > 104) & (away < 118)
card[away < 104] = np.median(card[ring], axis=0)
soft = np.asarray(Image.fromarray(card.astype("uint8")).filter(ImageFilter.GaussianBlur(5)))
mix = (away < 112)[..., None]
card = Image.fromarray(np.where(mix, soft, card).astype("uint8"))

for name, out, size in (("air_fists", "ground_slam", 232), ("air_sword", "plunge", 246), ("air_yarn", "yarn_storm", 246)):
    art = Image.open(SHOP + name + ".png").convert("RGBA")
    art.thumbnail((size, size), Image.LANCZOS)
    # Тёмная тушь на тёмном круге пропадает: под рисунок кладём светлую кайму
    line = Image.new("L", (N, N))
    at = ((N - art.width) // 2, (N - art.height) // 2)
    line.paste(art.getchannel("A"), at)
    line = line.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(1))
    done = card.copy()
    done.paste((226, 218, 202, 255), mask=line)
    done.alpha_composite(art, at)
    done.save(DIARY + out + ".png")
