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

def _modal_hit(n, modes, pitch_drop=0.0, drop_tau=0.011):
    """Suma de modos amortiguados (madera, cerámica, piedra) con caída de tono al impacto."""
    out = [0.0] * n
    for freq, amp, tau in modes:
        ph = 0.0
        for i in range(n):
            t = i / SR
            f = freq * (1.0 + pitch_drop * math.exp(-t / drop_tau))
            ph += TAU * f / SR
            env = math.exp(-t / tau) * min(1.0, i / 12.0)
            out[i] += math.sin(ph) * amp * env
    return out


def _dry_knock_burst(rng, dur_sec, freq, bw, tau, amp):
    """Transitorio muy corto filtrado (sin cola de ruido arenoso)."""
    m = max(8, int(dur_sec * SR))
    src = pink_band(m, rng, max(80.0, freq - bw * 0.6), min(SR * 0.45, freq + bw * 0.6))
    filt = bandpass(src, freq, bw)
    e = env_ad(m, 0.0005, tau)
    return [v * e[i] * amp for i, v in enumerate(filt)]


def _toe_settle(base, at_sec, src, gain):
    """Pequeño apoyo de puntera tras el talón para realismo."""
    return place(base, src, at_sec, gain)


def step_wood(rng, variant=0):
    """Pisada cálida y hueca sobre tabla de madera (140-240 Hz, sin ruido arenoso)."""
    dur = 0.18 + 0.01 * (variant % 2)
    n = int(dur * SR)
    # Frecuencias distintas por variante (como pisar tablas ligeramente distintas).
    base_f = (152.0, 178.0, 206.0)[variant % 3] * rng.uniform(0.97, 1.03)
    modes = [
        (base_f * 0.56, 0.30, 0.022),   # cavidad grave bajo la tarima
        (base_f, 0.85, 0.036),          # resonancia principal de la tabla (140-240 Hz)
        (base_f * 1.44, 0.52, 0.024),   # cuerpo hueco de tabla (220-310 Hz)
        (base_f * 2.45, 0.30, 0.011),   # golpe seco de madera dura (370-520 Hz)
    ]
    body = _modal_hit(n, modes, pitch_drop=0.28, drop_tau=0.009)
    # Ligero ataque de tacón/suela seco y corto (15 ms, filtrado en medios-graves).
    heel = _dry_knock_burst(rng, 0.016, 480.0 + 70.0 * variant, 360.0, 0.0032, 3.2)
    out = mix(body, heel)
    # Micro apoyo de la puntera unos ms después.
    toe_modes = [
        (base_f * 1.10, 0.36, 0.022),
        (base_f * 1.65, 0.24, 0.014),
    ]
    toe = _modal_hit(int(0.085 * SR), toe_modes, pitch_drop=0.18, drop_tau=0.007)
    _toe_settle(out, 0.044 + rng.uniform(0.0, 0.008), toe, 0.42)
    out = lowpass(lowpass(highpass(out, 45), 1850), 2100)
    return normalize(fade(out[:n], 0.001, 0.025), 0.58)


def step_tile(rng, variant=0):
    """Pisada seca y nítida sobre baldosa/cerámica/piedra (650-1800 Hz, caída ~0.05 s)."""
    dur = 0.145 + 0.008 * (variant % 2)
    n = int(dur * SR)
    base_f = (760.0, 890.0, 1020.0)[variant % 3] * rng.uniform(0.97, 1.03)
    modes = [
        (240.0 + 28.0 * variant, 0.34, 0.013),      # peso compacto de piedra/suela
        (base_f, 0.72, 0.014),                      # golpe cristalino principal
        (base_f * 1.37, 0.56, 0.010),               # brillo cerámico corto
        (min(1790.0, base_f * 1.72), 0.36, 0.007),  # borde agudo que cae rapidísimo
    ]
    body = _modal_hit(n, modes, pitch_drop=0.10, drop_tau=0.004)
    # Clic seco de suela dura (9 ms, sin cola sibilante).
    tap = _dry_knock_burst(rng, 0.009, 1380.0 + 130.0 * variant, 700.0, 0.0018, 2.2)
    out = mix(body, tap)
    # Leve toque secundario de puntera.
    toe_modes = [
        (base_f * 1.12, 0.28, 0.009),
        (min(1780.0, base_f * 1.52), 0.18, 0.006),
    ]
    toe = _modal_hit(int(0.055 * SR), toe_modes, pitch_drop=0.08, drop_tau=0.003)
    _toe_settle(out, 0.036 + rng.uniform(0.0, 0.007), toe, 0.28)
    out = lowpass(lowpass(highpass(out, 110), 2600), 2900)
    return normalize(fade(out[:n], 0.0005, 0.028), 0.56)


def step_grass(rng, variant=0):
    """Pisada suave sobre césped/tierra: grave sordo (90-180 Hz) + mínimo roce < 1800 Hz."""
    dur = 0.185 + 0.01 * (variant % 2)
    n = int(dur * SR)
    base_f = (98.0, 122.0, 148.0)[variant % 3] * rng.uniform(0.96, 1.04)
    # Cuerpo grave sordo y acolchado.
    body = _modal_hit(n, [
        (base_f, 0.85, 0.038),
        (base_f * 1.42, 0.24, 0.022),
    ], pitch_drop=0.22, drop_tau=0.014)
    att = env_ad(n, 0.008, 0.055)
    body = [v * att[i] for i, v in enumerate(body)]
    # Roce orgánico suave con ruido rosa filtrado (cero ruido blanco, siempre < 1800 Hz).
    rustle = normalize(pink_band(n, rng, 220.0, 1280.0 + 160.0 * variant), 0.42)
    r_env = env_ad(n, 0.014, 0.032 + 0.006 * variant)
    out = [b + r * r_env[i] * 0.72 for i, (b, r) in enumerate(zip(body, rustle))]
    # Micro-crujidos muy tenues de briznas de hierba (siempre < 1700 Hz).
    for _ in range(5):
        at = rng.uniform(0.012, 0.075)
        blade = _dry_knock_burst(rng, 0.018, rng.uniform(620.0, 1420.0), 420.0, 0.0045, rng.uniform(0.9, 1.6))
        place(out, blade, at)
    out = lowpass(lowpass(highpass(out, 45), 1600), 1750)
    return normalize(fade(out[:n], 0.004, 0.035), 0.52)


