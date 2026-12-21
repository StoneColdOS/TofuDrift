"""tofudrift radio, station 1: airy atmospheric jungle. The breaks lead, with lots of open space
behind them (washed-out keys, ambient textures, bells and a soft sub). 168 bpm, B minor, ~3:03, loops.
Uses the free "Strata: Ambient Sample Library" (SoundPacks.com); the raw samples are not in the repo.
    STRATA="/path/to/SoundPacks.com - Strata - Ambient Sample Library" python3 tools/jungle_airy.py
"""
import os, subprocess, wave
import numpy as np
from scipy import signal

SR = 44100
rng = np.random.default_rng(1168)
BPM = 168.0
BEAT = 60.0 / BPM
STEP = BEAT / 4
BAR = BEAT * 4
PHRASE = 8 * BAR
BARS = 128
N = int(round(BARS * BAR * SR))
LIB = os.environ.get('STRATA', '/tmp/strata')
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'audio', 'jungle_airy.ogg')


def load(rel, mono=True):
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', os.path.join(LIB, rel), '-f', 'f32le',
                          '-ac', '1' if mono else '2', '-ar', str(SR), '-'], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, np.float32).astype(np.float64)
    return x if mono else x.reshape(-1, 2)


def T(d):
    return np.arange(int(d * SR)) / SR


def norm(x):
    return x / (np.max(np.abs(x)) + 1e-9)


def pitch(x, semis):
    return np.interp(np.arange(0, len(x) - 1, 2 ** (semis / 12)), np.arange(len(x)), x)


def lp(x, fc, order=2):
    b, a = signal.butter(order, fc, fs=SR)
    return signal.lfilter(b, a, x, axis=0)


def hp(x, fc, order=2):
    b, a = signal.butter(order, fc, 'high', fs=SR)
    return signal.lfilter(b, a, x, axis=0)


class Bus:
    def __init__(self):
        self.L = np.zeros(N)
        self.R = np.zeros(N)

    def add(self, x, t, g=1.0, pan=0.0):
        l, r = (x[:, 0], x[:, 1]) if x.ndim == 2 else (x, x)
        idx = (int(round(t * SR)) + np.arange(len(l))) % N
        np.add.at(self.L, idx, l * g * min(1, 1 - pan))
        np.add.at(self.R, idx, r * g * min(1, 1 + pan))


def sec(bar):
    b = bar % BARS
    if b < 8: return 'intro'        # just air: textures and far-off keys
    if b < 16: return 'hats'        # ride, shakers and ghosts creep in
    if b < 56: return 'break'
    if b < 72: return 'space'       # drums drop to the ride; everything opens out
    if b < 112: return 'break2'
    return 'outro'


S = {k: load(v) for k, v in {
    'kick': 'Drum One-Shots/Kicks/TapeKick_Mid.wav', 'clap': 'Drum One-Shots/Snares & Rims/Clap.wav',
    'rim': 'Drum One-Shots/Snares & Rims/Rim_High.wav', 'ghost': 'Drum One-Shots/Snares & Rims/GhostSnare.wav',
    'brush': 'Drum One-Shots/Snares & Rims/BrushTap.wav', 'xstick': 'Drum One-Shots/Snares & Rims/CrossStick_Mid.wav',
    'hat': 'Drum One-Shots/Shakers & Textures/Hat.wav', 'shaker': 'Drum One-Shots/Shakers & Textures/Shaker.wav',
    'rattle': 'Drum One-Shots/Shakers & Textures/SeedRattle.wav', 'tick': 'Drum One-Shots/Shakers & Textures/Tick_High.wav',
    'pop': 'Drum One-Shots/Shakers & Textures/VinylPop.wav', 'shimmer': 'Drum One-Shots/Swells/ShimmerSwell_F#5.wav',
    'cymswell': 'Drum One-Shots/Swells/CymbalSwell.wav', 'bell': 'Drum One-Shots/Tuned Percussion/BellTap_B5.wav',
    'glass': 'Drum One-Shots/Tuned Percussion/GlassTap_E5.wav'}.items()}
