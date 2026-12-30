"""sheet.py <имя листа> <колонок> <ширина кадра> <снимок> <снимок> … — снимки из play/ на один лист"""
import sys
from pathlib import Path
from PIL import Image
out, cols, w, *names = sys.argv[1:]
cols, w, d = int(cols), int(w), Path(__file__).resolve().parent / "play"
shots = [Image.open(d / f"{n}.png").convert("RGB") for n in names]
h = w * shots[0].height // shots[0].width
sheet = Image.new("RGB", (cols * w, -(-len(shots) // cols) * h))
for i, im in enumerate(shots):
    sheet.paste(im.resize((w, h)), (i % cols * w, i // cols * h))
sheet.save(d / f"{out}.png")
