"""tofudrift radio, station 1: "3 AM bump" - dusty lo-fi boom bap in the spirit of late-night TV
bumper music, with a couple of flips into a double-time jungle break. 84 bpm, B minor, ~3:03, loops.
Uses the free "Strata: Ambient Sample Library" (SoundPacks.com); the raw samples are not in the repo.
    STRATA="/path/to/SoundPacks.com - Strata - Ambient Sample Library" python3 tools/bump_gen.py
"""
import os, subprocess, wave
import numpy as np
from scipy import signal

SR = 44100
rng = np.random.default_rng(303)
BPM = 84.0
BEAT = 60.0 / BPM
STEP = BEAT / 4
BAR = BEAT * 4
LOOP = 4 * BAR                       # the pack's loops are 4 bars at 84
BARS = 64
N = int(round(BARS * BAR * SR))
SWING = 0.58                         # MPC-style 16th swing
LIB = os.environ.get('STRATA', '/tmp/strata')
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'audio', 'bump.ogg')


def load(rel, mono=True):
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', os.path.join(LIB, rel), '-f', 'f32le',
                          '-ac', '1' if mono else '2', '-ar', str(SR), '-'], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, np.float32).astype(np.float64)
    return x if mono else x.reshape(-1, 2)


def T(d):
    return np.arange(int(d * SR)) / SR


def norm(x):
    return x / (np.max(np.abs(x)) + 1e-9)


def lp(x, fc, o=2):
    return signal.lfilter(*signal.butter(o, fc, fs=SR), x, axis=0)


def hp(x, fc, o=2):
    return signal.lfilter(*signal.butter(o, fc, 'high', fs=SR), x, axis=0)


def pitch(x, semis):
    return np.interp(np.arange(0, len(x) - 1, 2 ** (semis / 12)), np.arange(len(x)), x)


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
    if b < 4: return 'intro'          # crackle, muffled keys
    if b < 20: return 'beat'
    if b < 24: return 'flip'          # double-time jungle break over the same keys
    if b < 32: return 'beat'
    if b < 36: return 'break'         # drums out, keys chopped, bass
    if b < 52: return 'beat2'
    if b < 56: return 'flip'
    if b < 62: return 'beat2'
    return 'outro'                    # tape stop at the very end, back to the crackle


S = {k: load(v) for k, v in {
    'kick': 'Drum One-Shots/Kicks/TapeKick_Mid.wav', 'kick2': 'Drum One-Shots/Kicks/BoxKick_Low.wav',
    'clap': 'Drum One-Shots/Snares & Rims/Clap.wav', 'rim': 'Drum One-Shots/Snares & Rims/Rim_High.wav',
    'ghost': 'Drum One-Shots/Snares & Rims/GhostSnare.wav', 'xstick': 'Drum One-Shots/Snares & Rims/CrossStick_Mid.wav',
    'knock': 'Drum One-Shots/Snares & Rims/KnuckleKnock_Mid.wav', 'hat': 'Drum One-Shots/Shakers & Textures/Hat.wav',
    'shaker': 'Drum One-Shots/Shakers & Textures/Shaker.wav', 'tick': 'Drum One-Shots/Shakers & Textures/Tick_High.wav',
    'pop': 'Drum One-Shots/Shakers & Textures/VinylPop.wav', 'bell': 'Drum One-Shots/Tuned Percussion/BellTap_B5.wav',
    'riser': 'Drum One-Shots/Swells/NoiseRiser.wav', 'bass': 'Basses/Ore_84bpm_Bmin.wav'}.items()}
S['keys'] = load('Melodic/Kestrel_84bpm_Bmin.wav', False)[:int(round(LOOP * SR))]
S['groove'] = load('Drum Loops/Stubble_84bpm.wav', False)[:int(round(LOOP * SR))]
S['tex'] = load('Textures/Shoal_Bmin.wav', False)
S['bass'] = S['bass'][:int(round(LOOP * SR))]


# ---------------------------------------------------------------- drums: fat, dusty, swung
def boom():
    t = T(0.42)
    b = np.sin(2 * np.pi * np.cumsum(46 + 90 * np.exp(-t * 30)) / SR) * np.exp(-t * 7)
    out = np.zeros(max(len(t), len(S['kick'])))
    out[:len(t)] += b * 0.8
    out[:len(S['kick'])] += norm(S['kick']) * 0.7
    out[:len(S['kick2'])] += norm(S['kick2']) * 0.3
    return np.tanh(out * 1.6) * 0.85


def bap():
    t = T(0.35)
    body = np.sin(2 * np.pi * np.cumsum(180 * (1 + 0.35 * np.exp(-t * 50))) / SR) * np.exp(-t * 18)
    n = signal.lfilter(*signal.butter(2, [1200, 6000], 'band', fs=SR), rng.normal(0, 1, len(t))) * np.exp(-t * 11)
    out = body * 0.7 + n * 0.9
    out[:len(S['clap'])] += norm(S['clap']) * 0.9
    out[:len(S['rim'])] += norm(S['rim']) * 0.35
    return np.tanh(out * 1.5) * 0.8


