"""Sword n Magic — процедурная генерация музыки и звуковых эффектов.

Запуск:  python tools/gen_audio.py
Результат: assets/audio/*.wav  (22050 Hz, 16-bit, mono)

Все треки синтезируются с нуля (осцилляторы + огибающие + простые фильтры).
"""
import math
import os
import random
import wave

import numpy as np

SR = 22050
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
OUT = os.path.join(ROOT, "assets", "audio")


def midi(m):
    return 440.0 * (2.0 ** ((m - 69) / 12.0))


def osc(kind, freq, dur, vibrato=0.0, vib_rate=5.5, phase=0.0):
    n = max(1, int(dur * SR))
    t = np.arange(n) / SR
    if vibrato > 0.0:
        f = freq * (1.0 + vibrato * np.sin(2 * np.pi * vib_rate * t))
        ph = 2 * np.pi * np.cumsum(f) / SR + phase
    else:
        ph = 2 * np.pi * freq * t + phase
    if kind == "sine":
        w = np.sin(ph)
    elif kind == "tri":
        w = (2 / np.pi) * np.arcsin(np.sin(ph))
    elif kind == "saw":
        fr = ph / (2 * np.pi)
        w = 2.0 * (fr - np.floor(0.5 + fr))
    elif kind == "square":
        w = np.sign(np.sin(ph))
    elif kind == "pulse":
        w = np.where(np.sin(ph) > 0.55, 1.0, -1.0)
    elif kind == "soft":
        w = np.sin(ph) * 0.7 + np.sin(2 * ph) * 0.2 + np.sin(3 * ph) * 0.1
    else:
        w = np.sin(ph)
    return w


def lowpass(w, cutoff_norm):
    """Дешёвый аналог ФНЧ: усреднение по окну."""
    a = max(0.001, min(0.999, cutoff_norm))
    k = max(1, int(1.0 / a))
    if k <= 1:
        return w
    ker = np.ones(k) / k
    return np.convolve(w, ker, mode="same")


def adsr(n, a=0.01, d=0.08, s=0.75, r=0.12):
    env = np.ones(n)
    na = min(int(a * SR), n)
    nd = min(int(d * SR), n)
    nr = min(int(r * SR), n)
    if na > 0:
        env[:na] = np.linspace(0, 1, na)
    if nd > 0 and na < n:
        nd2 = min(nd, n - na)
        env[na:na + nd2] = np.linspace(1, s, nd2)
    if na + nd < n:
        env[na + nd:] = s
    if nr > 1:
        env[n - nr:] *= np.linspace(1, 0, nr)
    return env


def pluck(freq, dur, kind="tri", gain=0.6, decay=6.0, cut=0.35):
    n = max(1, int(dur * SR))
    w = lowpass(osc(kind, freq, dur), cut)
    t = np.arange(n) / SR
    env = np.exp(-decay * t) * (1 - np.exp(-300 * t))
    return w * env * gain


def pad(freqs, dur, kind="soft", gain=0.22, att=0.35, rel=0.5, cut=0.12):
    n = max(1, int(dur * SR))
    w = np.zeros(n)
    for f in freqs:
        for det in (-0.004, 0.0, 0.005):
            w += osc(kind, f * (1 + det), dur, phase=random.random() * 6.28) / 3.0
    w /= max(1, len(freqs))
    return lowpass(w, cut) * adsr(n, att, 0.05, 0.85, rel) * gain


def bass_note(freq, dur, kind="square", gain=0.5):
    n = max(1, int(dur * SR))
    w = osc(kind, freq, dur) * 0.6 + osc("sine", freq * 0.5, dur) * 0.8
    w = lowpass(w, 0.06)
    return w * adsr(n, 0.006, 0.05, 0.8, min(0.08, dur * 0.4)) * gain


def lead(freq, dur, kind="saw", gain=0.3, vib=0.006, cut=0.3):
    n = max(1, int(dur * SR))
    w = lowpass(osc(kind, freq, dur, vibrato=vib, vib_rate=5.2), cut)
    return w * adsr(n, 0.02, 0.1, 0.7, min(0.2, dur * 0.5)) * gain


def noise(dur, gain=0.4, decay=30.0, cut=0.4):
    n = max(1, int(dur * SR))
    rnd = np.random.default_rng(random.randint(0, 10 ** 6))
    w = lowpass(rnd.uniform(-1, 1, n), cut)
    t = np.arange(n) / SR
    return w * np.exp(-decay * t) * gain


