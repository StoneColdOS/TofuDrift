"""tofudrift radio: a late-night, lo-fi liquid jungle track (think 3 AM TV bumper music).
168 bpm, B minor, ~3:03, loops back to the intro.

Built around loops and one-shots from the free "Strata: Ambient Sample Library" by SoundPacks.com
(royalty free inside music; the raw files are NOT redistributed, so they aren't in this repo).
Point STRATA at your copy of the pack to rebuild:
    STRATA="/path/to/SoundPacks.com - Strata - Ambient Sample Library" python3 tools/jungle_gen.py
The 84 bpm Kestrel keys and Ore bass loops sit exactly at half of 168, so each loop is one
8-bar phrase. Synth layers (break punch, reese, electric piano, sub) follow the pack's own MIDI
for those loops, so everything is in key. The older all-synth version is tools/jungle_gen_synth.py.
"""
import os, subprocess, wave
import numpy as np
from scipy import signal

SR = 44100
rng = np.random.default_rng(84)
BPM = 168.0
BEAT = 60.0 / BPM
STEP = BEAT / 4
BAR = BEAT * 4
PHRASE = 8 * BAR                    # one 84-bpm sample loop
BARS = 128
N = int(round(BARS * BAR * SR))
LIB = os.environ.get('STRATA', '/tmp/strata')
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'audio', 'jungle.ogg')


def load(rel, mono=True):
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', os.path.join(LIB, rel), '-f', 'f32le',
                          '-ac', '1' if mono else '2', '-ar', str(SR), '-'], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, np.float32).astype(np.float64)
    return x if mono else x.reshape(-1, 2)


def T(d):
    return np.arange(int(d * SR)) / SR


def pitch(x, semis):
    """Resample to shift pitch (and length), like an old sampler."""
    idx = np.arange(0, len(x) - 1, 2 ** (semis / 12))
    return np.interp(idx, np.arange(len(x)), x)


def norm(x, peak=1.0):
    return x / (np.max(np.abs(x)) + 1e-9) * peak


class Bus:
    def __init__(self):
        self.L = np.zeros(N)
        self.R = np.zeros(N)

    def add(self, x, t, g=1.0, pan=0.0):
        l, r = (x[:, 0], x[:, 1]) if x.ndim == 2 else (x, x)
        idx = (int(round(t * SR)) + np.arange(len(l))) % N      # wraps round the loop point
        np.add.at(self.L, idx, l * g * min(1, 1 - pan))
        np.add.at(self.R, idx, r * g * min(1, 1 + pan))


def sec(bar):
    b = bar % BARS
    if b < 8: return 'intro'
    if b < 16: return 'groove'      # half-time groove, keys and bass come in
    if b < 48: return 'drop'
    if b < 64: return 'break'
    if b < 104: return 'drop2'
    if b < 120: return 'half'
    return 'outro'


# ---------------------------------------------------------------- samples
S = {
    'kick_tape': load('Drum One-Shots/Kicks/TapeKick_Mid.wav'),
    'kick_box': load('Drum One-Shots/Kicks/BoxKick_Low.wav'),
    'clap': load('Drum One-Shots/Snares & Rims/Clap.wav'),
    'rim': load('Drum One-Shots/Snares & Rims/Rim_High.wav'),
    'ghost': load('Drum One-Shots/Snares & Rims/GhostSnare.wav'),
    'brush': load('Drum One-Shots/Snares & Rims/BrushTap.wav'),
    'xstick': load('Drum One-Shots/Snares & Rims/CrossStick_Mid.wav'),
    'knock': load('Drum One-Shots/Snares & Rims/KnuckleKnock_Mid.wav'),
    'hat': load('Drum One-Shots/Shakers & Textures/Hat.wav'),
    'shaker': load('Drum One-Shots/Shakers & Textures/Shaker.wav'),
    'rattle': load('Drum One-Shots/Shakers & Textures/SeedRattle.wav'),
    'tick': load('Drum One-Shots/Shakers & Textures/Tick_High.wav'),
    'pop': load('Drum One-Shots/Shakers & Textures/VinylPop.wav'),
    'riser': load('Drum One-Shots/Swells/NoiseRiser.wav'),
    'cymswell': load('Drum One-Shots/Swells/CymbalSwell.wav'),
    'shimmer': load('Drum One-Shots/Swells/ShimmerSwell_F#5.wav'),
    'bell': load('Drum One-Shots/Tuned Percussion/BellTap_B5.wav'),
    'glass': load('Drum One-Shots/Tuned Percussion/GlassTap_E5.wav'),
    'keys': load('Melodic/Kestrel_84bpm_Bmin.wav', False),
    'bass': load('Basses/Ore_84bpm_Bmin.wav'),
    'groove': load('Drum Loops/Stubble_84bpm.wav', False),
    'tex_a': load('Textures/Tidal_Bmin.wav', False),
    'tex_b': load('Textures/Shoal_Bmin.wav', False),
}
for k in ('keys', 'bass', 'groove'):        # trim/pad the loops to exactly one phrase
    n = int(round(PHRASE * SR))
    x = S[k]
    S[k] = x[:n] if len(x) >= n else np.concatenate([x, np.zeros((n - len(x),) + x.shape[1:])])


