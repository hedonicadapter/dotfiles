"""Synthesise a stomach growl: growl.py <out.wav>

A growl is gas bubbles squeezed through liquid: a fast, uneven run of short
low thumps whose pitch wanders. Each thump here is a decaying sine that rises
slightly, like a bubble. Seeded, so every build gives the same file.
"""

import math
import random
import struct
import sys
import wave

RATE = 44100
rng = random.Random(11)

# start s, length s, bubbles per second, pitch contour in Hz, loudness
GURGLES = [
    (0.10, 1.30, 34, [150, 230, 180, 120], 1.0),
    (1.55, 0.45, 24, [210, 300], 0.5),
    (2.10, 1.60, 28, [130, 170, 280, 200, 110], 0.9),
    (3.85, 0.35, 16, [260, 380], 0.35),
]
LENGTH = 4.6


def contour(points, x):
    pos = x * (len(points) - 1)
    i = min(int(pos), len(points) - 2)
    return points[i] + (points[i + 1] - points[i]) * (pos - i)


samples = [0.0] * int(LENGTH * RATE)


def bubble(at, pitch, amp):
    decay = rng.uniform(0.018, 0.045)
    rise = rng.uniform(0.5, 3.0)  # how fast the pitch climbs, per second
    first = int(at * RATE)
    for i in range(int(decay * 6 * RATE)):
        if first + i >= len(samples):
            break
        t = i / RATE
        phase = 2 * math.pi * pitch * (t + rise * t * t / 2)
        env = min(1, t / 0.003) * math.exp(-t / decay)
        # Overtones keep it audible on small speakers
        tone = math.sin(phase) + 0.4 * math.sin(2 * phase) + 0.15 * math.sin(3 * phase)
        samples[first + i] += amp * env * tone


for start, length, rate, pitches, loudness in GURGLES:
    t = 0.0
    while t < length:
        x = t / length
        swell = math.sin(math.pi * x) ** 0.6
        bubble(
            start + t,
            contour(pitches, x) * rng.uniform(0.85, 1.2),
            loudness * swell * rng.uniform(0.35, 1.0),
        )
        t += rng.uniform(0.5, 1.5) / rate

peak = max(abs(s) for s in samples)
with wave.open(sys.argv[1], "wb") as out:
    out.setnchannels(1)
    out.setsampwidth(2)
    out.setframerate(RATE)
    # tanh rounds the peaks off, which thickens the quieter gurgles
    out.writeframes(
        b"".join(
            struct.pack("<h", int(29000 * math.tanh(1.8 * s / peak) / math.tanh(1.8)))
            for s in samples
        )
    )
