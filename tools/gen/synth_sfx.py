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


def _sole_burst(rng, dur_sec, lo_hz, hi_hz, attack, tau, peak):
    """Contacto de la suela: ruido en banda, muy breve y con pico conocido (sin cola)."""
    m = max(8, int(dur_sec * SR))
    e = env_ad(m, attack, tau)
    return normalize([v * e[i] for i, v in enumerate(pink_band(m, rng, lo_hz, hi_hz))], peak)


def _step_reflections(x, taps, cutoff):
    """Cola corta de cuarto alicatado: unas pocas reflexiones tempranas y apagadas."""
    out = list(x)
    soft = lowpass(x, cutoff)
    for at_sec, gain in taps:
        o = int(at_sec * SR)
        for i in range(o, len(out)):
            out[i] += soft[i - o] * gain
    return out


def step_wood(rng, variant=0):
    """Pisada sobre tarima: «toc» de talón con cuerpo hueco de tabla y apoyo de punta.

    Los modos de 380-1000 Hz son los que se oyen en el altavoz de un móvil (por debajo
    de ~400 Hz apenas suena): sin ellos solo quedaba el roce y parecía arena.
    """
    n = int((0.215 + 0.008 * (variant % 2)) * SR)
    f = (168.0, 186.0, 205.0)[variant % 3] * rng.uniform(0.98, 1.02)
    out = _modal_hit(n, [
        (f, 0.80, 0.034),          # resonancia principal de la tabla
        (f * 1.62, 0.52, 0.026),   # cámara de aire bajo la tarima
        (f * 2.55, 0.62, 0.018),   # cuerpo audible en altavoz pequeño
        (f * 3.90, 0.42, 0.011),
        (f * 5.70, 0.22, 0.006),   # dureza del golpe
    ], pitch_drop=0.12, drop_tau=0.006)
    place(out, _sole_burst(rng, 0.007, 900.0, 2600.0, 0.0003, 0.0014, 0.30), 0.0)
    # Punta: más ligera, algo más aguda y sin apenas graves.
    toe = _modal_hit(int(0.10 * SR), [
        (f * 1.18, 0.34, 0.022),
        (f * 2.05, 0.40, 0.016),
        (f * 3.20, 0.28, 0.010),
    ], pitch_drop=0.08, drop_tau=0.005)
    place(toe, _sole_burst(rng, 0.012, 450.0, 1500.0, 0.0015, 0.0035, 0.14), 0.0)
    place(out, toe, 0.074 + 0.005 * variant + rng.uniform(0.0, 0.005), rng.uniform(0.46, 0.56))
    out = lowpass(highpass(out, 60), 3600)
    return normalize(fade(out[:n], 0.0003, 0.03), 0.60)


def step_tile(rng, variant=0):
    """Pisada sobre baldosa/piedra: clic seco de talón, punta ligera y cola corta de cuarto."""
    n = int((0.170 + 0.006 * (variant % 2)) * SR)
    f = (1080.0, 1210.0, 1350.0)[variant % 3] * rng.uniform(0.98, 1.02)
    out = _modal_hit(n, [
        (232.0 + 16.0 * variant, 0.42, 0.012),  # peso del cuerpo sobre un suelo macizo
        (f * 0.52, 0.34, 0.008),
        (f, 0.62, 0.0065),                      # golpe principal
        (f * 1.63, 0.46, 0.0045),
        (f * 2.41, 0.28, 0.0030),               # filo cerámico
    ], pitch_drop=0.04, drop_tau=0.003)
    place(out, _sole_burst(rng, 0.005, 1800.0, 5200.0, 0.0002, 0.0009, 0.34), 0.0)
    toe = _modal_hit(int(0.05 * SR), [
        (f * 0.60, 0.26, 0.007),
        (f * 1.22, 0.36, 0.005),
        (f * 1.95, 0.20, 0.0035),
    ], pitch_drop=0.03, drop_tau=0.003)
    place(toe, _sole_burst(rng, 0.006, 1200.0, 3600.0, 0.0006, 0.0014, 0.12), 0.0)
    place(out, toe, 0.062 + 0.004 * variant + rng.uniform(0.0, 0.005), rng.uniform(0.38, 0.48))
    out = _step_reflections(out[:n], [(0.0083, 0.20), (0.0147, 0.14), (0.0231, 0.09), (0.0342, 0.05)], 2400)
    out = lowpass(highpass(out, 110), 6000)
    return normalize(fade(out, 0.0002, 0.03), 0.60)


