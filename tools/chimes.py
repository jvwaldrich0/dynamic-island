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


def sweep(length, start, end, fade, curve=1.0, attack=0.003):
    """One gliding tone, from one pitch to another."""
    t = np.arange(int(length * RATE)) / RATE
    freq = start + (end - start) * (t / length) ** curve
    return np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-t / fade) * np.minimum(1, t / attack)


def drip(freq):
    """One drop falling into water: a tick as it lands, then the bubble it leaves, rising as it closes."""
    out = np.zeros(int(0.32 * RATE))
    tick = sweep(0.02, freq * 3.2, freq * 2.4, 0.004, attack=0.0005) * 0.35
    bubble = sweep(0.26, freq, freq * 1.9, 0.055, 1.3)
    out[: len(tick)] += tick
    at = int(0.028 * RATE)
    out[at : at + len(bubble)] += bubble
    return out


def pluck(freq, length, fade):
    """A plucked string: every overtone at once, the high ones gone first."""
    return note(freq, length, [(n, 1 / n**1.3, fade / n**0.8) for n in range(1, 9)], 0.0015)


def breath(length, start, end, attack, vibrato=0.0, air=0.0, overtone=0.12):
    """A blown tone, with some air in it."""
    t = np.arange(int(length * RATE)) / RATE
    freq = start + (end - start) * np.minimum(1, t / length * 1.6)
    phase = 2 * np.pi * np.cumsum(freq * (1 + vibrato * np.sin(2 * np.pi * 5.5 * t))) / RATE
    noise = np.convolve(np.random.default_rng(7).normal(size=len(t)), np.hanning(24) / 12, "same")
    shape = np.minimum(1, t / attack) * np.minimum(1, (length - t) / (length * 0.45)) ** 1.5
    return (np.sin(phase) + overtone * np.sin(2 * phase) + air * noise) * shape


def square(freq, length, fade):
    """An old game console's voice, without the overtones that would hiss."""
    return note(freq, length, [(n, 1 / n, fade) for n in range(1, 12, 2) if freq * n < 14000])


def swell(freq, length):
    """A note that comes up slowly and goes the same way, two voices slightly apart."""
    t = np.arange(int(length * RATE)) / RATE
    tone = sum(loud * np.sin(2 * np.pi * freq * r * t) for r, loud in ((1, 1), (1.004, 0.8), (2, 0.2), (3, 0.06)))
    return tone * np.sin(np.pi * (t / length) ** 0.6) ** 2


def even(sound, level=0.19, peak=0.85):
    """As loud as the others: by the loudest tenth of a second, low notes counting for less, as in the ear."""
    spectrum = np.fft.rfft(sound, axis=0)
    f = np.maximum(np.fft.rfftfreq(len(sound), 1 / RATE), 1)[:, None]
    weight = 1.26 * 12194**2 * f**4 / ((f**2 + 20.6**2) * np.sqrt((f**2 + 107.7**2) * (f**2 + 737.9**2)) * (f**2 + 12194**2))
    heard = (np.fft.irfft(spectrum * weight, len(sound), axis=0) ** 2).mean(axis=1)
    window = int(0.1 * RATE)
    total = np.concatenate([[0], np.cumsum(heard)])
    loudest = np.sqrt((total[window:] - total[:-window]).max() / window)
    return sound * min(level / loudest, peak / np.abs(sound).max())


MALLET = [(1, 1.0, 0.3), (2, 0.25, 0.16), (4.0, 0.3, 0.09), (9.2, 0.07, 0.03)]
KALIMBA = [(1, 1.0, 0.42), (2, 0.1, 0.2), (5.4, 0.2, 0.05), (8.9, 0.06, 0.02)]
XYLOPHONE = [(1, 1.0, 0.13), (3, 0.35, 0.06), (6.1, 0.14, 0.025)]
BELL = [(0.5, 0.25, 0.9), (1, 1.0, 0.75), (1.2, 0.35, 0.5), (1.5, 0.25, 0.4), (2, 0.5, 0.45), (2.67, 0.2, 0.25), (4.1, 0.1, 0.12)]
TRIANGLE = [(1, 1.0, 0.7), (2.76, 0.5, 0.5), (5.4, 0.22, 0.3)]
TUBE = [(1, 1.0, 0.6), (2.76, 0.35, 0.22), (5.4, 0.1, 0.09)]
BOWL = [(1, 1.0, 1.1), (1.006, 0.8, 1.1), (2.71, 0.4, 0.7), (2.73, 0.3, 0.7), (5.1, 0.12, 0.3)]
PIANO = [(n * (1 + 0.0004 * n * n), 1 / n**1.5, 0.5 / n**0.6) for n in range(1, 8)]
WOOD = [(1, 1.0, 0.03), (2.4, 0.5, 0.018), (4.3, 0.25, 0.01)]
DOOR = [(1, 1.0, 0.55), (2, 0.18, 0.3), (3, 0.16, 0.2), (4.2, 0.05, 0.08)]

