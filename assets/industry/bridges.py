"""The roads that are cut: torn ends, what fell, the engineers' ramp, and the two bridges that still stand."""
from forge import *

# Where the ends of the road are: x across it, y 0 the ground, z out over the gap (BrokenRoad.luau frameOf).
GIRDERS = (-9.6, -3.3, 3.3, 9.6)
def torn(name, seed, longs, hang, bent):
    """longs: how far each plate of the deck still reaches out, from left to right. hang: where one hangs by its iron."""
    rnd = random.Random(seed)
    with prop(name, weight=1.25, place="BrokenRoad.edge: at the middle of the edge, +Z out over the gap"):
        n = len(longs); cuts = [-13 + 26 * i / n + (rnd.uniform(-1.1, 1.1) if 0 < i < n else 0) for i in range(n + 1)]
        lines = []                                        # the cracks between the plates, front ends open
        for i, x in enumerate(cuts):
            reach = max(longs[max(i - 1, 0)], longs[min(i, n - 1)]) + 1
            lines.append(jag((x, -.7), (x + (rnd.uniform(-1, 1) if 0 < i < n else 0), reach), .5 if 0 < i < n else .02, 3, rnd))
        def upto(L, z):
            out = [p for p in L if p.y < z]; a, b = out[-1], next(p for p in L if p.y >= z); return out + [a + (b - a) * ((z - a.y) / (b.y - a.y))]
        for i, long in enumerate(longs):
            L, R_ = upto(lines[i], long * rnd.uniform(.85, 1)), upto(lines[i + 1], long * rnd.uniform(.8, 1))
            front = jag(L[-1], R_[-1], .95, 3, rnd)
            P = L[:-1] + front + R_[:-1][::-1]; torn_ = range(0 if i else len(L) - 1, len(P) - (1 if i < n - 1 else len(R_)))
            sag = 2.2 + long * 1.35 + rnd.uniform(-1, 1.4)
            with at(mv(0, .12, -.6), rx(sag), rz(rnd.uniform(-1.6, 1.6) * (1 if 0 < i < n - 1 else .3)), mv(0, 0, .6)):
                slab("Conc", "Break", P, -1.65, -.24, torn_, rnd, .24, 3, .42)
                # The asphalt broke off further back, in a line of its own.
                f2 = [p + V((rnd.uniform(-.12, .12), -rnd.uniform(.25, 1.3))) for p in front]; f2[0].x, f2[-1].x = front[0].x + .04, front[-1].x - .04
                Q = [p + V((.05, 0)) for p in L if p.y < f2[0].y - .1] + f2 + [p - V((.05, 0)) for p in R_ if p.y < f2[-1].y - .1][::-1]
                slab("Asph", "AsphBreak", Q, -.3, 0, range(len(Q) - 1), rnd, .05, 1, .06, False)
                for k in range(int((cuts[i + 1] - cuts[i]) / 1.05)):
                    x = cuts[i] + .6 + k * 1.05 + rnd.uniform(-.3, .3); z = min((p for p in front), key=lambda p: abs(p.x - x)).y
                    iron("Rust", (x, -.55 if k % 2 else -1.3, z - .15), (rnd.uniform(-.15, .15), rnd.uniform(-.1, .1), 1), rnd.uniform(1.2, 2.9), rnd)
        # Steel under it, cut through and bent down.
        for i, x in enumerate(GIRDERS):
            z = min(6.4, longs[min(int((x + 13) / 26 * n), n - 1)] + (.4, 1.6, .2, 1.1)[(i + seed) % 4]); d = rnd.uniform(.2, .9)
            beam("Girder", I(1.25, 2.1, .18, .16), [(x, -1.72, -.4), (x, -1.85, z * .55), (x + d * .3, -2.05 - d * .3, z * .85), (x + d * .9, -2.4 - d, z + .4)], roll=[0, 0, 7 * (i % 2 * 2 - 1), 22 * (i % 2 * 2 - 1)])
        beam("Girder", I(.7, 1.3), [(-9.5, -2.1, 1.1), (9.5, -2.1, 1.1)])
        # The one that only its iron still holds.
        x, w, h = hang
        with at(mv(x, -1.5, longs[min(int((x + 13) / 26 * n), n - 1)] * .8 + .7), ry(rnd.uniform(-9, 9)), rx(67), rz(rnd.uniform(-7, 7))):
            P = jag((-w / 2, .2), (-w / 2, h), .5, 2, rnd)[:-1] + jag((-w / 2, h), (w / 2, h), .8, 3, rnd)[:-1] + jag((w / 2, h), (w / 2, .2), .5, 2, rnd)[:-1] + jag((w / 2, .2), (-w / 2, .2), .4, 2, rnd)[:-1]
            slab("Conc", "Break", P, -1.35, 0, range(len(P)), rnd, .22, 3, .3)
            for k in range(6): iron("Rust", (-w / 2 + .7 + k * (w - 1.4) / 5, -.5 - .5 * (k % 2), .3), (rnd.uniform(-.2, .2), .5, -1), rnd.uniform(1.3, 2.2), rnd)
            for k in range(4): iron("Rust", (-w / 2 + 1 + k * (w - 2) / 3, -.7, h - .3), (0, 0, 1), rnd.uniform(1, 2.2), rnd)
        # The road behind the edge has come up in plates.
        P = jag((-7.6, -.5), (-6.2, -7.5), .9, 3, rnd)[:-1] + jag((-6.2, -7.5), (6.8, -9.5), 1.3, 4, rnd)[:-1] + jag((6.8, -9.5), (7.7, -.5), .9, 3, rnd)
        slab("Asph", "AsphBreak", [(p.x, min(p.y, -.4)) for p in P], .02, .17, range(len(P) - 1), rnd, .03, 1, .02, False)
        # Rubble on the shoulders, never in the lane.
        for k in range(9):
            s = rnd.uniform(.5, 1.5); side = -1 if k % 2 else 1
            with at(mv(side * rnd.uniform(9.9, 13.2), s * .2, -rnd.uniform(.4, 9)), ry(rnd.uniform(0, 360)), rx(rnd.uniform(-20, 20))): stone("Break", (s * 1.5, s * .8, s * 1.1), rnd, 5, 1, .4)
        # The guard rail, torn off with the bridge.
        for s in (-1, 1):
            b = bent[(s + 1) // 2]
            prof = [(p[0] * -s, p[1]) for p in WLIGHT]
            beam("Rail", prof, [(s * 11.05, 2.0, -18), (s * 11.05, 2.0, -5), (s * 11.05 + b * .1, 1.75, -1.2), (s * 11.05 + b * .5, .7, 1.6), (s * 11.05 + b, -1.3, 3.6), (s * 11.05 + b * 1.25, -3.2, 4.4)], roll=[0, 0, 4 * s, 14 * s, 30 * s, 44 * s])
            for z, tilt in ((-17, 0), (-10.8, 0), (-4.6, 9)):
                with at(mv(s * 11.4, 0, z), rx(tilt)): beam("Rail", [(-.2, -.17), (.2, -.17), (.2, .17), (-.2, .17)], [(0, -.3, 0), (0, 2.45, 0)], (0, 0, 1))
torn("BridgeTornA", 11, (3.4, 6.3, 4.6, 2.7), (8.2, 6.6, 6.8), (1.8, -.9))
torn("BridgeTornB", 23, (5.8, 3.0, 6.6, 3.8), (-7.4, 7.4, 5.6), (-1.3, 1.6))

with prop("BridgeAbutment", place="BrokenRoad.edge, under the torn end: always there", weight=.9):
    # In front of the wall of the cut, which ends at z 1: a shelf for the girders, and piers down into the water.
    xp("Conc", [(.9, -1.7), (.9, -16.5), (2.0, -16.5), (2.0, -4.6), (1.45, -4.6), (1.45, -1.7)], -13.2, 13.2, .08)
    for s in (-1, 1):
        flat("Conc", [q if s > 0 else q[::-1] for q in (
            [(s * 13.2, .15, .95), (s * 13.2, -16.5, .95), (s * 13.2, -16.5, 3.4), (s * 13.2, -5, 3.4), (s * 13.2, .15, 2.3)][::-1],
            [(s * 14.8, .15, .95), (s * 14.8, -16.5, .95), (s * 14.8, -16.5, 3.4), (s * 14.8, -5, 3.4), (s * 14.8, .15, 2.3)],
            [(s * 13.2, -5, 3.4), (s * 14.8, -5, 3.4), (s * 14.8, .15, 2.3), (s * 13.2, .15, 2.3)][::-1],
            [(s * 13.2, -16.5, 3.4), (s * 14.8, -16.5, 3.4), (s * 14.8, -5, 3.4), (s * 13.2, -5, 3.4)][::-1],
            [(s * 13.2, .15, 2.3), (s * 14.8, .15, 2.3), (s * 14.8, .15, .95), (s * 13.2, .15, .95)][::-1])])
    for x in GIRDERS:
        box("Conc", (x, -4.35, 1.75), (2, .55, .75), .06); box("Girder", (x, -3.98, 1.75), (1.3, .2, .6), .02)
        box("Conc", (x, -10.6, 2.2), (1.7, 12, .7), .12)
    for x in (-6.4, 0, 6.4): cyl("Rust", "f", (x, -6.2, 1.9), .26, .7, 8, .03)

with prop("BridgePierBroken", place="BrokenRoad.pit: the middle of the gap, y 0 its broken top"):
    rnd = random.Random(5)
    P = [(-7.4, -1.6), (-7.4, 1.6)] + [(p.x, p.y) for p in jag((4.4, 1.6), (5.9, -1.6), .7, 3, rnd)]
    slab("Conc", "Break", P, -3, -.35, range(2, len(P) - 1), rnd, .3, 3, .5)
    P = jag((-6.4, -1.3), (-6.7, 1.1), .3, 2, rnd)[:-1] + jag((-6.7, 1.1), (3.4, 1.2), .4, 3, rnd)[:-1] + jag((3.4, 1.2), (4.2, -1.3), .4, 2, rnd)[:-1] + jag((4.2, -1.3), (-6.4, -1.3), .4, 3, rnd)[:-1]
    slab("Break", "Break", P, -.5, .35, range(len(P)), rnd, .25, 2, .3)
    for side in (-1, 1):
        solid("Conc", [(x, y, z) for z in (-1.25, 1.25) for x, y in ((side * 1.2, -3), (side * 5.6 if side < 0 else 4.6, -3), (side * 2.2, -5.2), (side * 1.2, -5.2))], .06)
        with at(mv(side * 2.7, -13, 0), rx(-90)): prism("Conc", ngon(1.35, 14), 10.4, .05)
    box("Conc", (0, -8.2, 0), (4.2, 1.6, 1.3), .08); box("Conc", (0, -12.4, 0), (10, 1.6, 4.2), .15)
    for k in range(11): iron("Rust", (-6 + k * .95, .3, rnd.uniform(-1, 1)), (rnd.uniform(-.3, .3), 1, rnd.uniform(-.3, .3)), rnd.uniform(1.2, 2.6), rnd)
    for k in range(5): iron("Rust", (5.0, -.9 - .4 * (k % 3), -1.2 + k * .6), (1, rnd.uniform(-.2, .2), 0), rnd.uniform(1, 2.6), rnd)

with prop("BridgeSpanFallen", place="BrokenRoad.pit: the middle of a span, 20 long along Z, y 0 the middle of the slab"):
    rnd = random.Random(8)
    a, b = jag((-8.6, 9.6), (8.6, 8.4), .95, 4, rnd), jag((8.6, -8.2), (-8.6, -9.8), .95, 4, rnd)
    P = a + b; k = len(a)
    slab("Conc", "Break", P, -.75, .62, [i for i in range(len(P) - 1) if i != k - 1], rnd, .26, 3, .45)
    a2 = [p - V((0, rnd.uniform(.3, 1.6))) for p in a]; b2 = [p + V((0, rnd.uniform(.3, 1.6))) for p in b]
    for L in (a2, b2):
        for p in L: p.x *= .92
    slab("Asph", "AsphBreak", a2 + b2, .55, .86, range(len(P)), rnd, .05, 1, .05, False)
    for s in (-1, 1):
        box("Conc", (s * 8.25, .95, -.3), (.7, .75, 16), .06)
        for z in (-6, -1.5, 3, 6.6): beam("Rail", B(.34, .4), [(s * 8.25, 1.2, z), (s * 8.25 + s * rnd.uniform(-.1, .5), 2.5 + rnd.uniform(-.3, .3), z + rnd.uniform(-.4, .4))], (0, 0, 1))
        beam("Rail", [(p[0] * -s, p[1]) for p in WLIGHT], [(s * 8.0, 2.2, -8.8), (s * 8.05, 2.35, -4), (s * 8.3, 2.0, 0), (s * 8.05, 2.3, 4), (s * 8.6, 2.5, 7.5), (s * 9.6, 3.2, 10)], roll=[8, 0, 9, 0, -8, -30])
    for i, x in enumerate((-6.6, -2.2, 2.2, 6.6)):
        beam("Girder", I(1.25, 2.1, .18, .16), [(x, -.75, -9.4 + i * .5), (x, -.75, 6.4), (x + .4, -.95, 8.3), (x + 1.1, -1.6, 9.9 - (i % 2))], roll=[0, 0, 5, 16])
    for z in (-5, 3): beam("Girder", I(.6, 1.2), [(-6.6, -1.1, z), (6.6, -1.1, z)])
    for L, w in ((a, 1), (b, -1)):
        for k in range(9): p = L[1 + k * (len(L) - 3) // 8]; iron("Rust", (p.x, -.4 + .7 * (k % 2), p.y - w * .1), (0, 0, w), rnd.uniform(1, 2.6), rnd)

for name, seed, size in (("BankRockA", 3, (9.5, 4.6, 5)), ("BankRockB", 9, (9.5, 4.2, 5.4))):
    with prop(name, place="BrokenRoad.bank: where one block of rock was, about its middle", weight=.8):
        rnd = random.Random(seed)
        for k, (x, y, z, s) in enumerate(((-2.9, .1, .1, 1.05), (.4, .35, -.2, 1.2), (3.2, -.05, .2, .95), (-1.4, -1.1, 1.5, .9), (1.9, -1.2, 1.6, .85), (-3.9, -1.3, 1.3, .6))):
            with at(mv(x, y, z), ry(rnd.uniform(0, 360)), rz(rnd.uniform(-18, 18))): stone("Rock", (4.2 * s, 3.4 * s, 3.2 * s), rnd, 8, 2)

# THE RAMP: 16 wide, 6 tall and 24 long about its middle, high at +Z, and the wheels run on the slope itself.
with prop("JumpRamp", weight=1.5, place="BrokenRoad.ramp: on the wedge, pulled to its size"):
    A_ = math.atan2(6, 24); SL = math.hypot(6, 24)
    with at(rx(-math.degrees(A_))):
        for i in range(8):                                 # the deck, in plates a man can carry
            z = -SL / 2 + SL * (i + .5) / 8
            box("Deck", (0, -.12, z), (15.1, .28, SL / 8 - .09), .03)
            for k in (-1, 0, 1): box("DeckBar", (0, .045, z + k * SL / 25), (14.4, .1, .17), 0)
        for s in (-1, 1):
            box("Haz", (s * 7.86, .02, .1), (.62, .56, SL - .5), .05)
            beam("Olive", I(.8, .75, .12, .12), [(s * 7.86, -.26, -SL / 2 + .3), (s * 7.86, -.26, SL / 2 - .1)])
        beam("Olive", I(.7, .75, .12, .12), [(0, -.26, -SL / 2 + .6), (0, -.26, SL / 2 - .2)])
        solid("Steel", [(x, y, z) for x in (-7.4, 7.4) for y, z in ((.05, -SL / 2 + .05), (-.3, -SL / 2 + .05), (-.12, -SL / 2 - .7), (-.18, -SL / 2 - .7))], .02)
        with fine():
            for i in range(8):
                z = -SL / 2 + SL * (i + .5) / 8
                bolts("t", .02, [(x, z + k) for x in (-7.2, -2.4, 2.4, 7.2) for k in (-1.3, 1.3)], .12, "Steel", .06)
    y = lambda z: z * .25
    for s in (-7.86, 0, 7.86):                             # a truss on each side and one in the middle
        beam("Olive", I(.62, .55, .1, .1), [(s, -2.42, -9.4), (s, -2.42, 11.7)])
        zs = (-4.6, -.6, 3.4, 7.4, 11.3)
        for i, z in enumerate(zs):
            strut("Olive", (s, -2.5, z), (s, y(z) - .8, z), .38)
            if i: strut("Olive", (s, -2.45, zs[i - 1] + .1), (s, y(z) - 1.0, z - .1), .26)
        if s:
            for z in zs[1:]:
                k = 1 if s > 0 else -1
                pl("Olive", "r" if s > 0 else "l", s + k * .2, [(z - .55, y(z) - 1.5), (z + .45, y(z) - 1.25), (z + .45, y(z) - .75), (z - .55, y(z) - 1.0)], .06, .015)
                with fine(): bolts("r" if s > 0 else "l", s + k * .26, [(z - .4, y(z) - 1.35), (z + .3, y(z) - 1.15), (z + .3, y(z) - .9), (z - .4, y(z) - 1.07)], .07, "Steel", .05)
        box("Steel", (s, -2.9, 11.2), (1.7, .2, 1.5), .03); box("Steel", (s, -2.9, -4.4), (1.4, .2, 1.4), .03)
    for z in (-.6, 7.4): strut("Olive", (-7.7, y(z) - 1.35, z), (7.7, y(z) - 1.35, z), .4)
    # The high end, which is what they see who come the other way.
    pl("Haz", "f", 11.72, (-8.1, 1.75, 8.1, 2.72), .14, .03)
    pl("Olive", "f", 11.86, (-2.6, 1.9, 2.6, 2.6), .03, .01)
    strut("Olive", (-7.7, 1.45, 11.5), (7.7, 1.45, 11.5), .45)
    for s in (-1, 1): strut("Olive", (s * 7.6, -2.3, 11.5), (s * .3, 1.3, 11.5), .3); strut("Olive", (s * .3, -2.3, 11.35), (s * 7.6, 1.3, 11.35), .3)
    for s in (-1, 1):                                       # a jack each side, a lamp on a stalk
        with at(mv(s * 8.35, 0, 8.6)):
            cyl("Olive", "t", (0, -2.9, 0), .42, 2.7, 10, .04); cyl("Steel", "t", (0, -.2, 0), .24, 1.5, 8, .02); box("Steel", (0, -2.92, 0), (1.3, .16, 1.3), .02)
        tube("Rust", [(s * 8.35, -.7, 8.9), (s * 8.5, -1.5, 9.6), (s * 8.1, -2.2, 10.6), (s * 7.9, -1.9, 11.4)], .07, 5, .5, 2)
        with at(mv(s * 8.25, 3.0, 11.55)):
            box("Olive", (0, .05, 0), (.62, .5, .62), .05); cyl("Glow", "t", (0, .3, 0), .24, .42, 10, .08); cyl("Steel", "t", (0, .7, 0), .29, .08, 10, .02)
            for a in range(4): q = PI / 2 * a + PI / 4; strut("Steel", (.28 * math.cos(q), .28, .28 * math.sin(q)), (.28 * math.cos(q), .74, .28 * math.sin(q)), .05)

# WHAT STILL STANDS
with prop("BridgeSpan", place="SortieSites.buildBridge: on the deck, along Z, the road at y 0; gone when EON blows it"):
    with again([mv(0, 0, z) for z in (-21, -7, 7, 21)]):
        box("Asph", (0, -.2, 0), (17.4, .4, 14), 0); box("Conc", (0, -.95, 0), (18.6, 1.1, 14), 0)
        for s in (-1, 1):
            box("Conc", (s * 9.0, -.1, 0), (.7, 1.1, 14), .06)
            for z in (-5, 0, 5): box("Rail", (s * 9.0, .62, z), (.36, .5, .36), .03)
        for x in (-6.9, -2.3, 2.3, 6.9):
            beam("Girder", I(1.3, 2.4, .2, .16), [(x, -1.5, -7), (x, -1.5, 7)], caps=False)
            for z in (-4.7, 0, 4.7):
                for s in (-1, 1): box("Girder", (x + s * .34, -2.7, z), (.5, 2, .1), 0)
        for z in (-7, 0): strut("Girder", (-6.9, -2.6, z + .3), (6.9, -2.6, z + .3), .5, .9)
with prop("BridgePier", place="Country.buildMillBridge and the plant's bridge: y 0 the ground, 14 along Z", weight=.8):
    box("Conc", (0, -2.4, 0), (4.6, 1.8, 15), .14)
    solid("Conc", [(x, y, z) for x, y, z0 in ((1.5, -3.3, 7), (1.5, -5, 5.4)) for x in (-x, x) for z in (-z0, z0)], .08)
    with at(mv(0, -16.2, 0), rx(-90)): prism("Conc", Round([(1.25 * math.cos(a) * 1.0, 1.25 * math.sin(a) + (3.9 if math.sin(a) > 0 else -3.9)) for a in [PI * k / 8 for k in range(9)] + [PI + PI * k / 8 for k in range(9)]]), 11.4, .02)
    box("Conc", (0, -14.6, 0), (4.4, 1.8, 13), .2)
    for z in (-5, 0, 5): box("Girder", (0, -1.45, z), (2.4, .2, 1.4), .03)