def step_wet(rng, variant=0):
    """Pisada húmeda con leve chapoteo sobre césped o piedra mojada (lluvia)."""
    dur = 0.205 + 0.012 * (variant % 2)
    n = int(dur * SR)
    base_f = (106.0, 132.0)[variant % 2] * rng.uniform(0.96, 1.04)
    # Golpe sordo amortiguado.
    thump = _modal_hit(n, [
        (base_f, 0.72, 0.032),
        (base_f * 2.1, 0.16, 0.012),
    ], pitch_drop=0.20, drop_tau=0.011)
    # Chapoteo suave: ruido rosa por formante móvil (efecto líquido/squish).
    src = pink_band(n, rng, 280.0, 2900.0)
    res = Resonator(900.0, 620.0)
    splash = []
    for i, v in enumerate(src):
        t = i / SR
        u = min(1.0, t / 0.12)
        f = 760.0 + 980.0 * math.sin(math.pi * u) + 180.0 * variant
        res.set(f, 640.0)
        env = min(1.0, t / 0.007) * math.exp(-t / 0.046)
        splash.append(res(v) * env)
    out = [t_v * 0.78 + s_v * 0.85 for t_v, s_v in zip(thump, splash)]
    # Micro-gotas / burbujitas que saltan al pisar el charco.
    drops = 6 + variant
    for k in range(drops):
        at = 0.014 + k * 0.013 + rng.uniform(0.0, 0.010)
        drop = rain_drop_sample(rng, 950.0, 2350.0, 0.003, 0.0085, click_gain=0.14)
        place(out, drop, at, rng.uniform(0.22, 0.42))
    out = lowpass(lowpass(highpass(out, 55), 3200), 3600)
    return normalize(fade(out[:n], 0.002, 0.035), 0.56)


def footstep(rng, bright):
    """Compatibilidad con step_1/2/3: pisada cálida realista sin ruido arenoso."""
    variant = int(round(bright * 2.0))
    return step_wood(rng, variant)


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


def pink_noise(n, rng):
    """Ruido rosa (Paul Kellet): pendiente -3 dB/octava, mucho más cálido y natural."""
    b0 = b1 = b2 = b3 = b4 = b5 = b6 = 0.0
    out = []
    for _ in range(n):
        w = rng.uniform(-1.0, 1.0)
        b0 = 0.99886 * b0 + w * 0.0555179
        b1 = 0.99332 * b1 + w * 0.0750759
        b2 = 0.96900 * b2 + w * 0.1538520
        b3 = 0.86650 * b3 + w * 0.3104856
        b4 = 0.55000 * b4 + w * 0.5329522
        b5 = -0.7616 * b5 - w * 0.0168980
        out.append((b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362) * 0.11)
        b6 = w * 0.115926
    return out


def pink_band(n, rng, lo_hz, hi_hz):
    """Ruido rosa filtrado suavemente en banda."""
    x = pink_noise(n, rng)
    x = lowpass(lowpass(x, hi_hz), hi_hz)
    return highpass(highpass(x, lo_hz), lo_hz)


def place_loop(dst, src, at_sec, gain=1.0):
    """Coloca src en un buffer circular dst para bucles musicales sin cortes."""
    n = len(dst)
    o = int(round(at_sec * SR)) % n
    for i, v in enumerate(src):
        dst[(o + i) % n] += v * gain
    return dst


def poisson_drop_times(rng, dur, rate_hz, cluster_prob=0.25):
    """Tiempos de gotas con proceso de Poisson + ligeros racimos (gamma-like)."""
    times = []
    t = rng.expovariate(rate_hz)
    while t < dur - 0.04:
        times.append(t)
        # A veces una gota arrastra 1-2 microgotas muy seguidas (alero / cristal).
        if rng.random() < cluster_prob:
            dt = rng.gammavariate(2.0, 0.022)
            t2 = t + dt
            if t2 < dur - 0.04:
                times.append(t2)
        t += rng.expovariate(rate_hz)
    return times


def rain_drop_sample(rng, f_lo, f_hi, tau_lo, tau_hi, click_gain=0.18):
    """Gota física: pop resonante amortiguado (burbuja) + micro-impacto en cristal/hoja."""
    f0 = rng.uniform(f_lo, f_hi)
    tau = rng.uniform(tau_lo, tau_hi)
    m = max(120, min(int(0.055 * SR), int(tau * 6.0 * SR)))
    bend = rng.uniform(0.08, 0.28)
    ph = 0.0
    out = []
    tau_s = tau * SR
    for i in range(m):
        u = i / m
        # Pequeña subida de tono al colapsar la película de agua (firma acústica real).
        f = f0 * (1.0 + bend * u)
        ph += TAU * f / SR
        env = math.exp(-i / tau_s) * min(1.0, i / 9.0)
        imp = rng.uniform(-1.0, 1.0) * math.exp(-i / 14.0) * click_gain
        out.append((math.sin(ph) * 0.9 + imp) * env)
    return out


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