BOOM, BAP = boom(), bap()
GHOST = norm(S['ghost']) * 0.22
HAT = [norm(S['hat']) * 0.2, norm(S['shaker']) * 0.18, norm(S['tick']) * 0.12]

# two boom-bap bars (16 steps each): K kick, S snare, g ghost
BEATS = [("K.....K.S.....g.", "..K.K...S..g...."),
         ("K......KS...g...", "K.K.....S.....gK"),
         ("K.....K.S..g....", "..K..K..S...g.S.")]
JUNGLE = ["K.K...S..gK...S.", "K...g.S..KK...Sg", "K.K...S..g.KS.gS", "K.g.S.gKg.K.S.gS"]


def swung(i):
    return i * STEP + ((SWING - 0.5) * 2 * STEP if i % 2 else 0.0)


def drums(bus, room):
    for bar in range(BARS):
        s = sec(bar)
        t0 = bar * BAR
        if s in ('intro', 'outro', 'break'):
            if s == 'break':
                for i in range(0, 16, 2):
                    bus.add(HAT[1], t0 + swung(i), 0.7, 0.3)
            continue
        if bar % 4 == 0 and s != 'flip':
            bus.add(S['groove'], t0, 0.35)            # the pack's loop underneath, for dust and shuffle
        if s == 'flip':                               # double time: a jungle bar every half bar
            for half in range(2):
                pat = JUNGLE[(bar * 2 + half) % 4]
                for i, ch in enumerate(pat):
                    t = t0 + half * BAR / 2 + i * STEP / 2
                    if ch == 'K':
                        bus.add(BOOM * 0.8, t)
                    elif ch == 'S':
                        bus.add(BAP * 0.8, t, rng.uniform(0.85, 1.0))
                        room.add(BAP, t, 0.15)
                    elif ch == 'g':
                        bus.add(GHOST, t, 1.2)
                    bus.add(HAT[i % 2], t, 0.6, 0.35)
            continue
        pat = BEATS[(bar // 8) % 3][bar % 2]
        if bar % 4 == 3:
            pat = pat[:12] + "g.gS"                   # little turnaround
        for i, ch in enumerate(pat):
            t = t0 + swung(i)
            if ch == 'K':
                bus.add(BOOM, t, rng.uniform(0.9, 1.0))
            elif ch == 'S':
                bus.add(BAP, t, rng.uniform(0.9, 1.0), rng.uniform(-0.05, 0.05))
                room.add(BAP, t, 0.35)
            elif ch == 'g':
                bus.add(GHOST, t, rng.uniform(1.0, 1.4), rng.uniform(-0.2, 0.2))
            v = [0.9, 0.35, 0.6, 0.4][i % 4] * rng.uniform(0.8, 1.1)
            bus.add(HAT[0] if s == 'beat' else HAT[(i // 2) % 2], t, v, 0.3)
        if bar % 8 == 7:
            bus.add(norm(S['knock']) * 0.4, t0 + swung(14), 1.0, -0.4)


# ---------------------------------------------------------------- music
def chop(keys):
    """MPC chop: cut the 4-bar loop into 16 beat slices and replay some bars in a new order."""
    n = len(keys) // 16
    sl = [keys[i * n:(i + 1) * n] for i in range(16)]
    orders = [[0, 1, 2, 3], [0, 1, 0, 1], [4, 5, 6, 7], [8, 9, 8, 11], [12, 13, 14, 12], [2, 3, 2, 3]]
    out = []
    for bar in range(4):
        o = orders[rng.integers(len(orders))]
        for k in o:
            x = sl[k].copy()
            f = int(0.004 * SR)
            x[:f] *= np.linspace(0, 1, f)[:, None]
            x[-f:] *= np.linspace(1, 0, f)[:, None]
            out.append(x)
    return np.concatenate(out)


def wow(x, depth=0.0035, rate=0.6):
    n = len(x)
    i = np.arange(n) + depth * SR * np.sin(2 * np.pi * rate * np.arange(n) / SR) / (2 * np.pi * rate)
    i += 0.0008 * SR * np.sin(2 * np.pi * 5.2 * np.arange(n) / SR) / (2 * np.pi * 5.2)   # flutter
    return np.stack([np.interp(i, np.arange(n), x[:, c]) for c in (0, 1)], 1)


ORE = [(0, 2, 31), (2.25, 1.5, 38), (4, 1.5, 35), (5.5, 2.25, 42), (8, 1.75, 31), (10, .5, 31), (10.75, 3.25, 38), (14, 2, 33)]


def music(keys, low, tex):
    k = lp(wow(S['keys']), 3800)
    kc = lp(wow(chop(S['keys'])), 3800)
    for lb in range(BARS // 4):
        s = sec(lb * 4)
        t0 = lb * LOOP
        x = kc if (s in ('break', 'beat2') and lb % 2) else k
        if s in ('intro', 'outro'):
            x = lp(x, 900)
        keys.add(x, t0, 0.85)
        if s not in ('intro', 'outro'):
            low.add(S['bass'], t0, 0.55)
            sub = np.zeros(int(LOOP * SR) + SR)
            for st, ln, note in ORE:                 # a round sub under the sample bass, on its own notes
                d = ln * BEAT
                tt = T(d)
                p = 2 * np.pi * 440 * 2 ** ((note + 12 - 69) / 12) * tt
                w = (np.sin(p) + 0.25 * np.sin(2 * p)) * np.minimum(1, tt / 0.01) * np.minimum(1, (d - tt) / 0.05)
                i0 = int(st * BEAT * SR)
                sub[i0:i0 + len(w)] += w * 0.3
            low.add(sub, t0)
    fade = int(5 * SR)
    t, i = 0.0, 0
    while t < N / SR:
        x = S['tex']
        r = np.minimum(1, np.minimum(np.arange(len(x)), len(x) - np.arange(len(x))) / fade)[:, None]
        tex.add(x * r, t, 0.35)
        t += (len(x) - fade) / SR


def reverb(x, secs, damp, decay, seed):
    r = np.random.default_rng(seed)
    t = T(secs)
    ir = lp(r.normal(0, 1, len(t)) * np.exp(-t * decay), damp, 1)
    ir /= np.sqrt(np.sum(ir ** 2))
    w = signal.fftconvolve(x, ir)
    y = w[:N].copy()
    y[:len(w) - N] += w[N:]
    return y


def crunch(x, rate=22050, bits=12):
    hold = rate / SR
    idx = np.minimum((np.floor(np.arange(N) * hold) / hold).astype(int), N - 1)
    return np.round(x[idx] * 2 ** (bits - 1)) / 2 ** (bits - 1)


def tape_stop(st, start_s, dur):
    """Slow the last stretch down to a halt, like hitting stop on a deck."""
    a = int(start_s * SR)
    n = int(dur * SR)
    rate = np.linspace(1.0, 0.0, n) ** 1.5
    pos = a + np.cumsum(rate)
    for c in range(2):
        st[a:a + n, c] = np.interp(pos, np.arange(len(st)), st[:, c]) * np.linspace(1, 0.2, n)
    return st


dr, room, keys, low, tex, fx = Bus(), Bus(), Bus(), Bus(), Bus(), Bus()
drums(dr, room)
music(keys, low, tex)
for j in rng.integers(0, N, 420):
    fx.add(norm(S['pop']) * rng.uniform(0.03, 0.09), j / SR, 1.0, rng.uniform(-0.6, 0.6))
for bar in range(0, BARS, 8):
    fx.add(norm(pitch(S['bell'], [0, 3, 7, -5][bar // 8 % 4])) * 0.07, bar * BAR + 2.5 * BEAT, 1.0, 0.4)
fx.add(norm(S['riser']) * 0.25, 20 * BAR - len(S['riser']) / SR)
fx.add(norm(S['riser']) * 0.25, 52 * BAR - len(S['riser']) / SR)

dL, dR = crunch(lp(dr.L, 9000)), crunch(lp(dr.R, 9000))
env = signal.lfilter([0.003], [1, -0.997], np.abs(dL + dR))
comp = 1 / (1 + 5 * env)
dL, dR = dL * 0.6 + dL * comp * 1.4, dR * 0.6 + dR * comp * 1.4
rL, rR = reverb(room.L, 1.1, 3500, 4.5, 1), reverb(room.R, 1.1, 3500, 4.5, 2)
kL, kR = crunch(keys.L, 26000, 13), crunch(keys.R, 26000, 13)
kLw, kRw = reverb(keys.L, 2.0, 3000, 2.5, 3), reverb(keys.R, 2.0, 3000, 2.5, 4)
hiss = hp(rng.normal(0, 1, N), 5000) * 0.006
duck = 1 - 0.3 * np.exp(-((np.arange(N) / SR) % BEAT) * 9)
L = dL + rL * 0.4 + low.L * duck + (kL * 0.8 + kLw * 0.3) * duck + tex.L * duck + fx.L + hiss
R = dR + rR * 0.4 + low.R * duck + (kR * 0.8 + kRw * 0.3) * duck + tex.R * duck + fx.R + np.roll(hiss, 999)
st = np.stack([L, R], 1)
st = np.tanh(st / np.percentile(np.abs(st), 99.9) * 1.15)
st = st / np.max(np.abs(st)) * 0.9
st = tape_stop(st, (62 * BAR) - 1.2, 1.2)                        # stop the deck going into the outro
fz = int(0.012 * SR)
st[:fz] *= np.linspace(0, 1, fz)[:, None]
st[-fz:] *= np.linspace(1, 0, fz)[:, None]
tmp = '/tmp/bump.wav'
with wave.open(tmp, 'wb') as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((st * 32767).astype('<i2').tobytes())
subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', tmp, '-c:a', 'libvorbis', '-q:a', '4', OUT], check=True)
print('bump', round(N / SR, 1), 's ->', OUT)
