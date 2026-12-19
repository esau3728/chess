#!/usr/bin/env python3
"""Make the game's sound effects from scratch (no recorded or third-party audio).

Run:  python3 ios/tools/make_sounds.py
Writes 16-bit mono WAV files to ios/ChessApp/Sounds/.
"""
import math
import os
import random
import struct
import wave

RATE = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "ChessApp", "Sounds")
random.seed(7)  # same files every run


def silence(seconds):
    return [0.0] * int(RATE * seconds)


def mix(base, layer, at=0.0, gain=1.0):
    """Add `layer` into `base` starting at `at` seconds, growing base if needed."""
    start = int(RATE * at)
    end = start + len(layer)
    if end > len(base):
        base.extend([0.0] * (end - len(base)))
    for i, v in enumerate(layer):
        base[start + i] += v * gain
    return base


def knock(pitch=150.0, length=0.16, click=1.0):
    """A wooden piece set down: a short low thump plus a filtered noise click."""
    n = int(RATE * length)
    out = []
    low = 0.0
    for i in range(n):
        t = i / RATE
        thump = math.sin(2 * math.pi * pitch * t) * math.exp(-t / 0.028)
        thump += 0.35 * math.sin(2 * math.pi * pitch * 2.7 * t) * math.exp(-t / 0.012)
        noise = random.uniform(-1, 1)
        low += 0.35 * (noise - low)  # soften the noise
        tick = low * math.exp(-t / 0.0045) * click
        out.append(0.8 * thump + 0.9 * tick)
    return out


def bell(freq, length=0.55, decay=0.22):
    """A soft bell: a sine with a little second partial, fading out."""
    n = int(RATE * length)
    out = []
    for i in range(n):
        t = i / RATE
        attack = min(1.0, t / 0.004)
        env = attack * math.exp(-t / decay)
        v = math.sin(2 * math.pi * freq * t) + 0.25 * math.sin(2 * math.pi * freq * 2.01 * t) * math.exp(-t / 0.08)
        out.append(v * env)
    return out


def beep(freq, length=0.07):
    n = int(RATE * length)
    out = []
    for i in range(n):
        t = i / RATE
        env = min(1.0, t / 0.003) * min(1.0, (length - t) / 0.01)
        out.append(math.sin(2 * math.pi * freq * t) * env)
    return out


def buzz(freq, length=0.16):
    """A dull buzzer: a few odd harmonics (a soft square wave)."""
    n = int(RATE * length)
    out = []
    for i in range(n):
        t = i / RATE
        env = min(1.0, t / 0.005) * min(1.0, (length - t) / 0.02)
        v = sum(math.sin(2 * math.pi * freq * k * t) / k for k in (1, 3, 5, 7))
        out.append(v * env)
    return out


def note(name):
    names = {"C": -9, "D": -7, "Eb": -6, "E": -5, "F": -4, "G": -2, "A": 0, "Bb": 1, "B": 2}
    octave = int(name[-1])
    semis = names[name[:-1]] + (octave - 4) * 12
    return 440.0 * 2 ** (semis / 12)


def save(name, samples, peak=0.8):
    top = max(abs(v) for v in samples) or 1.0
    fade = int(RATE * 0.004)  # no click at the end
    for i in range(fade):
        samples[-1 - i] *= i / fade
    data = b"".join(struct.pack("<h", int(max(-1, min(1, v * peak / top)) * 32767)) for v in samples)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data)


def main():
    os.makedirs(OUT, exist_ok=True)

    save("move", knock(), peak=0.55)
    save("capture", mix(knock(190, click=1.4), knock(240, click=1.2), at=0.035), peak=0.7)
    save("castle", mix(knock(150), knock(165), at=0.11), peak=0.55)
    save("check", mix(knock(170), bell(note("A5"), 0.3, 0.09), at=0.02, gain=0.55), peak=0.65)

    save("start", mix(bell(note("C5")), bell(note("G5")), at=0.13), peak=0.45)
    win = []
    for i, n in enumerate(["C5", "E5", "G5", "C6"]):
        mix(win, bell(note(n), 0.7, 0.25), at=i * 0.1)
    save("win", win, peak=0.5)
    loss = []
    for i, n in enumerate(["G4", "Eb4", "C4"]):
        mix(loss, bell(note(n), 0.8, 0.3), at=i * 0.16)
    save("loss", loss, peak=0.45)
    save("draw", mix(bell(note("E5"), 0.6), bell(note("E5"), 0.6), at=0.16), peak=0.45)

    mate = knock(120, 0.2, click=1.6)
    mix(mate, bell(note("C3"), 1.0, 0.4), at=0.01, gain=0.9)
    save("checkmate", mate, peak=0.75)
    save("timeout", mix(buzz(196), buzz(147, 0.24), at=0.2), peak=0.45)

    low = []
    for i in range(3):
        mix(low, beep(1320), at=i * 0.11)
    save("lowtime", low, peak=0.4)

    print("wrote", sorted(os.listdir(OUT)))


if __name__ == "__main__":
    main()