def _grass_press(rng, n, base_f, gain):
    """Un apoyo sobre tierra con hierba: hundimiento sordo y briznas sueltas que se doblan."""
    body = _modal_hit(n, [
        (base_f, 0.80, 0.030),
        (base_f * 1.9, 0.54, 0.022),
        (base_f * 3.3, 0.36, 0.015),
    ], pitch_drop=0.20, drop_tau=0.012)
    soft = env_ad(n, 0.006, 0.060)
    out = [v * soft[i] * gain for i, v in enumerate(body)]
    place(out, _sole_burst(rng, 0.045, 240.0, 760.0, 0.006, 0.010, 0.22 * gain), 0.0)
    # Briznas: granos separados y desiguales, no un siseo continuo (eso sonaba a arena).
    for _ in range(7):
        fc = rng.uniform(560.0, 1450.0)
        grain = normalize(bandpass(_sole_burst(rng, 0.014, fc * 0.8, fc * 1.2, 0.0015,
            rng.uniform(0.0018, 0.0036), 1.0), fc, fc * 0.22), 1.0)
        at = 0.004 + 0.046 * rng.random() ** 1.4
        place(out, grain, at, rng.uniform(0.06, 0.18) * gain)
    return out


def step_grass(rng, variant=0):
    """Pisada blanda sobre césped y tierra: talón sordo, punta más floja y briznas sueltas."""
    n = int((0.225 + 0.008 * (variant % 2)) * SR)
    f = (112.0, 126.0, 141.0)[variant % 3] * rng.uniform(0.98, 1.02)
    out = _grass_press(rng, n, f, 1.0)
    toe = _grass_press(rng, int(0.12 * SR), f * 1.22, 1.0)
    place(out, toe, 0.080 + 0.005 * variant + rng.uniform(0.0, 0.006), rng.uniform(0.44, 0.54))
    out = lowpass(lowpass(highpass(out, 60), 2400), 3200)
    return normalize(fade(out[:n], 0.002, 0.04), 0.56)


def step_wet(rng, variant=0):
    """Pisada en suelo mojado: palmada de agua, chapoteo que se cierra y gotas."""
    n = int((0.240 + 0.012 * (variant % 2)) * SR)
    f = (124.0, 142.0)[variant % 2] * rng.uniform(0.98, 1.02)
    out = _modal_hit(n, [
        (f, 0.62, 0.028),
        (f * 2.2, 0.38, 0.016),
        (f * 3.6, 0.22, 0.009),
    ], pitch_drop=0.16, drop_tau=0.010)
    place(out, _sole_burst(rng, 0.014, 700.0, 2600.0, 0.0015, 0.0035, 0.38), 0.0)
    # Chapoteo: un formante que baja al hundirse el pie y sube al soltar la punta.
    m = int(0.15 * SR)
    res = Resonator(1200.0, 260.0)
    squish = []
    for i, v in enumerate(pink_band(m, rng, 350.0, 2600.0)):
        t = i / SR
        res.set(1250.0 + 90.0 * variant - 560.0 * math.sin(math.pi * min(1.0, t / 0.11)), 260.0)
        env = min(1.0, t / 0.006) * (math.exp(-t / 0.026) + 0.45 * math.exp(-((t - 0.088) / 0.014) ** 2))
        squish.append(res(v) * env)
    place(out, normalize(squish, 0.42), 0.003)
    for k in range(6 + variant):
        drop = rain_drop_sample(rng, 850.0, 2100.0, 0.004, 0.009, click_gain=0.05)
        place(out, drop, 0.020 + k * 0.017 + rng.uniform(0.0, 0.012), rng.uniform(0.07, 0.19))
    out = lowpass(highpass(out, 60), 4200)
    return normalize(fade(out[:n], 0.001, 0.04), 0.58)


