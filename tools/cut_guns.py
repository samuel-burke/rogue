"""The sounds of the guns, cut from real recordings.

    python3 tools/cut_guns.py RECORDINGS audio [DEMO]

RECORDINGS is the folder with the libraries that docs/SOUND_CREDITS.md lists. Writes one file a gun, with a
silence between the pieces: audio/legend_<name>.wav for the legendary ones and audio/gun_<kind>.wav for the
plain ones, and src/shared/LegendaryCuts.luau. Nothing in here makes a sound: it cuts, layers, equalizes,
limits, and lets a recording come back from the walls of a room. There are two choices of gun for each shot.
Samuel, by ear, Jan 1: B for the new guns, A for the ones the game had.
"""
import functools, os, subprocess, sys, wave
import numpy as np

SR = 48000
ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
LIB, RF, DS = "free-firearm-library/", "restrained-firearms-soundpack/Restrained Freedom - ", "dailysounds/DailySounds_"
PISTOL, SHOTGUN = "zer0_sol-handgun/reload.wav", "zer0_sol-shotgun/"


@functools.lru_cache(None)
def load(name):
    b = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(ROOT, name), "-ac", "2", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(b, "<f4").reshape(-1, 2).astype(float)


def n(s): return int(round(s * SR))
def db(x): return 10 ** (x / 20)
def fade(x, a, b):
    x = x.copy(); a, b = min(n(a), len(x)), min(n(b), len(x))
    if a: x[:a] *= np.linspace(0, 1, a)[:, None]
    if b: x[-b:] *= (np.cos(np.linspace(0, np.pi, b)) * .5 + .5)[:, None]
    return x
def speed(x, r):
    "As a tape: faster is higher."
    t = np.arange(int(len(x) / r)) * r; return np.stack([np.interp(t, np.arange(len(x)), x[:, c]) for c in (0, 1)], 1)
def eq(x, *points):
    "Gain in dB at each frequency, a straight line between them on a log scale."
    m = 2 << int(np.ceil(np.log2(len(x) + 4800))); f = np.fft.rfftfreq(m, 1 / SR); fs, gs = zip(*points)
    return np.fft.irfft(np.fft.rfft(x, m, axis=0) * db(np.interp(np.log10(np.maximum(f, 5)), np.log10(fs), gs))[:, None], m, axis=0)[:len(x)]
