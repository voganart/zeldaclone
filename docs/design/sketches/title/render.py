"""Снимает варианты названия и листы через Edge. Запуск: python render.py  (нужен интернет: Google Fonts)."""
import subprocess, tempfile, pathlib, sys
from PIL import Image
H = pathlib.Path(__file__).resolve().parent
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
BOX = {"A": (50, 145, 960, 345), "B": (48, 92, 912, 342), "C": (46, 118, 944, 348), "D": (58, 118, 972, 318), "E": (55, 52, 955, 352)}

def shot(page, out, w, h, prof):
    # окно headless выше нужного: нижняя полоса иначе обрезается
    subprocess.run([EDGE, "--headless=new", "--disable-gpu", "--no-first-run", f"--user-data-dir={prof}", "--allow-file-access-from-files",
        "--hide-scrollbars", f"--window-size={w},{h + 140}", "--virtual-time-budget=15000", f"--screenshot={out}", (H / page.split("?")[0]).as_uri() + ("?" + page.split("?")[1] if "?" in page else "")], capture_output=True)
    Image.open(out).convert("RGB").crop((0, 0, w, h)).save(out)

with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as prof:
    for v, b in BOX.items():
        o = H / f"title_{v}.png"
        shot(f"title_variants.html?v={v}", o, 1000, 560, prof)
        im = Image.open(o).crop(b)
        im.resize((200, round(200 * im.height / im.width)), Image.LANCZOS).save(H / f"small_{v}.png")
    now = H / "title_now.png"
    if len(sys.argv) > 1:  # путь к снимку автора
        s = Image.open(sys.argv[1]).convert("RGB")
        s.crop((0, 0, 833, 467)).resize((1000, 560), Image.LANCZOS).save(now)
        t = s.crop((40, 50, 780, 350)); t.resize((200, 81), Image.LANCZOS).save(H / "small_now.png")
    shot("sheet.html", H / "title_variants.png", 2040, 2136, prof)
    if (H / "fonts_ui.html").exists():
        shot("fonts_ui.html", H / "fonts_ui.png", 2000, 970, prof)
