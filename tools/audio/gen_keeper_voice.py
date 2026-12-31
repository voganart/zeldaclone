"""Голос Замёрзшего Хранителя: сиплый старик, на каждом слове потрескивает лёд.  python tools/audio/gen_keeper_voice.py"""
from gen_monster_sfx import clock, envelope, noise
from gen_voices import GLASS, bank, body, gate, mix, np, put, talk, unit, SR


def old(rng, d, pitch, f1, f2=1150, **more):
    """Сип: голос дрожит, воздуха в нём больше, чем звука."""
    t = clock(d)
    air = noise(rng, d, 700, 3800) * envelope(t, more.get("attack", 0.03), more.get("release", 0.15))
    voice = talk(rng, d, pitch, f1, f2, 0.9, 0.12, 0.35, **more) * gate(t, 11, 0.3)
    return unit(voice + 0.3 * air)


def crackle(rng, d, count, low=1700, high=4600):
    y = np.zeros(int(d * SR))
    for at in rng.uniform(0, max(d - 0.1, 0.01), count):
        put(y, body(rng.uniform(low, high), GLASS, 0.09, 9), at, rng.uniform(0.25, 1.0))
    return y


def frozen_keeper():
    bank("frozen_keeper",
        windup=(3, lambda i, r: mix(0.9, (old(r, 0.75, ((0, 92 + 6 * i), (0.6, 120 + 9 * i), (1, 168 + 10 * i)), ((0, 360), (1, 640)), attack=0.15), 0, 1.0), (crackle(r, 0.8, 9), 0, 0.35))),
        hurt=(3, lambda i, r: mix(0.65, (old(r, 0.45, ((0, 190 + 14 * i), (1, 96)), ((0, 700), (1, 420)), attack=0.008), 0, 1.0), (crackle(r, 0.35, 8, 1300, 3600), 0, 0.6))),
        taunt=(2, lambda i, r: mix(1.6, *((old(r, 0.26, ((0, 128 - 9 * k + 8 * i), (1, 98 - 6 * k)), 560 - 40 * k, attack=0.02), 0.3 * k, 1.0 - 0.12 * k) for k in range(4)), (crackle(r, 1.4, 14), 0, 0.3))),
        death=(1, lambda i, r: mix(2.7, (crackle(r, 1.1, 34, 1100, 4200), 0, 0.7), (old(r, 1.9, ((0, 150), (0.3, 128), (1, 82)), ((0, 620), (0.5, 520), (1, 380)), attack=0.35, release=1.1), 0.55, 1.0))))


if __name__ == "__main__":
    frozen_keeper()