def bird_solo_1(rng):
    """Canto alegre solitario (mirlo/petirrojo): frase clara de 4-5 notas suaves."""
    out = silence(0.04)
    # Frase melódica con ligeros glissandos naturales.
    notes = [
        (0.00, 2350, 2680, 0.11, 0.85),
        (0.15, 2720, 2410, 0.09, 0.72),
        (0.28, 2580, 3150, 0.13, 0.95),
        (0.46, 3020, 2620, 0.10, 0.68),
        (0.60, 2860, 3260, 0.14, 0.80),
    ]
    for t0, f1, f2, dur, gain in notes:
        jitter = rng.uniform(0.97, 1.03)
        m = int(dur * SR)
        ph = 0.0
        s = []
        for i in range(m):
            u = i / m
            f = (f1 + (f2 - f1) * (0.5 - 0.5 * math.cos(math.pi * u))) * jitter
            f *= 1.0 + 0.011 * math.sin(TAU * 34.0 * i / SR)
            ph += f / SR
            env = (math.sin(math.pi * u) ** 1.6) * gain
            s.append((math.sin(TAU * ph) + 0.10 * math.sin(2.0 * TAU * ph)) * env)
        place(out, s, t0 + rng.uniform(0.0, 0.015))
    return fade(normalize(lowpass(out, 5200), 0.34), 0.01, 0.08)


def bird_solo_2(rng):
    """Silbido lejano doble: dos notas cálidas tipo tórtola/carbonero."""
    out = silence(0.04)
    phrases = [
        (0.00, 1780, 2040, 0.17, 0.78),
        (0.27, 1960, 1690, 0.22, 0.90),
        (0.58, 1740, 1920, 0.15, 0.62),
    ]
    for t0, f1, f2, dur, gain in phrases:
        m = int(dur * SR)
        ph = 0.0
        s = []
        for i in range(m):
            u = i / m
            f = (f1 + (f2 - f1) * (u ** 1.3)) * (1.0 + 0.008 * math.sin(TAU * 22.0 * i / SR))
            ph += f / SR
            env = (math.sin(math.pi * u) ** 2.0) * gain
            # Timbre más aterciopelado (casi flauta) con un soplo suave.
            breath = rng.uniform(-0.025, 0.025) * env
            s.append((math.sin(TAU * ph) + 0.06 * math.sin(2.0 * TAU * ph)) * env + breath)
        place(out, s, t0)
    return fade(normalize(lowpass(out, 4200), 0.30), 0.015, 0.12)


def ambient_drizzle(rng):
    """Llovizna fina: velo rosa muy suave y gotas pequeñas espaciadas en el cristal."""
    dur = 9.0 + AMB_XFADE
    n = int(dur * SR)
    swell = slow_curve(n, rng, 0.18, 0.55, 1.0)
    mist = pink_band(n, rng, 280, 2700)
    air = pink_band(n, rng, 110, 480)
    out = [(m * 0.62 + a * 0.38) * s for m, a, s in zip(mist, air, swell)]
    rms = math.sqrt(sum(v * v for v in out) / n)
    # Gotas delicadas en ventana/hojas con distribución de Poisson.
    for t in poisson_drop_times(rng, dur, 14.0, cluster_prob=0.18):
        drop = rain_drop_sample(rng, 1750, 3800, 0.0022, 0.0065, click_gain=0.14)
        place(out, drop, t, rms * rng.uniform(0.35, 1.15))
    # Pequeño goteo de alero en racimo ocasional.
    t_eave = rng.uniform(0.6, 1.8)
    while t_eave < dur - 0.5:
        drop = rain_drop_sample(rng, 950, 1450, 0.005, 0.011, click_gain=0.08)
        place(out, drop, t_eave, rms * rng.uniform(0.55, 0.95))
        t_eave += rng.uniform(1.4, 3.2)
    return finish_ambient(out[:n], 0.22, 4600)


def ambient_rain(rng):
    """Lluvia real sobre ventana y tejado: ruido rosa en capas + gotas Poisson/gamma."""
    dur = 10.5 + AMB_XFADE
    n = int(dur * SR)
    swell = slow_curve(n, rng, 0.22, 0.65, 1.0)
    gust = slow_curve(n, rng, 0.13, 0.45, 1.0)
    # Capas físicas: retumbo sordo en tejado, cuerpo medio de lluvia y brillo fino de cristal.
    roof = pink_band(n, rng, 140, 1350)
    drum = pink_band(n, rng, 65, 270)
    sheen = pink_band(n, rng, 1250, 3200)
    out = [
        (r * 0.72 + d * 0.48 + sh * 0.28 * g) * s
        for r, d, sh, g, s in zip(roof, drum, sheen, gust, swell)
    ]
    rms = math.sqrt(sum(v * v for v in out) / n)
    # Gotas medianas/grandes en el cristal con racimos irregulares.
    for t in poisson_drop_times(rng, dur, 36.0, cluster_prob=0.30):
        drop = rain_drop_sample(rng, 900, 2900, 0.0028, 0.0095, click_gain=0.22)
        place(out, drop, t, rms * rng.uniform(0.28, 1.25))
    # Salpicaduras más graves en el alféizar.
    for t in poisson_drop_times(rng, dur, 7.5, cluster_prob=0.20):
        drop = rain_drop_sample(rng, 480, 980, 0.0055, 0.013, click_gain=0.16)
        place(out, drop, t, rms * rng.uniform(0.45, 1.1))
    return finish_ambient(out[:n], 0.32, 4100)