S['keys'] = load('Melodic/Kestrel_84bpm_Bmin.wav', False)[:int(round(PHRASE * SR))]
S['tex_a'] = load('Textures/Tidal_Bmin.wav', False)
S['tex_b'] = load('Textures/Shoal_Bmin.wav', False)


# ---------------------------------------------------------------- drums: crisp, light, lots of room
def kick():
    t = T(0.2)
    body = np.sin(2 * np.pi * np.cumsum(58 + 120 * np.exp(-t * 45)) / SR) * np.exp(-t * 16)
    out = np.zeros(max(len(t), len(S['kick'])))
    out[:len(t)] += body * 0.6
    out[:len(S['kick'])] += norm(S['kick']) * 0.6
    return hp(np.tanh(out * 1.3), 45) * 0.75          # tight, not boomy: leaves room for the space


def snare():
    t = T(0.22)
    body = np.sin(2 * np.pi * np.cumsum(205 * (1 + 0.3 * np.exp(-t * 70))) / SR) * np.exp(-t * 32)
    crack = hp(rng.normal(0, 1, len(t)), 3000) * np.exp(-t * 22)
    out = np.zeros(len(t))
    out += body * 0.5 + crack * 0.6
    out[:len(S['clap'])] += norm(S['clap']) * 0.7
    out[:len(S['rim'])] += norm(S['rim']) * 0.35
    return np.tanh(out * 1.2) * 0.7


def ride():
    t = T(1.4)
    f = np.array([413, 612, 739, 1045, 1080, 1600]) * 2.0
    m = sum(signal.square(2 * np.pi * ff * t + rng.uniform(0, 6)) for ff in f)
    m = hp(m, 6000)
    ping = np.sin(2 * np.pi * 3700 * t) * 0.25
    return (m * 0.05 + ping * 0.06) * np.exp(-t * 3.2)


def open_hat():
    t = T(0.4)
    m = sum(signal.square(2 * np.pi * ff * t) for ff in (821, 1218, 1478, 2091))
    return hp(m, 8000) * np.exp(-t * 9) * 0.06


KICK, SNARE, SNARE2 = kick(), snare(), snare() * 0.85
RIDE, OHAT = ride(), open_hat()
GHOST = [norm(S['ghost']) * 0.22, norm(S['brush']) * 0.26, norm(S['xstick']) * 0.16]
HATS = [norm(S['hat']) * 0.2, norm(S['shaker']) * 0.19, norm(S['rattle']) * 0.17, norm(S['tick']) * 0.12]

BREAKS = ["K.K...S..gK...S.", "K.g...S.g.K.S..g", "K...g.S..KK...Sg", "K.K...S..g.KS.gS"]
BREAKS2 = ["K.g.S.gKg.K.S.gg", "K.K.S..gK..gS.K.", "K..KS.g..KK.S.g.", "KgK.S.gSg.KgS.gS"]
FILL = "S.SgS.SgSgSgSSSS"