# ---------------------------------------------------------------- drums: pack one-shots with synth punch under them
def kick_synth():
    t = T(0.26)
    f = 50 + 115 * np.exp(-t * 40)
    return np.tanh(np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 12) * 2.0) * 0.8


def snare_synth():
    t = T(0.25)
    body = np.sin(2 * np.pi * np.cumsum(195 * (1 + 0.3 * np.exp(-t * 60))) / SR) * np.exp(-t * 30)
    n = signal.lfilter(*signal.butter(2, [1800, 8000], 'band', fs=SR), rng.normal(0, 1, len(t))) * np.exp(-t * 18)
    return np.tanh((body * 0.8 + n * 1.2) * 1.5) * 0.6


def mix_hit(*parts):
    out = np.zeros(max(len(p) for p, _ in parts))
    for p, g in parts:
        out[:len(p)] += norm(p) * g
    return np.tanh(out * 1.2) * 0.85


KICK = mix_hit((kick_synth(), 0.8), (S['kick_tape'], 0.7), (S['kick_box'], 0.35))
SNARE = mix_hit((snare_synth(), 0.7), (S['clap'], 0.8), (S['rim'], 0.45))
SNARE2 = mix_hit((snare_synth(), 0.6), (S['clap'], 0.6), (S['xstick'], 0.5))
GHOST = [norm(S['ghost']) * 0.28, norm(S['brush']) * 0.3]
HATS = [norm(S['hat']) * 0.22, norm(S['shaker']) * 0.2, norm(S['rattle']) * 0.18, norm(S['tick']) * 0.14]

BREAKS_A = ["K.K...S..gK...S.", "K.K...S.g.K.S..g", "K...g.S..KK...Sg", "K.K...S..g.KS.gS"]
BREAKS_B = ["K.g.S.gKg.K.S.gg", "K.K.S..gK..gS.K.", "K..KS.g..KK.S.g.", "KgK.S.gSg.KgSSgS"]
FILLS = ["S.SgS.SgSgSSSSSS", "K.K.S.S.SSSSgSSS"]