def _distant_rumble(rng, dur, intensity=1.0, low_cut=460.0):
    """Trueno grave y lejano para incrustar en la capa de tormenta."""
    n = int(dur * SR)
    cut = [low_cut * math.exp(-i / (0.45 * SR)) + 85.0 for i in range(n)]
    rumble = lowpass(lowpass(pink_noise(n, rng), cut), cut)
    swell = [0.0] * n
    t = 0.0
    for k in range(rng.randint(2, 4)):
        rem = n - int(t * SR)
        if rem <= 10:
            break
        e = env_ad(rem, 0.09 + 0.14 * k, 0.5 + 0.38 * k)
        g = (1.0 / (1.0 + 0.55 * k)) * rng.uniform(0.75, 1.0)
        off = int(t * SR)
        for i, v in enumerate(e):
            swell[off + i] += v * g
        t += rng.uniform(0.32, 0.78)
    out = [v * s * intensity for v, s in zip(rumble, swell)]
    return fade(highpass(out, 28), 0.06, 0.7)


def ambient_storm(rng):
    """Tormenta intensa: lluvia densa, viento arremolinado y truenos lejanos variados."""
    dur = 12.0 + AMB_XFADE
    n = int(dur * SR)
    swell = slow_curve(n, rng, 0.28, 0.58, 1.0)
    wind_env = slow_curve(n, rng, 0.16, 0.22, 1.0)
    # Lluvia densa + cuerpo grave + ráfagas de viento rozando la ventana.
    sheet = pink_band(n, rng, 170, 2150)
    heavy = pink_band(n, rng, 55, 290)
    wind = pink_band(n, rng, 110, 440)
    out = [
        (sh * 0.78 + h * 0.58) * s + w * (we * we) * 0.55
        for sh, h, w, s, we in zip(sheet, heavy, wind, swell, wind_env)
    ]
    rms = math.sqrt(sum(v * v for v in out) / n)
    # Gotas densas y pesadas azotando cristal y tejado.
    for t in poisson_drop_times(rng, dur, 58.0, cluster_prob=0.38):
        drop = rain_drop_sample(rng, 700, 2500, 0.0028, 0.010, click_gain=0.28)
        place(out, drop, t, rms * rng.uniform(0.26, 1.25))
    # 2 truenos lejanos distintos que retumban suavemente dentro del bucle.
    r1 = _distant_rumble(rng, 3.8, intensity=1.0, low_cut=440.0)
    r1_rms = max(1e-9, math.sqrt(sum(v * v for v in r1) / len(r1)))
    place(out, r1, rng.uniform(1.0, 2.2), rms * 1.15 / r1_rms)
    r2 = _distant_rumble(rng, 3.2, intensity=0.8, low_cut=310.0)
    r2_rms = max(1e-9, math.sqrt(sum(v * v for v in r2) / len(r2)))
    place(out, r2, rng.uniform(6.4, 7.6), rms * 0.85 / r2_rms)
    return finish_ambient(out[:n], 0.38, 3900)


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


# --- Juegos y recompensas (v0.9.0) -----------------------------------------------------

def tone(freq, dur, attack=0.004, decay=0.15, partials=((1.0, 1.0),), bend=0.0, vib=0.0):
    """Nota con parciales (múltiplo, ganancia), ligero bend (fracción) y vibrato."""
    n = int(dur * SR)
    e = env_ad(n, attack, decay)
    out = []
    phases = [0.0] * len(partials)
    for i in range(n):
        t = i / SR
        f = freq * (1.0 + bend * math.exp(-t * 30.0)) * (1.0 + vib * math.sin(TAU * 5.5 * t))
        v = 0.0
        for k, (mul, g) in enumerate(partials):
            phases[k] += TAU * f * mul / SR
            v += math.sin(phases[k]) * g
        out.append(v * e[i])
    return out


def tick(rng, freq, dur=0.03, gain=1.0):
    """Clic seco: ráfaga de ruido resonante muy corta."""
    n = int(dur * SR)
    e = env_ad(n, 0.0004, dur * 0.18)
    return [v * e[i] * gain for i, v in enumerate(bandpass(noise(n, rng), freq, freq * 0.35))]


def slot_lever(rng):
    """Tirón mecánico de la palanca: trinquete, fricción grave y clac del muelle."""
    out = silence(0.01)
    # Trinquete al bajar: clics cada vez más seguidos.
    t = 0.0
    for k in range(7):
        place(out, tick(rng, 2400 - k * 120, 0.025), t, 0.8)
        t += 0.045 - k * 0.004
    # Fricción del brazo metálico.
    n = int(0.3 * SR)
    fr = bandpass(noise(n, rng), 520, 300)
    fe = [math.sin(math.pi * i / n) for i in range(n)]
    place(out, [v * e * 0.9 for v, e in zip(fr, fe)], 0.0)
    # Clac de tope y muelle que vibra.
    place(out, tick(rng, 1300, 0.05, 2.2), t + 0.02)
    thud = [math.sin(TAU * 90 * i / SR) * math.exp(-i / (0.03 * SR)) for i in range(int(0.12 * SR))]
    place(out, thud, t + 0.02, 0.9)
    spring = tone(310, 0.45, 0.002, 0.12, ((1.0, 1.0), (2.7, 0.25)), 0.0, 0.06)
    place(out, spring, t + 0.04, 0.35)
    return fade(normalize(out, 0.7), 0.002, 0.05)


def slot_tick(rng):
    """Rodillo que se detiene: clic retro seco con un golpecito grave."""
    out = tick(rng, 3100, 0.035, 1.0)
    knock = [math.sin(TAU * 180 * i / SR) * math.exp(-i / (0.012 * SR)) for i in range(int(0.06 * SR))]
    out = mix(out, [v * 0.6 for v in knock])
    return fade(normalize(out, 0.6), 0.0005, 0.01)


BRIGHT = ((1.0, 1.0), (2.0, 0.35), (3.0, 0.18), (4.0, 0.06))


