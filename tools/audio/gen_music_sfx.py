"""Музыка уровней, колыбельная Вабиты, звуки меню и ящиков. Нужны запущенный ComfyUI (Stable Audio 3 small) и ffmpeg.

  python tools/audio/gen_music_sfx.py [music] [lullaby] [ui] [crate]

Музыка уровней — перепев слоёв заглавной темы: 120 ударов в минуту, ля минор, Am–F–C–G, петля 32 с.
"""
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "comfyui"))
import audio_client  # noqa: E402

AUDIO = ROOT / "assets" / "audio"
CACHE = Path(tempfile.gettempdir()) / "zelda_audio"
SR = 44100
LOOP = 32.0
FADE = 2.0 # хвост петли вливается в её начало

STYLE = ", 120 bpm, A minor, instrumental, high quality"
# слой: (слой заглавной темы, seed, denoise, описание)
MUSIC = {
    "dawn_base": ("base", 1, 0.7, "Warm orchestral folk adventure theme, acoustic guitar arpeggios, light strings, soft hand percussion, hopeful, morning ruins, Ghibli style"),
    "dawn_calm": ("calm", 2, 0.7, "Gentle wooden flute melody with soft felt piano, airy strings, quiet morning, tender and hopeful, Ghibli style"),
    "dawn_combat": ("combat", 2, 0.7, "Energetic orchestral folk battle music, taiko drums, driving strings ostinato, plucked lute, playful adventure fight"),
    "gardens_base": ("base", 5, 0.8, "Dreamy flooded gardens theme, harp arpeggios, marimba, pizzicato strings, soft pads, gentle water mood, Ghibli style"),
    "gardens_calm": ("calm", 2, 0.7, "Lonely clarinet and celesta melody, harp, airy pads, overgrown greenhouse, mysterious and tender"),
    "gardens_combat": ("combat", 2, 0.7, "Tense playful battle, taiko drums, pizzicato and staccato strings, marimba runs"),
}
LEVELS = {"base": -17.5, "calm": -17.5, "combat": -14.5} # громкость слоёв заглавной темы

CRATE = "Wooden crate smashed apart by a punch, sharp crack, planks breaking, splinters and wood pieces clattering on the ground, close up, dry, game sound effect"
CRATE_B = "Old wooden box breaking, crunchy wood snap, small planks falling, satisfying cartoon game sound, dry"
TAP = "Soft low wooden tap, notebook closing softly, user interface back button, short, dry"
PIANO = "Single felt piano note C4, one-shot, soft, clean, sustained decay"
BOX = "Single music box note C5, one-shot, clean, delicate, long decay"


def read(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "2", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2).astype(np.float64)


def write(path, x, *codec):
    path.parent.mkdir(parents=True, exist_ok=True)
    channels = 1 if x.ndim == 1 else 2
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(channels), "-i", "-", *codec, str(path)], input=x.astype(np.float32).tobytes(), check=True)
    print(path.relative_to(ROOT), "%.2f s" % (len(x) / SR), "peak %.2f" % abs(x).max(), "rms %.1f" % (20 * np.log10(np.sqrt((x ** 2).mean()))))


def generate(kind, prompt, seconds, seed, ref=None, denoise=1.0, tag="a"):
    CACHE.mkdir(exist_ok=True)
    out = CACHE / f"{tag}_{seed}_{int(denoise * 100)}.flac"
    if not out.exists():
        audio_client.run(audio_client.graph(kind, prompt, seconds, seed, ref, denoise), out)
    return read(out)


def limit(x, ceiling=0.89):
    return ceiling * np.tanh(x / ceiling)


def resample(x, semitones):
    k = 2 ** (semitones / 12)
    at = np.arange(int(len(x) / k)) * k
    return np.interp(at, np.arange(len(x)), x)


def trim(x, threshold=0.05):
    start = max(0, int(np.argmax(abs(x) > threshold * abs(x).max())) - 40)
    return x[start:]


def fade_out(x, seconds):
    n = min(len(x), int(seconds * SR))
    x = x.copy()
    x[-n:] *= np.linspace(1, 0, n) ** 2
    return x


def music():
    refs = {}
    CACHE.mkdir(exist_ok=True)
    for layer in LEVELS:
        bar = read(AUDIO / "music" / f"Music_layer_{layer}.mp3")[: 16 * SR]
        path = CACHE / f"ref_{layer}.wav"
        write_ref = np.tile(bar, (3, 1))[: 36 * SR]
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", str(path)], input=write_ref.astype(np.float32).tobytes(), check=True)
        refs[layer] = audio_client.upload(path)
    for name, (layer, seed, denoise, prompt) in MUSIC.items():
        x = generate("music", prompt + STYLE, 36.0, seed, refs[layer], denoise, name)
        n, f = int(LOOP * SR), int(FADE * SR)
        y = x[:n].copy()
        k = np.linspace(0, 1, f)[:, None]
        y[:f] = x[:f] * np.sqrt(k) + x[n:n + f] * np.sqrt(1 - k)
        y *= 10 ** (LEVELS[layer] / 20) / np.sqrt((y ** 2).mean())
        write(AUDIO / "music" / f"{name}.ogg", limit(y), "-c:a", "libvorbis", "-q:a", "5")


