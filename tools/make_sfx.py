#!/usr/bin/env python3
"""Synthesise the game's sound effects.

    python3 tools/make_sfx.py

Writes 16-bit mono WAVs into sounds/. Standard library only — no numpy, no
scipy, nothing to install — and every sound is generated from maths, so a
re-run produces byte-identical files (the noise is seeded).

These are the sounds the game reached for most often:

  select    already there — a UI click
  impact    already there — a die hitting something
  score     already there — a die settling
  hand_up   NEW — the dice just made a better hand. A rising arpeggio, the
             sound of something going RIGHT.
  fanfare   NEW — the blind is cleared. A short brass-ish stab.
  fail      NEW — the round fell short. Two notes, going down.
  coin      NEW — money. The old arcade two-blip.
  ante      NEW — a new level. A low swell with a rising sweep, the sound of
             a bigger room.
"""

import math
import os
import random
import struct
import wave

SAMPLE_RATE = 44100
OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sounds")


# --- helpers -----------------------------------------------------------------

def envelope(i, total, attack=0.01, release=0.35, curve=2.0):
    """A simple attack/decay envelope, 0..1, peaking at the attack."""
    t = i / SAMPLE_RATE
    total_t = total / SAMPLE_RATE
    if t < attack:
        return t / attack
    tail = (total_t - t) / max(total_t - attack, 1e-6)
    return max(0.0, tail) ** curve


def tone(freq, duration, amp=0.5, harmonics=(1.0, 0.35, 0.12), decay=2.0,
         attack=0.005, detune=0.0):
    """A short musical note: a fundamental plus a couple of harmonics."""
    count = int(SAMPLE_RATE * duration)
    out = []
    for i in range(count):
        t = i / SAMPLE_RATE
        value = 0.0
        for h, weight in enumerate(harmonics, start=1):
            value += weight * math.sin(2 * math.pi * freq * h * t)
            if detune:
                value += weight * 0.5 * math.sin(
                    2 * math.pi * (freq + detune) * h * t
                )
        out.append(value * envelope(i, count, attack, curve=decay) * amp)
    return out


def mix(*layers):
    """Mix several equal-ish length buffers, padding with silence."""
    length = max(len(layer) for layer in layers)
    out = [0.0] * length
    for layer in layers:
        for i, value in enumerate(layer):
            out[i] += value
    return out


def noise_burst(duration, amp=0.2, seed=1, decay=3.0):
    """A filtered-ish noise burst — the sparkle on top of a chime."""
    rng = random.Random(seed)
    count = int(SAMPLE_RATE * duration)
    out = []
    last = 0.0
    for i in range(count):
        raw = rng.uniform(-1.0, 1.0)
        # One-pole low pass, so it is a soft hiss rather than pure static.
        last = last * 0.6 + raw * 0.4
        out.append(last * envelope(i, count, 0.002, curve=decay) * amp)
    return out


def sweep(freq_start, freq_end, duration, amp=0.4, decay=1.5):
    """A glide from one frequency to another."""
    count = int(SAMPLE_RATE * duration)
    out = []
    phase = 0.0
    for i in range(count):
        progress = i / max(count - 1, 1)
        freq = freq_start + (freq_end - freq_start) * progress
        phase += 2 * math.pi * freq / SAMPLE_RATE
        out.append(
            math.sin(phase) * envelope(i, count, 0.05, curve=decay) * amp
        )
    return out


def pad(layer, delay_seconds):
    """Silence in front of a buffer, so it can be layered at an offset."""
    return [0.0] * int(SAMPLE_RATE * delay_seconds) + list(layer)


def save(name, samples, peak=0.85):
    """Write a buffer to sounds/<name>.wav, normalised to `peak`."""
    high = max(abs(value) for value in samples) or 1.0
    scale = peak / high
    frames = bytearray()
    for value in samples:
        clipped = max(-1.0, min(1.0, value * scale))
        frames += struct.pack("<h", int(clipped * 32767))
    path = os.path.normpath(os.path.join(OUT_DIR, name + ".wav"))
    with wave.open(path, "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(SAMPLE_RATE)
        handle.writeframes(bytes(frames))
    print("wrote %s (%d samples)" % (path, len(samples)))


# --- the sounds --------------------------------------------------------------

NOTE = {
    "C4": 261.63, "D4": 293.66, "E4": 329.63, "F4": 349.23, "G4": 392.00,
    "A4": 440.00, "B4": 493.88,
    "C5": 523.25, "D5": 587.33, "E5": 659.25, "F5": 698.46, "G5": 783.99,
    "A5": 880.00, "B5": 987.77,
    "C6": 1046.50, "D6": 1174.66, "E6": 1318.51, "G6": 1567.98,
}


def make_hand_up():
    """A rising arpeggio — the dice just made a better hand."""
    steps = ["C5", "E5", "G5", "C6"]
    layers = []
    for index, name in enumerate(steps):
        note = tone(NOTE[name], 0.45, amp=0.45, decay=2.4, detune=2.0)
        layers.append(pad(note, index * 0.055))
    # A sparkle on top: the shine of something clicking into place.
    layers.append(pad(noise_burst(0.35, amp=0.12, seed=7, decay=2.0), 0.02))
    return mix(*layers)


def make_fanfare():
    """The blind is cleared: a quick stab and a held chord."""
    stab = mix(
        pad(tone(NOTE["C5"], 0.22, amp=0.4, decay=3.0), 0.0),
        pad(tone(NOTE["E5"], 0.22, amp=0.4, decay=3.0), 0.0),
        pad(tone(NOTE["G5"], 0.22, amp=0.4, decay=3.0), 0.0),
        pad(tone(NOTE["C6"], 0.22, amp=0.45, decay=3.0), 0.0),
    )
    chord = mix(
        tone(NOTE["C5"], 0.9, amp=0.3, decay=1.2, detune=1.5),
        tone(NOTE["E5"], 0.9, amp=0.26, decay=1.2, detune=1.5),
        tone(NOTE["G5"], 0.9, amp=0.24, decay=1.2, detune=1.5),
        tone(NOTE["C6"], 0.9, amp=0.28, decay=1.2, detune=1.5),
    )
    return mix(pad(stab, 0.0), pad(chord, 0.18))


def make_fail():
    """The round fell short. Two notes, falling."""
    return mix(
        tone(NOTE["A4"], 0.30, amp=0.42, decay=1.8, detune=3.0),
        pad(tone(NOTE["F4"], 0.55, amp=0.40, decay=1.4, detune=3.0), 0.22),
    )


def make_coin():
    """The arcade coin: two blips, up a fifth."""
    return mix(
        tone(NOTE["B5"], 0.07, amp=0.4, harmonics=(1.0, 0.6, 0.3), decay=3.0),
        pad(tone(NOTE["E6"], 0.32, amp=0.4, harmonics=(1.0, 0.6, 0.3), decay=2.0), 0.07),
    )


def make_ante():
    """A new level: a low swell with a rising sweep through it."""
    rumble = sweep(45.0, 58.0, 1.1, amp=0.45, decay=1.0)
    rise = sweep(120.0, 640.0, 0.9, amp=0.22, decay=1.6)
    air = pad(noise_burst(0.9, amp=0.10, seed=19, decay=1.4), 0.05)
    return mix(rumble, rise, air)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    save("hand_up", make_hand_up())
    save("fanfare", make_fanfare())
    save("fail", make_fail())
    save("coin", make_coin())
    save("ante", make_ante())


if __name__ == "__main__":
    main()