# The keys are the ones in SOUNDS, in qml/logic.js.
CHIMES = {
    "glass": mix(1.3, (0, 0.42, 0.8, note(1174.7, 1.2, GLASS)), (0.11, 0.58, 1.0, note(1760.0, 1.2, GLASS))),
    "marimba": mix(1.1, (0, 0.38, 0.8, note(784.0, 0.9, MARIMBA)), (0.1, 0.5, 0.85, note(1174.7, 0.9, MARIMBA)), (0.2, 0.62, 1.0, note(987.8, 0.9, MARIMBA))),
    "drop": mix(0.7, (0, 0.45, 0.9, drop()), (0.12, 0.55, 0.7, drop())),
    # In the manner of a phone's three quick notes, with a tune of its own.
    "phone": even(mix(1.2, (0, 0.42, 0.85, note(1046.5, 1.0, MALLET)), (0.105, 0.5, 0.9, note(1318.5, 1.0, MALLET)), (0.21, 0.58, 1.0, note(1568.0, 1.0, MALLET)))),
    "waterdrop": even(mix(0.6, (0, 0.5, 1.0, drip(820)))),
    "rain": even(mix(1.2, *((at, pan, loud, drip(f)) for at, pan, loud, f in (
        (0, 0.3, 0.8, 900), (0.13, 0.7, 0.55, 1240), (0.22, 0.45, 0.9, 760), (0.38, 0.8, 0.5, 1420), (0.47, 0.25, 0.65, 1050), (0.66, 0.6, 0.45, 860))))),
    "bubbles": even(mix(0.8, *((i * 0.075, 0.3 + 0.1 * i, 0.6 + 0.08 * i, sweep(0.11, 380 + 95 * i, 760 + 190 * i, 0.04, 1.4)) for i in range(5)))),
    "pop": even(mix(0.4, (0, 0.5, 1.0, sweep(0.09, 320, 1150, 0.022, 0.7, 0.001)))),
    "bell": even(mix(2.0, (0, 0.5, 1.0, note(880.0, 1.9, BELL)))),
    "triangle": even(mix(1.5, (0, 0.5, 1.0, note(2093.0, 1.4, TRIANGLE)))),
    "doorbell": even(mix(1.7, (0, 0.42, 1.0, note(830.6, 1.5, DOOR)), (0.36, 0.58, 1.0, note(659.3, 1.3, DOOR)))),
    "windchimes": even(mix(2.0, *((at, pan, loud, note(f, 1.4, TUBE)) for at, pan, loud, f in (
        (0, 0.25, 0.7, 1568.0), (0.09, 0.6, 0.6, 2093.0), (0.21, 0.4, 0.8, 1760.0), (0.3, 0.8, 0.5, 2637.0), (0.47, 0.55, 0.55, 2349.3))))),
    "bowl": even(mix(2.6, (0, 0.5, 1.0, note(392.0, 2.5, BOWL, 0.012)))),
    "piano": even(mix(1.5, (0, 0.42, 0.8, note(523.3, 1.4, PIANO)), (0.12, 0.5, 0.85, note(659.3, 1.3, PIANO)), (0.24, 0.58, 1.0, note(987.8, 1.2, PIANO)))),
    "harp": even(mix(1.6, *((i * 0.065, 0.3 + 0.08 * i, 0.7 + 0.06 * i, pluck(f, 1.2, 0.5)) for i, f in enumerate((523.3, 659.3, 784.0, 987.8, 1174.7, 1568.0))))),
    "kalimba": even(mix(1.3, (0, 0.4, 0.9, note(880.0, 1.1, KALIMBA)), (0.14, 0.6, 1.0, note(1318.5, 1.1, KALIMBA)))),
    "xylophone": even(mix(0.8, *((i * 0.075, 0.35 + 0.1 * i, 0.8 + 0.06 * i, note(f, 0.5, XYLOPHONE)) for i, f in enumerate((1046.5, 1174.7, 1396.9, 1760.0))))),
    "flute": even(mix(1.1, (0, 0.45, 0.9, breath(0.34, 784.0, 784.0, 0.05, 0.002, 0.08)), (0.27, 0.55, 1.0, breath(0.7, 1046.5, 1046.5, 0.06, 0.004, 0.08)))),
    "whistle": even(mix(0.7, (0, 0.48, 0.9, breath(0.2, 1350, 1900, 0.02, 0, 0.05, 0.03)), (0.23, 0.52, 1.0, breath(0.3, 2000, 1450, 0.02, 0, 0.05, 0.03)))),
    "bird": even(mix(0.9, *((at, pan, loud, sweep(length, a, b, length, 0.8, 0.008) * np.hanning(int(length * RATE))) for at, pan, loud, length, a, b in (
        (0, 0.4, 0.8, 0.09, 2700, 4100), (0.11, 0.4, 1.0, 0.1, 4200, 2900), (0.3, 0.6, 0.7, 0.07, 2900, 4300), (0.39, 0.6, 0.9, 0.07, 3000, 4400), (0.48, 0.6, 1.0, 0.13, 4500, 2800))))),
    "knock": even(mix(0.5, (0, 0.46, 0.85, note(520, 0.2, WOOD, 0.0008)), (0.13, 0.54, 1.0, note(560, 0.2, WOOD, 0.0008)))),
    "arcade": even(mix(0.7, *((i * 0.06, 0.5, 0.9, square(f, 0.3 if i == 3 else 0.07, 0.11)) for i, f in enumerate((587.3, 740.0, 880.0, 1174.7))))),
    "sonar": even(mix(1.8, (0, 0.5, 1.0, note(1244.5, 0.9, [(1, 1.0, 0.24)], 0.008)), (0.42, 0.25, 0.3, note(1244.5, 0.9, [(1, 1.0, 0.24)], 0.03)), (0.84, 0.75, 0.1, note(1244.5, 0.9, [(1, 1.0, 0.24)], 0.05)))),
    "dawn": even(mix(1.9, (0, 0.35, 0.8, swell(523.3, 1.4)), (0.15, 0.65, 0.8, swell(784.0, 1.4)), (0.32, 0.5, 0.9, swell(1174.7, 1.4)))),
}
for name, sound in CHIMES.items():
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "2", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "5", "-map_metadata", "-1", f"data/chimes/{name}.ogg"],
                   input=sound.astype("<f4").tobytes(), check=True)