def footstep(rng, bright):
    """step_1/2/3: pie descalzo en interior. Almohadilla blanda, sin clic de tacón ni roce."""
    variant = int(round(bright * 2.0))
    n = int((0.185 + 0.006 * (variant % 2)) * SR)
    f = (148.0, 163.0, 180.0)[variant % 3] * rng.uniform(0.98, 1.02)
    out = _modal_hit(n, [
        (f, 0.80, 0.022),
        (f * 1.85, 0.44, 0.014),
        (f * 3.0, 0.24, 0.008),
    ], pitch_drop=0.16, drop_tau=0.008)
    soft = env_ad(n, 0.0035, 0.060)
    out = [v * soft[i] for i, v in enumerate(out)]
    place(out, _sole_burst(rng, 0.018, 320.0, 950.0, 0.0025, 0.0042, 0.22), 0.0)
    # Bola del pie y dedos: dos toques muy juntos.
    at = 0.058 + 0.004 * variant + rng.uniform(0.0, 0.004)
    for dt, gain in ((0.0, 0.42), (0.013, 0.20)):
        pad = _modal_hit(int(0.07 * SR), [(f * 1.3, 0.70, 0.016), (f * 2.4, 0.40, 0.009)], 0.10, 0.006)
        s2 = env_ad(len(pad), 0.003, 0.050)
        pad = [v * s2[i] for i, v in enumerate(pad)]
        place(pad, _sole_burst(rng, 0.012, 350.0, 1100.0, 0.002, 0.0032, 0.20), 0.0)
        place(out, pad, at + dt, gain)
    out = lowpass(lowpass(highpass(out, 60), 1900), 2600)
    return normalize(fade(out[:n], 0.001, 0.03), 0.56)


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
    """Manilla (dos clics), y bisagra que cede a tirones: pulsos que excitan la madera."""
    n = int(1.0 * SR)
    pulses = [0.0] * n
    # Fricción pegar-soltar: un impulso irregular cada 9-18 ms, no una nota continua.
    t = 0.15
    while t < 0.86:
        u = (t - 0.15) / 0.71
        pulses[int(t * SR)] = math.sin(math.pi * u) ** 1.5 * rng.uniform(0.55, 1.0)
        t += rng.uniform(0.92, 1.08) / (58.0 + 42.0 * math.sin(math.pi * u * 0.8))
    creak = mix(bandpass(pulses, 430, 70), bandpass(pulses, 810, 110), bandpass(pulses, 1420, 200))
    out = [v * 0.8 for v in normalize(creak, 1.0)]
    place(out, ring(0.05, ((1650, 0.5, 0.004), (720, 0.5, 0.007), (260, 0.4, 0.012))), 0.0, 0.7)
    place(out, ring(0.06, ((1250, 0.6, 0.005), (540, 0.6, 0.009), (190, 0.6, 0.016))), 0.075, 0.9)
    return fade(normalize(lowpass(out[:n], 4200), 0.55), 0.001, 0.08)


def door_close(rng):
    """Hoja que encaja en el marco: golpe de madera con cuerpo y pestillo al final."""
    out = silence(0.42)
    thud = ring(0.32, ((88, 0.9, 0.055), (164, 0.8, 0.042), (292, 0.8, 0.026), (505, 0.6, 0.016), (890, 0.35, 0.008)))
    place(out, thud, 0.0, 1.0)
    # Rebote mínimo de la hoja contra el tope y resbalón de la cerradura.
    place(out, thud, 0.036 + rng.uniform(0.0, 0.004), 0.22)
    place(out, ring(0.04, ((1480, 0.6, 0.004), (640, 0.5, 0.008))), 0.085, 0.5)
    place(out, ring(0.04, ((1120, 0.5, 0.004), (470, 0.5, 0.009))), 0.118, 0.35)
    return fade(normalize(out, 0.7), 0.0005, 0.05)