def drums(bus, room):
    for bar in range(BARS):
        s = sec(bar)
        t0 = bar * BAR
        if bar % 8 == 0 and s in ('intro', 'groove', 'break', 'half'):
            g = S['groove']                                # the pack's 84 bpm loop = a half-time groove at 168
            if s == 'intro':                               # muffled, as if through a wall
                g = np.stack([signal.lfilter(*signal.butter(2, 700, fs=SR), g[:, c]) for c in (0, 1)], 1)
            bus.add(g, t0, 0.55 if s == 'intro' else 0.8)
        if s in ('intro', 'groove', 'break', 'outro'):
            if s in ('groove', 'break'):
                for i in range(0, 16, 2):
                    bus.add(HATS[1], t0 + i * STEP + (0.012 if i % 4 else 0), 0.8, 0.3)
            if s == 'break' and bar >= 60:                 # rolling back in
                for i in range(0, 16, 2 if bar < 62 else 1):
                    bus.add(GHOST[i % 2], t0 + i * STEP, 1.4)
            continue
        if s == 'half':                                    # half-time: kick on 1, snare on 3, rolling hats
            bus.add(KICK, t0)
            bus.add(SNARE, t0 + 8 * STEP, 0.9)
            room.add(SNARE, t0 + 8 * STEP, 0.3)
            for i in range(16):
                bus.add(HATS[i % 3], t0 + i * STEP, 0.7 if i % 2 == 0 else 0.4, 0.3)
            continue
        pats = BREAKS_B if s == 'drop2' else BREAKS_A
        pat = pats[3] if bar % 4 == 3 else pats[(bar // 2) % 3]
        if bar % 8 == 7:
            pat = pat[:8] + FILLS[(bar // 8) % 2][8:]
        for i, ch in enumerate(pat):
            t = t0 + i * STEP + (0.011 if i % 2 else 0.0)  # a little swing
            if ch == 'K':
                bus.add(KICK, t, rng.uniform(0.9, 1.0))
            elif ch == 'S':
                sn = SNARE if rng.random() < 0.7 else SNARE2
                bus.add(sn, t, rng.uniform(0.85, 1.0), rng.uniform(-0.08, 0.08))
                room.add(sn, t, 0.3)
            elif ch == 'g':
                bus.add(GHOST[rng.integers(2)], t, rng.uniform(0.9, 1.3), rng.uniform(-0.2, 0.2))
            bus.add(HATS[rng.integers(3)], t, 1.0 if i % 4 == 2 else (0.7 if i % 2 == 0 else 0.45), 0.35)
        if bar % 4 == 1:
            bus.add(norm(S['knock']) * 0.35, t0 + 7 * STEP, 1.0, -0.4)
        if s == 'drop2' and bar % 8 == 3:                  # stutter edit
            for k in range(8):
                bus.add(SNARE, t0 + 12 * STEP + k * STEP / 2, 0.3 + 0.08 * k)


def swells(bus):
    r = norm(S['riser']) * 0.35
    rc = norm(S['cymswell'])[::-1] * 0.4                   # reversed cymbal sucking into the drops
    for bar in (16, 64):
        bus.add(r, bar * BAR - len(r) / SR, 1.0, -0.2)
        bus.add(rc, bar * BAR - len(rc) / SR, 1.0, 0.2)
        bus.add(norm(S['cymswell']) * 0.3, bar * BAR, 1.0, 0.3)
    bus.add(norm(S['shimmer']) * 0.4, 48 * BAR, 1.0)
    bus.add(norm(S['shimmer']) * 0.3, 104 * BAR, 1.0)


# ---------------------------------------------------------------- chords & bass from the pack's MIDI
# (start, length in 84-bpm beats, midi note) for one phrase
KESTREL_CHORDS = [(0, [73, 78, 74]), (4, [59, 64, 69, 71]), (8, [67, 73, 78]), (14, [69, 74, 79])]
ORE = [(0, 2, 31), (2.25, 1.5, 38), (4, 1.5, 35), (5.5, 2.25, 42), (8, 1.75, 31), (10, .5, 31), (10.75, 3.25, 38), (14, 2, 33)]
HB = 60.0 / 84.0


def mhz(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def reese():
    out = np.zeros(N)
    gate = np.zeros(N)
    for ph in range(BARS // 8):
        s = sec(ph * 8)
        if s not in ('drop', 'drop2', 'half'):
            continue
        for st, ln, note in ORE:
            f = mhz(note + 12)
            dur = ln * HB
            t = T(dur)
            saw = lambda ff: 2 * ((ff * t + rng.random()) % 1) - 1
            x = (saw(f * 1.006) + saw(f * 0.994) + 0.5 * saw(f * 2.003)) * np.minimum(1, t / 0.02) * np.minimum(1, (dur - t) / 0.05)
            idx = (int((ph * PHRASE + st * HB) * SR) + np.arange(len(t))) % N
            np.add.at(out, idx, x)
            gate[idx] = 1.0 if s == 'drop2' else 0.75
    y = np.zeros(N)
    zi = np.zeros(4)
    for i in range(0, N, 512):                 # filter sweeps twice a bar
        lfo = 0.5 - 0.5 * np.cos(2 * np.pi * 2 * ((i / SR) % BAR) / BAR)
        b, a = signal.butter(4, 200 + 900 * lfo, fs=SR)
        y[i:i + 512], zi = signal.lfilter(b, a, out[i:i + 512], zi=zi)
    return np.tanh(y * 1.6) * 0.16 * gate


def sub_from_midi():
    """Clean sine sub on the Ore line, with a little harmonic so small speakers can hear it."""
    out = np.zeros(N)
    for ph in range(BARS // 8):
        if sec(ph * 8) in ('intro', 'outro'):
            continue
        for st, ln, note in ORE:
            dur = ln * HB
            t = T(dur)
            p = 2 * np.pi * mhz(note + 12) * t
            x = (np.sin(p) + 0.2 * np.sin(2 * p) + 0.08 * np.sin(3 * p)) * np.minimum(1, t / 0.008) * np.minimum(1, (dur - t) / 0.03)
            idx = (int((ph * PHRASE + st * HB) * SR) + np.arange(len(t))) % N
            np.add.at(out, idx, x * 0.32)
    return out


def epiano(f, dur):
    t = T(dur)
    car = np.sin(2 * np.pi * f * t + np.sin(2 * np.pi * f * t) * 1.6 * np.exp(-t * 5))
    tine = np.sin(2 * np.pi * f * 14 * t) * np.exp(-t * 18) * 0.1
    return (car + tine) * np.exp(-t * 1.1) * np.minimum(1, t / 0.004) * np.minimum(1, (dur - t) / 0.15) * 0.08


def ep_stabs():
    """Offbeat electric-piano stabs on Kestrel's chords in the drops: movement on top of the loop."""
    L = np.zeros(N)
    R = np.zeros(N)
    for ph in range(BARS // 8):
        s = sec(ph * 8)
        if s not in ('drop', 'drop2', 'break'):
            continue
        for b8 in range(32):                   # 8th-note slots at 168 across the phrase
            if b8 % 4 != 3 and not (s == 'break' and b8 % 8 == 0):
                continue
            jb = b8 * 0.5
            notes = [c for st, c in KESTREL_CHORDS if st <= jb / 2][-1]
            x = sum(epiano(mhz(n), 0.9 if s != 'break' else 2.2) for n in notes)
            idx = (int((ph * PHRASE + jb * BEAT) * SR) + np.arange(len(x))) % N
            pan = 0.35 if b8 % 8 == 3 else -0.35
            np.add.at(L, idx, x * (1 - pan))
            np.add.at(R, idx, x * (1 + pan))
    return L, R


def bells(bus):
    scale = [0, 2, 3, 5, 7, 8, 10, 12]         # B natural minor up from the B5 bell
    for bar in range(0, BARS, 2):
        if sec(bar) in ('break', 'intro', 'outro', 'groove') or rng.random() < 0.25:
            src = S['bell'] if rng.random() < 0.7 else pitch(S['glass'], 7)   # glass is E5: +7 -> B5
            x = norm(pitch(src, scale[rng.integers(len(scale))] - 12 * (rng.random() < 0.3))) * 0.09
            bus.add(x, bar * BAR + rng.integers(0, 8) * BEAT / 2, 1.0, rng.uniform(-0.5, 0.5))


# ---------------------------------------------------------------- loops
def wow(x, depth=0.0015, rate=0.45):
    """Slow tape wobble."""
    n = len(x)
    i = np.arange(n) + depth * SR * np.sin(2 * np.pi * rate * np.arange(n) / SR) / (2 * np.pi * rate)
    return np.stack([np.interp(i, np.arange(n), x[:, c]) for c in (0, 1)], 1)


def loops(keys_bus, bass_bus, tex_bus):
    k = wow(S['keys'])
    for ph in range(BARS // 8):
        s = sec(ph * 8)
        t0 = ph * PHRASE
        kk = k
        if s == 'intro':                       # keys behind a closed filter
            kk = np.stack([signal.lfilter(*signal.butter(2, 900, fs=SR), k[:, c]) for c in (0, 1)], 1)
        if s == 'drop2' and ph % 2 == 1:       # chopped: every 4th 16th ducked in the back half
            g = np.ones(len(k))
            st = int(STEP * SR)
            for j in range(len(k) // 2, len(k), st):
                if (j // st) % 4 == 3:
                    g[j:j + st] = 0.15
            kk = k * g[:, None]
        keys_bus.add(kk, t0, 0.7 if s == 'outro' else 0.9)
        if s not in ('intro', 'outro'):
            bass_bus.add(S['bass'], t0, 0.8)
    # texture bed: the two 60 s ambiences crossfaded end to end round the loop
    fade = int(4 * SR)
    t = 0.0
    k = 0
    while t < N / SR:
        x = (S['tex_a'], S['tex_b'])[k % 2]
        r = np.minimum(1, np.minimum(np.arange(len(x)), len(x) - np.arange(len(x))) / fade)[:, None]
        tex_bus.add(x * r, t)
        t += (len(x) - fade) / SR
        k += 1


# ---------------------------------------------------------------- effects
def reverb(x, secs, damp=3000, decay=3.0):
    t = T(secs)
    ir = signal.lfilter(*signal.butter(1, damp, fs=SR), rng.normal(0, 1, len(t)) * np.exp(-t * decay))
    ir /= np.sqrt(np.sum(ir ** 2))
    w = signal.fftconvolve(x, ir)
    y = w[:N].copy()
    y[:len(w) - N] += w[N:]
    return y


def dub_delay(x, delay=BEAT * 0.75, fb=0.45, n=6):
    y = np.zeros(N)
    z = x.copy()
    g = 1.0
    for _ in range(n):
        z = signal.lfilter(*signal.butter(1, [400, 3000], 'band', fs=SR), np.roll(z, int(delay * SR)))
        g *= fb
        y += z * g
    return y


def crunch(x, rate=26000, bits=12):
    """Old-sampler grit on the break."""
    hold = rate / SR
    idx = np.minimum((np.floor(np.arange(N) * hold) / hold).astype(int), N - 1)
    y = np.round(x[idx] * 2 ** (bits - 1)) / 2 ** (bits - 1)
    return np.tanh(y * 1.3) / 1.3


# ---------------------------------------------------------------- mix
dr, room, fx = Bus(), Bus(), Bus()
drums(dr, room)
swells(fx)
bells(fx)
kb, bb, tb = Bus(), Bus(), Bus()
loops(kb, bb, tb)
for i in rng.integers(0, N, 260):              # the pack's vinyl pops, scattered
    fx.add(norm(S['pop']) * rng.uniform(0.02, 0.07), i / SR, 1.0, rng.uniform(-0.6, 0.6))

dL, dR = crunch(dr.L), crunch(dr.R)
env = signal.lfilter([0.002], [1, -0.998], np.abs(dL + dR))      # parallel drum compression
comp = 1 / (1 + 6 * env)
dL = dL * 0.7 + dL * comp * 1.5
dR = dR * 0.7 + dR * comp * 1.5
rL, rR = reverb(room.L, 1.3, 4000, 4.0), reverb(room.R, 1.3, 4000, 4.0)
fL, fR = reverb(fx.L, 2.5, 3500, 2.0), reverb(fx.R, 2.5, 3500, 2.0)
epL, epR = ep_stabs()
echo = dub_delay(epL + epR)
epLw, epRw = reverb(epL, 2.4, 3500, 2.4), reverb(epR, 2.4, 3500, 2.4)
kLw, kRw = reverb(kb.L, 2.0, 3000, 2.6), reverb(kb.R, 2.0, 3000, 2.6)
bass = bb.L * 0.5 + sub_from_midi() + reese()
duck = 1 - 0.38 * np.exp(-((np.arange(N) / SR) % (BEAT * 2)) * 10)   # sidechain pump
bar_of = np.minimum((np.arange(N) / SR / BAR).astype(int), BARS - 1)
secs = np.array([sec(b) for b in range(BARS)])[bar_of]
tex_g = np.where(np.isin(secs, ['intro', 'break', 'outro']), 0.55, 0.25)

L = (dL + rL * 0.45 + bass * duck + (kb.L * 0.75 + kLw * 0.35) * duck + (epL * 0.6 + epLw * 0.5 + echo * 0.2) * duck
     + tb.L * tex_g * duck + fL * 0.8 + fx.L * 0.4)
R = (dR + rR * 0.45 + bass * duck + (kb.R * 0.75 + kRw * 0.35) * duck + (epR * 0.6 + epRw * 0.5 + np.roll(echo, 700) * 0.2) * duck
     + tb.R * tex_g * duck + fR * 0.8 + fx.R * 0.4)
st = np.stack([L, R], 1)
st = np.tanh(st / np.percentile(np.abs(st), 99.9) * 1.1)
st = st / np.max(np.abs(st)) * 0.9
fz = int(0.012 * SR)                           # no click at the loop point
st[:fz] *= np.linspace(0, 1, fz)[:, None]
st[-fz:] *= np.linspace(1, 0, fz)[:, None]
tmp = '/tmp/jungle3.wav'
with wave.open(tmp, 'wb') as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((st * 32767).astype('<i2').tobytes())
subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', tmp, '-c:a', 'libvorbis', '-q:a', '4', OUT], check=True)
print('jungle', round(N / SR, 1), 's ->', OUT)