def slot_win(rng):
    """Premio (par): arpegio brillante de 3 notas (Do-Mi-Sol agudos)."""
    out = silence(0.02)
    for k, f in enumerate((1046.5, 1318.5, 1568.0)):
        place(out, tone(f, 0.32 if k == 2 else 0.18, 0.003, 0.09 if k < 2 else 0.16, BRIGHT), 0.01 + k * 0.085)
    return fade(normalize(lowpass(out, 7000), 0.62), 0.002, 0.06)


def slot_jackpot(rng):
    """Jackpot: fanfarria arcade alegre de 6 notas que acaba en acorde."""
    out = silence(0.02)
    notes = (523.25, 659.25, 783.99, 1046.5, 1318.5, 1568.0)
    t = 0.01
    for k, f in enumerate(notes):
        last = k == len(notes) - 1
        place(out, tone(f, 0.9 if last else 0.16, 0.003, 0.35 if last else 0.07, BRIGHT, 0.0, 0.012 if last else 0.0), t)
        t += 0.095
    # Acorde final de respaldo y destellos de monedas.
    for f in (523.25, 659.25, 783.99):
        place(out, tone(f, 0.95, 0.02, 0.4, ((1.0, 1.0), (2.0, 0.2))), t - 0.095, 0.35)
    for k in range(5):
        place(out, tone(2637.0 + 300 * rng.random(), 0.12, 0.001, 0.03, ((1.0, 1.0), (2.76, 0.3))), t + k * 0.07, 0.25)
    return fade(normalize(lowpass(out, 8000), 0.7), 0.002, 0.2)


def gym_rep(rng):
    """Repetición perfecta: campana nítida (parciales inarmónicos) con brillo motivador."""
    bell = tone(1318.5, 0.75, 0.0015, 0.22, ((1.0, 1.0), (2.76, 0.42), (5.4, 0.18), (8.93, 0.06)))
    ping = tone(2637.0, 0.2, 0.001, 0.05, ((1.0, 1.0),))
    out = mix(bell, [v * 0.25 for v in ping])
    return fade(normalize(out, 0.6), 0.001, 0.12)


def spank(rng):
    """Palmada cartoon: chasquido de ruido y pop grave con el tono bajando."""
    n = int(0.22 * SR)
    slap = highpass(bandpass(noise(int(0.04 * SR), rng), 1900, 1600), 500)
    se = env_ad(len(slap), 0.0005, 0.008)
    slap = [v * e for v, e in zip(slap, se)]
    pop = []
    ph = 0.0
    for i in range(n):
        t = i / SR
        f = 260.0 + 300.0 * math.exp(-t * 32.0)
        ph += TAU * f / SR
        pop.append(math.sin(ph) * math.exp(-t * 22.0) * min(1.0, i / 20.0))
    out = mix([v * 0.8 for v in pop], [v * 1.6 for v in slap])
    return fade(normalize(out, 0.7), 0.0005, 0.04)


def plant_water(rng):
    """Chorrito suave de regadera sobre tierra húmeda: rumor líquido y gotitas."""
    dur = 1.0
    n = int(dur * SR)
    src = noise(n, rng)
    r = Resonator(900, 500)
    stream = []
    for i, v in enumerate(src):
        t = i / SR
        r.set(800 + 380 * math.sin(TAU * 7.0 * t) + 160 * math.sin(TAU * 13.0 * t), 500)
        env = min(1.0, t / 0.08) * min(1.0, (dur - t) / 0.3)
        stream.append(r(v) * env)
    drops = [0.0] * n
    for _ in range(16):
        at = rng.randrange(0, n - 900)
        f0 = rng.uniform(500, 1100)
        a = rng.uniform(0.15, 0.35)
        for i in range(800):
            drops[at + i] += math.sin(TAU * f0 * (1.0 + i / 1200.0) * i / SR) * math.exp(-i / 160.0) * a
    soil = lowpass(noise(n, rng), 300)
    se = [min(1.0, i / (0.2 * SR)) * math.exp(-i / (0.6 * SR)) for i in range(n)]
    out = [a + b * 0.6 + c * 0.5 * e for a, b, c, e in zip(stream, drops, soil, se)]
    return fade(normalize(lowpass(out, 4200), 0.45), 0.02, 0.2)


def xp_startup(rng):
    """Arranque de escritorio: acorde nostálgico y cálido de 4 notas que entran escalonadas."""
    out = silence(0.02)
    warm = ((1.0, 1.0), (2.0, 0.3), (3.0, 0.1))
    for k, f in enumerate((311.13, 466.16, 622.25, 783.99)):
        n = int((2.3 - k * 0.15) * SR)
        a = int(0.12 * SR)
        voice = []
        ph1 = 0.0
        ph2 = 0.0
        for i in range(n):
            t = i / SR
            env = (i / a if i < a else math.exp(-(i - a) / (0.9 * SR)))
            ph1 += TAU * f / SR
            ph2 += TAU * f * 1.004 / SR
            v = 0.0
            for mul, g in warm:
                v += (math.sin(ph1 * mul) + math.sin(ph2 * mul)) * 0.5 * g
            voice.append(v * env)
        place(out, voice, 0.02 + k * 0.16, 0.8 - 0.08 * k)
    # Chispa final.
    place(out, tone(1567.98, 0.6, 0.01, 0.25, ((1.0, 1.0), (2.0, 0.2))), 0.7, 0.25)
    return fade(normalize(lowpass(out, 5000), 0.5), 0.01, 0.4)