def shower(rng):
    """Ducha en bucle: chorro cálido que borbotea y gotas sueltas contra el plato."""
    n = int(4.0 * SR)
    flow = cyclic_curve(n, rng, 26, 0.72, 1.0)
    stream = to_rms([v * g for v, g in zip(loop_band(n, rng, 320, 2400, 900), flow)], -28.0)
    # Borboteo del agua al caer al suelo: formante que se mueve sin parar.
    wobble = cyclic_curve(n, rng, 44, 380.0, 980.0)
    swirl = cyclic_curve(n, rng, 34, 0.15, 1.0)
    res = Resonator(600, 220)
    src = noise(n, rng)
    gurgle = []
    for k in range(-2048, n):
        res.set(wobble[k], 220)
        v = res(src[k]) * swirl[k]
        if k >= 0:
            gurgle.append(v)
    out = mix(stream, to_rms(gurgle, -31.0))
    bank = [drop_hit(rng, 950, 2700, 0.0014, 0.0042) for _ in range(48)]
    scatter_drops(out, rng, bank, 240.0, 0.050, cyclic_curve(n, rng, 12, 0.6, 1.0))
    bank = [drop_hit(rng, 420, 900, 0.0040, 0.0090) for _ in range(24)]
    scatter_drops(out, rng, bank, 60.0, 0.034, None)
    return finish_loop(out, -22.0, 4800)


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
    """Toalla en bucle: dos pasadas de tela (ida y vuelta) con la trama marcada."""
    n = int(1.1 * SR)
    cloth = loop_band(n, rng, 220, 1500, 520)
    weave = cyclic_curve(n, rng, 72, 0.25, 1.0)
    out = []
    for i, v in enumerate(cloth):
        u = 2.0 * i / n
        stroke = math.sin(math.pi * (u % 1.0)) ** 1.6
        out.append(v * weave[i] * stroke * (1.0 if u < 1.0 else 0.74))
    return finish_loop(out, -24.0, 3000)


def chew(rng):
    """Bocado: crujido hecho de microfracturas y una segunda mordida más blanda."""
    out = silence(0.3)
    for at, cracks, gain, lo, hi in ((0.004, 15, 1.0, 900.0, 2700.0), (0.165, 8, 0.6, 600.0, 1700.0)):
        place(out, ring(0.07, ((135, 0.8, 0.016), (270, 0.4, 0.010))), at, 0.55 * gain)
        for _ in range(cracks):
            f = rng.uniform(lo, hi)
            crack = ring(0.02, ((f, 0.8, rng.uniform(0.0012, 0.0032)), (f * 1.62, 0.35, 0.0010)))
            place(out, crack, at + min(0.075, rng.expovariate(38.0)), gain * rng.uniform(0.25, 0.8))
        # Parte húmeda, corta y grave.
        moist = pulp(rng, 0.075, 520.0)
        place(out, moist, at + 0.012, 0.30 * gain)
    return fade(normalize(lowpass(out, 5200), 0.5), 0.001, 0.02)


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
    """Toque de interfaz: golpecito corto con cuerpo, sin llegar a sonar a pitido."""
    out = ring(dur, ((freq, 1.0, dur * 0.13), (freq * 2.01, 0.28, dur * 0.06), (freq * 0.42, 0.45, dur * 0.17)))
    return fade(normalize(out, 0.45), 0.0005, 0.01)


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
# Un lecho de ruido continuo, por suave que sea, se oye como una radio mal sintonizada. Por
# eso el lecho queda muy por debajo y lo que se oye son sucesos: gotas, cantos, ráfagas. Los
# bucles se construyen sobre un búfer circular (filtros incluidos), así que el final enlaza
# con el principio muestra a muestra, sin fundidos.

