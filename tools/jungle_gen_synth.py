"""tofudrift radio: an original atmospheric jungle track, synthesized from scratch (no samples).
172 bpm, D minor, ~2:40, loops cleanly back to the intro.
  - chopped breakbeat built from synthesized hits, crunched like an old 12-bit sampler
  - rhythmic sub bass that locks to the kicks (with harmonics so small speakers can hear it)
  - a growling reese in the drops with a moving filter
  - FM electric piano chords (the classic atmospheric-jungle sound) and a string pad
  - dub echoes, a reverse snare into each drop, vinyl crackle
Run: python3 tools/jungle_gen.py   (numpy, scipy, ffmpeg)  ->  assets/audio/jungle.ogg"""
import os, subprocess, wave
import numpy as np
from scipy import signal

SR = 44100
rng = np.random.default_rng(1993)
BPM = 172.0
BEAT = 60.0 / BPM
STEP = BEAT / 4
BAR = BEAT * 4
BARS = 112
N = int(round(BARS * BAR * SR))
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'audio', 'jungle.ogg')


def T(d):
    return np.arange(int(d * SR)) / SR


class Bus:
    def __init__(self):
        self.L = np.zeros(N)
        self.R = np.zeros(N)

    def add(self, x, t, g=1.0, pan=0.0):
        i = int(round(t * SR))
        idx = (i + np.arange(len(x))) % N          # wraps round the loop point
        np.add.at(self.L, idx, x * g * min(1, 1 - pan))
        np.add.at(self.R, idx, x * g * min(1, 1 + pan))

    def add_mono(self, x, g=1.0):
        self.L += x * g
        self.R += x * g


def sec(bar):
    bar %= BARS
    if bar < 8: return 'intro'
    if bar < 16: return 'build'
    if bar < 48: return 'drop'
    if bar < 64: return 'break'
    if bar < 96: return 'drop2'
    return 'outro'


# ---------------------------------------------------------------- drum voices
def kick(v=1.0):
    t = T(0.28)
    f = 52 + 120 * np.exp(-t * 38)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 11)
    click = signal.lfilter(*signal.butter(2, 3000, 'high', fs=SR), rng.normal(0, 1, len(t))) * np.exp(-t * 600)
    return np.tanh((body + click * 0.5) * 2.0) * 0.8 * v


def snare(v=1.0, tone=200):
    t = T(0.3)
    f = tone * (1 + 0.25 * np.exp(-t * 60))
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 28)
    n = rng.normal(0, 1, len(t))
    crack = signal.lfilter(*signal.butter(2, [1800, 9000], 'band', fs=SR), n) * np.exp(-t * 16)
    rattle = signal.lfilter(*signal.butter(2, 5000, 'high', fs=SR), n) * np.exp(-t * 9) * 0.25
    return np.tanh((body * 0.9 + crack * 1.4 + rattle) * 1.6) * 0.7 * v


HAT_F = np.array([205.3, 304.4, 369.6, 522.7, 540.0, 800.0]) * 10.0 ** 0.0 * 2.0   # 808-ish metallic cluster


def hat(v=1.0, open_=False):
    t = T(0.35 if open_ else 0.06)
    m = sum(signal.square(2 * np.pi * f * t + rng.uniform(0, 6)) for f in HAT_F)
    m = signal.lfilter(*signal.butter(2, 7000, 'high', fs=SR), m)
    return m * np.exp(-t * (11 if open_ else 75)) * 0.09 * v


def ride(v=1.0):
    t = T(1.0)
    m = sum(signal.square(2 * np.pi * f * 1.7 * t) for f in HAT_F[:4])
    m = signal.lfilter(*signal.butter(2, 5000, 'high', fs=SR), m)
    bell = np.sin(2 * np.pi * 2350 * t) * 0.3
    return (m * 0.05 + bell * 0.05) * np.exp(-t * 4.5) * v


def crash():
    t = T(2.0)
    n = signal.lfilter(*signal.butter(2, 4000, 'high', fs=SR), rng.normal(0, 1, len(t)))
    return n * np.exp(-t * 2.2) * 0.22


KICK = [kick(1.0), kick(0.9), kick(0.8)]
SNR = [snare(1.0, 200), snare(0.95, 210), snare(0.9, 195)]
GHOST = [snare(0.28, 220), snare(0.22, 230)]
RIM = np.sin(2 * np.pi * 1650 * T(0.05)) * np.exp(-T(0.05) * 120) * 0.35

# 16-step chopped breaks. K kick  S snare  g ghost  r rim  .
BREAKS_A = ["K.K...S..gK...S.", "K.K...S.g.K.S..g", "K...g.S..KK...Sg", "K.K...S..g.KS.gS"]
BREAKS_B = ["K.g.S.gKg.K.S.gg", "K.K.S..gK..gS.K.", "K..KS.g..KK.S.g.", "KgK.S.gSg.KgSSgS"]
FILLS = ["S.SgS.SgSgSSSSSS", "K.K.S.S.SSSSgSSS"]


