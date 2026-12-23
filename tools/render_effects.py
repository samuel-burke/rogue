"""Makes Rogue's sound effects and packs them into one file, pack_world.wav.

Usage: /usr/bin/python3 tools/render_effects.py <output folder>
Needs only numpy. Prints each sound's place in the file as Luau lines, then
measurements, so a weak or lookalike sound shows up without playing anything.
"""
import sys, wave, zlib
import numpy as np

SR = 48000
GAP = .5
out = sys.argv[1]
rg = np.random.default_rng(0)
T = lambda d: np.arange(int(round(d * SR))) / SR
sin = lambda x: np.sin(2 * np.pi * x)
sweep = lambda f: np.sin(2 * np.pi * np.cumsum(f) / SR)
unit = lambda x: x / (np.abs(x).max() + 1e-12)
level = lambda x: x / (x.std() + 1e-12)


# The first four helpers match render_audio.py, which renders on import.
def flt(x, kind, fc):
    "Second-order low or high pass. Works in a circle, so loops stay seamless."
    f = np.fft.rfftfreq(len(x), 1 / SR)
    r = (f / fc) ** 4
    return np.fft.irfft(np.fft.rfft(x) * np.sqrt((r if kind == "high" else 1) / (1 + r)), len(x))


def band(x, lo, hi):
    return flt(flt(x, "high", lo), "low", hi)


def saw(f, h, ph=0):
    p = 2 * np.pi * np.cumsum(f) / SR + ph
    return sum(np.sin(p * k) / k for k in range(1, h))


def put(track, x, at, g=1.0):
    i = int(at * SR)
    m = min(len(x), len(track) - i)
    if m > 0:
        track[i:i + m] += x[:m] * g


def wput(track, x, at, g=1.0):
    "Like put, but what runs past the end comes back at the start."
    np.add.at(track, (int(at * SR) + np.arange(len(x))) % len(track), x * g)


def noise(d, lo, hi):
    return level(band(rg.normal(size=len(T(d))), lo, hi))


def hit(d, lo, hi, decay, attack=.0004):
    "A burst of noise with a hard front."
    q = T(d)
    return noise(d, lo, hi) * np.minimum(1, q / attack) * np.exp(-q * decay) * .4


def modes(d, parts):
    "Struck metal: (frequency, strength, decay) for each way it rings."
    q = T(d)
    return sum(a * sin(f * q) * np.exp(-q * k) for f, a, k in parts)


def thump(d, top, low, drop, decay):
    "A body blow: a tone that falls fast from top to low."
    q = T(d)
    return sweep(low + (top - low) * np.exp(-q * drop)) * np.exp(-q * decay)


def swept(x, fc, q=2.0, kind="band"):
    "Filter whose cutoff moves with the array fc."
    g = np.tan(np.pi * np.clip(fc, 20, SR * .45) / SR)
    k, a, b, y = 1 / q, 0.0, 0.0, np.empty(len(x))
    a1 = 1 / (1 + g * (g + k))
    for i, (s, gi, ai) in enumerate(zip(x.tolist(), g.tolist(), a1.tolist())):
        v3 = s - b
        v1 = ai * a + gi * ai * v3
        v2 = b + gi * v1
        a, b = 2 * v1 - a, 2 * v2 - b
        y[i] = v1 * k if kind == "band" else v2
    return y


def tail(size, dark):
    "The sound of a room. Padded, or the filter would echo its start at its end."
    n = len(T(size))
    ir = np.pad(rg.normal(size=n) * np.exp(-T(size) * 5 / size), n)
    ir = flt(flt(ir, "low", dark), "high", 180)[n:2 * n]
    return ir / np.sqrt((ir ** 2).sum())


def room(x, amount, size=.5, dark=5000):
    "Short reverb that keeps the length of x."
    ir = tail(size, dark)
    n = len(x) + len(ir)
    return x + np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)[:len(x)] * amount


def ring_room(x, amount, size=2.0, dark=3000):
    "The same for a loop: the tail wraps round."
    return x + np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(tail(size, dark), len(x)), len(x)) * amount


def crush(x, hold, bits):
    "Cheap converter gone wrong: fewer samples, fewer steps."
    x = np.repeat(x[::hold], hold)[:len(x)]
    return np.round(x * 2 ** (bits - 1)) / 2 ** (bits - 1)


def share(x, lo, hi):
    "Part of the energy between two frequencies."
    f = np.fft.rfftfreq(len(x), 1 / SR)
    p = np.abs(np.fft.rfft(x)) ** 2
    return p[(f >= lo) & (f < hi)].sum() / p.sum()


def presence(x, least, edge="constant"):
    "Lifts what a phone speaker can play until it holds enough of the energy."
    n = SR // 4
    top = band(np.pad(x, n, edge), 420, 6000)[n:-n]
    for _ in range(20):
        if share(x, 300, 5000) >= least:
            break
        x = x + top * .25
    return x