def coin(rng):
    """Moneda: tintineo metálico limpio de dos notas (Si - Mi agudos)."""
    metal = ((1.0, 1.0), (2.0, 0.15), (2.92, 0.2), (4.1, 0.08))
    out = tone(987.77, 0.08, 0.001, 0.04, metal)
    place(out, tone(1318.5, 0.42, 0.001, 0.13, metal), 0.065)
    return fade(normalize(out, 0.55), 0.0008, 0.06)


# --- Música de TV (v0.14.0) ------------------------------------------------------------

def _rhodes_note(freq, dur, vel=1.0, tine_amt=0.22):
    """Nota cálida estilo Rhodes/piano eléctrico: fundamental redonda + tine suave + trémolo."""
    n = int(dur * SR)
    out = []
    ph1 = 0.0
    ph2 = 0.0
    for i in range(n):
        t = i / SR
        att = min(1.0, t / 0.014)
        rel = min(1.0, (dur - t) / 0.14)
        dec = math.exp(-t * 1.15)
        tine_env = math.exp(-t * 11.0)
        trem = 0.88 + 0.12 * math.sin(TAU * 3.1 * t)
        ph1 += TAU * freq / SR
        ph2 += TAU * (freq * 1.0022) / SR
        body = (
            (math.sin(ph1) + math.sin(ph2)) * 0.5
            + 0.22 * math.sin(2.0 * ph1) * math.exp(-t * 1.8)
            + 0.06 * math.sin(3.0 * ph1) * math.exp(-t * 3.2)
            + tine_amt * math.sin(4.0 * ph1) * tine_env
        )
        out.append(body * att * rel * dec * trem * vel)
    return out


def _warm_bass(freq, dur, vel=1.0):
    """Bajo cálido redondo con ligera caída."""
    n = int(dur * SR)
    out = []
    ph = 0.0
    for i in range(n):
        t = i / SR
        att = min(1.0, t / 0.012)
        rel = min(1.0, (dur - t) / 0.06)
        env = att * rel * math.exp(-t * 2.1)
        ph += TAU * freq / SR
        v = math.sin(ph) + 0.34 * math.sin(2.0 * ph) * math.exp(-t * 3.5) + 0.08 * math.sin(3.0 * ph)
        out.append(v * env * vel)
    return out


def _warm_pluck(freq, dur, vel=1.0):
    """Lead/melodía pop brillante pero amable con ligero chorus."""
    n = int(dur * SR)
    out = []
    ph1 = 0.0
    ph2 = 0.0
    for i in range(n):
        t = i / SR
        vib = 1.0 + (0.004 if t > 0.16 else 0.0) * math.sin(TAU * 5.2 * t)
        f = freq * vib
        att = min(1.0, t / 0.009)
        rel = min(1.0, (dur - t) / 0.08)
        bright = math.exp(-t * 5.0)
        env = att * rel * math.exp(-t * 2.8)
        ph1 += TAU * f / SR
        ph2 += TAU * (f * 1.0035) / SR
        v = (
            (math.sin(ph1) + math.sin(ph2)) * 0.5
            + 0.42 * math.sin(2.0 * ph1) * (0.4 + 0.6 * bright)
            + 0.22 * math.sin(3.0 * ph1) * bright
            + 0.09 * math.sin(4.0 * ph1) * bright
        )
        out.append(v * env * vel)
    return out


def _kick(rng, punch=1.0, decay=15.0):
    n = int(0.24 * SR)
    out = []
    ph = 0.0
    for i in range(n):
        t = i / SR
        f = 48.0 + 115.0 * punch * math.exp(-t * 30.0)
        ph += TAU * f / SR
        click_v = rng.uniform(-0.18, 0.18) * math.exp(-t * 220.0) * punch
        out.append((math.sin(ph) * math.exp(-t * decay) + click_v) * min(1.0, i / 14.0))
    return out


def _lofi_snare(rng):
    n = int(0.14 * SR)
    body = [math.sin(TAU * (185.0 + 70.0 * math.exp(-i / 220.0)) * i / SR) * math.exp(-i / (0.04 * SR)) for i in range(n)]
    brush = bandpass(noise(n, rng), 1150, 950)
    env = env_ad(n, 0.002, 0.048)
    return [b * 0.45 + br * e * 0.72 for b, br, e in zip(body, brush, env)]


def _hat(rng, open_hat=False, freq=5800):
    dur = 0.11 if open_hat else 0.042
    n = int(dur * SR)
    h = highpass(bandpass(noise(n, rng), freq, 2600), 3200)
    env = env_ad(n, 0.001, 0.036 if open_hat else 0.011)
    return [v * e for v, e in zip(h, env)]


