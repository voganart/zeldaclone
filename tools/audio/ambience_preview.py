"""Прослушивание и проверка фона: по 8 секунд каждого уровня подряд, таблица — из level_ambience.gd.

  python tools/audio/ambience_preview.py

Пишет docs/design/audio/ambience_preview.mp3 и .md с метками времени. Редкие звуки стоят чаще, чем в игре.
"""
import re
import subprocess

import numpy as np

from gen_ambience import OUT, ROOT, SR, lufs, read

DOCS = ROOT / "docs" / "design" / "audio"
TABLE = ROOT / "common" / "components" / "ambience" / "level_ambience.gd"
SECONDS, FADE = 8.0, 0.4
FAR = -4.0 # звук в стороне от камеры
BOOST = 12.0 # в игре фон тихий, здесь поднят одинаково для всех


def tables():
    names = {"true": True, "false": False}
    text = re.sub(r"\s+#.*", "", TABLE.read_text(encoding="utf-8"))
    for name, value in re.findall(r"^const (\w+)(?:: [^=]+?)? ?:?= (\{.*?^\}|[-\d.]+$)", text, re.M | re.S):
        names[name] = eval(value, {}, names)
    return names["LEVELS"], names["SPOTS"], names["OFF"]


def check_loop(name):
    x = read(f"ambience/{name}.ogg")
    steps = abs(np.diff(x, axis=0)).max(1)
    jump = abs(x[0] - x[-1]).max()
    limit = np.quantile(steps, 0.999)
    k = int(0.1 * SR)
    edge = 20 * np.log10(x[:k].std() / x[-k:].std())
    print("%-13s %5.1f LUFS  peak %.2f  seam %.4f, usual step to %.4f, edge %+.1f dB  %s" % (name, lufs(x), abs(x).max(), jump, limit, edge, "ok" if jump <= limit else "CLICK"))
    return x


def main():
    levels, spots, off = tables()
    n = int(SECONDS * SR)
    beds = {}
    parts, lines = [], ["# Фон уровней: прослушивание", "", "Файл `ambience_preview.mp3`, по 8 секунд на уровень. Громче, чем в игре, на %d дБ; редкие звуки стоят чаще." % BOOST, "", "| Время | Уровень | Петли | Редкие звуки |", "| --- | --- | --- | --- |"]
    shows = [(level, 0) for level in levels if level not in ("Hub", "playground")]
    for level, night in shows:
        table = levels[level]
        y = np.zeros((n, 2))
        used = []
        for name in table["beds"]:
            if name not in beds:
                beds[name] = check_loop(name)
            db = table["beds"][name][night]
            if db > off:
                used.append(name)
                y += np.take(beds[name], np.arange(n) + 5 * SR, axis=0, mode="wrap") * 10 ** (db / 20)
        quiet = lufs(y)
        here = list(table["night" if night else "day"])
        for other in ("day", "night"):
            for name in table[other]:
                missing = [i for i in range(1, spots[name]["count"] + 1) if not (OUT / f"{name}_{i}.ogg").exists()]
                assert not missing, (name, missing)
        rng = np.random.default_rng(1)
        slots = max(3, len(here))
        for i in range(slots):
            name = here[i % len(here)]
            x = read(f"ambience/{name}_{i // len(here) + 1}.ogg").mean(1)
            at = int((0.5 + i * 7.0 / slots) * SR)
            x = x[:n - at] * 10 ** ((spots[name]["db"] + FAR) / 20)
            pan = rng.uniform(0.2, 0.8)
            y[at:at + len(x)] += np.outer(x, [np.cos(pan * np.pi / 2), np.sin(pan * np.pi / 2)]) * 1.41
        print("== %-28s beds %.1f LUFS, with spots %.1f, peak %.2f" % (level, quiet, lufs(y), abs(y).max()))
        k = int(FADE * SR)
        y[:k] *= np.linspace(0, 1, k)[:, None]
        y[-k:] *= np.linspace(1, 0, k)[:, None]
        start = int(len(parts) * SECONDS)
        lines.append("| %d:%02d | %s | %s | %s |" % (start // 60, start % 60, level, ", ".join(used), ", ".join(here)))
        parts.append(y)
    DOCS.mkdir(parents=True, exist_ok=True)
    mix = np.clip(np.concatenate(parts) * 10 ** (BOOST / 20), -0.98, 0.98)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-b:a", "160k", str(DOCS / "ambience_preview.mp3")], input=mix.astype(np.float32).tobytes(), check=True)
    (DOCS / "ambience_preview.md").write_text("\n".join(lines) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