def shot(x, drive=1.5, fade=.25, least=.42):
    "Finish a one-shot: glue, no DC, a clean end, peak at 0.9."
    x = presence(np.tanh(unit(presence(x, least)) * drive), least)
    x = flt(np.pad(x, SR // 4), "high", 32)[SR // 4:-(SR // 4)]
    n = max(int(len(x) * fade), 96)
    x[-n:] *= np.cos(np.linspace(0, np.pi / 2, n)) ** 2
    x[:10] *= np.linspace(0, 1, 10)
    return unit(x) * .9


def loop(x, drive=1.2, peak=.8, least=.36):
    return unit(presence(np.tanh(level(presence(x - x.mean(), least, "wrap")) * drive * .5), least, "wrap")) * peak


SOUNDS = []


def sound(loops, name=None, **kw):
    def add(make):
        SOUNDS.append((name or make.__name__, make, kw, loops))
        return make
    return add


def lfo(q, turns, phase=0.0):
    "0 to 1, a whole number of turns in the loop."
    return .5 + .5 * sin(turns * q / (len(q) / SR) + phase)


# ---- Loops ----------------------------------------------------------------

@sound(True)
def PowerHum():
    q = T(8)
    x = sum(a * sin(60 * k * q + k * k * .13) for k, a in
            ((1, .6), (2, 1), (3, .75), (4, .85), (5, .4), (6, .55), (8, .42), (10, .3), (12, .26), (16, .16), (20, .12)))
    x *= .85 + .15 * lfo(q, 3)
    x += noise(8, 1400, 5000) * np.abs(sin(60 * q)) ** 10 * (.35 + .35 * lfo(q, 5))
    x = np.tanh(x * .8)
    for _ in range(46):
        wput(x, hit(.03, 1800, 8000, rg.uniform(120, 400)), rg.uniform(0, 8), rg.uniform(.3, 1.3))
    return loop(x, 1.1)


@sound(True)
def WaterFlow():
    q = T(8)
    x = noise(8, 260, 1300) * (.5 + .3 * lfo(q, 7) + .2 * lfo(q, 11, .3))
    x += noise(8, 2400, 7000) * (.22 + .3 * lfo(q, 3, .1) ** 2)
    x += noise(8, 60, 180) * .3
    for f, n in ((410, 5), (735, 9), (1190, 13)):
        x += noise(8, f * .97, f * 1.03) * .3 * lfo(q, n, f)
    for _ in range(170):
        d, f = rg.uniform(.04, .13), rg.uniform(260, 1100)
        w = T(d)
        wput(x, sweep(f * (1 + w / d * rg.uniform(.3, 1.2))) * np.sin(np.pi * w / d) ** .6 * np.exp(-w * 14),
             rg.uniform(0, 8), rg.uniform(.5, 2.0))
    return loop(ring_room(x, .25, .6, 2500), 1.1)


@sound(True)
def SiloBed():
    q = T(8)
    x = sum(a * sin(f * q) for f, a in ((36, .8), (36.5, .6), (54.75, .7), (73, .5), (109.5, .3)))
    x += noise(8, 40, 160) * .35
    for f, n in ((233, 1), (311, 2), (523, 1), (790, 3), (1245, 2)):
        x += noise(8, f * .985, f * 1.015) * .3 * lfo(q, n, f * .37)
    wet = np.zeros(len(q))
    for i in range(4):
        for at, g in ((0, 1), (.11, .6)):
            c = hit(.05, 1200, 6000, 160) * 1.6 + modes(.05, ((1850, .8, 90), (2900, .5, 120), (640, .7, 70)))
            wput(x, c, i * 2 + .4 + at, 1.7 * g)
            wput(wet, c, i * 2 + .4 + at, g)
    for at in (4.6, 5.7):
        w = T(.8)
        horn = np.tanh(saw(np.full(len(w), 370.0) * (1 - .06 * np.exp(-w * 14)), 12) * 2) * np.minimum(1, np.minimum(w / .03, (.8 - w) / .05))
        wput(wet, horn, at, .3)
    return loop(x * .8 + ring_room(wet, 1.4, 3.2, 2200), 1.0)


@sound(True)
def Static():
    n = len(T(4)); x = np.zeros(n); i = 0
    while i < n:
        m = min(int(rg.choice([1, 1, 2, 3, 4]) * SR / 24), n - i)
        w = np.arange(m) / SR
        kind, f = rg.integers(6), rg.choice([622, 933, 1245, 1866, 2489, 3322])
        if kind < 2:
            s = crush(rg.uniform(-1, 1, m), int(rg.integers(6, 40)), 3)
        elif kind == 2:
            s = np.sign(sin(f * w)) * .7 + crush(rg.uniform(-.5, .5, m), 9, 4)
        elif kind == 3:
            s = crush(np.sign(sin(f * w)) * sin(f * 1.414 * w), 14, 3)
        elif kind == 4:
            s = rg.uniform(-1, 1, m) * (sin(60 * w) > .2)
        else:
            s = np.tile(crush(rg.uniform(-1, 1, 900), 11, 3), m // 900 + 1)[:m]
        x[i:i + m] = s * rg.choice([.55, .8, 1])
        i += m
    q = T(4)
    x += .35 * np.sign(sin(117 * q)) * sin(702 * q)
    return loop(band(x, 900, 9000), 1.5, .6)


def hum(root, ratios, beat, depth, rough, air, whine, peak):
    q = T(6)
    whole = lambda f: round(f * 6) / 6
    x = np.zeros(len(q))
    for i, r in enumerate(ratios):
        f = whole(root * r)
        x += saw(np.full(len(q), f), 3 + int(rough * 14), i + 2) / (1 + .25 * i)
        x += saw(np.full(len(q), f + beat / 2), 3 + int(rough * 14), i * 2 + 2.5) / (1 + .25 * i) * .7
    x = level(x)
    x += .3 * sin(whole(root / 2) * q)
    x = level(np.tanh(x * (.6 + 2.2 * rough)))
    x += noise(6, 300, 900 + 2600 * rough) * air
    for k, (f, a) in enumerate(whine):
        x += a * sin(whole(f) * q + .8 * rough * sin(whole(beat) * q)) * (.4 + .6 * lfo(q, round(beat * 6) + k))
    x = np.tanh(level(x) * .7) * (1 - depth * lfo(q, round(beat * 6)))
    return loop(x, .9, peak)


sound(True, "Hum1", root=58, ratios=(1, 2, 3, 6), beat=1 / 3, depth=.2, rough=.1, air=.45, whine=(), peak=.55)(hum)
sound(True, "Hum2", root=78, ratios=(1, 2, 2.4, 4.8), beat=2, depth=.35, rough=.3, air=.35, whine=((936, .12),), peak=.62)(hum)
sound(True, "Hum3", root=131, ratios=(1, 1.414, 2, 2.12), beat=5, depth=.55, rough=.6, air=.35, whine=((1320, .25), (1398, .22)), peak=.75)(hum)
sound(True, "Hum4", root=196, ratios=(1, 1.06, 1.414, 2.9), beat=11, depth=.8, rough=1, air=.6,
      whine=((1980, .5), (2100, .45), (2970, .3)), peak=.88)(hum)


@sound(True)
def CarWhine():
    q = T(6)
    wob = .8 * sin(q / 2) + .3 * sin(q * 5 / 3)
    x = sum(a * sin(f * q + wob * f / 640 + f * .137) for f, a in
            ((213, .5), (426, .4), (640, 1), (1280, .55), (1920, .32), (2560, .15), (3200, .22), (3413, .12), (2987, .12)))
    x *= .85 + .15 * lfo(q, 48)
    x += noise(6, 90, 700) * .55 + noise(6, 900, 3000) * .12
    return loop(x, 1.0)


@sound(True)
def Jet():
    churn = 1 + .45 * noise(6, 3, 34)
    x = noise(6, 80, 420) * churn + noise(6, 1800, 5500) * .9 * (1 + .3 * noise(6, 8, 60)) + noise(6, 40, 110) * .5
    x += noise(6, 1480, 1560) * .22
    return loop(x, 1.7)


@sound(True)
def Rumble():
    q = T(8)
    x = noise(8, 28, 95) * 1.0 * (1 + .3 * noise(8, 1, 8))
    pops = noise(8, 150, 2200)
    x += np.sign(pops) * np.abs(pops) ** 2.2 * .28 * (1 + .4 * noise(8, 2, 14))
    for i in range(8 * 17):
        at = i / 17 + rg.uniform(-.012, .012)
        f = rg.choice([610, 870, 1330, 1980])
        wput(x, modes(.06, ((f, 1, 60), (f * 1.52, .6, 80), (f * 2.3, .4, 100))), at % 8, rg.uniform(.1, 1.1) * (.4 + .8 * lfo(np.array([at / 8 * len(q) / SR * 1.0]), 1)[0]))
    return loop(x, 1.6)


@sound(True)
def Wind():
    q = T(8)
    gust = .35 + .65 * (lfo(q, 1, -.25) * .6 + lfo(q, 3, .2) * .4)
    x = noise(8, 90, 420) * .6 * gust + noise(8, 1200, 4500) * .12 * gust ** 2
    for i, f in enumerate((330, 410, 510, 640, 800, 1000)):
        x += noise(8, f * .97, f * 1.03) * 1.3 * np.exp(-((lfo(q, 1, -.25) * .7 + lfo(q, 2, .1) * .3 - i / 5) * 3.2) ** 2) * (.5 + .5 * gust)
    return loop(x, .7)


# ---- One-shots: the interface ----------------------------------------------

@sound(False)
def Tap():
    return shot(hit(.08, 1500, 7000, 260) * 1.2 + modes(.08, ((1650, .7, 75), (820, .8, 60), (3100, .3, 120))) + thump(.08, 420, 190, 90, 60) * .8)


@sound(False)
def Tick():
    return shot(hit(.05, 2500, 9000, 500) + modes(.05, ((2350, .8, 130), (3700, .4, 180))))


@sound(False)
def Good():
    x = np.zeros(len(T(.45)))
    for f, at in ((784, 0), (1175, .11)):
        w = T(.34)
        note = (sin(f * w + .8 * np.exp(-w * 20) * sin(2 * f * w)) + .3 * sin(3 * f * w) * np.exp(-w * 18) + .35 * sin(f / 2 * w)) * np.exp(-w * 8)
        put(x, note, at); put(x, hit(.02, 2500, 8000, 300), at, .4)
    return shot(room(x, .3, .3, 7000), 1.3)


@sound(False)
def Bad():
    q = T(.5)
    x = np.tanh((saw(np.full(len(q), 98.0), 30) + saw(np.full(len(q), 104.5), 30, 1) + .6 * saw(np.full(len(q), 139.0), 20)) * 2.5)
    x = band(x, 90, 2600) * (.35 + .65 * ((q < .17) | (q > .23))) * np.exp(-q * 2)
    put(x, hit(.05, 500, 4000, 90), 0, 1); put(x, thump(.2, 200, 60, 40, 14), 0, .8)
    return shot(room(x, .2, .2), 2, .2)


@sound(False)
def Open():
    q = T(.3)
    x = swept(noise(.3, 200, 9000), 500 + 3600 * (q / .3) ** 1.3, 2.5) * np.sin(np.pi * np.minimum(1, q / .24)) ** .7 * 1.4
    x += sweep(240 + 900 * q) * .35 * np.sin(np.pi * np.minimum(1, q / .24))
    put(x, hit(.03, 900, 6000, 160) + thump(.03, 400, 180, 60, 60), 0, .9)
    put(x, hit(.06, 1000, 6000, 130) + modes(.06, ((980, .7, 60), (1730, .5, 80))) + thump(.06, 320, 130, 60, 40), .215, 1.5)
    return shot(x, 2.6, .1)


@sound(False)
def Clear():
    q = T(.9)
    x = np.zeros(len(q))
    for i, f in enumerate((392, 523.3, 659.3, 1046.5)):
        w = T(.9 - i * .07)
        put(x, (sin(f * w) + .35 * sin(2 * f * w) * np.exp(-w * 6) + .2 * sin(3.01 * f * w) * np.exp(-w * 12)) * np.minimum(1, w / .003) * np.exp(-w * 3.6), i * .07, .8)
    x += swept(noise(.9, 200, 12000), 5000 * np.exp(-q * 3.5) + 500, 1.2) * np.exp(-q * 5) * .8
    put(x, thump(.35, 190, 65, 30, 10) * 1.3 + hit(.35, 800, 5000, 90), 0, 1)
    return shot(room(x, .5, .8, 6000), 1.4, .3)


@sound(False)
def Alert():
    x = np.zeros(len(T(.9)))
    for i in range(6):
        f, w = (1245, 880)[i % 2], T(.125)
        tone = np.tanh((sin(f * w) + .5 * sin(3 * f * w) + .5 * sin(f / 2 * w)) * 2.2) * np.minimum(1, np.minimum(w / .002, (.125 - w) / .012))
        put(x, tone, i * .13, 1); put(x, hit(.02, 2000, 8000, 250), i * .13, .7)
    put(x, thump(.3, 260, 80, 30, 10), 0, .7)
    return shot(room(x, .3, .4), 1.3, .12)


@sound(False)
def Strike():
    q = T(2)
    x = hit(2, 60, 9000, 9) * 3 + hit(2, 40, 700, 3) * 2.2 + thump(2, 260, 38, 14, 2.6) * 1.8
    x += modes(2, tuple((f * r, a, k) for f, a, k in ((187, .5, 3), (331, .6, 3.4), (547, .55, 4), (823, .45, 4.5), (1379, .4, 6), (2210, .3, 8)) for r in (1, 1.013))) * .9
    arcs = noise(2, 1200, 9000) * (np.repeat(rg.uniform(0, 1, 400), 240)[:len(q)] > .62) * np.abs(sin(60 * q)) ** 2
    x += arcs * np.exp(-q * 2.4) * .9
    for _ in range(34):
        at = .15 + 1.4 * rg.uniform() ** 1.5
        f = rg.uniform(700, 3600)
        put(x, modes(.12, ((f, 1, 40), (f * 1.61, .6, 55))) + hit(.12, 1500, 7000, 120), at, .6 * np.exp(-at * 1.4))
    return shot(room(x, .4, 1.4, 5000), 3.4, .35, .66)


@sound(False)
def Phase():
    q, up = T(2.4), .85
    x = np.zeros(len(q))
    r = T(up); u = r / up
    rise = swept(noise(up, 100, 12000), 250 * 18 ** u, 3) * u ** 2 * 1.5 + sweep(110 * 5 ** u) * u ** 2 * .35 + saw(116 * 5 ** u, 12) * u ** 3 * .3
    rise[-1200:] *= np.linspace(1, 0, 1200)
    put(x, rise, 0, .75)
    w = T(2.4 - up)
    brass = sum(saw(np.full(len(w), f * (1 + d)) * (1 - .03 * np.exp(-w * 25)), 40, f * d * 99) for f, _ in ((36.7, 0), (55, 0), (73.4, 0), (110, 0), (155.6, 0)) for d in (-.005, .004))
    brass = swept(level(brass), 350 + 2600 * np.exp(-w * 2.2) * np.minimum(1, w / .05), .8, "low")
    b = np.tanh(brass * 1.6) * np.minimum(1, w / .008) * np.exp(-w * 1.5)
    b += thump(len(w) / SR, 170, 34, 12, 2.5) * 1.3
    put(b, hit(.5, 200, 5000, 12), 0, 1)
    put(x, b, up, 1.3)
    return shot(room(x, .4, 1.3, 2200), 2.6, .3, .33)


@sound(False)
def Taken():
    q, cut = T(2.5), .7
    x = np.zeros(len(q))
    r = T(cut)
    swell = (modes(cut, ((466, 1, 7), (494, .9, 7), (698, .7, 8), (1480, .5, 9))) + hit(cut, 600, 9000, 7))[::-1]
    put(x, swell, 0, .7)
    w = T(2.5 - cut - .03); d = len(w) / SR
    f = 3400 * (190 / 3400) ** ((w / d) ** .8) * (1 + .05 * np.sign(sin(23 * w)))
    p = 2 * np.pi * np.cumsum(f) / SR
    scream = np.tanh(2.5 * (1.3 * np.sin(p + 1.3 * np.sin(p * 1.414)) + .6 * np.sin(p * 1.5 + .8 * np.sin(p * 2.76))))
    scream = np.concatenate([crush(c, h, 4) for c, h in zip(np.array_split(scream, 24), rg.choice([3, 5, 8, 13, 18], 24))])
    gate = np.repeat(rg.uniform(size=int(d * 32) + 1) > .2, SR // 32)[:len(w)].astype(float)
    gate[:int(.35 * SR)] = 1
    gate = np.convolve(gate, np.ones(48) / 48, "same")
    scream = scream * gate + .22 * crush(rg.uniform(-1, 1, len(w)), 22, 3) * np.exp(-w * 1.5)
    scream *= np.exp(-w * .9)
    put(scream, thump(.6, 150, 40, 16, 6), 0, 1.4)
    put(x, scream, cut + .03, 1)
    return shot(room(x, .15, .5), 1.6, .15, .7)


@sound(False)
def Freed():
    q = T(1.4); x = np.zeros(len(q))
    r = T(.45); u = r / .45
    put(x, swept(noise(.45, 100, 12000), 220 * 16 ** u, 1.8) * u ** 1.3 * 1.5 + sweep(90 * 4.4 ** u) * u * .6, 0, .8)
    w = T(.98)
    chord = sum(saw(np.full(len(w), f * (1 + k)), 14, f) for f in (98, 196, 246.9, 293.7, 392, 587.3) for k in (-.002, .002))
    chord = level(swept(chord, 900 + 2600 * np.exp(-w * 4), .8, "low")) * np.minimum(1, w / .006) * np.exp(-w * 1.8)
    put(x, chord * .75 + thump(.98, 160, 49, 25, 6) * 1.3 + modes(.98, ((1174.7, .4, 4), (1568, .3, 5), (2349, .2, 7))), .42, 1)
    put(x, hit(.1, 1500, 8000, 60), .42, .9)
    return shot(room(x, .4, .8, 6000), 2.2, .3)


@sound(False)
def Stall():
    q = T(.8)
    x = thump(.8, 330, 52, 26, 8) * 1.4 + hit(.8, 300, 3500, 55) * 2
    x += modes(.8, ((415, .6, 16), (690, .5, 20)))
    x += saw(60 + 640 * np.exp(-q * 9), 8) * np.exp(-q * 9) * .55
    shimmer = sum(sin(f * q + i * .37) * (.6 + .4 * sin((9 + i * 2.3) * q)) for i, f in enumerate((1865, 2217, 2794, 3322, 4186)))
    x += shimmer * np.minimum(1, q / .09) * np.exp(-q * 3) * .16
    return shot(room(x, .4, .7, 7000), 2.4, .3)


# ---- One-shots: the three systems -------------------------------------------

@sound(False)
def Breaker():
    x = np.zeros(len(T(.35)))
    put(x, hit(.03, 1200, 7000, 260), 0, 1.0)
    clack = hit(.33, 500, 6500, 65) * 2.6 + thump(.33, 300, 72, 45, 17) * 1.5
    clack += modes(.33, ((540, .8, 28), (905, .8, 32), (1480, .6, 40), (2650, .4, 60)))
    put(x, clack, .018, 1)
    put(x, hit(.05, 900, 5000, 130) + modes(.05, ((1120, .5, 70),)), .085, .8)
    return shot(room(x, .35, .3), 3.2, .3)


@sound(False)
def Valve():
    x = thump(.8, 210, 58, 28, 9) * 1.7 + hit(.8, 150, 2200, 45) * 2.2
    x += modes(.8, ((392, .6, 5), (397, .5, 5), (812, .5, 6), (1335, .4, 7.5), (1990, .25, 10), (2760, .15, 14)))
    w = T(.5)
    put(x, swept(noise(.5, 200, 6000), 1500 * np.exp(-w * 6) + 300, 2) * np.exp(-w * 8), .03, .7)
    return shot(room(x, .4, .7, 3000), 1.8, .3)


@sound(False)
def Hiss():
    q = T(.7)
    x = swept(noise(.7, 700, 14000), 4200 * np.exp(-q * 1.8) + 900, 1.0) * np.minimum(1, q / .004) * (np.exp(-q * 4) + .25)
    x += noise(.7, 1500, 5000) * np.exp(-q * 6) * .4 + noise(.7, 200, 500) * np.exp(-q * 9) * .35
    put(x, hit(.05, 400, 5000, 80) + thump(.05, 400, 160, 60, 50), 0, 2)
    return shot(flt(x, "low", 6000), 3, .35)


@sound(False)
def Unplug():
    x = np.zeros(len(T(.3)))
    w = T(.05)
    put(x, noise(.05, 700, 3500) * (w / .05) ** 1.5, 0, .5)
    put(x, thump(.2, 520, 95, 45, 22) * 1.5 + hit(.2, 500, 4500, 90) * 2 + modes(.2, ((730, .6, 40), (1190, .4, 50))), .05, 1)
    for at in (.105, .125, .14, .172, .2):
        put(x, hit(.03, 2500, 11000, rg.uniform(150, 350)), at, rg.uniform(.7, 1.3))
    return shot(room(x, .25, .2), 3, .25)


@sound(False)
def Klaxon():
    q = T(.9)
    f = 415 * (1 - .22 * np.exp(-q * 16)) * (1 - .18 * np.clip((q - .72) / .18, 0, 1))
    x = np.tanh((saw(f, 24) + .8 * saw(f * 1.006, 24, 1) + .5 * saw(f / 2, 24)) * 2.4) * (.72 + .28 * np.sign(sin(47 * q)))
    x = band(x, 260, 4200) * np.minimum(1, np.minimum(q / .008, (.9 - q) / .08))
    put(x, hit(.04, 500, 5000, 120), 0, 1.2)
    return shot(room(x, .45, .6, 3000), 1.5, .1)


@sound(False)
def Bolt():
    x = np.zeros(len(T(1.4)))
    w = T(.13)
    put(x, noise(.13, 500, 3000) * (.5 + .5 * np.sign(sin(70 * w))) * (w / .13), 0, .45)
    slam = thump(1.27, 240, 44, 22, 5) * 2 + hit(1.27, 200, 5000, 38) * 3
    slam += modes(1.27, ((163, .7, 3), (278, .7, 2.6), (281, .6, 2.6), (467, .7, 2.8), (742, .6, 3.2), (749, .5, 3.2), (1187, .4, 4), (1810, .3, 5), (2690, .2, 7)))
    put(x, slam, .13, 1)
    put(x, hit(.1, 600, 5000, 70) + modes(.1, ((880, .6, 40), (1540, .4, 50))), .3, .9)
    return shot(room(x, .5, 1.2, 3500), 2.2, .3)


# ---- One-shots: people, things and robots -------------------------------------

def step(kind, tone):
    d = .25
    x = np.zeros(len(T(d)))
    if kind == "concrete":
        heel = thump(d, 230 * tone, 85 * tone, 55, 32) * 1.3 + hit(d, 450, 4200, 85) * 1.8 + modes(d, ((410 * tone, .5, 60),))
        put(x, heel, 0); put(x, hit(.1, 700, 5000, 75) + thump(.1, 180, 110, 40, 50) * .5, .07 + .01 * tone, .8)
        put(x, noise(.09, 1200, 5000) * np.hanning(len(T(.09))), .06, .14)
        return shot(room(x, .3, .2, 4000), 1.8, .35)
    if kind == "metal":
        plate = tuple((f * tone, a, k) for f, a, k in ((263, .8, 14), (431, .9, 13), (688, .8, 15), (1130, .6, 18), (1745, .5, 22), (2580, .35, 28)))
        put(x, thump(d, 210, 80, 50, 26) + hit(d, 600, 5500, 95) * 1.6 + modes(d, plate), 0)
        put(x, modes(.16, tuple((f * 1.03, a * .6, k * 1.4) for f, a, k in plate)) + hit(.16, 800, 5000, 120), .075, .8)
        return shot(room(x, .35, .25), 1.6, .4)
    put(x, thump(d, 170 * tone, 70, 45, 34) * 1.2 + hit(d, 150, 900, 45), 0)
    for _ in range(46):
        at = abs(rg.normal(.045, .045))
        put(x, hit(.02, 700 * tone, 5200, rg.uniform(200, 500)), at, rg.uniform(.3, 1.4))
    return shot(x, 1.6, .35)


for i, t in enumerate((1, 1.12, .91), 1):
    sound(False, f"StepConcrete{i}", kind="concrete", tone=t)(step)
for i, t in enumerate((1, 1.09, .93), 1):
    sound(False, f"StepMetal{i}", kind="metal", tone=t)(step)
for i, t in enumerate((1, 1.15), 1):
    sound(False, f"StepGround{i}", kind="ground", tone=t)(step)


@sound(False)
def Thunk():
    x = thump(.7, 190, 56, 30, 11) * 1.8 + hit(.7, 180, 2600, 42) * 2.3
    x += modes(.7, ((337, .5, 11), (521, .5, 13), (903, .35, 17)))
    put(x, hit(.08, 900, 6000, 110) + modes(.08, ((1420, .7, 60), (2240, .5, 70))), .075, 1.2)
    return shot(room(x, .45, .6, 2800), 1.9, .35)


@sound(False)
def Buzz():
    q = T(.5)
    x = np.tanh((np.sign(sin(233 * q)) + np.sign(sin(247 * q))) * 1.2) * (sin(31 * q) > -.55)
    x = band(np.pad(x, 2400), 380, 3800)[2400:-2400] * np.minimum(1, np.minimum(q / .002, (.5 - q) / .02))
    put(x, hit(.03, 900, 5000, 150), 0, 1)
    return shot(room(x, .2, .2), 1.4, .08)


@sound(False)
def PickUp():
    q = T(.25)
    x = hit(.25, 700, 5000, 60) * 1.4 + thump(.25, 300, 140, 40, 30)
    x += sweep(520 + 2600 * q) * np.exp(-q * 13) * np.minimum(1, q / .01) * .6
    put(x, hit(.06, 1500, 7000, 120) + modes(.06, ((1980, .6, 60), (2960, .4, 70))), .09, .9)
    return shot(room(x, .2, .15), 1.5, .3)


@sound(False)
def Drop():
    x = np.zeros(len(T(.5)))
    box = ((286, .7, 13), (455, .8, 14), (731, .7, 16), (1236, .5, 20), (2050, .4, 26), (3120, .2, 34))
    for at, g, r in ((0, 1, 1), (.14, .5, 1.04), (.225, .28, .98)):
        put(x, thump(.36, 230, 78, 40, 20) * 1.4 + hit(.36, 400, 5000, 80) * 2 + modes(.36, tuple((f * r, a, k) for f, a, k in box)), at, g)
    return shot(room(x, .35, .4, 4000), 1.8, .3)


@sound(False)
def Torch():
    x = np.zeros(len(T(.1)))
    put(x, hit(.03, 1800, 8000, 300) + modes(.03, ((2700, .5, 150),)), 0, .7)
    put(x, hit(.07, 900, 6000, 170) * 1.5 + modes(.07, ((1250, .8, 80), (2080, .5, 100))) + thump(.07, 420, 200, 80, 70), .028, 1)
    return shot(x, 1.6, .2)


@sound(False)
def Land():
    x = thump(.4, 200, 54, 32, 14) * 1.9 + hit(.4, 250, 3200, 48) * 2.4
    put(x, hit(.2, 400, 4000, 60) + thump(.2, 160, 80, 40, 30), .035, 1)
    for _ in range(14):
        put(x, hit(.03, 1200, 5500, 200), rg.uniform(.05, .22), rg.uniform(.2, .6))
    return shot(room(x, .35, .35, 3000), 2, .4)


@sound(False)
def RobotStep():
    x = np.zeros(len(T(.35)))
    w = T(.11)
    put(x, np.tanh(2 * sweep(480 + 700 * np.sin(np.pi * w / .11))) * np.sin(np.pi * w / .11) ** .7, 0, .4)
    foot = thump(.25, 230, 46, 32, 13) * 2 + hit(.25, 250, 4500, 60) * 2.6
    foot += modes(.25, ((196, .7, 14), (373, .7, 16), (612, .6, 18), (1015, .5, 24), (1730, .3, 30)))
    put(x, foot, .1, 1)
    return shot(room(x, .3, .25, 3500), 2.4, .25)


@sound(False)
def RobotScan():
    q = T(1); u = q
    f = 520 + 1500 * (.5 - .5 * np.cos(2 * np.pi * u)) + 25 * np.sign(sin(16 * q))
    p = 2 * np.pi * np.cumsum(f) / SR
    x = np.sin(p + 1.2 * np.sin(p * 2)) * (.55 + .45 * sin(32 * q)) * np.minimum(1, np.minimum(q / .01, (1 - q) / .1))
    x += .4 * sin(130 * q) * np.sin(np.pi * q)
    for at in (0, .25, .5, .75):
        put(x, hit(.03, 2000, 8000, 200) + modes(.03, ((2637, .8, 80),)), at, .6)
    return shot(room(x, .3, .4), 1.3, .15)


@sound(False)
def EonGlitch():
    n = len(T(.6)); x = np.zeros(n); i = 0
    while i < n:
        m = min(int(rg.choice([.018, .03, .045, .07]) * SR), n - i)
        w = np.arange(m) / SR; f = rg.choice([185, 277, 554, 740, 1480, 2217])
        s = np.sin(2 * np.pi * f * w + 4 * sin(f * .707 * w))
        x[i:i + m] = crush(s, int(rg.integers(4, 26)), 3) * rg.choice([0, .7, 1, 1])
        i += m
    put(x, hit(.05, 400, 6000, 90) + thump(.05, 300, 90, 40, 40), 0, 1.3)
    return shot(room(x, .2, .25), 1.6, .15)


# ---- Pack and measure ----------------------------------------------------------

def centre(x):
    "Middle of the spectrum in Hz, weighed by octave as an ear would."
    f = np.fft.rfftfreq(len(x), 1 / SR)[1:]
    p = np.abs(np.fft.rfft(x))[1:] ** 2
    return np.exp((np.log(f) * p).sum() / p.sum())


def pulse(x):
    "How deeply the loudness flutters, over 20 ms steps."
    e = np.sqrt((x[:len(x) // 960 * 960].reshape(-1, 960) ** 2).mean(1))
    return e.std() / e.mean()


def seam(x):
    "Where the loop point's step and kink rank among all the others: 100% is the worst."
    step = np.abs(x - np.roll(x, 1))
    kink = np.abs(x - 2 * np.roll(x, 1) + np.roll(x, 2))
    return (step <= step[0]).mean(), (kink <= kink[:2].max()).mean()


def overlap(a, b, slot=0):
    "How much of two sounds' energy sits in the same third-octaves (and slots of time): 0 to 1."
    if slot:
        n, m = int(slot * SR), max(len(a), len(b))
        a, b = (np.pad(x, (0, m - len(x))) / np.sqrt((x ** 2).sum()) for x in (a, b))
        total = 0
        for i in range(0, m, n):
            u, v = a[i:i + n], b[i:i + n]
            eu, ev = (u ** 2).sum(), (v ** 2).sum()
            if min(eu, ev) > 1e-9:
                total += overlap(u, v) * min(eu, ev)
        return total
    edges = 30 * 2 ** (np.arange(29) / 3)
    pa, pb = (np.array([share(x, lo, hi) for lo, hi in zip(edges, edges[1:])]) for x in (a, b))
    return np.minimum(pa / pa.sum(), pb / pb.sum()).sum()


made, pieces, at = {}, [], 0.0
for name, make, kw, loops in SOUNDS:
    rg = np.random.default_rng(zlib.crc32(name.encode()))  # changing one sound leaves the rest alone
    x = made[name] = make(**kw)
    pieces += [x, x[:int(GAP * SR)] if loops else np.zeros(int(GAP * SR))]
    print(f"\t{name} = NumberRange.new({at:.3f}, {at + len(x) / SR:.3f}),")
    at += len(x) / SR + GAP
x = np.concatenate(pieces)
assert np.abs(x).max() < 1 and at <= 200 and len(x) * 2 <= 19e6
with wave.open(f"{out}/pack_world.wav", "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((x * 32767).astype("<i2").tobytes())
print(f"\n{at:.1f} s, {len(x) * 2 / 1e6:.1f} MB")

print("\nname            peak  loudest 200 ms   300-5k  under 300  centre Hz  flutter  rise ms / seam step, kink rank")
for name, _, _, loops in SOUNDS:
    x = made[name]; n = min(len(x), SR // 5)
    s = np.cumsum(np.concatenate([[0], x ** 2]))
    rms = np.sqrt((s[n:] - s[:-n]).max() / n)
    line = f"{name:14} {np.abs(x).max():5.2f}  {20 * np.log10(rms):8.1f} dB   {share(x, 300, 5000):7.0%}  {share(x, 0, 300):7.0%}  {centre(x):8.0f}  {pulse(x):8.2f}"
    if loops:
        line += "  " + " ".join(f"{k:6.1%}" for k in seam(x))
    else:
        line += f"   {np.argmax(np.abs(x) > .6) / 48:7.1f}"
    print(line)
for group in (("PowerHum", "WaterFlow", "SiloBed", "Static"), ("Hum1", "Hum2", "Hum3", "Hum4"), ("Alert", "Taken", "Phase", "Strike", "Klaxon"),
              ("CarWhine", "Jet", "Rumble", "Wind", "WaterFlow")):
    slot = .15 if "Alert" in group else 0  # one-shots differ in time as well
    print(("\nshared in time  " if slot else "\nshared spectrum ") + " ".join(f"{b:>10}" for b in group))
    for a in group:
        print(f"{a:15} " + " ".join(f"{overlap(made[a], made[b], slot):10.2f}" for b in group))
