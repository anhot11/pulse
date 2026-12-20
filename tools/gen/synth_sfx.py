#!/usr/bin/env python3
"""Sintetiza los efectos y ambientes de Pulse (WAV mono 22,05 kHz, 16 bits).

Solo usa la biblioteca estándar: la CI los convierte después a Ogg Vorbis con
oggenc (tools/ci/gen_assets.sh). Todo es procedural y determinista (semilla fija),
así que cada ejecución produce los mismos archivos.

Uso: synth_sfx.py <carpeta_salida>
"""
import math
import os
import random
import struct
import sys
import wave

SR = 22050
TAU = 2.0 * math.pi


def silence(sec):
    return [0.0] * int(sec * SR)


def env_ad(n, attack, decay_tau):
    """Envolvente de ataque lineal y caída exponencial (segundos)."""
    a = max(1, int(attack * SR))
    out = []
    for i in range(n):
        if i < a:
            out.append(i / a)
        else:
            out.append(math.exp(-(i - a) / (decay_tau * SR)))
    return out


def noise(n, rng):
    return [rng.uniform(-1.0, 1.0) for _ in range(n)]


def lowpass(x, cutoff):
    """Paso bajo de un polo; cutoff en Hz (escalar o lista por muestra)."""
    y = []
    s = 0.0
    for i, v in enumerate(x):
        fc = cutoff[i] if isinstance(cutoff, list) else cutoff
        a = 1.0 - math.exp(-TAU * fc / SR)
        s += a * (v - s)
        y.append(s)
    return y


def highpass(x, cutoff):
    lp = lowpass(x, cutoff)
    return [a - b for a, b in zip(x, lp)]


class Resonator:
    """Filtro paso banda de dos polos (formantes, tonos metálicos)."""

    def __init__(self, freq, bw):
        self.set(freq, bw)
        self.y1 = 0.0
        self.y2 = 0.0

    def set(self, freq, bw):
        r = math.exp(-math.pi * bw / SR)
        self.b1 = 2.0 * r * math.cos(TAU * freq / SR)
        self.b2 = -r * r
        self.g = 1.0 - r

    def __call__(self, v):
        y = self.g * v + self.b1 * self.y1 + self.b2 * self.y2
        self.y2 = self.y1
        self.y1 = y
        return y


def bandpass(x, freq, bw):
    r = Resonator(freq, bw)
    return [r(v) for v in x]


def mix(*tracks):
    n = max(len(t) for t in tracks)
    out = [0.0] * n
    for t in tracks:
        for i, v in enumerate(t):
            out[i] += v
    return out


def place(dst, src, at_sec, gain=1.0):
    o = int(at_sec * SR)
    need = o + len(src)
    if need > len(dst):
        dst.extend([0.0] * (need - len(dst)))
    for i, v in enumerate(src):
        dst[o + i] += v * gain
    return dst


def normalize(x, peak=0.85):
    m = max(1e-9, max(abs(v) for v in x))
    return [v * peak / m for v in x]


def fade(x, fin=0.004, fout=0.02):
    n = len(x)
    a = int(fin * SR)
    b = int(fout * SR)
    for i in range(min(a, n)):
        x[i] *= i / a
    for i in range(min(b, n)):
        x[n - 1 - i] *= i / b
    return x


def loopify(x, xfade_sec):
    """Hace el sonido cíclico: funde el final con el principio."""
    k = int(xfade_sec * SR)
    body = x[: len(x) - k]
    tail = x[len(x) - k:]
    for i in range(k):
        t = i / k
        body[i] = body[i] * math.sqrt(t) + tail[i] * math.sqrt(1.0 - t)
    return body


def write_wav(path, x):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        frames = bytearray()
        for v in x:
            frames += struct.pack("<h", int(max(-1.0, min(1.0, v)) * 32767))
        w.writeframes(bytes(frames))


# --- Sonidos ---------------------------------------------------------------------------

