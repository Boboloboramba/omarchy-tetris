#!/usr/bin/env python3
"""Generate retro sound effects for Omarchy Tetris.

Pure stdlib (wave + math). Synthesizes short, punchy square/saw/triangle
waves with quick envelopes -- 8-bit arcade style.

Usage: python3 generate-sounds.py [outdir]
"""

import math
import os
import struct
import sys
import wave

RATE = 44100


def write_wav(path, samples):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(
            struct.pack("<h", int(max(-1.0, min(1.0, s)) * 32767))
            for s in samples
        ))


def silence(seconds):
    return [0.0] * int(RATE * seconds)


def tone(freq, seconds, volume=0.6, shape="square", attack=0.003, decay=0.01):
    n = int(RATE * seconds)
    out = []
    for i in range(n):
        t = i / RATE
        phase = (freq * t) % 1.0
        if shape == "square":
            v = 1.0 if phase < 0.5 else -1.0
        elif shape == "saw":
            v = 2.0 * phase - 1.0
        elif shape == "triangle":
            v = 4.0 * abs(phase - 0.5) - 1.0
        else:
            v = math.sin(2.0 * math.pi * freq * t)
        env = min(1.0, i / (RATE * attack)) if attack else 1.0
        env *= math.exp(-t * decay * 60)
        out.append(v * env * volume)
    return out


def sweep(f0, f1, seconds, volume=0.6, shape="square", attack=0.003):
    n = int(RATE * seconds)
    out = []
    for i in range(n):
        t = i / RATE
        frac = t / seconds
        freq = f0 + (f1 - f0) * frac
        phase = (freq * t) % 1.0
        if shape == "square":
            v = 1.0 if phase < 0.5 else -1.0
        elif shape == "saw":
            v = 2.0 * phase - 1.0
        else:
            v = math.sin(2.0 * math.pi * freq * t)
        env = min(1.0, i / (RATE * attack))
        env *= 1.0 - frac
        out.append(v * env * volume)
    return out


def arpeggio(freqs, note_dur, volume=0.55, shape="square"):
    out = []
    for f in freqs:
        out += tone(f, note_dur, volume, shape, 0.002, 0.02)
    return out


def main(outdir):
    os.makedirs(outdir, exist_ok=True)

    # Move: short bright blip
    write_wav(os.path.join(outdir, "move.wav"),
              tone(520, 0.04, 0.35, "square", 0.001, 0.04))

    # Rotate: quick two-tone tick
    rot = tone(660, 0.03, 0.4, "triangle", 0.001, 0.03) + \
          tone(880, 0.04, 0.35, "triangle", 0.001, 0.03)
    write_wav(os.path.join(outdir, "rotate.wav"), rot)

    # Soft drop: descending zip
    write_wav(os.path.join(outdir, "softdrop.wav"),
              sweep(600, 300, 0.06, 0.4, "triangle"))

    # Hard drop: punchy slam
    hard = sweep(800, 120, 0.08, 0.7, "saw", 0.001) + \
           tone(80, 0.12, 0.6, "square", 0.001, 0.02)
    write_wav(os.path.join(outdir, "harddrop.wav"), hard)

    # Lock: thud
    lock = tone(150, 0.08, 0.5, "saw", 0.002, 0.02) + \
           tone(90, 0.1, 0.4, "square", 0.002, 0.015)
    write_wav(os.path.join(outdir, "lock.wav"), lock)

    # Line clear: ascending sweep
    write_wav(os.path.join(outdir, "clear1.wav"),
              sweep(300, 900, 0.2, 0.6, "square"))

    # Double clear
    dbl = sweep(300, 700, 0.15, 0.55, "square") + \
          sweep(700, 1100, 0.15, 0.55, "square")
    write_wav(os.path.join(outdir, "clear2.wav"), dbl)

    # Triple clear
    tri = sweep(300, 600, 0.12, 0.55, "square") + \
          sweep(600, 900, 0.12, 0.55, "square") + \
          sweep(900, 1200, 0.15, 0.55, "square")
    write_wav(os.path.join(outdir, "clear3.wav"), tri)

    # Tetris! Big fanfare
    tet = sweep(400, 800, 0.1, 0.6, "saw") + \
          sweep(800, 1200, 0.15, 0.65, "saw") + \
          arpeggio([880, 1100, 1320, 1760], 0.12, 0.6, "square") + \
          tone(1760, 0.25, 0.65, "square", 0.002, 0.01)
    write_wav(os.path.join(outdir, "tetris.wav"), tet)

    # Hold piece: soft click
    write_wav(os.path.join(outdir, "hold.wav"),
              tone(740, 0.04, 0.3, "triangle", 0.001, 0.03))

    # Level up: rising arpeggio + sweep
    lvl = arpeggio([523.25, 659.25, 783.99, 1046.5], 0.1, 0.55, "square") + \
          sweep(800, 1400, 0.2, 0.5, "triangle")
    write_wav(os.path.join(outdir, "levelup.wav"), lvl + silence(0.06))

    # Game over: three descending notes
    go = tone(392, 0.2, 0.55, "saw", 0.003, 0.01) + \
         tone(311, 0.22, 0.55, "saw", 0.003, 0.01) + \
         tone(233, 0.45, 0.6, "saw", 0.003, 0.008)
    write_wav(os.path.join(outdir, "gameover.wav"), go)

    # Menu / UI click
    write_wav(os.path.join(outdir, "ui.wav"),
              tone(1100, 0.035, 0.35, "sine", 0.001, 0.03))

    print(f"wrote {len(os.listdir(outdir))} sounds to {outdir}")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "sounds")