def drums(bus, room):
    for bar in range(BARS):
        s = sec(bar)
        t0 = bar * BAR
        if s == 'intro':
            continue
        # the air on top: ride on the beat, open hats on the off-beats, wide shakers
        for b in range(4):
            bus.add(RIDE, t0 + b * BEAT, 0.9 if b % 2 == 0 else 0.7, 0.4)
            room.add(RIDE, t0 + b * BEAT, 0.25, 0.4)
            if s in ('break', 'break2') and (b % 2 == 1 or s == 'break2'):
                bus.add(OHAT, t0 + b * BEAT + 2 * STEP, 0.8, -0.45)
                room.add(OHAT, t0 + b * BEAT + 2 * STEP, 0.3, -0.45)
        for i in range(16):
            sh = HATS[1 + (i % 2)]
            bus.add(sh, t0 + i * STEP + (0.012 if i % 2 else 0), 0.8 if i % 2 == 0 else 0.5, 0.6 if i % 4 < 2 else -0.6)
        if s in ('hats', 'space', 'outro'):
            if s == 'hats' and bar >= 12 or s == 'space' and bar >= 68:     # ghosts roll back in
                for i in range(0, 16, 2 if bar % 4 < 2 else 1):
                    bus.add(GHOST[i % 2], t0 + i * STEP, 1.2, 0.15 * (-1) ** i)
            if s == 'space' and bar % 4 == 0:
                bus.add(KICK, t0, 0.6)
            continue
        pats = BREAKS2 if s == 'break2' else BREAKS
        pat = pats[3] if bar % 4 == 3 else pats[(bar // 2) % 3]
        if bar % 8 == 7:
            pat = pat[:8] + FILL[8:]
        for i, ch in enumerate(pat):
            t = t0 + i * STEP + (0.011 if i % 2 else 0.0)
            if ch == 'K':
                bus.add(KICK, t, rng.uniform(0.85, 1.0))
            elif ch == 'S':
                sn = SNARE if rng.random() < 0.75 else SNARE2
                bus.add(sn, t, rng.uniform(0.85, 1.0), rng.uniform(-0.06, 0.06))
                room.add(sn, t, 0.55, rng.uniform(-0.3, 0.3))           # big snare tail = the airy feel
            elif ch == 'g':
                g = GHOST[rng.integers(3)]
                bus.add(g, t, rng.uniform(0.9, 1.3), rng.uniform(-0.25, 0.25))
                room.add(g, t, 0.25)
            if i % 2 == 0:
                bus.add(HATS[0], t, 0.8 if i % 4 == 2 else 0.5, 0.25)
        if bar % 16 == 0:
            room.add(norm(S['cymswell']) * 0.25, t0, 1.0, 0.3)


# ---------------------------------------------------------------- the space behind
ORE = [(0, 2, 31), (2.25, 1.5, 38), (4, 1.5, 35), (5.5, 2.25, 42), (8, 1.75, 31), (10, .5, 31), (10.75, 3.25, 38), (14, 2, 33)]
HB = 60.0 / 84.0


def sub():
    out = np.zeros(N)
    for ph in range(BARS // 8):
        if sec(ph * 8) not in ('break', 'break2'):
            continue
        for st, ln, note in ORE:
            dur = ln * HB
            t = T(dur)
            p = 2 * np.pi * 440 * 2 ** ((note + 12 - 69) / 12) * t
            x = (np.sin(p) + 0.12 * np.sin(2 * p)) * np.minimum(1, t / 0.02) * np.minimum(1, (dur - t) / 0.08)
            np.add.at(out, (int((ph * PHRASE + st * HB) * SR) + np.arange(len(t))) % N, x * 0.22)
    return out


def wow(x, depth=0.002, rate=0.35):
    n = len(x)
    i = np.arange(n) + depth * SR * np.sin(2 * np.pi * rate * np.arange(n) / SR) / (2 * np.pi * rate)
    return np.stack([np.interp(i, np.arange(n), x[:, c]) for c in (0, 1)], 1)


def music(keys, tex, fx):
    k = lp(wow(S['keys']), 2600)          # the keys sit far back, softened
    for ph in range(BARS // 8):
        s = sec(ph * 8)
        keys.add(k, ph * PHRASE, {'intro': 0.6, 'hats': 0.7, 'space': 0.9, 'outro': 0.6}.get(s, 0.55))
    fade = int(5 * SR)
    t, i = 0.0, 0
    while t < N / SR:
        x = (S['tex_a'], S['tex_b'])[i % 2]
        r = np.minimum(1, np.minimum(np.arange(len(x)), len(x) - np.arange(len(x))) / fade)[:, None]
        tex.add(x * r, t)
        t += (len(x) - fade) / SR
        i += 1
    scale = [0, 2, 3, 5, 7, 10, 12]
    for bar in range(0, BARS, 2):
        if sec(bar) in ('intro', 'space', 'outro') or rng.random() < 0.4:
            src = S['bell'] if rng.random() < 0.6 else pitch(S['glass'], 7)
            fx.add(norm(pitch(src, scale[rng.integers(len(scale))] - 12 * (rng.random() < 0.4))) * 0.08,
                   bar * BAR + rng.integers(0, 8) * BEAT / 2, 1.0, rng.uniform(-0.7, 0.7))
    for bar in (0, 56, 112):
        fx.add(norm(S['shimmer']) * 0.35, bar * BAR, 1.0)
    for j in rng.integers(0, N, 200):
        fx.add(norm(S['pop']) * rng.uniform(0.02, 0.06), j / SR, 1.0, rng.uniform(-0.6, 0.6))


def reverb(x, secs, damp, decay, seed):
    r = np.random.default_rng(seed)
    t = T(secs)
    ir = lp(r.normal(0, 1, len(t)) * np.exp(-t * decay), damp, 1)
    ir[:int(0.012 * SR)] = 0                               # pre-delay: keeps the hits clear of their tails
    ir /= np.sqrt(np.sum(ir ** 2))
    w = signal.fftconvolve(x, ir)
    y = w[:N].copy()
    y[:len(w) - N] += w[N:]
    return y


def crunch(x, rate=36000, bits=14):
    hold = rate / SR
    idx = np.minimum((np.floor(np.arange(N) * hold) / hold).astype(int), N - 1)
    return np.round(x[idx] * 2 ** (bits - 1)) / 2 ** (bits - 1)


dr, room, keys, tex, fx = Bus(), Bus(), Bus(), Bus(), Bus()
drums(dr, room)
music(keys, tex, fx)
dL, dR = crunch(dr.L), crunch(dr.R)
env = signal.lfilter([0.002], [1, -0.998], np.abs(dL + dR))
comp = 1 / (1 + 3 * env)
dL, dR = dL * 0.8 + dL * comp * 0.9, dR * 0.8 + dR * comp * 0.9
rL, rR = reverb(room.L, 2.6, 7000, 2.4, 1), reverb(room.R, 2.6, 7000, 2.4, 2)        # big bright room for the drums
kL, kR = reverb(keys.L, 5.0, 3000, 1.1, 3), reverb(keys.R, 5.0, 3000, 1.1, 4)          # keys: mostly tail
fL, fR = reverb(fx.L, 4.0, 5000, 1.3, 5), reverb(fx.R, 4.0, 5000, 1.3, 6)
bass = sub()
duck = 1 - 0.2 * np.exp(-((np.arange(N) / SR) % (BEAT * 2)) * 8)
L = dL + rL * 0.7 + bass * duck + (keys.L * 0.25 + kL * 0.8) * duck + tex.L * 0.6 * duck + fL * 0.9 + fx.L * 0.3
R = dR + rR * 0.7 + bass * duck + (keys.R * 0.25 + kR * 0.8) * duck + tex.R * 0.6 * duck + fR * 0.9 + fx.R * 0.3
st = np.stack([L, R], 1)
st = np.tanh(st / np.percentile(np.abs(st), 99.9) * 1.0)
st = st / np.max(np.abs(st)) * 0.9
fz = int(0.012 * SR)
st[:fz] *= np.linspace(0, 1, fz)[:, None]
st[-fz:] *= np.linspace(1, 0, fz)[:, None]
tmp = '/tmp/jungle_airy.wav'
with wave.open(tmp, 'wb') as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((st * 32767).astype('<i2').tobytes())
subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', tmp, '-c:a', 'libvorbis', '-q:a', '5', OUT], check=True)
print('airy', round(N / SR, 1), 's ->', OUT)