def footstep(rng, bright):
    n = int(0.16 * SR)
    e = env_ad(n, 0.003, 0.03)
    thump = [math.sin(TAU * (70 + 40 * math.exp(-i / 300)) * i / SR) * e[i] for i in range(n)]
    scuff = lowpass(noise(n, rng), 900 + 700 * bright)
    scuff = [v * e[i] * 0.9 for i, v in enumerate(scuff)]
    return fade(normalize(mix([v * 0.8 for v in thump], scuff), 0.55))


def key_jingle(rng):
    out = silence(0.05)
    # Varios golpes metálicos (llavero) y el giro de la cerradura al final.
    for k, t in enumerate([0.0, 0.07, 0.13, 0.2, 0.31]):
        n = int(0.35 * SR)
        e = env_ad(n, 0.001, 0.06 + 0.03 * rng.random())
        src = noise(n, rng)
        s = [0.0] * n
        for f in [3150, 4720, 6100, 7900]:
            f *= 0.92 + 0.16 * rng.random()
            r = bandpass(src, f, 60)
            s = [a + b for a, b in zip(s, r)]
        place(out, [v * e[i] for i, v in enumerate(s)], t, 0.8 - 0.1 * k)
    # Clic-clac del cerrojo.
    for t, f in [(0.5, 1800), (0.58, 1200)]:
        n = int(0.05 * SR)
        e = env_ad(n, 0.0005, 0.008)
        place(out, [v * e[i] for i, v in enumerate(bandpass(noise(n, rng), f, 400))], t, 2.5)
    return fade(normalize(out, 0.7))


def door_open(rng):
    dur = 1.1
    n = int(dur * SR)
    out = [0.0] * n
    # Chirrido: diente de sierra a baja frecuencia con fricción irregular, filtrado.
    phase = 0.0
    creak = []
    for i in range(n):
        t = i / SR
        f = 140 + 90 * math.sin(t * 3.1) + 40 * math.sin(t * 11.0) + rng.uniform(-15, 15)
        phase += f / SR
        saw = 2.0 * (phase % 1.0) - 1.0
        amp = min(1.0, t / 0.1) * max(0.0, 1.0 - (t - 0.15) / 0.8) if t > 0.15 else min(1.0, t / 0.1)
        creak.append(saw * amp)
    creak = bandpass(creak, 900, 500)
    creak = mix(creak, bandpass(creak, 2200, 700))
    # Pestillo al principio.
    m = int(0.06 * SR)
    e = env_ad(m, 0.0005, 0.01)
    latch = [v * e[i] * 3.0 for i, v in enumerate(bandpass(noise(m, rng), 1500, 500))]
    out = mix([v * 0.5 for v in creak], latch)
    return fade(normalize(out, 0.6), 0.002, 0.12)


def door_close(rng):
    n = int(0.45 * SR)
    e = env_ad(n, 0.002, 0.06)
    thud = [math.sin(TAU * 62 * i / SR) * e[i] for i in range(n)]
    knock = lowpass(noise(n, rng), 600)
    knock = [v * e[i] * 2.0 for i, v in enumerate(knock)]
    m = int(0.05 * SR)
    e2 = env_ad(m, 0.0005, 0.01)
    click = [v * e2[i] for i, v in enumerate(bandpass(noise(m, rng), 2000, 600))]
    out = mix(thud, knock)
    place(out, click, 0.09, 3.0)
    return fade(normalize(out, 0.7))


def shower(rng):
    dur = 3.2
    n = int(dur * SR)
    hiss = highpass(lowpass(noise(n, rng), 6500), 700)
    # Gotas sueltas que golpean el plato.
    drops = [0.0] * n
    for _ in range(int(dur * 120)):
        at = rng.randrange(0, n - 400)
        f = rng.uniform(1500, 4200)
        a = rng.uniform(0.1, 0.4)
        for i in range(300):
            drops[at + i] += math.sin(TAU * f * i / SR) * math.exp(-i / 50) * a
    mod = [0.85 + 0.15 * math.sin(TAU * 0.6 * i / SR + 1.3 * math.sin(TAU * 0.23 * i / SR)) for i in range(n)]
    out = [(h * 0.8 + d * 0.25) * mod[i] for i, (h, d) in enumerate(zip(hiss, drops))]
    return normalize(loopify(out, 0.4), 0.45)