def ring(dur, modes):
    """Golpe seco: suma de modos (Hz, ganancia, caída en s) que arrancan desde cero."""
    n = int(dur * SR)
    out = [0.0] * n
    for freq, amp, tau in modes:
        w = TAU * freq / SR
        k = 1.0 / (tau * SR)
        for i in range(n):
            out[i] += math.sin(w * i) * math.exp(-i * k) * amp
    return out


def pulp(rng, dur, top_hz):
    """Ráfaga corta y blanda de ruido grave (parte húmeda de un bocado)."""
    n = int(dur * SR)
    x = lowpass(lowpass(noise(n, rng), top_hz), top_hz)
    return normalize([v * math.sin(math.pi * i / n) ** 2 for i, v in enumerate(x)], 1.0)


def cyclic(x, fn, warm=0.4):
    """Aplica un filtro a un búfer circular: lo calienta con el final antes del principio."""
    k = min(len(x), int(warm * SR))
    return fn(x[len(x) - k:] + x)[k:]


def cyclic_curve(n, rng, points, lo, hi):
    """Curva aleatoria suave y periódica con `points` valores repartidos en n muestras."""
    pts = [rng.uniform(lo, hi) for _ in range(points)]
    out = []
    for i in range(n):
        x = i * points / n
        k = int(x)
        u = 0.5 - 0.5 * math.cos(math.pi * (x - k))
        a = pts[k % points]
        out.append(a + (pts[(k + 1) % points] - a) * u)
    return out


def loop_band(n, rng, lo_hz, hi_hz, tilt_hz):
    """Lecho circular en banda que cae 6 dB/octava desde tilt_hz y 18 dB desde hi_hz."""
    def shape(x):
        x = lowpass(lowpass(lowpass(x, tilt_hz), hi_hz), hi_hz)
        return highpass(highpass(x, lo_hz), lo_hz)
    return cyclic(noise(n, rng), shape)


def to_rms(x, db):
    """Lleva x a un nivel eficaz en dBFS."""
    rms = max(1e-9, math.sqrt(sum(v * v for v in x) / len(x)))
    g = 10.0 ** (db / 20.0) / rms
    return [v * g for v in x]


def drop_hit(rng, f_lo, f_hi, tau_lo, tau_hi):
    """Gota contra una superficie: golpe breve con un segundo modo que se apaga antes."""
    f = rng.uniform(f_lo, f_hi)
    tau = rng.uniform(tau_lo, tau_hi)
    return ring(min(0.06, tau * 7.0), ((f, 0.8, tau), (f * rng.uniform(1.5, 1.9), 0.3, tau * 0.45)))


def scatter_drops(dst, rng, bank, rate_hz, gain, density):
    """Reparte gotas al azar por un búfer circular. Muchas flojas y pocas fuertes (Pareto);
    density (0..1 por muestra) las hace ir y venir con las rachas."""
    dur = len(dst) / SR
    t = rng.expovariate(rate_hz)
    while t < dur:
        keep = rng.random()
        g = gain * min(6.0, rng.paretovariate(1.7))
        drop = bank[rng.randrange(len(bank))]
        if density is None or keep < density[min(len(dst) - 1, int(t * SR))]:
            place_loop(dst, drop, t, g)
        t += rng.expovariate(rate_hz)
    return dst


def finish_loop(x, rms_db, top_hz, peak=0.5):
    """Remate de un bucle: sin siseo ni graves inútiles, nivel eficaz fijo y pico acotado."""
    x = cyclic(x, lambda v: highpass(lowpass(lowpass(v, top_hz), top_hz), 45))
    x = to_rms(x, rms_db)
    top = max(abs(v) for v in x)
    return [v * peak / top for v in x] if top > peak else x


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


