"""Renders Rogue's sounds from the recipe behind the concept clip's soundtrack.

Usage: /usr/bin/python3 tools/render_audio.py <handoff folder> <output folder>
Needs only numpy. The handoff folder holds EON's voice recordings.
"""
import sys, wave
import numpy as np

SR = 48000
src, out = sys.argv[1], sys.argv[2]
rg = np.random.default_rng(4)
T = lambda d: np.arange(int(d * SR)) / SR
sin = lambda x: np.sin(2 * np.pi * x)
sweep = lambda f: np.sin(2 * np.pi * np.cumsum(f) / SR)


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


def reverb(x, amount, tail=2.6):
    ir = flt(rg.normal(size=int(tail * SR)) * np.exp(-T(tail) * 2.6), "low", 4500)
    ir /= np.sqrt((ir ** 2).sum())
    n = len(x) + len(ir)
    wet = np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)
    return np.pad(x, (0, len(ir))) * (1 - amount * 0.6) + wet * amount * 0.8


def put(track, x, at, g=1.0):
    i = int(at * SR)
    m = min(len(x), len(track) - i)
    if m > 0:
        track[i:i + m] += x[:m] * g


def save(name, x, peak):
    x = np.asarray(x) * peak / np.abs(x).max()
    with wave.open(f"{out}/{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    print(f"{name}: {len(x)/SR:.1f}s rms {20*np.log10(np.sqrt((x**2).mean())):.1f} dB")


def read(name):
    with wave.open(f"{src}/{name}.wav") as w:
        assert w.getframerate() == SR and w.getnchannels() == 1
        x = np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32768
    return x / np.abs(x).max()


# Room hum with fans. Slowing it to 0.845 gives the clip's drop to 49 Hz.
q = T(10)
fan = flt(rg.normal(size=len(q)), "low", 700)
save("hum_loop", sin(58*q) + .5*sin(116*q) + .22*sin(174*q) + .12*sin(290*q) + .22*fan/fan.std(), .6)


def clunk():
    q = T(1.4)
    body = sweep(95*np.exp(-q*9) + 38) * np.exp(-q*5)
    ring = sum(np.sin(2*np.pi*a*q + a)*np.exp(-q*b) for a, b in ((311, 14), (487, 18), (743, 22), (1210, 30))) * .22
    x = body + ring + flt(rg.normal(size=len(q)), "low", 2600)*np.exp(-q*45)*1.4
    w = T(.8)
    put(x, sweep(180*np.exp(-w*3))*np.exp(-w*4), .04, .15)
    return x


save("lights_out", reverb(clunk(), .55), .85)
x = np.zeros(int(1.8*SR)); put(x, clunk(), 0, 1.7); put(x, clunk(), .12, .7)
save("blackout", reverb(x, .55), .95)

# The score. Second 0 is 1:00 on the clock and it cuts dead at 0:03.
L = 57.0
t = T(L)
env = lambda *p: np.interp(t, [a for a, _ in p], [b for _, b in p])
score = np.zeros(len(t)); wet = np.zeros(len(t))
drone = flt(sum(saw(np.full(len(t), f), 9, f) for f in (36.7, 36.95, 73.2, 73.6)), "low", 260)
score += drone * env((0, 0), (4, .45), (15, .6), (45, .9), (L, 1.3)) * .055
b, beats = 15.0, []
while b < L - .1:
    beats.append(b)
    b += 60 / (60 + 60*np.clip((b - 45)/12, 0, 1)**1.2)
for i, b in enumerate(beats):
    u = np.clip((b - 15)/42, 0, 1)
    q = T(.45); put(score, sweep(58 + 50*np.exp(-q*40))*np.exp(-q*9), b, .2 + .18*u)
    gap = (beats[i+1] - b if i + 1 < len(beats) else .5)/2
    q = T(.05); put(score, flt(rg.normal(size=len(q)), "high", 5000)*np.exp(-q*120), b + gap, .03 + .05*u)
    q = T(.22); n0 = (146.8, 146.8, 155.6, 138.6)[i//4 % 4]
    put(wet, flt(saw(np.full(len(q), n0), 10), "low", 500 + 900*u)*np.exp(-q*12)*np.minimum(1, q/.005), b, .04 + .05*u)
slide = env((0, 1), (46, 1), (L, 1.62)); level = env((0, 0), (44, 0), (48, .35), (55, 1), (L, 1.25))
for v in (220, 233.1, 293.7, 311.1, 440):
    vib = 1 + .004*np.sin(2*np.pi*(5 + v/300)*t + v)
    wet += band(saw(v*slide*vib, 10, v), 180, 3200)*level*(.72 + .28*np.sin(2*np.pi*11*t + v))*.026
score = np.tanh((score + reverb(wet, .45)[:len(t)])*1.6)
score[-240:] *= np.linspace(1, 0, 240)
save("score", score, .9)

# One breath for the silence.
q = T(1.6)
save("breath", band(rg.normal(size=len(q)), 700, 3200)*np.sin(np.pi*q/1.6)**2, .5)

# Win: power comes back, then one warm chord.
q = T(6); x = np.zeros(len(q))
x += flt(sum(saw(np.full(len(q), f*(1 + d)), 8, f) for f in (73.4, 146.8, 220, 293.7, 370) for d in (-.001, .001)), "low", 900) \
    * np.minimum(1, q/.8)*np.exp(-np.maximum(0, q - 1.5)*.8)
x /= np.abs(x).max(); put(x, clunk(), 0, .5)
save("win", reverb(x, .5), .85)

# Two notes for a wrong block, from the clip's failed login beep.
x = np.zeros(int(.5*SR))
for f, d, at in ((392, .12, 0), (311, .3, .15)):
    q = T(d); put(x, (sin(f*q) + .25*sin(3*f*q))*np.minimum(1, np.minimum(q/.004, (d - q)/.01)), at)
save("wrong_block", reverb(x, .3, 1.2), .7)

# Distant phone, two rings.
x = np.zeros(int(3*SR))
for at in (0, 1.4):
    q = T(.75)
    r = (sin(440*q) + sin(480*q) + .4*sin(1320*q))*(.6 + .4*np.sign(sin(20*q)))
    put(x, r*np.minimum(1, np.minimum(q/.01, (.75 - q)/.05)), at)
save("phone", reverb(flt(x, "high", 500), .7), .6)


def eon(i):
    "The deep mix: a voice, a lower double, and a whisper made from its shape."
    d1 = read(f"d1_{i}"); m = len(d1)
    d2 = np.pad(read(f"d2_{i}"), (0, m))[:m]
    noise = rg.normal(size=m); whisper = np.zeros(m)
    for lo, hi in ((900, 1500), (1500, 2400), (2400, 3800), (3800, 6000)):
        whisper += band(noise, lo, hi)*np.maximum(flt(np.abs(band(d1, lo, hi)), "low", 30), 0)*3.2
    shape = np.maximum(flt(np.abs(d1), "low", 18), 0)
    x = np.zeros(m + int(.1*SR))
    put(x, band(d1, 70, 7500), .03, .8); put(x, flt(d2, "low", 1400), .036, .34)
    put(x, whisper, 0, .5); put(x, sin(36.7*np.arange(m)/SR)*shape/shape.max(), .03, .16)
    return x


x = np.zeros(int(4.6*SR)); put(x, eon(0), 0); put(x, eon(1), 2.35)
save("eon_front_door", reverb(x, .24), .95)


# MUSIC. Four loops in the score's key, D minor. Everything wraps round the end,
# so each loop is seamless.
def wput(track, x, at, g=1.0):
    np.add.at(track, (int(at * SR) + np.arange(len(x))) % len(track), x * g)


def wreverb(x, amount, tail=3.0):
    ir = flt(rg.normal(size=int(tail * SR)) * np.exp(-T(tail) * 2.2), "low", 4500)
    ir = np.pad(ir / np.sqrt((ir ** 2).sum()), (0, len(x) - len(ir)))
    wet = np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(ir), len(x))
    return x * (1 - amount * .6) + wet * amount * .8


def pad(freqs, d, cut, attack=2.0, release=3.0):
    q = T(d + release)
    x = sum(saw(np.full(len(q), f * (1 + e)), 9, f + e * 900) for f in freqs for e in (-.0025, .0025)) / len(freqs)
    return flt(x, "low", cut) * np.minimum(1, q / attack) * np.minimum(1, (d + release - q) / release)


def bell(f, d=3.5):
    q = T(d)
    return (sin(f*q) + .35*sin(2.01*f*q)*np.exp(-q*3) + .12*sin(5.4*f*q)*np.exp(-q*9)) * np.exp(-q*1.5) * np.minimum(1, q/.004)


def kick(g=50):
    q = T(.5)
    return sweep(48 + 70*np.exp(-q*38)) * np.exp(-q*8)


def tick(decay=120, low=5000):
    q = T(.06)
    return flt(rg.normal(size=len(q)), "high", low) * np.exp(-q*decay)


def pluck(f, cut, d=.24):
    q = T(d)
    return flt(saw(np.full(len(q), f), 12), "low", cut) * np.exp(-q*11) * np.minimum(1, q/.004)


def braam(f):
    q = T(3.2)
    x = sum(saw(np.full(len(q), f*k*(1 + e)), 14, k) for k in (1, 1.5, 2) for e in (-.004, .004))
    return np.tanh(flt(x, "low", 900) * .5) * np.minimum(1, q/.05) * np.exp(-q*1.1)


D, F, G, A, Bb, C, E = 73.4, 87.3, 98.0, 110.0, 58.3, 65.4, 82.4
CHORDS = {"Dm": (D, D*2, F*2, A*2), "Bb": (Bb, Bb*2, D*2, F*2), "Gm": (G/2, G, Bb*2, D*2),
          "A": (A/2, A, E*2, 138.6*1), "F": (F/2, F, A, C*2), "C": (C/2, C*2, E*2, G*2)}


def finish(dry, wet, amount, drive):
    x = dry + wreverb(wet, amount)
    # Phone speakers play almost nothing under 250 Hz, so lift what is above it.
    x = flt(x, "high", 28) + 1.8 * flt(x, "high", 260)
    return np.tanh(x / np.sqrt((x**2).mean()) * drive)


# Watch: the base at rest. Slow chords, a far heartbeat, a few lonely bells.
n = 48 * SR; dry, wet = np.zeros(n), np.zeros(n)
for i, name in enumerate(("Dm", "Bb", "Gm", "A")):
    wput(wet, pad(CHORDS[name], 12, 620, 3.5, 5), i*12, .5)
for b in range(24):
    wput(dry, kick(), b*2, .16)
for at, f in ((3, 440), (4.5, 587.3), (9, 698.5), (15, 466.2), (17, 587.3), (21, 440), (27, 392), (28.5, 466.2), (33, 587.3), (39, 554.4), (41, 440), (45, 329.6)):
    wput(wet, bell(f), at, .16)
watch = finish(dry, wet, .7, .16)

# Mission: moving fast and staying quiet. 100 beats a minute.
n = 48 * SR; dry, wet = np.zeros(n), np.zeros(n); beat = .6
for b in range(80):
    bar = b // 20
    root = (D, D, Bb, G)[bar]
    if b % 4 in (0, 2):
        wput(dry, kick(), b*beat, .5)
    for s in range(2):
        note = root * (1, 1, 2, 1, 1, 1.5, 1, 1.189)[(b*2 + s) % 8]
        wput(dry, pluck(note, 420 + 260*np.sin(np.pi*b/80)), (b + s/2)*beat, .34)
        wput(dry, tick(), (b + s/2)*beat, .05 if s == 0 else .09)
    if b % 8 == 6:
        wput(wet, pluck(root*8, 2400, .5), b*beat, .12); wput(wet, pluck(root*8*1.189, 2400, .5), (b + .75)*beat, .1)
for i, name in enumerate(("Dm", "Dm", "Bb", "Gm")):
    wput(wet, pad(CHORDS[name], 12, 800, 4, 2), i*12, .28)
mission = finish(dry, wet, .45, .2)

# Finale: EON's own room. 120 beats a minute, strings and brass.
n = 48 * SR; dry, wet = np.zeros(n), np.zeros(n); beat = .5
for b in range(96):
    root = (D, D, F, F, Bb, Bb, G, A)[b // 12]
    wput(dry, kick(), b*beat, .62)
    for s in range(4):
        wput(wet, pluck(root*4*(1, 1.189, 1.498, 1.189)[s], 1500 + 900*(b % 24)/24, .16), (b + s/4)*beat, .16)
        wput(dry, tick(90), (b + s/4)*beat, .1 if s == 2 else .045)
    if b % 4 == 2:
        q = T(.3); wput(wet, band(rg.normal(size=len(q)), 180, 3500)*np.exp(-q*14), b*beat, .3)
    if b % 12 == 0:
        wput(wet, braam(root/2 if root > 80 else root), b*beat, .55)
finale = finish(dry, wet, .4, .24)

# Ascent: the launch. It climbs and it hopes. 80 beats a minute.
n = 48 * SR; dry, wet = np.zeros(n), np.zeros(n); beat = .75
for i, name in enumerate(("Bb", "F", "C", "Dm")):
    wput(wet, pad(CHORDS[name], 12, 1100 + 250*i, 3, 3), i*12, .5)
    for s in range(32):
        note = CHORDS[name][1 + (0, 1, 2, 1)[s % 4]] * (4 if s % 8 > 3 else 2)
        wput(wet, pluck(note, 1500 + 40*s, .3), i*12 + s*beat/2, .17)
    for b in range(16):
        if b % 2 == 0:
            wput(dry, kick(), i*12 + b*beat, .3 + .012*b)
for at, f in ((0, 466.2), (6, 587.3), (12, 523.3), (18, 698.5), (24, 659.3), (30, 784), (36, 698.5), (42, 880)):
    wput(wet, bell(f, 5), at, .2)
ascent = finish(dry, wet, .6, .19)


# Roblox limits how many sounds an account may add each month, so the short
# sounds share one file and the music shares another. Each part gets a little of
# its own start after its end, so a loop never catches silence.
def pack(name, parts, gap=.5):
    at, pieces = 0.0, []
    for part, x, loops in parts:
        x = np.asarray(x)
        tail = x[:int(gap*SR)] if loops else np.zeros(int(gap*SR))
        pieces += [x, tail]
        print(f'\t{part} = NumberRange.new({at:.3f}, {at + len(x)/SR:.3f}),')
        at += (len(x) + len(tail)) / SR
    x = np.concatenate(pieces)
    with wave.open(f"{out}/{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


def made(name):
    with wave.open(f"{out}/{name}.wav") as w:
        return np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32768


pack("pack_music", [(k, x / np.abs(x).max() * .85, True) for k, x in
                    (("Watch", watch), ("Mission", mission), ("Finale", finale), ("Ascent", ascent))])
pack("pack_effects", [(k, made(f), f == "hum_loop") for k, f in
                      (("Hum", "hum_loop"), ("Phone", "phone"), ("Breath", "breath"), ("Breaker", "blackout"), ("Win", "win"),
                       ("LightsOut", "lights_out"), ("WrongBlock", "wrong_block"), ("FrontDoor", "eon_front_door"))])
