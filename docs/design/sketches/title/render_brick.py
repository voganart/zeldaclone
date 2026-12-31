"""Каменная кладка: подписи 1–3 листом, готовые логотипы без фона. python render_brick.py [номер подписи для игры]"""
import subprocess, tempfile, pathlib, sys
from PIL import Image
H = pathlib.Path(__file__).resolve().parent
KIT = H.parents[3] / "assets/ui/kit"
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"

def shot(q, out, prof, k=1):
    subprocess.run([EDGE, "--headless=new", "--disable-gpu", "--no-first-run", f"--user-data-dir={prof}", "--allow-file-access-from-files", "--hide-scrollbars",
        "--default-background-color=00000000", f"--force-device-scale-factor={k}", "--window-size=1000,700", "--virtual-time-budget=15000", f"--screenshot={out}", (H / "title_brick.html").as_uri() + "?v=A&" + q], capture_output=True)
    return Image.open(out).convert("RGBA").crop((0, 0, 1000 * k, 560 * k))

with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as prof:
    if len(sys.argv) > 1:
        assert sys.argv[1] in "123", "номер подписи: 1, 2 или 3"
        for lang, en in (("ru", 0), ("en", 1)):
            im = shot(f"sub={sys.argv[1]}&en={en}&clear=1", KIT / f"logo_{lang}.png", prof, 2)
            x0, y0, x1, y1 = im.getbbox()
            im.crop((x0 - 8, y0 - 8, x1 + 8, y1 + 8)).save(KIT / f"logo_{lang}.png")
    else:
        w = Image.new("RGB", (1500, 840))
        for i in range(3):
            for en in (0, 1):
                im = shot(f"sub={i + 1}&en={en}", H / "_tmp.png", prof).convert("RGB").crop((0, 90, 1000, 370))
                w.paste(im.resize((750, 210)) if en else im.resize((750, 210)), (750 * en, 280 * i + 35))
        w.save(H / "brick_subtitles.png")
        (H / "_tmp.png").unlink()