def kick(dur=0.28, gain=0.6, f0=120.0, f1=42.0):
    n = max(1, int(dur * SR))
    t = np.arange(n) / SR
    f = f1 + (f0 - f1) * np.exp(-28 * t)
    w = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-9 * t)
    return w * gain


def add(buf, w, start_sec, gain=1.0):
    s = int(start_sec * SR)
    if s >= len(buf):
        return
    e = min(len(buf), s + len(w))
    buf[s:e] += w[: e - s] * gain


def normalize(buf, peak=0.9):
    m = np.max(np.abs(buf))
    if m < 1e-9:
        return buf
    return buf * (peak / m)


def soft_clip(buf):
    return np.tanh(buf * 1.15) * 0.92


def fade_edges(buf, ms=8):
    n = int(SR * ms / 1000.0)
    if n > 0 and len(buf) > 2 * n:
        buf[:n] *= np.linspace(0, 1, n)
        buf[-n:] *= np.linspace(1, 0, n)
    return buf


def write_wav(name, buf, peak=0.9):
    os.makedirs(OUT, exist_ok=True)
    buf = normalize(np.asarray(buf, dtype=np.float64), peak)
    pcm = np.clip(buf * 32767.0, -32768, 32767).astype(np.int16)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(pcm.tobytes())
    return path


SCALES = {
    "minor": [0, 2, 3, 5, 7, 8, 10],
    "dorian": [0, 2, 3, 5, 7, 9, 10],
    "phrygian": [0, 1, 3, 5, 7, 8, 10],
    "major": [0, 2, 4, 5, 7, 9, 11],
    "harmonic": [0, 2, 3, 5, 7, 8, 11],
}

# ============================================================ PHONK (drift / DVRST-style)
# Треки в стиле drift-phonk: 808-бас с подкатами, «мемфисский» ковбелл-хук,
# тёмный пэд с сайдчейном, вокальные формантные чопы, быстрые хэты с дробями,
# клэпы и виниловый шум.

def bass808(freq, dur, gain=0.85, slide_from=None, drive=1.9, decay=2.4):
    n = max(1, int(dur * SR))
    t = np.arange(n) / SR
    if slide_from is None:
        f = np.full(n, freq)
    else:
        f = freq + (slide_from - freq) * np.exp(-t * 22.0)
    ph = 2 * np.pi * np.cumsum(f) / SR
    w = np.sin(ph)
    env = np.exp(-decay * t) * (1.0 - np.exp(-300.0 * t))
    return np.tanh(w * env * drive) * gain


def cowbell(freq=560.0, dur=0.17, gain=0.32, decay=20.0):
    n = max(1, int(dur * SR))
    t = np.arange(n) / SR
    w = np.sign(np.sin(2 * np.pi * freq * t)) * 0.6 + np.sign(np.sin(2 * np.pi * freq * 1.47 * t)) * 0.5
    w = w - lowpass(w, 0.30)
    env = np.exp(-decay * t) * (1.0 - np.exp(-1200.0 * t))
    return np.tanh(w * env * 1.6) * gain


def hat(dur=0.05, gain=0.15, decay=110.0, open_=False):
    d = 0.2 if open_ else dur
    w = noise(d, 1.0, 26.0 if open_ else decay, 0.92)
    w = w - lowpass(w, 0.55)
    return w * gain


def clap(gain=0.28):
    dur = 0.2
    n = max(1, int(dur * SR))
    w = noise(dur, 1.0, 24.0, 0.6)
    for off in (0.011, 0.023):
        k = int(off * SR)
        w[k:] += noise(dur, 0.8, 24.0, 0.6)[:n - k]
    t = np.arange(n) / SR
    tone = np.sin(2 * np.pi * 190.0 * t) * np.exp(-30.0 * t) * 0.5
    return (w * 0.55 + tone) * gain


def vowel(freq, dur, gain=0.26, formants=((700, 1.0, 110), (1220, 0.6, 140), (2600, 0.25, 220))):
    n = max(1, int(dur * SR))
    t = np.arange(n) / SR
    ph = 2 * np.pi * freq * t
    w = np.zeros(n)
    for k in range(1, 26):
        fk = freq * k
        if fk > 5800.0:
            break
        a = 0.0
        for (F, A, BW) in formants:
            a += A * math.exp(-0.5 * ((fk - F) / BW) ** 2)
        w += a * np.sin(k * ph + 0.37 * k)
    return w * adsr(n, 0.02, 0.05, 0.72, 0.09) * gain


