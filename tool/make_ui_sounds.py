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


def glide(f0, f1, dur, decay, start=0.0, gain=1.0, attack=0.012, harmonics=((1, 1.0), (2, 0.12))):
    """Note qui glisse doucement d'une hauteur à l'autre pendant qu'elle s'éteint."""
    n0 = int(start * RATE)
    n = int(dur * RATE)
    out, phase = [0.0] * (n0 + n), 0.0
    for i in range(n):
        t = i / RATE
        phase += 2 * math.pi * (f0 + (f1 - f0) * i / n) / RATE
        out[n0 + i] = gain * min(1.0, t / attack) * math.exp(-t / decay) * sum(a * math.sin(h * phase) for h, a in harmonics)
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


# Timbre rond, peu brillant : la fondamentale et un soupçon d'octave.
ROUND = ((1, 1.0), (2, 0.12))

# Palette choisie le 2026-12-12 (demande user : plus discret, moins aigu) : tout est descendu d'environ une octave
# et joué moins fort que le premier lot (qui était en do / si / mi aigus, pic 0,45 à 0,5).

# Coche : une note ronde (mi, 659 Hz).
write('ui_check.wav', tone(659.3, 0.16, 0.05, harmonics=ROUND, attack=0.006), 0.32)

# +1 : deux notes douces qui montent (sol puis do, 392 → 523 Hz), sans attaque.
write('ui_plus.wav', mix(
    tone(392.0, 0.1, 0.055, attack=0.012, gain=0.8),
    tone(523.3, 0.22, 0.075, start=0.08, attack=0.012),
), 0.28)

# Touché : un coup sourd puis deux notes qui montent (sol puis do).
write('ui_hit.wav', mix(
    sweep(190, 55, 0.18, 0.06, gain=1.0),
    tone(392.0, 0.2, 0.08, start=0.04, harmonics=ROUND, gain=0.55),
    tone(523.3, 0.34, 0.12, start=0.12, harmonics=ROUND, gain=0.6),
), 0.36)

# Timbre de cuivre : plus d'harmoniques, pour la fanfare et le trombone des rangs.
BRASS = ((1, 1.0), (2, 0.45), (3, 0.22), (4, 0.08))

# Sons de rang choisis le 2026-12-16 sur une page d'écoute (5 propositions de chaque) : « Fanfare » et « Trombone ».

# Rang gagné : fanfare, ta-ta-taaa (do, do, puis sol tenu sur le do), timbre de cuivre.
write('ui_rank_up.wav', mix(
    tone(523.3, 0.1, 0.09, harmonics=BRASS, attack=0.01, gain=0.8),
    tone(523.3, 0.1, 0.09, start=0.12, harmonics=BRASS, attack=0.01, gain=0.8),
    tone(784.0, 0.55, 0.22, start=0.24, harmonics=BRASS, attack=0.012),
    tone(523.3, 0.55, 0.22, start=0.24, harmonics=BRASS, attack=0.012, gain=0.4),
), 0.3)

# Rang perdu : trombone moqueur, wah, wah, waaah (si bémol, la, puis la bémol qui glisse vers le bas).
write('ui_rank_down.wav', mix(
    tone(466.2, 0.16, 0.12, harmonics=BRASS, attack=0.02, gain=0.8),
    tone(440.0, 0.16, 0.12, start=0.18, harmonics=BRASS, attack=0.02, gain=0.8),
    glide(415.3, 360.0, 0.6, 0.26, start=0.36, attack=0.02, harmonics=BRASS),
), 0.28)

# Blocs à glisser (2026-12-30) : un cran très discret par quart d'heure, un « clac » doux quand le bloc se pose.
write('ui_block_tick.wav', tone(523.3, 0.045, 0.012, harmonics=ROUND, attack=0.002), 0.12)
write('ui_block_drop.wav', mix(
    sweep(240, 90, 0.12, 0.035, gain=0.9),
    tone(440.0, 0.16, 0.045, start=0.012, harmonics=ROUND, gain=0.7),
), 0.32)
