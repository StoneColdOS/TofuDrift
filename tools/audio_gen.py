"""Generates tofudrift's audio, all synthesized from scratch (no samples):
  assets/audio/engine_on.wav   4-cylinder on throttle, looped, recorded at 3000 rpm
  assets/audio/engine_off.wav  same engine off throttle (overrun burble), looped, 3000 rpm
  assets/audio/jungle.ogg      a ~2.5 min looping 170 bpm jungle track for the car radio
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
        p = amp * (tone * 0.8 + rasp * (0.55 if on_throttle else 0.25))
        idx = (int(start) + np.arange(len(p))) % L
        np.add.at(x, idx, p)
    # exhaust/intake resonances, then tame the top end
    y = np.zeros(L)
    for f0, q, g in ((fire, 3, 1.0), (fire * 2, 4, 0.7), (fire * 3, 5, 0.45 if on_throttle else 0.2), (620, 2, 0.5 if on_throttle else 0.15)):
        b, a = signal.iirpeak(f0, q, SR)
        y += g * circ_filter(x, b, a)
    y += 0.25 * x
    b, a = signal.butter(2, 2600 if on_throttle else 1500, fs=SR)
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

# ============================================================== jungle track
BPM = 170.0
BEAT = 60.0 / BPM
STEP = BEAT / 4                       # 16th notes
BAR = BEAT * 4
BARS = 104                            # ~2:27, loops back to the intro
L = int(round(BARS * BAR * SR))
mixL = np.zeros(L)
mixR = np.zeros(L)


def place(sig, t, gain=1.0, pan=0.0):
    i = int(round(t * SR)) % L
    n = len(sig)
    idx = (i + np.arange(n)) % L       # wraps round the loop point
    np.add.at(mixL, idx, sig * gain * min(1.0, 1.0 - pan))
    np.add.at(mixR, idx, sig * gain * min(1.0, 1.0 + pan))


def env_t(dur):
    return np.arange(int(dur * SR)) / SR


# ---- drum voices (all synthesized)
def kick():
    t = env_t(0.32)
    f = 48 + 110 * np.exp(-t * 32)
    ph = 2 * np.pi * np.cumsum(f) / SR
    k = np.sin(ph) * np.exp(-t * 9) + 0.3 * rng.normal(0, 1, len(t)) * np.exp(-t * 400)
    return np.tanh(k * 1.8) * 0.9


def snare(bright=1.0):
    t = env_t(0.22)
    n = rng.normal(0, 1, len(t))
    b, a = signal.butter(2, [1500, 7500], btype='band', fs=SR)
    n = signal.lfilter(b, a, n) * np.exp(-t * (19 / bright))
    body = np.sin(2 * np.pi * 185 * t) * np.exp(-t * 30) + 0.5 * np.sin(2 * np.pi * 330 * t) * np.exp(-t * 40)
    return np.tanh((n * 1.3 + body * 0.8) * 1.4) * 0.8


def hat(open_=False):
    t = env_t(0.25 if open_ else 0.05)
    n = rng.normal(0, 1, len(t))
    b, a = signal.butter(2, 8000, btype='high', fs=SR)
    return signal.lfilter(b, a, n) * np.exp(-t * (14 if open_ else 90)) * 0.35


def ride():
    t = env_t(0.6)
    m = sum(np.sin(2 * np.pi * f * t) for f in (3135, 4410, 5217, 6400))
    n = signal.lfilter(*signal.butter(2, 6000, btype='high', fs=SR), rng.normal(0, 1, len(t)))
    return (m * 0.08 + n * 0.2) * np.exp(-t * 6) * 0.5


KICKS = [kick() for _ in range(3)]
SNARES = [snare(1.0 + 0.15 * i) for i in range(4)]
GHOST = [snare(0.6) * 0.3 for _ in range(3)]
HATS = [hat() for _ in range(6)]
OHAT = hat(True)
RIDE = ride()

# jungle break patterns, 16 steps per bar: K kick, S snare, g ghost snare, . rest
BREAKS = [
    "K.K...S..gK.S..g",
    "K.K...S.g.K.S.g.",
    "K...g.S..KK.S..g",
    "K.K...S..g.KS.gS",      # busier: used at the end of phrases
]
FILL = "S.SgS.SgSSgSSSSS"

# ---- song layout per bar: what plays
def section(bar):
    if bar < 8:
        return 'intro'          # pad + ride, filtered
    if bar < 16:
        return 'build'          # drums come in, no bass
    if bar < 48:
        return 'drop'
    if bar < 64:
        return 'break'          # bass + pad, sparse drums
    if bar < 96:
        return 'drop2'
    return 'outro'


drum_bus_L = np.zeros(L)


def drums():
    for bar in range(BARS):
        s = section(bar)
        if s == 'intro':
            for b in range(4):
                place(RIDE, bar * BAR + b * BEAT, 0.5, 0.25)
            continue
        if s == 'break' and bar % 4 != 3:
            for b in range(4):
                place(RIDE, bar * BAR + b * BEAT, 0.45, 0.25)
            if bar % 2 == 0:
                place(KICKS[0], bar * BAR, 0.8)
            continue
        pat = BREAKS[3] if bar % 4 == 3 else BREAKS[(bar // 2) % 3]
        if bar % 8 == 7 or (s == 'build' and bar == 15):
            pat = pat[:8] + FILL[8:]
        for i, ch in enumerate(pat):
            t = bar * BAR + i * STEP + (0.012 if i % 2 else 0.0)   # a touch of swing
            if ch == 'K':
                place(KICKS[rng.integers(3)], t, 0.95)
            elif ch == 'S':
                place(SNARES[rng.integers(4)], t, 0.75 * rng.uniform(0.85, 1.0), rng.uniform(-0.1, 0.1))
            elif ch == 'g':
                place(GHOST[rng.integers(3)], t, 1.0, rng.uniform(-0.2, 0.2))
            if i % 2 == 0 and s != 'build':
                place(HATS[rng.integers(6)], t, rng.uniform(0.5, 0.85), 0.3)
            elif s != 'build' and rng.random() < 0.35:
                place(HATS[rng.integers(6)], t, 0.35, 0.35)
        if bar % 4 == 3:
            place(OHAT, bar * BAR + 14 * STEP, 0.6, -0.3)


# ---- bass: reese (detuned saws, lowpassed) over a clean sub, in D minor
NOTE = {'D1': 36.71, 'F1': 43.65, 'A#0': 29.14, 'C1': 32.70, 'A0': 27.50, 'G0': 24.50, 'E1': 41.20}
BASSLINE = [  # (note, bars) – an 8 bar phrase
    ('D1', 2), ('F1', 1), ('C1', 1), ('D1', 2), ('A#0', 1), ('A0', 1),
]


def saw(f, t):
    return 2 * ((f * t) % 1.0) - 1


def bass():
    sub = np.zeros(L)
    reese = np.zeros(L)
    t0 = 0.0
    bar = 0
    while bar < BARS:
        for note, n_b in BASSLINE:
            if bar >= BARS:
                break
            s = section(bar)
            dur = n_b * BAR
            if s in ('drop', 'drop2', 'break'):
                t = env_t(dur)
                f = NOTE[note] * 2
                env = np.minimum(1, t / 0.02) * np.minimum(1, (dur - t) / 0.05)
                # half-time wobble on the reese, the sub stays solid
                wob = 0.5 + 0.5 * np.sin(2 * np.pi * (BPM / 60 / 2) * t - np.pi / 2)
                i0 = int(bar * BAR * SR)
                n = min(len(t), L - i0)
                sub[i0:i0 + n] += (np.sin(2 * np.pi * f * 0.5 * t) * env)[:n] * 0.38
                r = (saw(f * 1.004, t) + saw(f * 0.996, t) + 0.5 * saw(f * 2.01, t)) * env
                reese[i0:i0 + n] += r[:n] * (0.25 + 0.2 * wob[:n]) * (0.6 if s == 'break' else 1.0)
            bar += n_b
    b, a = signal.butter(2, 950, fs=SR)      # keep its growl up where phone/handheld speakers can play it
    reese = signal.lfilter(b, a, reese)
    reese = np.tanh(reese * 2.6) * 0.42
    return sub, reese


# ---- pad: dark detuned chords with a slow swell, and sparse bells
CHORDS = [  # Hz, one per 2 bars
    (146.8, 174.6, 220.0, 261.6),   # Dm7
    (174.6, 220.0, 261.6, 329.6),   # F maj7
    (116.5, 146.8, 174.6, 220.0),   # Bb maj7
    (110.0, 130.8, 164.8, 196.0),   # Am7
]


def pad():
    p = np.zeros(L)
    for k in range(BARS // 2):
        ch = CHORDS[k % 4]
        dur = 2 * BAR + 0.6
        t = env_t(dur)
        env = np.minimum(1, t / 0.9) * np.minimum(1, (dur - t) / 0.6)
        tone = sum(np.sin(2 * np.pi * f * d * t + rng.uniform(0, 6)) for f in ch for d in (0.997, 1.0, 1.004))
        i0 = int(k * 2 * BAR * SR)
        idx = (i0 + np.arange(len(t))) % L
        np.add.at(p, idx, tone * env * 0.05)
    return p


def bells():
    out = np.zeros(L)
    scale = [293.7, 349.2, 440.0, 523.3, 587.3, 698.5]
    for bar in range(0, BARS, 2):
        if section(bar) in ('break', 'intro', 'outro') or rng.random() < 0.3:
            for _ in range(rng.integers(1, 3)):
                f = scale[rng.integers(len(scale))]
                t = env_t(1.6)
                b = (np.sin(2 * np.pi * f * t) + 0.3 * np.sin(2 * np.pi * f * 2.76 * t)) * np.exp(-t * 3.0)
                st = int((bar * BAR + rng.integers(0, 8) * BEAT / 2) * SR)
                idx = (st + np.arange(len(t))) % L
                np.add.at(out, idx, b * 0.06)
    return out


def reverb(x, secs=2.6, mix=0.35):
    t = env_t(secs)
    ir = rng.normal(0, 1, len(t)) * np.exp(-t * 3.0)
    ir = signal.lfilter(*signal.butter(1, 3500, fs=SR), ir)
    ir /= np.sqrt(np.sum(ir ** 2))
    wet = signal.fftconvolve(np.concatenate([x, x[:len(ir)]]), ir)[:len(x) + len(ir)]
    w = wet[:len(x)].copy()
    w[:len(ir)] += wet[len(x):len(x) + len(ir)]          # fold the tail back over the loop
    return x * (1 - mix) + w * mix * 1.6


drums()
dL, dR = mixL.copy(), mixR.copy()
mixL[:] = 0
mixR[:] = 0
sub, reese = bass()
pd = reverb(pad(), 3.2, 0.6)
bl = reverb(bells(), 3.0, 0.7)

# intro: drums filtered, sections faded with per-bar gains
bar_idx = (np.arange(L) / SR / BAR).astype(int)
sec = np.array([section(b) for b in range(BARS)])[np.minimum(bar_idx, BARS - 1)]
drum_g = np.where(sec == 'intro', 0.6, np.where(sec == 'outro', 0.8, 1.0))
pad_g = np.where(np.isin(sec, ['intro', 'break', 'outro']), 1.0, 0.6)
dL = reverb(dL, 0.8, 0.12) * drum_g
dR = reverb(dR, 0.8, 0.12) * drum_g
# sidechain: the pad and reese duck under each kick-ish beat
duck = 1 - 0.35 * np.exp(-((np.arange(L) / SR) % BEAT) * 14)
L_out = dL + (sub + reese * duck) + pd * pad_g * duck * 1.0 + bl * 0.9
R_out = dR + (sub + reese * duck) + np.roll(pd, 900) * pad_g * duck * 1.0 + np.roll(bl, 1400) * 0.9
st = np.stack([L_out, R_out], axis=1)
st = np.tanh(st / np.max(np.abs(st)) * 1.5)
st = st / np.max(np.abs(st)) * 0.89
tmp = '/tmp/jungle.wav'
write_wav(tmp, st)
subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', tmp, '-c:a', 'libvorbis', '-q:a', '4',
                os.path.join(OUT, 'jungle.ogg')], check=True)
print('jungle done', round(L / SR, 1), 's')