def music_lofi(rng):
    """Pista lo-fi cálida en bucle perfecto (96 BPM, 8 compases = 20.0 s):
    Rhodes Fmaj7 -> Em7 -> Dm7 -> Cmaj7, bajo suave, melodía tranquila y groove con swing."""
    bpm = 96.0
    beat = 60.0 / bpm  # 0.625 s
    bar_s = 4.0 * beat  # 2.5 s
    dur = 8.0 * bar_s  # 20.0 s exactos
    n = int(round(dur * SR))
    out = [0.0] * n

    chords = [
        # (bajo Hz, notas del acorde Hz)
        (87.31, (174.61, 220.00, 261.63, 329.63)),   # Fmaj7
        (82.41, (164.81, 196.00, 246.94, 293.66)),   # Em7
        (73.42, (146.83, 174.61, 220.00, 261.63)),   # Dm7
        (65.41, (130.81, 164.81, 196.00, 246.94)),   # Cmaj7
    ]

    for bar in range(8):
        t0 = bar * bar_s
        bass_f, notes = chords[bar % 4]
        # Acorde Rhodes arpegiado muy sutil (toque humano) en el pulso 1 y re-ataque suave en 2.5.
        for k, f in enumerate(notes):
            place_loop(out, _rhodes_note(f, bar_s * 0.96, 0.24 - 0.015 * k, tine_amt=0.16), t0 + k * 0.022)
        for k, f in enumerate(notes[1:]):
            place_loop(out, _rhodes_note(f, beat * 1.4, 0.11, tine_amt=0.22), t0 + 2.54 * beat + k * 0.018)

        # Bajo suave en negras con paso al quinto en el cuarto pulso.
        place_loop(out, _warm_bass(bass_f, beat * 1.75, 0.34), t0)
        place_loop(out, _warm_bass(bass_f, beat * 0.95, 0.24), t0 + 2.0 * beat)
        place_loop(out, _warm_bass(bass_f * 1.498, beat * 0.78, 0.19), t0 + 3.0 * beat + 0.03)

        # Batería lo-fi suave con swing ligero.
        kick_steps = [0.0, 2.53] if bar % 2 == 0 else [0.0, 1.56, 2.52]
        for ks in kick_steps:
            place_loop(out, _kick(rng, punch=0.55, decay=18.0), t0 + ks * beat, 0.36)
        for ss in (1.0, 3.0):
            place_loop(out, _lofi_snare(rng), t0 + ss * beat + 0.01, 0.20)
        for step in range(8):
            swing = 0.055 * beat if step % 2 == 1 else 0.0
            gain = 0.065 if step % 2 == 0 else 0.045
            place_loop(out, _hat(rng, open_hat=(step == 7 and bar % 4 == 3), freq=4400), t0 + step * 0.5 * beat + swing, gain)

    # Melodía tranquila y nostálgica (A: compases 0-3, B: compases 4-7 con respuesta).
    melody = [
        # (compás, pulso, freq Hz, duración en pulsos, vel)
        (0, 0.5, 523.25, 1.0, 0.22), (0, 1.5, 659.25, 1.2, 0.20), (0, 3.0, 587.33, 0.9, 0.18),
        (1, 0.0, 493.88, 1.6, 0.21), (1, 2.0, 392.00, 1.0, 0.18), (1, 3.5, 440.00, 0.8, 0.17),
        (2, 0.5, 523.25, 1.1, 0.20), (2, 2.0, 440.00, 1.4, 0.21), (2, 3.5, 392.00, 0.7, 0.16),
        (3, 0.0, 329.63, 2.0, 0.22), (3, 2.5, 392.00, 1.2, 0.18),
        (4, 0.5, 659.25, 0.9, 0.23), (4, 1.5, 587.33, 0.9, 0.20), (4, 2.5, 523.25, 1.3, 0.22),
        (5, 0.0, 587.33, 1.2, 0.21), (5, 1.5, 493.88, 1.2, 0.19), (5, 3.0, 440.00, 0.9, 0.18),
        (6, 0.5, 523.25, 0.9, 0.20), (6, 1.5, 587.33, 1.0, 0.22), (6, 2.5, 440.00, 1.3, 0.20),
        (7, 0.0, 392.00, 1.7, 0.22), (7, 2.0, 493.88, 0.8, 0.17), (7, 3.0, 329.63, 1.0, 0.19),
    ]
    for bar, step, freq, d_beats, vel in melody:
        t = bar * bar_s + step * beat
        place_loop(out, _rhodes_note(freq, d_beats * beat * 1.15, vel, tine_amt=0.32), t)

    # Calidez sutil tipo vinilo (muy tenue, jamás molesta).
    crackle = [0.0] * n
    for _ in range(55):
        at = rng.randrange(0, n - 12)
        amp = rng.uniform(0.003, 0.011)
        for i in range(6):
            crackle[at + i] += amp * math.exp(-i * 0.9) * rng.choice((-1.0, 1.0))
    out = [v + c for v, c in zip(out, crackle)]
    # Filtro cálido lo-fi (recorta agudos ásperos) y normalización agradable.
    out = lowpass(lowpass(highpass(out, 36), 3400), 4600)
    return normalize(out, 0.42)