def scrub(rng):
    n = int(0.42 * SR)
    src = noise(n, rng)
    out = []
    r = Resonator(1200, 900)
    for i, v in enumerate(src):
        t = i / SR
        # Espuma: ráfagas rápidas y burbujas (formante que sube y baja).
        r.set(1100 + 700 * math.sin(TAU * 9 * t), 900)
        a = (0.5 + 0.5 * math.sin(TAU * 13 * t)) ** 2 * math.sin(math.pi * t / 0.42)
        out.append(r(v) * a)
    bubbles = [0.0] * n
    for _ in range(14):
        at = rng.randrange(0, n - 700)
        f0 = rng.uniform(600, 1400)
        for i in range(600):
            bubbles[at + i] += math.sin(TAU * f0 * (1 + i / 900) * i / SR) * math.exp(-i / 140) * 0.3
    return fade(normalize(mix(out, bubbles), 0.5), 0.01, 0.06)


def dry(rng):
    n = int(0.7 * SR)
    src = lowpass(highpass(noise(n, rng), 250), 2600)
    out = []
    for i, v in enumerate(src):
        t = i / SR
        a = (0.35 + 0.65 * abs(math.sin(TAU * 2.6 * t))) * math.sin(math.pi * t / 0.7)
        out.append(v * a)
    return fade(normalize(out, 0.45), 0.02, 0.08)


def chew(rng):
    out = silence(0.02)
    for t in [0.0, 0.16]:
        n = int(0.11 * SR)
        e = env_ad(n, 0.004, 0.025)
        crunch = [0.0] * n
        for _ in range(9):
            at = rng.randrange(0, n - 200)
            for i in range(160):
                crunch[at + i] += rng.uniform(-1, 1) * math.exp(-i / 30)
        crunch = bandpass(crunch, rng.uniform(1600, 2400), 1800)
        squish = lowpass(noise(n, rng), 500)
        place(out, [(c * 1.2 + s * 0.6) * e[i] for i, (c, s) in enumerate(zip(crunch, squish))], t)
    return fade(normalize(out, 0.5))


def ball(rng):
    n = int(0.3 * SR)
    e = env_ad(n, 0.001, 0.05)
    out = []
    phase = 0.0
    for i in range(n):
        f = 140 + 220 * math.exp(-i / 250)
        phase += f / SR
        out.append(math.sin(TAU * phase) * e[i])
    slap = bandpass(noise(int(0.03 * SR), rng), 1200, 900)
    out = mix(out, [v * 1.5 * math.exp(-i / 80) for i, v in enumerate(slap)])
    return fade(normalize(out, 0.7))


def click(freq, dur):
    n = int(dur * SR)
    e = env_ad(n, 0.001, dur * 0.25)
    out = [(math.sin(TAU * freq * i / SR) + 0.3 * math.sin(TAU * freq * 2.01 * i / SR)) * e[i] for i in range(n)]
    return fade(normalize(out, 0.45), 0.001, 0.01)


def giggle(rng, f0, vowels):
    """Risita: sílabas "ji-ji-ji" con fuente glotal y formantes (sin muestras reales)."""
    out = silence(0.02)
    t = 0.0
    syll = 5
    for k in range(syll):
        dur = 0.085 + 0.02 * rng.random()
        n = int(dur * SR)
        f1, f2, f3 = vowels[k % len(vowels)]
        # Fuente: tren de pulsos suavizado con la altura que baja en cada sílaba.
        src = []
        phase = 0.0
        pitch = f0 * (1.12 - 0.06 * k) * (1.0 + 0.02 * rng.random())
        for i in range(n):
            u = i / n
            f = pitch * (1.04 - 0.1 * u)
            phase += f / SR
            p = phase % 1.0
            src.append((1.0 - 2.0 * p) * 0.7 + rng.uniform(-0.25, 0.25))
        rs = [Resonator(f1, 90), Resonator(f2, 130), Resonator(f3, 200)]
        voiced = [rs[0](v) * 1.0 + rs[1](v) * 0.55 + rs[2](v) * 0.3 for v in src]
        # Aspiración inicial ("j").
        h = int(0.025 * SR)
        breath = bandpass(noise(h, rng), f2, 900)
        e = env_ad(n, 0.012, dur * 0.35)
        s = [v * e[i] for i, v in enumerate(voiced)]
        for i in range(h):
            s[i] += breath[i] * 0.5 * (1.0 - i / h)
        place(out, s, t, 1.0 - 0.13 * k)
        t += dur + 0.045 + 0.02 * rng.random()
    return fade(normalize(lowpass(out, 5000), 0.6), 0.005, 0.05)