# Мотив: верхний голос заглавной темы (до–ля–до–ре, до–ля–соль), вдвое медленнее. (доля, нота, длина)
MOTIF = [
    (0, 72, 3), (3, 69, 1), (4, 72, 2), (6, 74, 2), (8, 72, 3), (11, 69, 1), (12, 67, 4),
    (16, 72, 3), (19, 74, 1), (20, 76, 2), (22, 74, 2), (24, 72, 2), (26, 74, 2), (28, 69, 4),
]
CHORDS = [(57, 64, 69, 72), (53, 60, 65, 69), (48, 55, 64, 67), (55, 62, 67, 71)] * 2 # Am F C G


def lullaby():
    piano, box = (trim(generate("sfx", p, 3.0, 1 + s, tag=t).mean(1)) for p, s, t in ((PIANO, 1, "piano"), (BOX, 2, "box")))
    piano, box = piano / abs(piano).max(), box / abs(box).max()
    total = int(LOOP * SR)
    mix = np.zeros((total, 2))

    def play(sample, root, note, beat, gain, pan):
        y = fade_out(resample(sample, note - root), 0.3) * gain
        at = (int(beat * SR) + np.arange(len(y))) % total # хвост последних нот переходит в начало петли
        np.add.at(mix[:, 0], at, y * np.cos(pan * np.pi / 2))
        np.add.at(mix[:, 1], at, y * np.sin(pan * np.pi / 2))

    for i, chord in enumerate(CHORDS):
        for j, step in enumerate((0, 1, 2, 3, 2, 1, 2, 1)):
            play(piano, 72, chord[step], i * 4 + j * 0.5, 0.30 if j == 0 else 0.17, 0.35 + 0.06 * step)
    for beat, note, length in MOTIF:
        play(box, 84, note + 12, beat, 0.42, 0.6)
        play(piano, 72, note, beat, 0.22, 0.45)
    # Небольшой зал: три отражения по кругу петли
    wet = sum(np.roll(mix[:, ::-1], int(t * SR), axis=0) * g for t, g in ((0.043, 0.22), (0.097, 0.16), (0.171, 0.12), (0.29, 0.08)))
    mix += wet
    mix *= 10 ** (-19 / 20) / np.sqrt((mix ** 2).mean())
    write(AUDIO / "music" / "vabita_lullaby.ogg", limit(mix), "-c:a", "libvorbis", "-q:a", "5")


def ui():
    """Переход по кнопкам. Нажатия собирает gen_hands_sfx.py."""
    tap = trim(generate("sfx", TAP, 1.0, 5, tag="tap").mean(1))[: int(0.12 * SR)]
    y = resample(fade_out(tap / abs(tap).max(), 0.05), 9)[: int(0.08 * SR)]
    y = fade_out(y, 0.04)
    write(AUDIO / "sfx" / "ui" / "ui_focus.wav", y / abs(y).max() * 0.30, "-c:a", "pcm_s16le")


def crate():
    hits = [trim(generate("sfx", CRATE, 2.0, s, tag="crate").mean(1)) for s in (1, 3, 6, 8)]
    debris = [trim(generate("sfx", CRATE_B, 2.0, s, tag="crate_b").mean(1)) for s in (2, 3, 4, 5)]
    t = np.arange(int(0.22 * SR)) / SR
    thump = np.sin(2 * np.pi * (62 * t + 5.0 * (1 - np.exp(-t * 28)))) * np.exp(-t * 20)
    for i, (hit, fall) in enumerate(zip(hits, debris)):
        y = np.zeros(int(1.15 * SR))
        for part, at, gain in ((hit, 0.0, 0.8), (thump, 0.0, 0.55), (fall, 0.11, 0.6)):
            start = int(at * SR)
            part = part[: len(y) - start] / abs(part).max()
            y[start: start + len(part)] += part * gain
        y = limit(fade_out(y, 0.4) * 2.2)
        write(AUDIO / "sfx" / "crate" / f"crate_break_0{i + 1}.wav", y / abs(y).max() * 0.85, "-c:a", "pcm_s16le")


if __name__ == "__main__":
    jobs = {"music": music, "lullaby": lullaby, "ui": ui, "crate": crate}
    for job in sys.argv[1:] or jobs:
        jobs[job]()
