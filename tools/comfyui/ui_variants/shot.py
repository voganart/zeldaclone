"""HTML -> PNG через headless Edge с отдельным профилем."""
import subprocess, sys, tempfile
from pathlib import Path
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"


def shot(html, png, w=1920, h=1080):
    html, png = Path(html).resolve(), Path(png).resolve()
    png.unlink(missing_ok=True)
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as prof:
        subprocess.run([EDGE, "--headless=new", f"--user-data-dir={prof}", "--no-first-run", "--disable-extensions", "--hide-scrollbars",
                        "--allow-file-access-from-files", "--force-device-scale-factor=1", "--virtual-time-budget=4000",
                        f"--window-size={w},{h}", f"--screenshot={png}", html.as_uri()], check=True, capture_output=True, timeout=120)
    if not png.exists():
        raise SystemExit("нет скриншота " + str(png))


if __name__ == "__main__":
    shot(*sys.argv[1:3], *map(int, sys.argv[3:5]))
