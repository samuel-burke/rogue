"""The guns as they are heard in the game: the times of client/Sidearm.luau and
client/LegendaryShots.luau, for tools/cut_guns.py."""
import os
import re
import numpy as np

SR = 48000
GAP = {"Vesper": .21, "Halberd": .10, "Breakwater": .95, "Sidearm": .21, "Rifle": .10, "Shotgun": .95}
RELOAD = {"Vesper": 1.45, "Halberd": 2.3, "Sidearm": 1.45, "Rifle": 2.3}
TAIL_EVERY, TAIL_OUT = .28, .25
LEVEL = {k: float(v) for k, v in re.findall(r"(\w+) = ([\d.]+)", re.search(r"local LEVEL.*= (\{.*\})", open("src/client/LegendaryShots.luau").read())[1])}


class Line:
    def __init__(self, g, d): self.g, self.y, self.at, self.turn, self.tail = g, np.zeros((int(d * SR), 2)), .2, 0, None
    def put(self, name, at, k=1.):
        x = self.g.parts[name] * k * (LEVEL[self.g.name] * 10 ** (-4 / 20) if name[:4] in ("Shot", "Last", "Insi", "Outs") else LEVEL["Hand"] * 10 ** (-9 / 20)); i = int(at * SR); e = min(len(self.y), i + len(x)); self.y[i:e] += x[:e - i]; return i, x
    def shot(self, at, out=False, last=False):
        shots = [p for p in self.g.parts if p.startswith("Shot")]; self.put("Last" if last else shots[self.turn % len(shots)], at, .94 + .06 * ((self.turn * 7) % 3) / 2); self.turn += 1
        if self.tail is None or at - self.tail[0] >= TAIL_EVERY:
            if self.tail:                                                            # the one before makes room
                i, x = self.tail[1]; a = int(at * SR) - i
                if 0 < a < len(x): w = np.ones(len(x)); m = int(TAIL_OUT * SR); w[a:a + m] = np.linspace(1, 0, m)[:len(x) - a]; w[a + m:] = 0; e = min(len(self.y), i + len(x)); self.y[i:e] -= (x * (1 - w)[:, None])[:e - i]
            self.tail = (at, self.put("Outside" if out else "Inside", at + .004))
    def rest(self, s): self.at += s; self.tail = None


def play(guns, out):
    os.makedirs(out, exist_ok=True)
    from cut_guns import save
    for g in guns:
        L = Line(g, 40); name, gap = g.name, GAP[g.name]; pump = "PumpBack" in g.parts; marks = []
        def mark(s): marks.append((round(L.at, 1), s))
        def fire(k, outside=False, last=False, every=gap):
            for i in range(k):
                L.shot(L.at, outside, last and i == k - 1)
                if pump: L.put("PumpBack", L.at + .22); L.put("PumpHome", L.at + .42)
                L.at += every
        mark("drawn"); L.put("Draw", L.at); L.rest(1.1)
        mark("one shot inside"); fire(1); L.rest(2.0)
        mark("one shot outside"); fire(1, True); L.rest(2.6)
        mark("fast"); fire({.21: 6, .10: 14, .95: 3}[gap]); L.rest(1.9)
        mark("the last round, and then empty"); fire(3 if not pump else 1, False, True); L.rest(1.3); L.put("Dry", L.at); L.rest(.9)
        mark("loading it")
        if pump:
            for i in range(5): L.at += .46; L.put(f"Shell{i % 3 + 1}", L.at)
            L.at += .46; L.put("ShellFull", L.at); L.rest(1.2)
        else: L.put("MagOut", L.at); L.put("MagIn", L.at + .72); L.put("Rack", L.at + RELOAD[name] - .14); L.rest(RELOAD[name] + .7)
        mark("one more"); fire(1); L.rest(2.0)
        y = L.y[:int(L.at * SR)]; over = np.abs(y).max(); save(f"{out}/{name}.wav", y * 1.8); print(name, "peak", round(float(over), 2), marks)