def drums(bus, room):
    for bar in range(BARS):
        s = sec(bar)
        t0 = bar * BAR
        if bar % 16 == 0 and s in ('drop', 'drop2'):
            room.add(crash(), t0, 1.0, 0.2)
        if s == 'intro':
            if bar >= 4:
                for b in range(8):
                    bus.add(ride(0.7), t0 + b * BEAT / 2, 1.0, 0.3)
            continue
        if s == 'break':
            for b in range(4):
                bus.add(ride(0.6), t0 + b * BEAT, 1.0, 0.3)
            if bar % 2 == 0:
                bus.add(KICK[1], t0)
            if bar % 4 == 3:
                room.add(RIM, t0 + 14 * STEP, 0.9, -0.4)
            if bar >= 60:                                  # rolling back in
                for i in range(0, 16, 2 if bar < 62 else 1):
                    bus.add(GHOST[i % 2], t0 + i * STEP, 1.5)
            continue
        pats = BREAKS_B if s == 'drop2' else BREAKS_A
        pat = pats[bar % 4] if bar % 4 == 3 else pats[(bar // 2) % 3]
        if bar % 8 == 7:
            pat = pat[:8] + FILLS[(bar // 8) % 2][8:]
        if s == 'build' and bar < 12:
            pat = pat.replace('S', 'g')                     # build: just the ghosts, hats come in
        for i, ch in enumerate(pat):
            t = t0 + i * STEP + (0.010 if i % 2 else 0.0)   # a little swing
            if ch == 'K':
                bus.add(KICK[rng.integers(3)], t)
            elif ch == 'S':
                bus.add(SNR[rng.integers(3)], t, rng.uniform(0.85, 1.0), rng.uniform(-0.08, 0.08))
                room.add(SNR[0], t, 0.25)
            elif ch == 'g':
                bus.add(GHOST[rng.integers(2)], t, rng.uniform(0.8, 1.2), rng.uniform(-0.2, 0.2))
            hv = 1.0 if i % 4 == 2 else (0.6 if i % 2 == 0 else 0.35)
            if s != 'build' or bar >= 12:
                bus.add(hat(hv * rng.uniform(0.85, 1.1)), t, 1.0, 0.35)
        if bar % 4 == 1 or (s == 'drop2' and bar % 2):
            bus.add(hat(0.8, True), t0 + 6 * STEP, 1.0, -0.35)
        # stutter edit: a 32nd-note snare repeat at the end of some phrases
        if s == 'drop2' and bar % 8 == 3:
            for k in range(8):
                bus.add(SNR[1] * (0.4 + 0.08 * k), t0 + 12 * STEP + k * STEP / 2)


def reverse_snare(room):
    """A reversed, reverbed snare that sucks into each drop."""
    x = snare(1.0)
    tail = signal.fftconvolve(x, rng.normal(0, 1, int(SR * 1.2)) * np.exp(-T(1.2) * 3.5))[:int(SR * 1.3)]
    tail = tail / np.max(np.abs(tail)) * 0.5
    r = tail[::-1]
    for bar in (16, 64):
        room.add(r, bar * BAR - len(r) / SR, 1.0)


# ---------------------------------------------------------------- bass
D = 36.71  # D1
def hz(semi):
    return D * 2 ** (semi / 12)


# per 8 bars: (root semitone from D1) per 2 bars, following the chords below
ROOTS = [0, -4, 5, 3]          # D, Bb, G, F
# rhythmic sub figure in 16ths over two bars: (step, length in steps, semitone offset)
SUBFIG = [(0, 6, 0), (6, 4, 0), (10, 6, 12), (16, 3, 0), (20, 2, 0), (22, 6, 7), (28, 4, 0)]


def sub_bass():
    out = np.zeros(N)
    for bar in range(0, BARS, 2):
        s = sec(bar)
        if s not in ('drop', 'drop2', 'break'):
            continue
        root = ROOTS[(bar // 2) % 4]
        fig = SUBFIG if s != 'break' else [(0, 30, 0)]
        prev = None
        for st, ln, off in fig:
            f1 = hz(root + off) * 2
            dur = ln * STEP
            t = T(dur + 0.02)
            f0 = prev if prev else f1
            f = f1 + (f0 - f1) * np.exp(-t * 60)          # little glide from the last note
            ph = 2 * np.pi * np.cumsum(f) / SR
            env = np.minimum(1, t / 0.006) * np.clip((dur + 0.02 - t) / 0.03, 0, 1)
            x = (np.sin(ph) + 0.18 * np.sin(2 * ph) + 0.1 * np.sin(3 * ph)) * env   # harmonics: audible on a handheld
            i0 = int((bar * BAR + st * STEP) * SR)
            idx = (i0 + np.arange(len(x))) % N
            np.add.at(out, idx, x * 0.42)
            prev = f1
    return np.tanh(out * 1.3)


def reese():
    raw = np.zeros(N)
    gate = np.zeros(N)
    for bar in range(0, BARS, 2):
        s = sec(bar)
        if s not in ('drop', 'drop2'):
            continue
        f = hz(ROOTS[(bar // 2) % 4]) * 4
        t = T(2 * BAR)
        saw = lambda ff: 2 * ((ff * t) % 1) - 1
        x = saw(f * 1.006) + saw(f * 0.994) + 0.6 * saw(f * 0.5)
        env = np.minimum(1, t / 0.05) * np.minimum(1, (2 * BAR - t) / 0.08)
        i0 = int(bar * BAR * SR)
        n = min(len(t), N - i0)
        raw[i0:i0 + n] += (x * env)[:n]
        gate[i0:i0 + n] = 1.0 if s == 'drop2' else 0.75
    # moving resonant lowpass (block-wise so the cutoff can sweep): 2 sweeps per bar in drop2, 1 in drop
    out = np.zeros(N)
    blk = 512
    zi = np.zeros(4)
    for i in range(0, N, blk):
        tt = i / SR
        bar = int(tt / BAR)
        rate = 2.0 if sec(bar) == 'drop2' else 1.0
        lfo = 0.5 - 0.5 * np.cos(2 * np.pi * rate * (tt % BAR) / BAR)
        fc = 220 + 1100 * lfo
        sos = signal.butter(4, fc, fs=SR, output='ba')
        y, zi = signal.lfilter(sos[0], sos[1], raw[i:i + blk], zi=zi)
        out[i:i + blk] = y
    return np.tanh(out * 1.8) * 0.22 * gate


# ---------------------------------------------------------------- keys & pad
# Dm9, Bbmaj7, Gm9, F/A  (one chord per 2 bars)
CHORDS = [
    [146.83, 174.61, 220.00, 261.63, 329.63],
    [116.54, 146.83, 174.61, 220.00, 293.66],
    [98.00, 116.54, 146.83, 174.61, 220.00],
    [110.00, 130.81, 174.61, 220.00, 261.63],
]


def epiano(f, dur, v=1.0):
    """FM electric piano: 1:1 carrier/mod with a decaying index, plus a bell partial."""
    t = T(dur)
    idx = 1.8 * np.exp(-t * 5)
    mod = np.sin(2 * np.pi * f * t) * idx
    car = np.sin(2 * np.pi * f * t + mod)
    tine = np.sin(2 * np.pi * f * 14.0 * t) * np.exp(-t * 18) * 0.12
    env = np.exp(-t * 0.9) * np.minimum(1, t / 0.004) * np.minimum(1, (dur - t) / 0.2)
    return (car + tine) * env * 0.11 * v


# comping rhythm over 2 bars (in 8ths): when the chord is struck
COMP = [0, 3, 6, 8, 11, 14]


def keys():
    L = np.zeros(N)
    R = np.zeros(N)
    for bar in range(0, BARS, 2):
        s = sec(bar)
        ch = CHORDS[(bar // 2) % 4]
        hits = [0] if s in ('drop', 'drop2') and bar % 8 not in (0, 4) else (COMP if s in ('break', 'intro', 'outro', 'build') else [0, 6])
        if s in ('drop', 'drop2') and bar % 4 == 2:
            continue
        for k, h in enumerate(hits):
            t0 = bar * BAR + h * BEAT / 2
            dur = (2 * BAR - h * BEAT / 2) if k == len(hits) - 1 else 1.6
            v = 1.0 if k == 0 else 0.65
            x = sum(epiano(f, min(dur, 3.0), v) for f in ch)
            i0 = int(t0 * SR)
            idx = (i0 + np.arange(len(x))) % N
            trem = 0.5 + 0.5 * np.sin(2 * np.pi * 4.2 * np.arange(len(x)) / SR)   # stereo tremolo
            np.add.at(L, idx, x * (0.6 + 0.4 * trem))
            np.add.at(R, idx, x * (1.0 - 0.4 * trem))
    return L, R


def pad():
    out = np.zeros(N)
    for bar in range(0, BARS, 2):
        s = sec(bar)
        g = 1.0 if s in ('intro', 'break', 'outro') else 0.45
        ch = CHORDS[(bar // 2) % 4]
        dur = 2 * BAR + 0.8
        t = T(dur)
        x = np.zeros(len(t))
        for f in ch[:4]:
            for d in (0.996, 1.0, 1.005):
                x += 2 * ((f * d * t + rng.random()) % 1) - 1
        env = np.minimum(1, t / 1.2) * np.minimum(1, (dur - t) / 0.8)
        i0 = int(bar * BAR * SR)
        idx = (i0 + np.arange(len(t))) % N
        np.add.at(out, idx, x * env * 0.012 * g)
    return signal.lfilter(*signal.butter(2, 1300, fs=SR), out)


# ---------------------------------------------------------------- effects
def reverb(x, secs, damp=3000, decay=3.0):
    t = T(secs)
    ir = rng.normal(0, 1, len(t)) * np.exp(-t * decay)
    ir = signal.lfilter(*signal.butter(1, damp, fs=SR), ir)
    ir /= np.sqrt(np.sum(ir ** 2))
    w = signal.fftconvolve(x, ir)
    y = w[:N].copy()
    y[:len(w) - N] += w[N:]                             # fold the tail back round the loop
    return y


def dub_delay(x, delay=BEAT * 0.75, fb=0.5, n=6):
    y = np.zeros(N)
    d = int(delay * SR)
    g = 1.0
    z = x.copy()
    for _ in range(n):
        z = np.roll(z, d)
        z = signal.lfilter(*signal.butter(1, [400, 3000], 'band', fs=SR), z)
        g *= fb
        y += z * g
    return y


def crunch(x):
    """Old-sampler grit on the break: 12-bit, ~26 kHz, then a touch of tape saturation."""
    hold = 26000 / SR
    idx = (np.floor(np.arange(N) * hold) / hold).astype(int)
    y = x[np.minimum(idx, N - 1)]
    y = np.round(y * 2048) / 2048
    return np.tanh(y * 1.4) / 1.4


def vinyl():
    v = np.zeros(N)
    pops = rng.integers(0, N, 900)
    v[pops] = rng.normal(0, 1, 900) * 0.25
    v = signal.lfilter(*signal.butter(2, [1500, 9000], 'band', fs=SR), v)
    hiss = signal.lfilter(*signal.butter(1, 4000, 'high', fs=SR), rng.normal(0, 1, N)) * 0.004
    return v + hiss


# ---------------------------------------------------------------- mix
dr = Bus()
room = Bus()
drums(dr, room)
reverse_snare(room)
dL, dR = crunch(dr.L), crunch(dr.R)
rL = reverb(room.L, 1.4, 4000, 4.0)
rR = reverb(room.R, 1.4, 4000, 4.0)
# drum bus compression (parallel): squash a copy and blend it back
env = signal.lfilter([0.002], [1, -0.998], np.abs(dL + dR))
comp = 1 / (1 + 6 * env)
dL = dL * 0.7 + dL * comp * 1.6
dR = dR * 0.7 + dR * comp * 1.6
# the intro drums sit behind a lowpass, opening up into the build
bar_of = np.minimum((np.arange(N) / SR / BAR).astype(int), BARS - 1)
intro = np.isin(bar_of, range(0, 8))
dL[intro] = signal.lfilter(*signal.butter(2, 1200, fs=SR), dL)[intro]
dR[intro] = signal.lfilter(*signal.butter(2, 1200, fs=SR), dR)[intro]

sb = sub_bass()
rs = reese()
kL, kR = keys()
kLw = reverb(kL, 2.8, 3500, 2.2)
kRw = reverb(kR, 2.8, 3500, 2.2)
pd = pad()
pdw = reverb(pd, 3.5, 2500, 1.6)
echo = dub_delay(kL + kR, fb=0.45)
vy = vinyl()

# sidechain the music to the beat (kicks land on beats)
duck = 1 - 0.4 * np.exp(-((np.arange(N) / SR) % (BEAT * 2)) * 10)
L = dL + rL * 0.5 + (sb + rs) * duck + (kL * 0.6 + kLw * 0.7 + echo * 0.25) * duck + (pd * 0.5 + pdw) * duck + vy
R = dR + rR * 0.5 + (sb + rs) * duck + (kR * 0.6 + kRw * 0.7 + np.roll(echo, 700) * 0.25) * duck + (np.roll(pd, 600) * 0.5 + np.roll(pdw, 900)) * duck + vy
st = np.stack([L, R], 1)
st = np.tanh(st / np.percentile(np.abs(st), 99.9) * 1.1)     # gentle limiting
st = st / np.max(np.abs(st)) * 0.9
fz = int(0.012 * SR)                                       # no click at the loop point
st[:fz] *= np.linspace(0, 1, fz)[:, None]
st[-fz:] *= np.linspace(1, 0, fz)[:, None]
pcm = (st * 32767).astype('<i2')
tmp = '/tmp/jungle2.wav'
with wave.open(tmp, 'wb') as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(pcm.tobytes())
subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', tmp, '-c:a', 'libvorbis', '-q:a', '5', OUT], check=True)
print('jungle', round(N / SR, 1), 's ->', OUT)
