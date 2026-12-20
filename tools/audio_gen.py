"""Generates tofudrift's audio, all synthesized from scratch (no samples):
  assets/audio/engine_on.wav   4-cylinder on throttle, looped, recorded at 3000 rpm
  assets/audio/engine_off.wav  same engine off throttle (overrun burble), looped, 3000 rpm
Run: python3 tools/audio_gen.py   (needs numpy, scipy, ffmpeg)"""
import os, subprocess, wave
import numpy as np
from scipy import signal

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'audio')
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)


def write_wav(path, x):
    x = np.asarray(x)
    if x.ndim == 1:
        x = x[:, None]
    pcm = (np.clip(x, -1, 1) * 32767).astype('<i2')
    with wave.open(path, 'wb') as w:
        w.setnchannels(pcm.shape[1])
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def circ_filter(x, b, a):
    """Filter a loop so it stays seamless: run it over 3 copies, keep the middle."""
    y = signal.lfilter(b, a, np.concatenate([x, x, x]))
    return y[len(x):2 * len(x)]


# ============================================================== engine
def engine(on_throttle):
    rpm = 3000.0
    fire = rpm / 60.0 * 2.0                  # 4 cylinders: 2 firings per revolution = 100 Hz
    n_fire = 200                             # 2 s loop, an exact number of firings
    period = SR / fire
    L = int(round(n_fire * period))
    x = np.zeros(L)
    t = np.arange(int(period * 3)) / SR
    for i in range(n_fire):
        start = i * period + rng.normal(0, period * 0.015)      # slight timing wobble
        amp = 1.0 + rng.normal(0, 0.08) + (0.12 if i % 4 == 0 else 0.0)   # one cylinder a bit fatter
        # each firing: a thump (decaying low tone) plus a rasp of noise
        tone = np.sin(2 * np.pi * fire * 0.5 * t) * np.exp(-t * 90)
        rasp = rng.normal(0, 1, len(t)) * np.exp(-t * (260 if on_throttle else 420))
        p = amp * (tone * 0.8 + rasp * (0.3 if on_throttle else 0.18))
        idx = (int(start) + np.arange(len(p))) % L
        np.add.at(x, idx, p)
    # exhaust/intake resonances, then tame the top end
    y = np.zeros(L)
    for f0, q, g in ((fire, 3, 1.0), (fire * 2, 4, 0.7), (fire * 3, 5, 0.45 if on_throttle else 0.2), (520, 2, 0.2 if on_throttle else 0.08)):
        b, a = signal.iirpeak(f0, q, SR)
        y += g * circ_filter(x, b, a)
    y += 0.25 * x
    b, a = signal.butter(2, 1400 if on_throttle else 1000, fs=SR)   # warm, not buzzy
    y = circ_filter(y, b, a)
    if not on_throttle:
        # overrun: lumpy and burbly, the odd crackle
        crack = np.zeros(L)
        for _ in range(9):
            c = rng.integers(0, L)
            k = np.arange(400)
            np.add.at(crack, (c + k) % L, rng.normal(0, 1, 400) * np.exp(-k / 70) * 0.6)
        y = y * (0.75 + 0.25 * np.sin(2 * np.pi * np.arange(L) / L * 7)) + crack
    y = np.tanh(y / np.max(np.abs(y)) * 1.6)
    return y / np.max(np.abs(y)) * 0.9


write_wav(os.path.join(OUT, 'engine_on.wav'), engine(True))
write_wav(os.path.join(OUT, 'engine_off.wav'), engine(False))
print('engine loops done')

# the radio track lives in tools/jungle_gen.py