def ambient_day(rng):
    """Día: casi silencio. Brisa grave que va y viene, hojas en las ráfagas y pájaros lejanos."""
    dur = 12.0
    n = int(dur * SR)
    gust = [g * g for g in cyclic_curve(n, rng, 5, 0.05, 1.0)]
    out = to_rms([v * g for v, g in zip(loop_band(n, rng, 90, 380, 180), gust)], -45.0)
    # Hojas: roces sueltos (no un soplido) que solo aparecen con la ráfaga.
    leaves = [pulp(rng, rng.uniform(0.012, 0.035), rng.uniform(900.0, 1900.0)) for _ in range(20)]
    scatter_drops(out, rng, leaves, 26.0, 0.0022, gust)
    # Pájaros al otro lado de la ventana: pocos, espaciados y a distinta distancia.
    t = rng.uniform(0.4, 1.2)
    while t < dur - 0.6:
        place_loop(out, bird_call(rng, rng.uniform(1900, 3000)), t, 0.05 * rng.uniform(0.35, 1.0))
        t += rng.uniform(1.3, 3.2)
    return finish_loop(out, -37.0, 4200)


def ambient_night(rng):
    """Noche: aire apenas perceptible y dos grillos lejanos que callan a ratos."""
    dur = 10.0
    n = int(dur * SR)
    air = cyclic_curve(n, rng, 4, 0.3, 1.0)
    out = to_rms([v * g for v, g in zip(loop_band(n, rng, 80, 260, 140), air)], -49.0)
    m = int(0.024 * SR)
    for f, gain, period, start in ((3350.0, 0.030, 0.62, 0.3), (2980.0, 0.014, 0.81, 1.1)):
        t = start
        while t < dur - 0.3:
            for _ in range(rng.randint(3, 6)):
                level = gain * rng.uniform(0.75, 1.0)
                for k in range(3):
                    ff = f * (1.0 + 0.003 * rng.uniform(-1, 1))
                    pulse = [math.sin(TAU * ff * i / SR) * math.sin(math.pi * i / m) ** 2 for i in range(m)]
                    place_loop(out, pulse, t + k * 0.037, level * (0.7 + 0.15 * k))
                t += period * rng.uniform(0.95, 1.05)
                if t >= dur - 0.3:
                    break
            t += rng.uniform(0.9, 2.2)
    return finish_loop(out, -40.0, 4200)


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
    """Llovizna: gotitas sueltas en el cristal y goteo del alero, casi sin lecho."""
    n = int(9.0 * SR)
    density = cyclic_curve(n, rng, 5, 0.35, 1.0)
    out = to_rms([v * g for v, g in zip(loop_band(n, rng, 110, 700, 220), density)], -47.0)
    pane = [drop_hit(rng, 900, 2300, 0.0016, 0.0045) for _ in range(40)]
    scatter_drops(out, rng, pane, 34.0, 0.016, density)
    # Alero: una gota gorda cada segundo y pico, con el pulso irregular del goteo real.
    eave = [drop_hit(rng, 480, 860, 0.0060, 0.0110) for _ in range(5)]
    t = rng.uniform(0.3, 0.9)
    while t < 8.8:
        place_loop(out, eave[rng.randrange(len(eave))], t, rng.uniform(0.035, 0.065))
        t += rng.uniform(0.9, 1.7)
    return finish_loop(out, -33.0, 4600)


