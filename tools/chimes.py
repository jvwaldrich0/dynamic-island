#!/usr/bin/env python3
"""Makes the notification sounds in data/chimes. They're drawn from scratch, partial by partial,
so they carry nobody's rights. Needs numpy and ffmpeg; run it from the repository's folder."""
import subprocess

import numpy as np

RATE = 48000


def note(freq, length, partials, attack=0.002):
    """One struck note. partials: (times the pitch, loudness, seconds to fade to a third)."""
    t = np.arange(int(length * RATE)) / RATE
    tone = sum(loud * np.sin(2 * np.pi * freq * ratio * t) * np.exp(-t / fade) for ratio, loud, fade in partials)
    return tone * np.minimum(1, t / attack)


# A wooden bar rings at 1, 4 and about 10 times its pitch; a glass one higher and longer.
MARIMBA = [(1, 1.0, 0.22), (3.98, 0.28, 0.07), (9.9, 0.08, 0.025)]
GLASS = [(1, 1.0, 0.38), (2.01, 0.22, 0.25), (3.02, 0.12, 0.14), (5.4, 0.07, 0.05)]


def mix(length, *notes):
    out = np.zeros((int(length * RATE), 2))
    for start, pan, loud, sound in notes:
        at = int(start * RATE)
        sound = sound[: len(out) - at]
        out[at : at + len(sound), 0] += sound * loud * np.sqrt(1 - pan)
        out[at : at + len(sound), 1] += sound * loud * np.sqrt(pan)
    # A little room: a few quiet, softened echoes.
    for delay, loud in ((0.031, 0.16), (0.047, 0.12), (0.083, 0.08), (0.127, 0.05)):
        d = int(delay * RATE)
        out[d:] += loud * out[:-d, ::-1]
    fade = int(0.08 * RATE)
    out[-fade:] *= np.linspace(1, 0, fade)[:, None]
    return out / np.abs(out).max() * 0.6


def drop():
    t = np.arange(int(0.16 * RATE)) / RATE
    freq = 620 + 900 * (t / 0.16) ** 1.6
    return np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-t / 0.05) * np.minimum(1, t / 0.003)


CHIMES = {
    "glass": mix(1.3, (0, 0.42, 0.8, note(1174.7, 1.2, GLASS)), (0.11, 0.58, 1.0, note(1760.0, 1.2, GLASS))),
    "marimba": mix(1.1, (0, 0.38, 0.8, note(784.0, 0.9, MARIMBA)), (0.1, 0.5, 0.85, note(1174.7, 0.9, MARIMBA)), (0.2, 0.62, 1.0, note(987.8, 0.9, MARIMBA))),
    "drop": mix(0.7, (0, 0.45, 0.9, drop()), (0.12, 0.55, 0.7, drop())),
}
for name, sound in CHIMES.items():
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "2", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "5", "-map_metadata", "-1", f"data/chimes/{name}.ogg"],
                   input=sound.astype("<f4").tobytes(), check=True)
