"""Маска глубины для параллакса титульного фона: зоны размечены вручную по title_bg.png (координаты 1440x810)."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
import numpy as np
W, H = 1440, 810
sky = np.linspace(0, 1, H)[:, None] * np.ones((1, W))
a = np.where(sky > 0.62, 60 + (sky - 0.62) / 0.38 * 90, 10 + sky * 60)      # облачное море приближается книзу
im = Image.fromarray(a.astype("uint8")); d = ImageDraw.Draw(im)
def zone(v, pts): d.polygon(pts, fill=v)
zone(70, [(255, 300), (335, 300), (335, 405), (255, 405)])
zone(95, [(335, 435), (475, 435), (475, 590), (335, 590)])
zone(115, [(640, 270), (875, 270), (875, 560), (640, 560)])
zone(115, [(1150, 250), (1430, 250), (1430, 515), (1150, 515)])
zone(150, [(740, 190), (960, 10), (1130, 20), (1190, 270), (1030, 430), (850, 410)])
zone(255, [(700, 810), (700, 650), (900, 625), (1025, 640), (1035, 420), (1185, 420), (1185, 610), (1230, 540), (1440, 540), (1440, 810)])
out = Path(__file__).resolve().parents[2] / "assets/ui/kit/title_depth.png"
im.filter(ImageFilter.GaussianBlur(16)).resize((640, 360), Image.LANCZOS).save(out)
