#!/usr/bin/env python3
"""Fabrique les petits sons de l'interface (assets/audio/ui_*.wav).

Sons de synthèse (aucun fichier tiers, donc aucun droit à vérifier) : mono,
44,1 kHz, 16 bits. Relancer après un changement : python3 tool/make_ui_sounds.py
"""
import math
import os
import struct
import wave

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'audio')


def tone(freq, dur, decay, start=0.0, gain=1.0, harmonics=((1, 1.0),), attack=0.004):
    """Note « marimba » : attaque brève, extinction exponentielle."""
    n0 = int(start * RATE)
    out = [0.0] * (n0 + int(dur * RATE))
    for i in range(int(dur * RATE)):
        t = i / RATE
        env = min(1.0, t / attack) * math.exp(-t / decay)
        s = sum(a * math.sin(2 * math.pi * freq * h * t) for h, a in harmonics)
        out[n0 + i] = gain * env * s
    return out


def sweep(f0, f1, dur, decay, gain=1.0):
    """Coup sourd : la hauteur descend pendant que le son s'éteint."""
    out, phase = [], 0.0
    for i in range(int(dur * RATE)):
        t = i / RATE
        f = f1 + (f0 - f1) * math.exp(-t / (dur / 4))
        phase += 2 * math.pi * f / RATE
        out.append(gain * min(1.0, t / 0.002) * math.exp(-t / decay) * math.sin(phase))
    return out


def mix(*parts):
    out = [0.0] * max(len(p) for p in parts)
    for p in parts:
        for i, v in enumerate(p):
            out[i] += v
    return out


def write(name, samples, peak):
    top = max(abs(v) for v in samples) or 1.0
    fade = int(0.008 * RATE)  # fin sans « clic »
    n = len(samples)
    with wave.open(os.path.join(OUT, name), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        frames = bytearray()
        for i, v in enumerate(samples):
            k = min(1.0, (n - i) / fade)
            frames += struct.pack('<h', int(32767 * peak * k * v / top))
        w.writeframes(bytes(frames))


SOFT = ((1, 1.0), (2, 0.25), (4, 0.08))

# Coche : une note courte et ronde.
write('ui_check.wav', tone(1046.5, 0.16, 0.045, harmonics=SOFT), 0.45)

# +1 : deux notes qui montent (si puis mi), façon pièce ramassée.
write('ui_plus.wav', mix(
    tone(987.8, 0.09, 0.05, harmonics=SOFT, gain=0.8),
    tone(1318.5, 0.26, 0.085, start=0.07, harmonics=SOFT),
), 0.45)

# Touché : un coup sourd puis un accord clair égrené (do, mi, sol).
write('ui_hit.wav', mix(
    sweep(190, 55, 0.18, 0.06, gain=1.1),
    tone(1046.5, 0.5, 0.16, start=0.03, harmonics=SOFT, gain=0.55),
    tone(1318.5, 0.5, 0.16, start=0.075, harmonics=SOFT, gain=0.5),
    tone(1568.0, 0.52, 0.2, start=0.12, harmonics=SOFT, gain=0.5),
), 0.5)