def ambient_day(rng):
    dur = 8.0
    n = int(dur * SR)
    # Fondo de habitación: ruido muy grave y suave.
    room = lowpass(noise(n, rng), 180)
    room = [v * 0.6 for v in room]
    out = room[:]
    # Pájaros lejanos al otro lado de la ventana.
    for _ in range(7):
        at = rng.uniform(0.3, dur - 1.0)
        notes = rng.randint(2, 4)
        f = rng.uniform(2600, 3600)
        for j in range(notes):
            m = int(0.07 * SR)
            chirp = []
            ph = 0.0
            for i in range(m):
                u = i / m
                ff = f * (1.0 + 0.25 * math.sin(math.pi * u)) * (1.0 - 0.05 * j)
                ph += ff / SR
                chirp.append(math.sin(TAU * ph) * math.sin(math.pi * u) ** 2)
            place(out, chirp, at + j * 0.11, 0.05)
    return normalize(loopify(out, 1.0), 0.3)


def ambient_night(rng):
    dur = 6.0
    n = int(dur * SR)
    out = [v * 0.5 for v in lowpass(noise(n, rng), 140)]
    # Grillos: tono agudo con pulsos rápidos en grupos.
    for c in range(3):
        f = 4300 + 300 * c
        start = rng.uniform(0, 1.0)
        t = start
        while t < dur - 0.4:
            m = int(0.22 * SR)
            chirp = []
            for i in range(m):
                u = i / SR
                pulse = 0.5 + 0.5 * math.sin(TAU * 32 * u)
                chirp.append(math.sin(TAU * f * u) * pulse * math.sin(math.pi * i / m))
            place(out, chirp, t, 0.035)
            t += rng.uniform(0.7, 1.4)
    return normalize(loopify(out, 0.8), 0.25)


def main():
    out_dir = sys.argv[1]
    os.makedirs(out_dir, exist_ok=True)
    rng = random.Random(20261220)
    sounds = {}
    for k in range(3):
        sounds["step_%d" % (k + 1)] = footstep(rng, k / 2.0)
    sounds["key"] = key_jingle(rng)
    sounds["door_open"] = door_open(rng)
    sounds["door_close"] = door_close(rng)
    sounds["shower"] = shower(rng)
    sounds["scrub"] = scrub(rng)
    sounds["dry"] = dry(rng)
    sounds["chew"] = chew(rng)
    sounds["ball"] = ball(rng)
    sounds["click"] = click(1250, 0.06)
    sounds["click_soft"] = click(820, 0.05)
    # Vocales "i", "e" (F1, F2, F3): voz aguda (Lía, Maya) y más grave (Nico).
    sounds["giggle_hi"] = giggle(rng, 330, [(330, 2500, 3200), (420, 2250, 3000)])
    sounds["giggle_lo"] = giggle(rng, 175, [(300, 2100, 2800), (400, 1900, 2600)])
    sounds["amb_day"] = ambient_day(rng)
    sounds["amb_night"] = ambient_night(rng)
    for name, x in sounds.items():
        write_wav(os.path.join(out_dir, name + ".wav"), x)
        print("%-12s %.2f s" % (name, len(x) / SR))


if __name__ == "__main__":
    main()
