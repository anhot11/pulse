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


# --- Ambientes -------------------------------------------------------------------------
# Antes el fondo era ruido blanco filtrado normalizado a pico: sonaba a radio mal
# sintonizada. Ahora cada ambiente es una capa muy suave (brisa, lluvia) con eventos
# naturales encima, sin agudos sobrantes (paso bajo final) ni continua (paso alto), y
# con un fundido largo entre el final y el principio para que el bucle no haga clic.

AMB_XFADE = 1.5


def slow_curve(n, rng, rate, lo=0.0, hi=1.0):
    """Curva aleatoria suave (interpolación coseno entre puntos cada 1/rate s)."""
    step = max(1, int(SR / rate))
    pts = [rng.uniform(lo, hi) for _ in range(n // step + 3)]
    out = []
    for i in range(n):
        k, f = divmod(i, step)
        u = 0.5 - 0.5 * math.cos(math.pi * f / step)
        out.append(pts[k] + (pts[k + 1] - pts[k]) * u)
    return out


def soft_noise(n, rng, lo_hz, hi_hz):
    """Ruido de banda limitada con pendiente suave (dos polos a cada lado)."""
    x = noise(n, rng)
    x = lowpass(lowpass(x, hi_hz), hi_hz)
    return highpass(highpass(x, lo_hz), lo_hz)


def bird_call(rng, f0):
    """Canto corto de pájaro: 2-5 notas con glissando y vibrato, sin ataques secos."""
    out = []
    notes = rng.randint(2, 5)
    shape = rng.choice((1.0, -1.0))
    for j in range(notes):
        dur = rng.uniform(0.06, 0.13)
        m = int(dur * SR)
        ph = 0.0
        f = f0 * (1.0 + 0.06 * rng.uniform(-1, 1)) * (1.0 - 0.04 * j)
        note = []
        for i in range(m):
            u = i / m
            ff = f * (1.0 + 0.18 * shape * (u - 0.5)) * (1.0 + 0.012 * math.sin(TAU * 38 * i / SR))
            ph += ff / SR
            env = math.sin(math.pi * u) ** 2
            # Segundo armónico muy flojo: más pájaro y menos pitido.
            note.append((math.sin(TAU * ph) + 0.12 * math.sin(2.0 * TAU * ph)) * env)
        out.extend(note)
        out.extend([0.0] * int(rng.uniform(0.04, 0.09) * SR))
    return out


def finish_ambient(x, peak, top_hz):
    """Paso bajo final (sin siseo), bucle sin clic y nivel."""
    x = lowpass(lowpass(x, top_hz), top_hz)
    x = highpass(x, 45)
    return normalize(loopify(x, AMB_XFADE), peak)


def ambient_day(rng):
    dur = 12.0 + AMB_XFADE
    n = int(dur * SR)
    # Brisa suave: banda 120-700 Hz con ráfagas lentas (sin el "shhh" de los agudos).
    gust = slow_curve(n, rng, 0.35, 0.25, 1.0)
    breeze = soft_noise(n, rng, 120, 700)
    out = [v * g * g * 0.9 for v, g in zip(breeze, gust)]
    # Hojas: un poco de banda media solo cuando la ráfaga sube.
    leaves = soft_noise(n, rng, 600, 1800)
    out = [o + v * max(0.0, g - 0.6) * 0.5 for o, v, g in zip(out, leaves, gust)]
    rms = math.sqrt(sum(v * v for v in out) / n)
    # Pájaros lejanos al otro lado de la ventana: pocos y espaciados.
    t = rng.uniform(0.4, 1.2)
    while t < dur - 1.0:
        call = bird_call(rng, rng.uniform(1900, 3200))
        place(out, call, t, rms * rng.uniform(1.4, 2.6))
        t += rng.uniform(1.1, 2.8)
    return finish_ambient(out[:n], 0.26, 4200)


def ambient_night(rng):
    dur = 10.0 + AMB_XFADE
    n = int(dur * SR)
    # Fondo casi mudo: aire grave muy flojo.
    air = soft_noise(n, rng, 90, 350)
    gust = slow_curve(n, rng, 0.2, 0.5, 1.0)
    out = [v * g * 0.5 for v, g in zip(air, gust)]
    rms = math.sqrt(sum(v * v for v in out) / n)
    # Grillos lejanos: trinos de 3-4 pulsos redondeados (sin bordes que piten).
    for c, (f, gain) in enumerate(((4100, 1.0), (3700, 0.6))):
        t = rng.uniform(0.0, 0.8)
        while t < dur - 0.5:
            pulses = rng.randint(3, 4)
            for k in range(pulses):
                m = int(0.022 * SR)
                ff = f * (1.0 + 0.004 * rng.uniform(-1, 1))
                chirp = [math.sin(TAU * ff * i / SR) * math.sin(math.pi * i / m) ** 2 for i in range(m)]
                place(out, chirp, t + k * 0.034, rms * 0.9 * gain)
            t += rng.uniform(0.55, 1.1) + 0.25 * c
    return finish_ambient(out[:n], 0.16, 5200)


def ambient_rain(rng):
    dur = 9.0 + AMB_XFADE
    n = int(dur * SR)
    # Lluvia sobre el tejado: rumor grave y continuo con pequeñas variaciones.
    swell = slow_curve(n, rng, 0.25, 0.75, 1.0)
    roof = soft_noise(n, rng, 160, 1300)
    drum = soft_noise(n, rng, 60, 260)
    out = [(r * 0.8 + d * 0.5) * s for r, d, s in zip(roof, drum, swell)]
    rms = math.sqrt(sum(v * v for v in out) / n)
    # Gotas en el cristal de la ventana: golpecitos breves y amortiguados.
    for _ in range(int(dur * 30)):
        m = int(0.03 * SR)
        f = rng.uniform(1100, 2600)
        tau = rng.uniform(0.003, 0.008) * SR
        drop = [math.sin(TAU * f * i / SR) * math.exp(-i / tau) * min(1.0, i / 12.0) for i in range(m)]
        place(out, drop, rng.uniform(0.0, dur - 0.05), rms * rng.uniform(0.3, 1.1))
    return finish_ambient(out[:n], 0.3, 3600)


def thunder(rng):
    """Trueno lejano y suave: chasquido amortiguado y retumbo grave que se apaga."""
    dur = 4.2
    n = int(dur * SR)
    # Retumbo: ruido grave con el corte bajando (de lejos llegan solo los graves).
    cut = [700.0 * math.exp(-i / (0.35 * SR)) + 110.0 for i in range(n)]
    rumble = lowpass(lowpass(noise(n, rng), cut), cut)
    # Dos o tres oleadas: el sonido rebota en las nubes.
    swell = [0.0] * n
    t = 0.0
    for k in range(rng.randint(2, 3)):
        e = env_ad(n - int(t * SR), 0.06 + 0.1 * k, 0.55 + 0.35 * k)
        g = 1.0 / (1.0 + 0.6 * k)
        for i, v in enumerate(e):
            swell[int(t * SR) + i] += v * g
        t += rng.uniform(0.35, 0.8)
    out = [v * s for v, s in zip(rumble, swell)]
    rms = math.sqrt(sum(v * v for v in out) / n)
    # Chasquido inicial muy apagado.
    crack = bandpass(noise(int(0.25 * SR), rng), 420, 380)
    ce = env_ad(len(crack), 0.004, 0.06)
    crack = [c * e for c, e in zip(crack, ce)]
    crms = max(1e-9, math.sqrt(sum(v * v for v in crack) / len(crack)))
    place(out, crack, 0.0, rms * 1.2 / crms)
    out = highpass(out, 30)
    return fade(normalize(out, 0.6), 0.01, 0.6)


def dance_beat(rng):
    """Ritmo limpio en bucle (120 BPM, 4 compases = 8 s): bombo suave, palmas, charles y acorde."""
    bpm = 120.0
    beat = 60.0 / bpm
    dur = beat * 16.0  # 4 compases exactos (8.0 s)
    n = int(dur * SR)
    out = [0.0] * n
    # Bombo en cada pulso.
    for b in range(16):
        m = int(0.18 * SR)
        kick = []
        ph = 0.0
        for i in range(m):
            t = i / SR
            f = 52.0 + 115.0 * math.exp(-t * 28.0)
            ph += TAU * f / SR
            kick.append(math.sin(ph) * math.exp(-t * 16.0) * min(1.0, i / 18.0))
        place(out, kick, b * beat, 0.55)
    # Palma suave en pulsos 2 y 4.
    for b in range(1, 16, 2):
        m = int(0.09 * SR)
        clap = bandpass(noise(m, rng), 1300, 900)
        env = env_ad(m, 0.002, 0.032)
        place(out, [v * e for v, e in zip(clap, env)], b * beat, 0.22)
    # Charles discreto a contratiempo.
    for b in range(16):
        m = int(0.04 * SR)
        hat = bandpass(noise(m, rng), 5200, 1800)
        env = env_ad(m, 0.001, 0.012)
        place(out, [v * e for v, e in zip(hat, env)], (b + 0.5) * beat, 0.09)
    # Bajo y pad cálido (progresión I - vi - IV - V en Do).
    roots = [130.81, 110.0, 87.31, 98.0]
    for bar in range(4):
        f = roots[bar]
        t0 = bar * 4.0 * beat
        for step in (0.0, 1.5, 2.0, 3.0):
            m = int(0.32 * SR)
            bass = [math.sin(TAU * f * i / SR) * math.exp(-i / (0.14 * SR)) * min(1.0, i / 40.0) for i in range(m)]
            place(out, bass, t0 + step * beat, 0.26)
        cm = int(4.0 * beat * SR)
        chord = [
            (math.sin(TAU * (f * 2.0) * i / SR) + 0.6 * math.sin(TAU * (f * 2.5) * i / SR) + 0.5 * math.sin(TAU * (f * 3.0) * i / SR))
            * math.sin(math.pi * i / cm)
            for i in range(cm)
        ]
        place(out, chord, t0, 0.06)
    out = lowpass(highpass(out, 38), 5800)
    return normalize(out, 0.34)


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
    # Cada ambiente con su propia semilla: retocar uno no cambia los demás.
    sounds["amb_day"] = ambient_day(random.Random(20261221))
    sounds["amb_night"] = ambient_night(random.Random(20261222))
    sounds["amb_rain"] = ambient_rain(random.Random(20261223))
    sounds["thunder"] = thunder(random.Random(20261224))
    sounds["dance_beat"] = dance_beat(random.Random(20261225))
    for name, x in sounds.items():
        write_wav(os.path.join(out_dir, name + ".wav"), x)
        print("%-12s %.2f s" % (name, len(x) / SR))


if __name__ == "__main__":
    main()