def unit(x, peak=1.): return x * peak / np.abs(x).max()
def press(x, by):
    "Brings the peaks down by so many dB, with a limiter that looks 1 ms ahead."
    x = unit(x) * db(by); need = np.minimum(1, 1 / np.maximum(np.abs(x).max(1), 1e-9)); w = n(.001)
    need = np.lib.stride_tricks.sliding_window_view(np.pad(need, (w, w), constant_values=1), 2 * w + 1).min(1); k = np.exp(-1 / (.030 * SR)); g = np.empty(len(need)); v = 1.
    for i, a in enumerate(need): v = a if a < v else 1 - (1 - v) * k if 1 - (1 - v) * k < a else a; g[i] = v
    g = np.convolve(np.pad(g, (w // 2, w // 2), mode="edge"), np.ones(w // 2 * 2 + 1) / (w // 2 * 2 + 1), "valid"); y = x * g[:, None]; return unit(y)
def onset(name, near):
    "Where the shot near this time begins, to the sample."
    x = np.abs(load(name)).max(1); a = n(near - .03); s = x[a:n(near + .05)]; return a + int(np.argmax(s > s.max() * .12))
def shot(name, near, long): i = onset(LIB + name, near); return load(LIB + name)[i - n(.0015):i + n(long)]
def cut(name, a, b, out=.03): return fade(load(name)[n(a):n(b)], .002, out)
def mix(long, *layers):
    y = np.zeros((n(long), 2))
    for x, at, gain in layers: i = n(at); e = min(len(y), i + len(x)); y[i:e] += x[:e - i] * db(gain)
    return y
def room(x, size, far, soft, long):
    "The recording itself, back from the walls, the floor and the ceiling: a mirror of it behind each."
    y = np.zeros((n(long), 2)); src = np.array(size) * (.42, .5, .35); ear = src + (.5, -.8, .2); R = range(-9, 10); hit = {}
    for i in R:
        for j in R:
            for k in range(-6, 7):
                if i or j or k:
                    p = np.array([i * size[0] + (src[0] if i % 2 == 0 else size[0] - src[0]), j * size[1] + (src[1] if j % 2 == 0 else size[1] - src[1]), k * size[2] + (src[2] if k % 2 == 0 else size[2] - src[2])]) - ear
                    r = np.linalg.norm(p); o = abs(i) + abs(j) + abs(k); hit.setdefault(min(o, 14), []).append((r / 343, soft ** o * far / (far + r), .5 + .4 * p[0] / r))
    for o, list_ in hit.items():
        h = np.zeros((n(long), 2))
        for t, g, pan in list_:
            if n(t) < len(h): h[n(t)] += (g * (1 - pan) * 2, g * pan * 2)
        m = 2 << int(np.ceil(np.log2(n(long) + len(x)))); d = np.fft.irfft(np.fft.rfft(eq(x, (12, -60), (30, -12), (90, -3), (200, 0), (1000, -.35 * o), (4000, -1.3 * o), (12000, -3.5 * o)), m, axis=0) * np.fft.rfft(h, m, axis=0), m, axis=0)[:n(long)]; y += d
    return fade(y, 0, long * .5)


def close(x, hold, fall, gain):
    """The shot by itself: what the field sends back a tenth of a second later would be a second bang once
    it is limited, so it is turned down here and has a piece of its own (Outside). The ground and what stands
    next to it, back within some hundredths, give it weight."""
    t = np.arange(len(x)) / SR; y = x * np.exp(-np.maximum(0, t - hold) / fall)[:, None]; return y + unit(room(y[:n(.06)], (3.1, 4.3, 2.6), 3, .6, len(x) / SR), np.abs(y).max() * db(gain))


class Gun:
    def __init__(self, name, made): self.name, self.made, self.parts = name, made, {}
    def add(self, name, x, peak): self.parts[name] = unit(x, peak)


def vesper(pick):
    # No suppressed shot was to be had. A pistol with the top taken off is the nearest that is real.
    file, mid, takes, far, made = ("R_35P.wav", "R_30P.wav", (.48, 4.48), (.45, 3.87), "Ruger Mark III, .22") if pick == "A" else ("X_39P.wav", "X_31P.wav", (1.40, 6.44, 10.66), (1.08, 5.24), "Walther PPQ, 9 mm")
    g = Gun("Vesper", made); dull = ((20, -30), (45, -6), (90, 3), (220, 4), (700, 0), (1500, -7), (3500, -15), (9000, -24), (18000, -34))
    bolt = lambda r: eq(speed(cut(PISTOL, 1.178, 1.34), r), (150, -14), (600, -3), (2500, 2), (9000, 3))
    for i in range(4):
        near, back = unit(shot(file, takes[i % len(takes)], .42)), unit(shot(mid, far[i % 2], .42)); r = (1, 1.012, .985, 1.02)[i]
        x = press(speed(close(eq(mix(.42, (near, 0, 0), (back, 0, -7)), *dull), .05, .035, -10), r), 13)
        g.add(f"Shot{i + 1}", fade(mix(.42, (x, 0, 0), (unit(bolt(1.15 * r)), .030, -11)), 0, .3), .62)
    x = press(close(eq(mix(.42, (unit(shot(file, takes[0], .42)), 0, 0), (unit(shot(mid, far[0], .42)), 0, -7)), *dull), .05, .035, -10), 13); g.add("Last", fade(mix(.42, (x, 0, 0), (unit(eq(cut(PISTOL, 1.03, 1.17), (150, -12), (3000, 2))), .026, -8)), 0, .28), .62)
    g.add("Inside", room(g.parts["Shot1"][:n(.12)], (7, 11, 3.4), 4, .74, .8), .15); g.add("Outside", fade(press(eq(shot(mid, far[1], .9)[n(.05):], *dull), 8), .05, .5), .07)
    g.add("Far", fade(press(eq(shot(mid, far[0], 1.2), *dull), 6), 0, .7), .8)
    g.add("Dry", cut(RF + "Colt Python - Trigger Single Action-001.wav", 0, .16), .49); g.add("MagOut", eq(cut(PISTOL, .085, .30), (80, -12), (400, 0), (3000, 3)), .55)
    g.add("MagIn", cut(PISTOL, .565, .87, .08), .72); g.add("Rack", cut(PISTOL, 1.025, 1.46, .12), .8); g.add("Draw", cut(PISTOL, 1.175, 1.46, .14), .45)
    return g


def halberd(pick):
    near, takes, mid, far, made = ("C_28P.wav", (.61, 3.25, 6.02, 9.15), "C_31P.wav", (.33, 4.40), "AK-47, with a Springfield 1917 in .30-06 under it") if pick == "A" else ("M_21P.wav", (1.03, 5.01, 9.15, 14.13), "M_26P.wav", (1.13, 6.10, 10.74), "Mosin Nagant, with a Tikka T3 in .30-06 under it")
    low, at = ("B_24P.wav", (1.30, 6.73)) if pick == "A" else ("W_29P.wav", (.57, 5.66)); g = Gun("Halberd", made); tone = ((20, -30), (38, -5), (75, 4), (250, 2), (900, 0), (4000, -1), (12000, -3))
    steel = lambda r: eq(speed(cut(DS + "Rifle_Cocking.wav", .445, .66), r), (100, -10), (400, 0), (3000, 1))
    def body(i, r): return press(speed(close(eq(mix(.6, (unit(shot(near, takes[i], .6)), 0, 0), (unit(shot(mid, far[i % len(far)], .6)), 0, -5), (eq(unit(shot(low, at[i % 2], .6)), (200, 0), (1200, -12)), 0, -3)), *tone), .05, .06, -8), r), 13)
    for i in range(4): r = (.97, .958, .98, .965)[i]; g.add(f"Shot{i + 1}", fade(mix(.6, (body(i, r), 0, 0), (unit(steel(.92 * r)), .034, -13)), 0, .4), .86)
    g.add("Last", fade(mix(.6, (body(0, .97), 0, 0), (unit(cut(RF + "Tikka T3 - Open bolt and Eject (No Cock)-002.wav", .48, .72)), .045, -9)), 0, .25), .86)
    g.add("Inside", room(g.parts["Shot1"][:n(.15)], (9, 16, 4.2), 5, .8, 1.6), .30); g.add("Outside", fade(press(eq(shot(mid, far[1], 2.1)[n(.09):], *tone), 9), .06, 1.3), .24)
    g.add("Far", fade(press(shot(mid, far[0], 1.3), 5), 0, .8), .8); g.add("Dry", cut(RF + "Tikka T3 - Hammer on Empty Chamber-001.wav", 0, .16), .46)
    g.add("MagOut", speed(cut(RF + "Tikka T3 - Magazine Eject-001.wav", 0, .36), .94), .55); g.add("MagIn", speed(cut(RF + "Tikka T3 - Magazine Insert-001.wav", .57, .95, .1), .94), .72)
    g.add("Rack", speed(cut(DS + "Rifle_Cocking.wav", .2, .72, .15), .96), .81); g.add("Draw", speed(cut(RF + "Tikka T3 - Load Round While Closing Bolt-003.wav", .1, .45, .1), .96), .45)
    return g


def even(x, way, most=14, w=.022):
    "One bang, not two: rides the level of the recording so that it falls once and smoothly, along `way`."
    k = n(.002); m = len(x) // k; p = (x[:m * k] ** 2).mean(1).reshape(m, k).mean(1); h = np.hanning(int(w / .002) | 1); h /= h.sum()
    e = 10 * np.log10(np.convolve(np.pad(p, len(h) // 2, mode="edge"), h, "valid") + 1e-12); i = int(e[:9].argmax()); t = np.arange(m) * .002 - i * .002
    g = np.clip(np.interp(np.maximum(t, 0), *zip(*way)) + e[i] - e, -24, most); g[:i + 3] = 0; h = np.hanning(13); h /= h.sum(); g = np.convolve(np.pad(g, 6, mode="edge"), h, "valid")
    return x[:m * k] * db(np.interp(np.arange(m * k) / k, np.arange(m), g))[:, None]


def breakwater(pick):
    """Samuel, Jan 1: "The shotgun sounds need to be shotguns." These were cut like the rifles, over in 50 ms and with
    a rifle's low end. Now only shotguns are in them. By ear, out of three for each: the shot from a clay range for
    the old gun, and for the new one all of it slowed down, with the field rolling after it."""
    L = 2.2; old = pick == "A"; pump, rack = DS + "Shotgun_Pump.wav", SHOTGUN + "Rack.mp3"
    near, takes, mid, far, clay = ("O_21P.wav", (.43, 3.46), "O_17P.wav", (.69, 3.70), "2854") if old else ("K_22P.wav", (.84, 7.44), "N_26P.wav", (.78, 4.57), "2853")
    g = Gun("Breakwater", "Benelli Nova and a clay range, 12 gauge" if old else "Winchester Model 12, Mossberg 190, Benelli Nova and a clay range, 12 gauge, slowed down")
    low = lambda x: eq(x, (20, -24), (35, -4), (60, 4), (120, 5), (250, 2), (600, -1), (2000, -3), (6000, -6), (14000, -12))
    def one(name, at): x = shot(name, at, L); return unit(np.pad(x, ((0, n(L) - len(x) + n(.0115)), (0, 0))))
    def range_():
        x = load(f"bigsoundbank/bsb{clay}.wav"); a = np.abs(x).max(1); x = x[max(0, int(np.argmax(a > a.max() * .12)) - n(.0015)):]; x = fade(x[:np.where(np.abs(x).max(1) > 1e-5)[0][-1]], 0, .25)
        return unit(np.pad(x, ((0, max(0, n(L) - len(x))), (0, 0)))[:n(L)])
    def wide(x):        # one microphone: what comes back from the ground gets to each ear a little later
        y = x.copy(); y[n(.011):, 0] += db(-5) * x[:-n(.011), 0]; y[n(.017):, 1] += db(-5) * x[:-n(.017), 1]; return y
    def whole(i, r):
        a, b, c = one(near, takes[i % 2]), one(mid, far[i % 2]), range_()
        if old:
            x = mix(L, (unit(press(wide(c), 15)), 0, 0), (a, 0, -7), (unit(press(low(b), 10)), .004, -13)); x = speed(press(eq(x, (20, -30), (40, -2), (70, 3), (150, 2), (500, 0), (3000, 1), (8000, 0)), 5), r)
            way = ((0, 0), (.04, -7), (.12, -10.5), (.30, -20), (.60, -30), (1.1, -41), (2.2, -60))
        else:
            x = mix(L, (unit(press(wide(low(c)), 17)), 0, 0), (a, 0, -5), (unit(press(low(b), 18)), .006, -5), (unit(press(low(one("O_17P.wav", (.69, 3.70)[i % 2])), 16)), .018, -7))
            x = speed(press(eq(x, (20, -30), (32, -2), (60, 6), (110, 4), (300, 4), (700, 4), (1500, 1), (5000, -2), (12000, -7)), 8), .752 * r)
            way = ((0, 0), (.05, -4), (.16, -8), (.35, -14), (.80, -23), (1.5, -34), (2.2, -46))
        return unit(fade(even(x[:n(L)], way), 0, .7))
    # A shot and its Outside are the two halves of one recording: together they are what he picked.
    def split(x): t = np.arange(len(x)) / SR; w = (np.cos(np.pi * np.clip((t - .10) / .55, 0, 1)) * .5 + .5)[:, None]; return (x * w)[:n(.95)], x * (1 - w)
    for i, r in enumerate((1, .985, .97)): g.add(f"Shot{i + 1}", split(whole(i, r))[0], .96)
    g.add("Last", split(whole(1, .975))[0], .96); g.add("Inside", room(g.parts["Shot1"][:n(.22)], (11, 19, 5), 6, .83, 2.1), .40)
    a, b = split(whole(0, 1)); b = b[:n(2)]; g.add("Outside", fade(b, 0, .2), .96 * np.abs(b).max() / np.abs(a).max())
    g.add("Far", fade(eq(whole(1, .96), (1500, 0), (5000, -5), (14000, -14))[:n(1.4)], 0, .8), .85)
    heavy = ((60, -10), (150, 5), (700, 3), (3000, 1), (10000, -4)); parts = (cut(pump, 0, .335, .08), cut(pump, .34, .72, .16)) if old else (cut(rack, .60, .825, .05), cut(rack, .825, 1.12, .15))
    g.add("PumpBack", eq(parts[0], *heavy), .8); g.add("PumpHome", eq(parts[1], *heavy), .9)
    g.add("Dry", speed(cut(RF + "Tikka T3 - Hammer on Empty Chamber-003.wav", 0, .16), .85), .48); g.add("Draw", speed(cut(pump, .34, .72, .2), .95), .42)
    first, more = SHOTGUN + "First Shell.mp3", SHOTGUN + "Subsequent Shells.mp3"
    g.add("Shell1", cut(first, .63, .93, .1), .5); g.add("Shell2", cut(more, 1.015, 1.31, .1), .5); g.add("Shell3", cut(more, .67, .99, .08), .5); g.add("ShellFull", cut(first, .49, .93, .1), .6)
    return g


# OUT -----------------------------------------------------------------------------------------

def save(path, x):
    with wave.open(path, "wb") as f: f.setparams((2, 2, SR, 0, "NONE", "")); f.writeframes((np.clip(x, -1, 1) * 32767).round().astype("<i2").tobytes())


if __name__ == "__main__":
    guns, lines = [vesper("B"), halberd("B"), breakwater("B")], []; os.makedirs(sys.argv[2], exist_ok=True)
    for kind, made in (("Sidearm", vesper), ("Rifle", halberd), ("Shotgun", breakwater)): g = made("A"); g.name = kind; guns.append(g)
    for g in guns:
        at, whole = .1, [np.zeros((n(.1), 2))]; lines.append(f"\t{g.name} = {{\n")
        for name, x in g.parts.items(): d = len(x) / SR; lines.append(f"\t\t{name} = {{ {at:.3f}, {at + d:.3f}, {np.abs(x).max():.2f} }},\n"); whole += [x, np.zeros((n(.12), 2))]; at += n(.12) / SR + d
        lines.append("\t},\n"); save(f"{sys.argv[2]}/{'gun' if g.name in ('Sidearm', 'Rifle', 'Shotgun') else 'legend'}_{g.name.lower()}.wav", np.concatenate(whole)); print(g.name, g.made, round(at, 1), "s")
    with open("src/shared/LegendaryCuts.luau", "w") as f: f.write("--!strict\n-- Written by tools/cut_guns.py, with audio/legend_*.wav and audio/gun_*.wav. Where each piece of a gun's file begins\n-- and ends, in seconds, and its loudest point.\n\nlocal CUTS: { [string]: { [string]: { number } } } = {\n" + "".join(lines) + "}\n\nreturn CUTS\n")
    if len(sys.argv) > 3: from cut_guns_demo import play; play(guns, sys.argv[3])