def bell(freq, dur, gain=0.2):
    n = max(1, int(dur * SR))
    t = np.arange(n) / SR
    w = (np.sin(2 * np.pi * freq * t) + 0.45 * np.sin(2 * np.pi * freq * 2.76 * t)
         + 0.2 * np.sin(2 * np.pi * freq * 5.4 * t))
    env = np.exp(-5.5 * t) * (1.0 - np.exp(-600.0 * t))
    return w * env * gain


RIFFS = [
    [(0.0, 0), (0.5, 0), (1.0, 2), (1.5, 0), (2.0, 3), (2.5, 2), (3.0, 0), (3.5, 2)],
    [(0.0, 0), (0.75, 2), (1.5, 3), (2.0, 2), (2.5, 0), (3.25, 1), (3.5, 2)],
    [(0.0, 3), (0.5, 2), (1.0, 0), (1.5, 2), (2.0, 3), (2.5, 4), (3.0, 2), (3.5, 0)],
    [(0.0, 0), (1.0, 0), (1.5, 4), (2.0, 3), (3.0, 2), (3.5, 0)],
]

PHONK_TRACKS = {
    "phonk_menu": dict(bpm=116, bars=16, root=45, prog=[0, 5, 3, 4], bass=0.66, drive=1.35,
                       cow=0.82, riff=1, bell=0.2, choir=0.18, hatg=0.85, chop=0.0, lead=0.0),
    "phonk_forest": dict(bpm=130, bars=20, root=41, prog=[0, 0, 5, 3], bass=0.86, drive=1.9,
                         cow=0.95, riff=0, bell=0.16, choir=0.18, hatg=1.0, chop=0.2, lead=0.0),
    "phonk_elven": dict(bpm=124, bars=20, root=43, prog=[0, 5, 2, 5], bass=0.84, drive=1.8,
                        cow=0.88, riff=3, bell=0.22, choir=0.24, hatg=0.95, chop=0.26, lead=0.0),
    "phonk_mountain": dict(bpm=136, bars=20, root=38, prog=[0, 3, 5, 4], bass=0.9, drive=2.1,
                           cow=0.9, riff=2, bell=0.14, choir=0.22, hatg=1.0, chop=0.18, lead=0.16),
    "phonk_otaku": dict(bpm=142, bars=20, root=44, prog=[0, 5, 3, 4], bass=0.86, drive=1.85,
                        cow=1.0, riff=1, bell=0.24, choir=0.16, hatg=1.1, chop=0.22, lead=0.0),
    "phonk_boss_forest": dict(bpm=148, bars=20, root=39, prog=[0, 1, 0, 5], scale="phrygian",
                              bass=0.95, drive=2.4, cow=1.0, riff=0, bell=0.14, choir=0.24,
                              hatg=1.15, chop=0.3, lead=0.2),
    "phonk_boss_elven": dict(bpm=140, bars=20, root=41, prog=[0, 4, 1, 5], scale="harmonic",
                             bass=0.95, drive=2.3, cow=0.96, riff=3, bell=0.18, choir=0.26,
                             hatg=1.1, chop=0.3, lead=0.2),
    "phonk_boss_mountain": dict(bpm=152, bars=20, root=37, prog=[0, 5, 3, 4], bass=1.0, drive=2.6,
                                cow=0.94, riff=2, bell=0.14, choir=0.24, hatg=1.2, chop=0.26, lead=0.22),
    "phonk_boss_otaku": dict(bpm=158, bars=20, root=42, prog=[0, 5, 3, 4], bass=0.98, drive=2.5,
                             cow=1.0, riff=1, bell=0.22, choir=0.2, hatg=1.25, chop=0.3, lead=0.2),
}