def music_fit(rng):
    """Música pop/electrónica motivadora para el canal de Ejercicio/Aeróbicos
    (128 BPM, 8 compases = 15.0 s exactos en bucle perfecto): C -> G -> Am -> F."""
    bpm = 128.0
    beat = 60.0 / bpm  # 0.46875 s
    bar_s = 4.0 * beat  # 1.875 s
    dur = 8.0 * bar_s  # 15.0 s exactos
    n = int(round(dur * SR))
    out = [0.0] * n

    chords = [
        (65.41, (261.63, 329.63, 392.00)),   # C
        (98.00, (246.94, 293.66, 392.00)),   # G
        (110.00, (220.00, 261.63, 329.63)),  # Am
        (87.31, (261.63, 349.23, 440.00)),   # F
    ]

    for bar in range(8):
        t0 = bar * bar_s
        bass_f, triad = chords[bar % 4]
        energy = 1.0 if bar < 4 else 1.12

        # Bombo cuatro-en-el-suelo motivador.
        for b in range(4):
            place_loop(out, _kick(rng, punch=1.0, decay=15.0), t0 + b * beat, 0.46)

        # Palmas/caja pop en pulsos 2 y 4.
        for b in (1, 3):
            m = int(0.11 * SR)
            clap = highpass(bandpass(noise(m, rng), 1600, 1300), 600)
            env = env_ad(m, 0.001, 0.036)
            place_loop(out, [v * e for v, e in zip(clap, env)], t0 + b * beat, 0.22 * energy)

        # Redoble corto al final del compás 8 para volver con empuje al 1.
        if bar == 7:
            for k in range(4):
                m = int(0.06 * SR)
                sn = bandpass(noise(m, rng), 1800, 1000)
                env = env_ad(m, 0.001, 0.02)
                place_loop(out, [v * e for v, e in zip(sn, env)], t0 + (3.0 + k * 0.25) * beat, 0.14 + 0.04 * k)

        # Charles brillante en contratiempo + semicorcheas discretas.
        for step in range(8):
            is_off = step % 2 == 1
            gain = 0.105 if is_off else 0.045
            place_loop(out, _hat(rng, open_hat=is_off, freq=6200), t0 + step * 0.5 * beat, gain * energy)

        # Bajo octavado saltarín (estilo disco/aeróbicos).
        for step in range(8):
            f = bass_f * (2.0 if step % 2 == 1 else 1.0)
            gain = 0.30 if step % 2 == 1 else 0.22
            place_loop(out, _warm_bass(f, 0.42 * beat, gain), t0 + step * 0.5 * beat)

        # Acordes pop rítmicos ("stabs") a contratiempo.
        for step in (0.5, 1.5, 2.5, 3.0, 3.5):
            for f in triad:
                place_loop(out, _warm_pluck(f, 0.36 * beat, 0.085 * energy), t0 + step * beat)

    # Melodía pegadiza y alegre (compases 0-3 introducción brillante, 4-7 clímax arriba).
    melody = [
        (0, 0.0, 523.25, 0.7, 0.20), (0, 1.0, 659.25, 0.7, 0.20), (0, 2.0, 783.99, 0.9, 0.22), (0, 3.0, 659.25, 0.7, 0.19),
        (1, 0.0, 587.33, 0.9, 0.20), (1, 1.5, 659.25, 0.6, 0.18), (1, 2.0, 783.99, 1.0, 0.22), (1, 3.5, 587.33, 0.6, 0.18),
        (2, 0.0, 523.25, 0.7, 0.20), (2, 1.0, 587.33, 0.7, 0.20), (2, 2.0, 659.25, 0.9, 0.22), (2, 3.0, 523.25, 0.7, 0.19),
        (3, 0.0, 440.00, 1.2, 0.21), (3, 2.0, 523.25, 0.7, 0.20), (3, 3.0, 587.33, 0.7, 0.21),
        (4, 0.0, 783.99, 0.7, 0.23), (4, 1.0, 880.00, 0.6, 0.22), (4, 1.5, 1046.5, 1.1, 0.25), (4, 3.0, 783.99, 0.7, 0.21),
        (5, 0.0, 880.00, 0.7, 0.22), (5, 1.0, 783.99, 0.7, 0.21), (5, 2.0, 783.99, 1.0, 0.23), (5, 3.0, 659.25, 0.7, 0.20),
        (6, 0.0, 659.25, 0.7, 0.22), (6, 1.0, 783.99, 0.7, 0.22), (6, 2.0, 880.00, 1.0, 0.24), (6, 3.0, 659.25, 0.7, 0.20),
        (7, 0.0, 698.46, 0.8, 0.23), (7, 1.0, 783.99, 0.8, 0.23), (7, 2.0, 880.00, 0.7, 0.24), (7, 3.0, 1046.5, 0.9, 0.25),
    ]
    for bar, step, freq, d_beats, vel in melody:
        place_loop(out, _warm_pluck(freq, d_beats * beat, vel), bar * bar_s + step * beat)

    out = lowpass(highpass(out, 38), 6400)
    return normalize(out, 0.44)


def main():
    out_dir = sys.argv[1]
    os.makedirs(out_dir, exist_ok=True)
    rng = random.Random(20261220)
    sounds = {}
    for k in range(3):
        sounds["step_%d" % (k + 1)] = footstep(random.Random(20270110 + k), k / 2.0)
    # v0.16.0: pisadas reales por superficie (semillas propias, sin ruido arenoso).
    for k in range(3):
        sounds["step_wood_%d" % (k + 1)] = step_wood(random.Random(20270120 + k), k)
        sounds["step_tile_%d" % (k + 1)] = step_tile(random.Random(20270130 + k), k)
        sounds["step_grass_%d" % (k + 1)] = step_grass(random.Random(20270140 + k), k)
    for k in range(2):
        sounds["step_wet_%d" % (k + 1)] = step_wet(random.Random(20270150 + k), k)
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
    # Juegos y recompensas (v0.9.0), también con semilla propia cada uno.
    sounds["slot_lever"] = slot_lever(random.Random(20261226))
    sounds["slot_tick"] = slot_tick(random.Random(20261227))
    sounds["slot_win"] = slot_win(random.Random(20261228))
    sounds["slot_jackpot"] = slot_jackpot(random.Random(20261229))
    sounds["gym_rep"] = gym_rep(random.Random(20261230))
    sounds["spank"] = spank(random.Random(20261231))
    sounds["plant_water"] = plant_water(random.Random(20270101))
    sounds["xp_startup"] = xp_startup(random.Random(20270102))
    sounds["coin"] = coin(random.Random(20270103))
    # v0.14.0: pájaros sueltos, lluvia variada y música de TV.
    sounds["bird_1"] = bird_solo_1(random.Random(20270104))
    sounds["bird_2"] = bird_solo_2(random.Random(20270105))
    sounds["amb_drizzle"] = ambient_drizzle(random.Random(20270106))
    sounds["amb_storm"] = ambient_storm(random.Random(20270107))
    sounds["music_lofi"] = music_lofi(random.Random(20270108))
    sounds["music_fit"] = music_fit(random.Random(20270109))
    for name, x in sounds.items():
        write_wav(os.path.join(out_dir, name + ".wav"), x)
        print("%-12s %.2f s" % (name, len(x) / SR))


if __name__ == "__main__":
    main()
