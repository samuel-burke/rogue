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