def render_phonk(name, cfg):
    random.seed(abs(hash(name)) % 99991)
    bpm = float(cfg["bpm"])
    beat = 60.0 / bpm
    bars = int(cfg["bars"])
    total = bars * 4 * beat
    n = int(total * SR) + SR
    buf = np.zeros(n)
    pad_buf = np.zeros(n)
    scale = SCALES[cfg.get("scale", "minor")]
    root = int(cfg["root"])
    prog = cfg["prog"]
    drive = float(cfg.get("drive", 1.9))
    bass_g = float(cfg.get("bass", 0.85))
    hatg = float(cfg.get("hatg", 1.0))

    def deg(d, octv=0):
        return root + scale[d % len(scale)] + 12 * (d // len(scale)) + 12 * octv

    # --- 808-бас (он же кик)
    kicks = []
    for bar in range(bars):
        t0 = bar * 4 * beat
        ch = prog[bar % len(prog)]
        b = deg(ch - 2, -1)
        if bar % 4 == 3:
            pat = [(0.0, 1.2), (1.5, 0.45), (2.0, 0.9), (3.0, 0.35), (3.5, 0.4)]
        else:
            pat = [(0.0, 1.35), (1.5, 0.45), (2.0, 1.25), (3.25, 0.4)]
        for (pos, dur) in pat:
            f = midi(b)
            slide = f * 1.5 if pos in (1.5, 3.25, 3.5) else None
            g = bass_g * (0.32 if pos > 0 else 0.43)
            add(buf, bass808(f, dur * beat * 1.7, g, slide, 1.0 + (drive - 1.0) * 0.7), t0 + pos * beat)
            kicks.append(t0 + pos * beat)

    # --- пэд/хор с сайдчейном
    for bar in range(0, bars, 2):
        ch = prog[bar % len(prog)]
        freqs = [midi(deg(ch + o, 0)) for o in (0, 2, 4)]
        w = pad(freqs, beat * 8.1, "soft", float(cfg.get("choir", 0.2)) * 1.6, 0.6, 0.9, 0.16)
        add(pad_buf, w, bar * 4 * beat, 1.0)
    for tk in kicks:
        s = int(tk * SR)
        if s >= len(pad_buf):
            continue
        e = min(len(pad_buf), s + int(0.32 * SR))
        k = np.exp(-np.arange(e - s) / SR * 16.0)
        pad_buf[s:e] *= (1.0 - 0.72 * k)
    buf += pad_buf

    # --- ковбелл-хук
    cowg = float(cfg.get("cow", 1.0))
    riff = RIFFS[int(cfg.get("riff", 0)) % len(RIFFS)]
    if cowg > 0.0:
        for bar in range(bars):
            t0 = bar * 4 * beat
            ch = prog[bar % len(prog)]
            for (pos, d) in riff:
                if bar % 8 == 7 and pos >= 3.0:
                    continue
                add(buf, cowbell(midi(deg(ch + d, 1)), 0.17, 0.62 * cowg), t0 + pos * beat)

    # --- колокольчик-мелодия (раз в 2 такта)
    bellg = float(cfg.get("bell", 0.0))
    if bellg > 0.0:
        for bar in range(0, bars, 2):
            t0 = bar * 4 * beat
            ch = prog[bar % len(prog)]
            for (pos, d) in [(0.0, 4), (1.0, 2), (2.0, 4), (3.0, 5)]:
                add(buf, bell(midi(deg(ch + d, 1)), beat * 1.5, bellg * 1.7), t0 + pos * beat)

    # --- вокальные чопы
    chopg = float(cfg.get("chop", 0.0))
    if chopg > 0.0:
        for bar in range(bars):
            if bar % 4 not in (1, 3):
                continue
            ch = prog[bar % len(prog)]
            for (pos, d, dur) in [(0.0, 0, 0.4), (0.5, 0, 0.3), (1.0, 2, 0.5), (2.5, 0, 0.35),
                                  (3.0, 1, 0.45)]:
                add(buf, vowel(midi(deg(ch + d, 0)), dur * beat, chopg * 1.5),
                    bar * 4 * beat + pos * beat)

    # --- лид (у боссов)
    leadg = float(cfg.get("lead", 0.0))
    if leadg > 0.0:
        for bar in range(0, bars, 4):
            ch = prog[bar % len(prog)]
            for (pos, d, dur) in [(0.0, 0, 1.0), (1.0, 2, 1.0), (2.0, 4, 0.5), (2.5, 3, 0.5),
                                  (3.0, 2, 1.0)]:
                add(buf, lead(midi(deg(ch + d, 1)), dur * beat * 0.95, "saw", leadg * 1.7, 0.004, 0.32),
                    bar * 4 * beat + pos * beat)

    # --- хэты, клэпы, дроби
    for bar in range(bars):
        t0 = bar * 4 * beat
        for s in range(16):
            g = 0.27 if s % 4 == 2 else 0.15
            add(buf, hat(gain=g * hatg), t0 + s * beat * 0.25)
        if bar % 2 == 1:
            for r in range(4):
                add(buf, hat(dur=0.03, gain=0.16 * hatg, decay=150.0), t0 + (3.0 + r * 0.125) * beat)
        add(buf, hat(gain=0.24 * hatg, open_=True), t0 + 1.5 * beat)
        add(buf, clap(0.55), t0 + 1.0 * beat)
        add(buf, clap(0.55), t0 + 3.0 * beat)

    # --- виниловый шум
    rnd = np.random.default_rng(abs(hash(name)) % 9999)
    buf += lowpass(rnd.uniform(-1, 1, n), 0.35) * 0.03

    buf = buf[: int(total * SR)]
    return fade_edges(soft_clip(buf), 6)


# ----------------------------------------------------------------- SFX

def sfx_slash():
    buf = np.zeros(int(0.30 * SR))
    add(buf, noise(0.26, 0.9, 16, 0.8), 0.0)
    add(buf, noise(0.10, 0.55, 55, 0.9), 0.01)
    add(buf, pluck(1400, 0.20, "saw", 0.28, 14, 0.5), 0.0)
    add(buf, bell(2600, 0.22, 0.10), 0.0)
    return buf


def sfx_hit():
    buf = np.zeros(int(0.20 * SR))
    add(buf, kick(0.18, 0.9, 220, 60), 0.0)
    add(buf, noise(0.12, 0.5, 45, 0.35), 0.0)
    add(buf, noise(0.05, 0.4, 80, 0.85), 0.0)
    return buf


def sfx_shoot():
    buf = np.zeros(int(0.25 * SR))
    add(buf, pluck(900, 0.22, "tri", 0.5, 12, 0.5), 0.0)
    add(buf, noise(0.2, 0.35, 20, 0.7), 0.0)
    return buf


def sfx_magic():
    buf = np.zeros(int(0.5 * SR))
    for i, f in enumerate([880, 1320, 1760, 1180]):
        add(buf, pluck(f, 0.4, "sine", 0.35, 6, 0.4), i * 0.045)
    return buf


def sfx_fireball():
    buf = np.zeros(int(0.6 * SR))
    add(buf, noise(0.55, 0.8, 8, 0.28), 0.0)
    add(buf, kick(0.4, 0.5, 180, 50), 0.0)
    return buf


def sfx_explosion():
    buf = np.zeros(int(1.0 * SR))
    add(buf, noise(1.0, 1.0, 5, 0.16), 0.0)
    add(buf, noise(0.5, 0.6, 10, 0.5), 0.0)
    add(buf, kick(0.5, 0.8, 140, 32), 0.0)
    return buf


def sfx_dash():
    buf = np.zeros(int(0.3 * SR))
    for i in range(3):
        add(buf, noise(0.14, 0.5 - i * 0.12, 12, 0.5 + i * 0.12), i * 0.06)
    return buf


def sfx_teleport():
    buf = np.zeros(int(0.35 * SR))
    add(buf, pluck(400, 0.3, "sine", 0.5, 4, 0.5), 0.0)
    add(buf, pluck(1600, 0.25, "sine", 0.3, 8, 0.5), 0.1)
    add(buf, noise(0.2, 0.2, 25, 0.8), 0.0)
    return buf


def sfx_levelup():
    buf = np.zeros(int(0.9 * SR))
    for i, f in enumerate([523, 659, 784, 1047, 1319]):
        add(buf, pluck(f, 0.5, "pulse", 0.4, 4, 0.6), i * 0.08)
    return buf


def sfx_hurt():
    buf = np.zeros(int(0.3 * SR))
    add(buf, lead(160, 0.28, "square", 0.6, 0.02, 0.3), 0.0)
    add(buf, noise(0.2, 0.4, 20, 0.3), 0.0)
    return buf


def sfx_death():
    buf = np.zeros(int(0.9 * SR))
    for i in range(6):
        add(buf, lead(440 - i * 55, 0.25, "square", 0.4, 0.01, 0.3), i * 0.1)
    return buf


def sfx_pickup():
    buf = np.zeros(int(0.16 * SR))
    add(buf, pluck(1200, 0.14, "sine", 0.5, 12, 0.6), 0.0)
    add(buf, pluck(1800, 0.12, "sine", 0.3, 16, 0.6), 0.04)
    return buf


def sfx_cast():
    buf = np.zeros(int(0.45 * SR))
    for i in range(8):
        add(buf, pluck(300 + i * 90, 0.2, "saw", 0.3, 10, 0.4), i * 0.035)
    return buf


def sfx_beam():
    buf = np.zeros(int(0.7 * SR))
    add(buf, lead(220, 0.6, "saw", 0.35, 0.03, 0.4), 0.0)
    add(buf, lead(330, 0.6, "saw", 0.25, 0.03, 0.4), 0.02)
    add(buf, noise(0.6, 0.3, 6, 0.6), 0.0)
    return buf


def sfx_summon():
    buf = np.zeros(int(0.9 * SR))
    for f in (110, 165, 220, 277):
        add(buf, lead(f, 0.8, "soft", 0.3, 0.01, 0.25), 0.0)
    add(buf, noise(0.5, 0.2, 10, 0.2), 0.0)
    return buf


def sfx_roar():
    buf = np.zeros(int(1.4 * SR))
    for f in (58, 72, 86, 43):
        add(buf, lead(f, 1.3, "saw", 0.30, 0.05, 0.14), 0.0)
    add(buf, noise(1.2, 0.6, 3, 0.12), 0.0)
    return buf


def sfx_ui():
    buf = np.zeros(int(0.09 * SR))
    add(buf, pluck(900, 0.08, "sine", 0.5, 22, 0.7), 0.0)
    return buf


def sfx_silence():
    buf = np.zeros(int(0.6 * SR))
    for i in range(5):
        add(buf, pluck(700 - i * 110, 0.3, "sine", 0.35, 8, 0.5), i * 0.08)
    return buf



def sfx_charge():
    """Нарастающий звук подготовки способности."""
    dur = 0.5
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = 180.0 * (3.2 ** (t / dur))
    ph = 2 * np.pi * np.cumsum(f) / SR
    w = np.sin(ph) * 0.5 + np.sign(np.sin(ph * 0.5)) * 0.12
    env = np.linspace(0.15, 1.0, n) ** 1.5
    shimmer = noise(dur, 0.12, 3.0, 0.8) * np.linspace(0.2, 1.0, n)
    out = np.zeros(n + int(0.04 * SR))
    out[:n] += (w * env + shimmer) * 0.5
    return fade_edges(out, 6)


def sfx_warn():
    """Короткий тревожный сигнал телеграфа атаки босса."""
    out = np.zeros(int(0.34 * SR))
    for i, tt in enumerate((0.0, 0.15)):
        f = 880.0 if i == 0 else 660.0
        w = np.sign(np.sin(2 * np.pi * f * np.arange(int(0.13 * SR)) / SR)) * 0.35
        w *= adsr(len(w), 0.004, 0.02, 0.8, 0.03)
        add(out, w, tt)
    return out


def sfx_punch():
    """Тяжёлый удар кулаком (обычная атака Дио/Диаволо)."""
    buf = np.zeros(int(0.30 * SR))
    add(buf, kick(0.22, 1.0, 170, 48), 0.0)
    add(buf, noise(0.10, 0.6, 46, 0.35), 0.0)
    add(buf, pluck(220, 0.15, "saw", 0.3, 22, 0.5), 0.0)
    return buf


def sfx_cleave():
    """Тонкий разрез-линия (Сукуна): резкий свист и стальной звон."""
    dur = 0.42
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = 2600.0 * np.exp(-t * 5.5) + 700.0
    ph = 2 * np.pi * np.cumsum(f) / SR
    w = np.sign(np.sin(ph)) * np.exp(-t * 12.0) * 0.22 + np.sin(ph * 0.5) * np.exp(-t * 9.0) * 0.3
    buf = np.zeros(n + int(0.05 * SR))
    buf[:n] += w
    add(buf, noise(0.30, 0.7, 16, 0.85), 0.0)
    add(buf, noise(0.10, 0.5, 60, 0.9), 0.02)
    add(buf, bell(2400, 0.35, 0.10), 0.02)
    return fade_edges(buf, 4)


def sfx_holy():
    """Солнечная линия Эсканора: светлый аккорд и свист рассечения."""
    buf = np.zeros(int(0.95 * SR))
    add(buf, noise(0.55, 0.85, 7, 0.7), 0.0)
    for f in (523.25, 784.0, 1046.5, 1568.0):
        add(buf, lead(f, 0.85, "soft", 0.22, 0.01, 0.5), 0.0)
    add(buf, bell(1318.5, 0.8, 0.22), 0.02)
    add(buf, kick(0.3, 0.5, 140, 46), 0.0)
    return buf


def sfx_timestop():
    """Остановка времени Дио: под-удар, обратный свист и тиканье часов."""
    dur = 1.8
    n = int(dur * SR)
    t = np.arange(n) / SR
    buf = np.zeros(n)
    f = 320.0 * np.exp(-t * 1.4) + 34.0
    ph = 2 * np.pi * np.cumsum(f) / SR
    buf += np.sin(ph) * np.exp(-t * 1.1) * 0.75
    sw = noise(dur, 0.5, 1.2, 0.2) * (np.linspace(0.0, 1.0, n) ** 2.2)
    buf += sw * 0.8
    for i in range(2):
        add(buf, pluck(1800 - i * 200, 0.06, "pulse", 0.4, 40, 0.8), 0.35 + i * 0.16)
    add(buf, kick(0.5, 0.9, 150, 30), 0.0)
    return fade_edges(buf, 8)


def sfx_knife():
    """Свист и стальной блеск метательного ножа."""
    buf = np.zeros(int(0.3 * SR))
    add(buf, noise(0.26, 0.55, 24, 0.85), 0.0)
    add(buf, bell(3200, 0.22, 0.16), 0.0)
    add(buf, pluck(1900, 0.2, "sine", 0.25, 20, 0.7), 0.0)
    return buf


def sfx_roadroller():
    """РОАД РОЛЛЕРО ДА: рёв двигателя и тяжёлый удар катка."""
    dur = 2.1
    n = int(dur * SR)
    t = np.arange(n) / SR
    buf = np.zeros(n)
    rev = 44.0 + 30.0 * np.clip(t / 1.1, 0.0, 1.0)
    ph = 2 * np.pi * np.cumsum(rev) / SR
    eng = 2.0 * ((ph / (2 * np.pi)) % 1.0 - 0.5)
    buf += lowpass(eng, 0.08) * 0.9 * np.clip(t / 0.5, 0.0, 1.0)
    buf += lowpass(noise(dur, 0.5, 0.4, 0.1), 0.2) * 0.6
    add(buf, kick(0.6, 1.0, 130, 26), 1.05)
    add(buf, noise(0.9, 1.0, 5, 0.12), 1.05)
    add(buf, noise(0.25, 0.7, 30, 0.6), 1.05)
    return fade_edges(soft_clip(buf), 8)


def sfx_muda():
    """МУДА МУДА МУДА!: очередь быстрых ударов стенда."""
    buf = np.zeros(int(1.5 * SR))
    for i in range(11):
        tt = i * 0.105
        g = 0.55 + 0.45 * (i / 10.0)
        add(buf, kick(0.11, 0.9 * g, 210 + (i % 2) * 30, 70), tt)
        add(buf, noise(0.06, 0.5 * g, 60, 0.5), tt)
        add(buf, pluck(300 + (i % 3) * 60, 0.09, "saw", 0.22 * g, 26, 0.6), tt)
    return fade_edges(buf, 5)


def sfx_stand():
    """Призыв стенда: мощный «ДУН» и струящийся гул."""
    buf = np.zeros(int(1.3 * SR))
    add(buf, kick(0.6, 0.9, 110, 32), 0.0)
    for f in (55.0, 82.5, 110.0, 165.0):
        add(buf, lead(f, 0.9, "soft", 0.3, 0.02, 0.2), 0.0)
    add(buf, noise(0.8, 0.3, 3.0, 0.25), 0.0)
    add(buf, bell(880, 0.7, 0.12), 0.1)
    return fade_edges(buf, 6)


def sfx_timeskip():
    """Стирание времени (Кинг Кримсон): обратная перемотка и глитч."""
    dur = 0.9
    n = int(dur * SR)
    t = np.arange(n) / SR
    buf = np.zeros(n)
    f = 1500.0 * np.exp(-((t - 0.30) ** 2) * 22.0) + 90.0
    ph = 2 * np.pi * np.cumsum(f) / SR
    saw = 2.0 * ((ph / (2 * np.pi)) % 1.0 - 0.5)
    buf += lowpass(saw, 0.35) * 0.55
    gate = (np.sin(2 * np.pi * 26.0 * t) > 0.0).astype(float)
    buf += noise(dur, 0.4, 3.0, 0.5) * gate * 0.45
    add(buf, kick(0.4, 0.8, 160, 34), 0.55)
    add(buf, bell(1320, 0.3, 0.12), 0.56)
    return fade_edges(buf, 6)


def sfx_infinity():
    """Бесконечность Годжо: мягкий гул и мерцание."""
    dur = 1.6
    n = int(dur * SR)
    t = np.arange(n) / SR
    env = np.clip(t / 0.35, 0.0, 1.0) * np.clip((dur - t) / 0.6, 0.0, 1.0)
    buf = np.zeros(n)
    for f, g in ((110.0, 0.4), (165.0, 0.25), (220.0, 0.2), (330.0, 0.12)):
        buf += np.sin(2 * np.pi * f * t + 0.4 * np.sin(2 * np.pi * 3.0 * t)) * g * env
    buf += noise(dur, 0.25, 1.0, 0.1) * env * 0.5
    return fade_edges(buf, 8)


def sfx_shrine():
    """Храм/домен Сукуны: тёмный гонг с низким гулом."""
    dur = 2.2
    n = int(dur * SR)
    t = np.arange(n) / SR
    buf = np.zeros(n)
    for f, g in ((73.4, 0.55), (110.0, 0.35), (146.8, 0.22), (220.0, 0.14), (293.7, 0.08)):
        buf += np.sin(2 * np.pi * f * t) * g * np.exp(-t * 1.1)
    buf += np.sin(2 * np.pi * 146.8 * t * 1.5) * 0.12 * np.exp(-t * 3.0)
    add(buf, noise(0.6, 0.7, 8, 0.2), 0.0)
    add(buf, kick(0.7, 0.9, 90, 26), 0.0)
    return fade_edges(soft_clip(buf), 10)


def sfx_wryyy():
    """Крик Дио «WRYYYY»: искажённый рёв с тремоло."""
    dur = 1.2
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = 190.0 + 140.0 * np.exp(-((t - 0.25) ** 2) * 6.0) + 20.0 * np.sin(2 * np.pi * 9.0 * t)
    ph = 2 * np.pi * np.cumsum(f) / SR
    w = np.sign(np.sin(ph)) * 0.4 + np.sin(ph * 2.0) * 0.25 + np.sin(ph * 3.0) * 0.18
    env = np.clip(t / 0.08, 0.0, 1.0) * np.clip((dur - t) / 0.35, 0.0, 1.0)
    buf = lowpass(w, 0.3) * env * 0.9
    add(buf, noise(dur, 0.35, 1.5, 0.2) * env, 0.0)
    return fade_edges(soft_clip(buf), 6)


SFX = {
    "sfx_slash": sfx_slash, "sfx_hit": sfx_hit, "sfx_shoot": sfx_shoot, "sfx_magic": sfx_magic,
    "sfx_fireball": sfx_fireball, "sfx_explosion": sfx_explosion, "sfx_dash": sfx_dash,
    "sfx_teleport": sfx_teleport, "sfx_levelup": sfx_levelup, "sfx_hurt": sfx_hurt,
    "sfx_death": sfx_death, "sfx_pickup": sfx_pickup, "sfx_cast": sfx_cast, "sfx_beam": sfx_beam,
    "sfx_summon": sfx_summon, "sfx_boss_roar": sfx_roar, "sfx_ui": sfx_ui,
    "sfx_silence": sfx_silence, "sfx_charge": sfx_charge, "sfx_warn": sfx_warn,
    # --- новые звуки: Дио, Диаволо, Сукуна, Эсканор, Годжо
    "sfx_punch": sfx_punch, "sfx_cleave": sfx_cleave, "sfx_holy": sfx_holy,
    "sfx_timestop": sfx_timestop, "sfx_knife": sfx_knife, "sfx_roadroller": sfx_roadroller,
    "sfx_muda": sfx_muda, "sfx_stand": sfx_stand, "sfx_timeskip": sfx_timeskip,
    "sfx_infinity": sfx_infinity, "sfx_shrine": sfx_shrine, "sfx_wryyy": sfx_wryyy,
}


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, cfg in PHONK_TRACKS.items():
        buf = render_phonk(name, cfg)
        p = write_wav(name, buf, 0.72)
        print("music %-20s %5.1fs %6.0f KB" % (name, len(buf) / SR, os.path.getsize(p) / 1024))
    for name, fn in SFX.items():
        buf = fn()
        p = write_wav(name, buf, 0.85)
        print("sfx   %-20s %5.2fs %6.0f KB" % (name, len(buf) / SR, os.path.getsize(p) / 1024))


if __name__ == "__main__":
    main()