def ambient_rain(rng):
    """Lluvia en casa: repiqueteo sordo del techo y gotas nítidas contra la ventana."""
    n = int(10.5 * SR)
    density = cyclic_curve(n, rng, 7, 0.45, 1.0)
    out = to_rms([v * g for v, g in zip(loop_band(n, rng, 90, 800, 200), density)], -39.0)
    roof = [drop_hit(rng, 210, 560, 0.0050, 0.0110) for _ in range(40)]
    scatter_drops(out, rng, roof, 85.0, 0.020, density)
    pane = [drop_hit(rng, 700, 2100, 0.0018, 0.0055) for _ in range(56)]
    scatter_drops(out, rng, pane, 80.0, 0.030, density)
    # Chorrito del canalón: gotas gordas en racimos.
    sill = [drop_hit(rng, 430, 900, 0.0060, 0.0120) for _ in range(12)]
    t = rng.uniform(0.2, 0.8)
    while t < 10.2:
        for k in range(rng.randint(1, 3)):
            place_loop(out, sill[rng.randrange(len(sill))], t + k * rng.uniform(0.07, 0.13), rng.uniform(0.05, 0.10))
        t += rng.uniform(0.7, 1.6)
    return finish_loop(out, -27.0, 4600)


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
    """Tormenta: aguacero a rachas en techo y cristal, viento que gira y truenos lejanos."""
    n = int(12.0 * SR)
    density = cyclic_curve(n, rng, 9, 0.35, 1.0)
    out = to_rms([v * g for v, g in zip(loop_band(n, rng, 80, 900, 220), density)], -35.0)
    # Viento: resonancia grave que sube y baja con cada racha.
    pitch = cyclic_curve(n, rng, 7, 170.0, 420.0)
    push = cyclic_curve(n, rng, 6, 0.0, 1.0)
    res = Resonator(250, 90)
    src = noise(n, rng)
    wind = []
    for k in range(-4096, n):
        res.set(pitch[k], 90)
        v = res(src[k]) * push[k] * push[k]
        if k >= 0:
            wind.append(v)
    out = mix(out, to_rms(wind, -37.0))
    roof = [drop_hit(rng, 190, 520, 0.0050, 0.0120) for _ in range(40)]
    scatter_drops(out, rng, roof, 130.0, 0.026, density)
    pane = [drop_hit(rng, 650, 2300, 0.0018, 0.0055) for _ in range(64)]
    scatter_drops(out, rng, pane, 130.0, 0.036, density)
    # Dos truenos muy lejanos, distintos entre sí.
    place_loop(out, to_rms(_distant_rumble(rng, 3.8, low_cut=440.0), -33.0), rng.uniform(1.0, 2.2))
    place_loop(out, to_rms(_distant_rumble(rng, 3.2, low_cut=310.0), -36.0), rng.uniform(6.4, 7.6))
    return finish_loop(out, -24.5, 4600)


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
    """Repetición perfecta: discos que asientan (golpe y roce metálico) y campana de premio."""
    out = silence(0.75)
    place(out, ring(0.16, ((118, 1.0, 0.030), (236, 0.5, 0.018))), 0.0, 0.55)
    place(out, ring(0.12, ((1870, 0.5, 0.012), (2640, 0.35, 0.009), (3910, 0.15, 0.005))), 0.004, 0.40)
    place(out, ring(0.09, ((2010, 0.5, 0.009), (2890, 0.3, 0.006))), 0.052 + rng.uniform(0.0, 0.006), 0.16)
    # Sin parciales por encima de Nyquist: el de 11,8 kHz se plegaba y sonaba desafinado.
    bell = tone(1318.5, 0.72, 0.0015, 0.20, ((1.0, 1.0), (2.76, 0.30), (5.4, 0.08)))
    place(out, bell, 0.012, 0.55)
    return fade(normalize(out[: int(0.75 * SR)], 0.6), 0.0005, 0.12)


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
    # Semilla propia para cada uno: retocar un efecto no cambia los demás.
    sounds["door_open"] = door_open(random.Random(20270201))
    sounds["door_close"] = door_close(random.Random(20270202))
    sounds["shower"] = shower(random.Random(20270203))
    sounds["scrub"] = scrub(random.Random(20270204))
    sounds["dry"] = dry(random.Random(20270205))
    sounds["chew"] = chew(random.Random(20270206))
    sounds["ball"] = ball(random.Random(20270207))
    sounds["click"] = click(1250, 0.06)
    sounds["click_soft"] = click(820, 0.05)
    # Vocales "i", "e" (F1, F2, F3): voz aguda (Lía, Maya) y más grave (Nico).
    sounds["giggle_hi"] = giggle(random.Random(20270208), 330, [(330, 2500, 3200), (420, 2250, 3000)])
    sounds["giggle_lo"] = giggle(random.Random(20270209), 175, [(300, 2100, 2800), (400, 1900, 2600)])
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
