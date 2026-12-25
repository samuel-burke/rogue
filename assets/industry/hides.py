"""What stands round the bays EON hides in (server/HideSites.luau): each hideout's own landmark.
The windows that turn red are Parts of the game: nothing here covers them. Front to -Z."""
from forge import *
R4 = [ry(90 * k) for k in range(4)]

def planks(layer, x0, x1, y0, y1, z, seed, wide=.85, t=.1, skip=()):
    """Upright boards on a face to -Z, each a bit different."""
    rnd = random.Random(seed); n = max(1, round((x1 - x0) / wide)); w = (x1 - x0) / n
    for k in range(n):
        a, b = x0 + k * w + .02, x0 + (k + 1) * w - .02
        pl(layer, "b", z, (a, y0 + rnd.uniform(0, .05), b, y1 - rnd.uniform(0, .05)), t + rnd.uniform(0, .04), .02)
def rail(layer, x0, x1, y, z, tall=1.7, step=2.4, w=.18):
    n = max(1, round((x1 - x0) / step))
    for k in range(n + 1): box(layer, (x0 + (x1 - x0) * k / n, y + tall / 2, z), (w, tall, w), .02)
    for h in (tall, tall * .55): box(layer, ((x0 + x1) / 2, y + h, z), (x1 - x0 + w, w, w * .8), .02)

with prop("TimberBlind", weight=1.1, place="HideSites: a wall of boards, a bay 7 wide and 9 tall, .3 out from the wall at z 0"):
    pl("Hollow", "b", 0, (-3.5, 0, 3.5, 9), .14, 0)
    planks("Wood", -3.5, 3.5, .3, 9, -.12, 4, 1.0, .1)
    for x in (-3.42, -1.17, 1.17, 3.42): pl("Wood", "b", -.2, (x - .09, .5, x + .09, 9), .12, .02)
    pl("Conc", "b", 0, (-3.5, 0, 3.5, .5), .36, .05); pl("Wood", "b", -.2, (-3.5, 4.3, 3.5, 4.7), .1, .02)
    with fine():
        for k in range(14):
            for y in (.8, 4.5, 8.6): cyl("Rust", "b", (-3.25 + k * .5, y, -.3), .03, .03, 6)

with prop("HideClock", weight=1.2, place="HideSites Hall: the clock, 6.2 across, about its middle, on a wall at z 0. It shows the wrong time"):
    cyl("Stone", "b", (0, 0, 0), 3.1, .3, 28, .05); cyl("White", "b", (0, 0, -.3), 2.6, .04, 28, .01)
    for k in range(12):
        a = PI * 2 * k / 12; s, c = math.sin(a), math.cos(a); big = k % 3 == 0; r0, r1, w = (1.75, 2.4, .13) if big else (2.05, 2.4, .07)
        pl("Dark", "b", -.34, [(s * r0 - c * w, c * r0 + s * w), (s * r0 + c * w, c * r0 - s * w), (s * r1 + c * w, c * r1 - s * w), (s * r1 - c * w, c * r1 + s * w)], .04, 0)
    def hand(deg, long, w):
        a = D(deg); s, c = math.sin(a), math.cos(a)
        pl("Dark", "b", -.42, [(-s * .5 - c * w, -c * .5 + s * w), (-s * .5 + c * w, -c * .5 - s * w), (s * long, c * long)], .06, .01)
    hand(4, 2.2, .14); hand(118, 1.5, .2); cyl("Steel", "b", (0, 0, -.36), .24, .16, 12)

with prop("HideClockTop", weight=1.7, place="HideSites Hall: the top of the clock tower. y 0 is the head of its brick, 27 up. 8.8 across, 7 tall"):
    box("Stone", (0, .2, 0), (8.4, .4, 8.4), .06); box("Stone", (0, .7, 0), (8.9, .6, 8.9), .1)
    with again(R4):
        for k in range(7): box("Stone", (-3.6 + k * 1.2, .1, -4.2), (.5, .5, .5), .05)
        # A corner pier, and the arch of an opening. What is behind the slats is the game's.
        box("Stone", (-2.75, 3.6, -2.75), (1.1, 5.2, 1.1), .06); box("Stone", (-2.75, 1.4, -2.75), (1.4, .8, 1.4), .06); box("Stone", (-2.75, 5.7, -2.75), (1.4, .4, 1.4), .06)
        pl("Stone", "b", -2.7, (-2.3, 1, 2.3, 1.8), .4, .04); pl("Stone", "b", -2.7, [(-2.3, 6.1), (-2.3, 5.2), (-1.5, 5.2), (-1.0, 5.55), (0, 5.75), (1.0, 5.55), (1.5, 5.2), (2.3, 5.2), (2.3, 6.1)], .4, .04)
        for s in (-1, 1): pl("Stone", "b", -2.7, (s * 1.9 - .4, 1.8, s * 1.9 + .4, 5.2), .3, .03)
        for y in (2.5, 3.3, 4.1, 4.9): box("Dark", (0, y, -3.42), (3.1, .1, .22), .01)
        flat("RoofTin", [((-4.1, 6.5, -4.1), (0, 7.5, 0), (4.1, 6.5, -4.1))]); beam("RoofTin", B(.2, .2), [(-4.0, 6.55, -4.0), (0, 7.55, 0)])
    box("Stone", (0, 6.3, 0), (8.2, .45, 8.2), .08)

with prop("HideLookout", weight=2.0, place="HideSites Lookout: a fire lookout, 12 across and 41 tall, from the ground. The glass is 8 by 8, from y 36.2 to 39.4"):
    H = 33
    with again(R4):
        strut("Wood", (-4.6, 0, -4.6), (-3.4, H, -3.4), .8); box("Conc", (-4.6, .3, -4.6), (1.9, .9, 1.9), .08)
    with again(R4):
        for y0, y1 in ((1, 11.5), (11.5, 22), (22, 32)):
            e = lambda y: 4.6 - 1.2 * y / H
            strut("Wood", (-e(y0), y0, -e(y0) - .3), (e(y1), y1, -e(y1) - .3), .32); strut("Wood", (e(y0), y0, -e(y0) + .15), (-e(y1), y1, -e(y1) + .15), .32)
            strut("Wood", (-e(y1) - .4, y1, -e(y1) - .1), (e(y1) + .4, y1, -e(y1) - .1), .5)
            for s in (-1, 1): box("Steel", (s * e(y1), y1, -e(y1) - .42), (.7, .9, .06), .01)
    for k in range(5): box("Wood", (-4.8 + k * 2.4, H - .3, 0), (.4, .6, 11.6), .03)
    rnd = random.Random(2)
    with again([mv(0, 0, 0), ry(180)]):
        for k in range(6): box("Wood", (0, H + .15, -5.5 + k * 1.0), (12 + rnd.uniform(-.1, .1), .24, .95), .02)
    with again(R4):
        rail("Wood", -5.8, 5.8, H + .27, -5.8)
        planks("Wood", -4.2, 4.2, H + .3, 36.1, -4.1, 8, .84, .1)
        box("Wood", (0, 36.2, -4.22), (8.8, .22, .5), .03); box("Wood", (0, 39.4, -4.15), (8.8, .4, .4), .03)
        for x in (-4.1, -2.05, 0, 2.05): box("Wood", (x, 37.8, -4.12), (.26, 3.2, .26), .02)
        box("Wood", (1.0, 37.8, -4.1), (.1, 3.2, .12), 0); box("Wood", (-1.0, 37.8, -4.1), (.1, 3.2, .12), 0)
        flat("RoofTin", [((-6, 39.5, -6), (0, 41.6, 0), (6, 39.5, -6)), ((-6, 39.4, -6), (6, 39.4, -6), (0, 39.4, 0))])
        box("RoofTin", (0, 39.45, -5.95), (12.1, .3, .16), .03); beam("RoofTin", B(.3, .16), [(-6, 39.55, -6), (0, 41.65, 0)])
        with fine():
            for k in range(1, 12): x = -6 + k; h = 6 - abs(x); strut("RoofTin", (x, 39.55, -5.95), (x, 39.55 + 2.1 * h / 6, -5.95 + h), .1)
    # The ladder up, on the left.
    for z in (-.55, .55): strut("Steel", (-5.0, .3, z), (-5.0, H + 1.6, z), .14)
    with again([mv(-5.0, 1.2 + k * 1.15, 0) for k in range(28)]): box("Steel", (0, 0, 0), (.09, .09, 1.1), 0)

with prop("HideSignalTop", weight=1.7, place="HideSites Signals: the upper floor of the signal box. y 0 is its deck, 11 up. The glass is 8.6 by 8, from y .6 to 5.2"):
    box("Wood", (0, .15, 0), (10.6, .3, 10), .03)
    with again([mv(0, 0, 0), ry(180)]):
        for k in range(8): box("Wood", (0, .38, -4.7 + k * .59), (10.6, .16, .56), .02)
        for x in (-4.5, -2.25, 0, 2.25, 4.5): box("White", (x, 2.9, -4.08), (.3, 4.7, .3), .02)
        for y, t in ((.65, .4), (2.6, .16), (5.2, .4)): box("White", (0, y, -4.08), (9.2, t, .28), .02)
    with again([ry(90), ry(270)]):
        for x in (-2.7, 0, 2.7): box("White", (x, 2.9, -4.38), (.3, 4.7, .3), .02)
        for y, t in ((.65, .4), (2.6, .16), (5.2, .4)): box("White", (0, y, -4.38), (8.2, t, .28), .02)
    box("Timber", (0, 5.45, 0), (10.2, .3, 9.8), .04)
    # A hipped roof of slate, a chimney at the back.
    r = 2.2; P = [(-5.7, 5.55, -5.4), (5.7, 5.55, -5.4), (5.7, 5.55, 5.4), (-5.7, 5.55, 5.4)]; T = [(-2.2, 5.55 + r, 0), (2.2, 5.55 + r, 0)]
    flat("SlateTile", [(P[0], T[0], T[1], P[1]), (P[2], T[1], T[0], P[3]), (P[1], T[1], P[2]), (P[3], T[0], P[0]), P])
    with again([mv(0, 0, 0), ry(180)]):
        box("White", (0, 5.55, -5.4), (11.5, .3, .16), .03); beam("Steel", B(.3, .14), [P[0], T[0]]); beam("Steel", B(.3, .14), [P[1], T[1]])
        with fine():
            for k in range(1, 9): y = k / 9; w = 5.7 - 3.5 * y; strut("SlateTile", (-w, 5.6 + r * y, -5.4 * (1 - y) - .02), (w, 5.6 + r * y, -5.4 * (1 - y) - .02), .12)
    with again([ry(90), ry(270)]): box("White", (0, 5.55, -5.7), (10.9, .3, .16), .03)
    strut("Steel", (-2.2, 5.55 + r, 0), (2.2, 5.55 + r, 0), .34)
    box("BrickC", (2.6, 7.3, 2.4), (1.3, 3.4, 1.3), .04); box("Stone", (2.6, 9.0, 2.4), (1.6, .3, 1.6), .04)
    # The stair down its right side.
    for s in (-1, 1): beam("Wood", B(.16, .8), [(5.6 + s * 1.05, .1, -3.8), (5.6 + s * 1.05, -10.9, 5.9)])
    with again([mv(5.6, -.5 - k * .95, -3.3 + k * .838) for k in range(11)]): box("Wood", (0, 0, 0), (2.1, .14, .85), .02)
    with again([mv(5.6 + 1.05, .3 - k * 2.75, -3.8 + k * 2.42) for k in range(5)]): box("Wood", (0, .7, 0), (.16, 2.2, .16), .02)
    strut("Wood", (6.65, 2.0, -3.8), (6.65, -9.0, 5.9), .16)

with prop("HideSemaphore", weight=.9, place="HideSites Signals: a signal that says stop, 19 tall. Its arm goes to -X"):
    box("Conc", (0, .2, 0), (1.8, .5, 1.8), .06); strut("White", (0, .3, 0), (0, 19, 0), .55); lathe_at = mv(0, 19, 0)
    with at(lathe_at): lathe("Dark", [(0.0, 0), (.4, 0), (.4, .15), (.12, .3), (.2, .6), (.0, 1.0)], 10)
    pl("Red", "b", -.38, (-5.6, 16.6, -.1, 17.9), .1, .02); pl("White", "b", -.48, (-4.9, 16.62, -4.4, 17.88), .02, 0); box("Dark", (0, 17.2, -.4), (.7, 1.5, .3), .04)
    cyl("Lens", "b", (.75, 17.6, -.42), .42, .12, 14); cyl("Dark", "b", (.75, 17.6, -.3), .55, .12, 14); cyl("Dark", "b", (.75, 16.5, -.3), .5, .2, 14)
    strut("Steel", (.4, 1.2, -.35), (.4, 16.4, -.35), .1)
    for s in (-.3, .3): strut("Steel", (s, .8, .65), (s, 17.5, .65), .1)
    with again([mv(0, 1.5 + k * 1.0, .65) for k in range(16)]): box("Steel", (0, 0, 0), (.6, .1, .1), 0)
    box("Steel", (0, 15.2, .5), (1.8, .1, 1.7), .02)

with prop("HideFerryRoof", weight=1.8, place="HideSites Ferry: the roof of the boat house, 24.6 wide and 12 deep, from the head of its walls. The window in the gable is 3 by 1.5, from y 3.2, over the sign"):
    run, up = 12.0, 6.2; hyp = math.hypot(run, up); a = math.degrees(math.atan2(up, run))
    with again([mv(0, 0, 0), ry(180)]):
        flat("RoofTin", [((-12.3, -.1, -5.9), (-12.3, -.1, 5.9), (0, up, 5.9), (0, up, -5.9)), ((-12.3, -.25, -5.9), (0, up - .2, -5.9), (0, up - .2, 5.9), (-12.3, -.25, 5.9))])
        box("Wood", (-12.2, -.25, 0), (.2, .5, 11.8), .03)
        for z in (-5.85, 5.85): beam("Wood", B(.16, .6), [(-12.3, -.35, z), (0, up - .2, z)])
        with fine():
            for k in range(24): z = -5.7 + k * .496; strut("RoofTin", (-12.3, -.05, z), (0, up + .05, z), .16)
            for k in range(1, 4): t = k / 4; strut("RoofTin", (-12.3 + 12.3 * t, up * t - .02, -5.9), (-12.3 + 12.3 * t, up * t - .02, 5.9), .1)
    strut("RoofTin", (0, up + .05, -6), (0, up + .05, 6), .5, .2)
    for side in (0, 180):
        with at(ry(side)):
            n = 26; w = 23.4 / n
            for k in range(n):
                x0, x1 = -11.7 + k * w + .02, -11.7 + (k + 1) * w - .02; top = lambda x: up * (1 - abs(x) / 12.3) - .35
                y0 = 0
                if side == 0 and -1.6 < (x0 + x1) / 2 < 1.6: pl("Wood", "b", -5.0, (x0, 0, x1, 3.2), .12, .02); y0 = 4.7
                if min(top(x0), top(x1)) > y0 + .1: pl("Wood", "b", -5.0, [(x0, y0), (x1, y0), (x1, top(x1)), (x0, top(x0))], .12, .02)
    ring("White", "b", -5.05, (-1.75, 2.95, 1.75, 4.95), (-1.5, 3.2, 1.5, 4.7), .28, .03)
    beam("Wood", B(.4, .5), [(0, up - .7, -5.0), (0, up - .7, -7.6)]); strut("Rust", (0, up - .9, -7.3), (0, up - 2.4, -7.3), .1); box("Rust", (0, up - 2.5, -7.3), (.5, .5, .3), .06)

with prop("HideJetty", weight=1.2, place="HideSites Ferry: a jetty that ends in the air, 4 wide and 17 long, its deck at y 2.9"):
    rnd = random.Random(12)
    with again([mv(0, 0, z) for z in (-7.5, -2.5, 2.5, 7.5)]):
        for x in (-1.8, 1.8): cyl("Wood", "t", (x, 0, 0), .42, 3.7, 10, .04); cyl("Dark", "t", (x, 0, 0), .46, .7, 10, .02)
        box("Wood", (0, 2.3, 0), (4.2, .4, .4), .03)
    for x in (-1.5, 1.5): box("Wood", (x, 2.6, 0), (.35, .3, 16.8), .03)
    for k in range(22):
        if k in (3, 14): continue
        z = -8.2 + k * .78; long = 4.2 + rnd.uniform(-.2, .2)
        with at(mv(rnd.uniform(-.1, .1), 2.82, z), ry(rnd.uniform(-1.5, 1.5))): box("Wood", (0, 0, 0), (long, .18, .7), .02)
    with at(mv(1.8, 3.4, -7.5)):
        for k in range(3): lathe_ = [(.42, k * .13), (.56, k * .13), (.56, k * .13 + .12), (.42, k * .13 + .12)]; lathe("Cloth", lathe_, 12)

with prop("HideBoat", weight=1.5, place="HideSites Ferry: a small ferry on the ground beside the house, 5.4 wide, 14 long, its bow to -Z. The cabin's glass is 4.2 by 1.5 by 4, from y 5.4, about z 2.4"):
    # Half frames from bow to stern: (z, half width at the deck, half width at the chine, height of the deck, of the chine, of the keel)
    F_ = [(-7.2, .12, .06, 4.5, 2.6, 1.9), (-5.6, 1.35, .75, 4.15, 1.75, .85), (-3.4, 2.3, 1.7, 3.8, 1.35, .45), (0, 2.65, 2.2, 3.6, 1.2, .35), (3.4, 2.65, 2.2, 3.6, 1.2, .4), (6.6, 2.4, 1.95, 3.7, 1.4, .8)]
    for s in (-1, 1):
        A_, C_2 = [], []
        for p, q in zip(F_, F_[1:]):
            k = lambda f, i: ((s * f[1], f[3], f[0]), (s * f[2], f[4], f[0]), (0, f[5], f[0]))[i]
            side = (k(p, 0), k(p, 1), k(q, 1), k(q, 0)); low = (k(p, 1), k(p, 2), k(q, 2), k(q, 1))
            A_.append(side if s < 0 else side[::-1]); C_2.append(low if s < 0 else low[::-1])
        flat("White", A_); flat("Red", C_2)
        beam("Timber", B(.22, .3), [(s * f[1], f[3] + .05, f[0]) for f in F_])
        for p, q in zip(F_, F_[1:]): strut("Steel", (s * (p[1] - .1), p[3] + 1.0, p[0]), (s * (q[1] - .1), q[3] + 1.0, q[0]), .09)
        for f in F_[1:]: strut("Steel", (s * (f[1] - .1), f[3], f[0]), (s * (f[1] - .1), f[3] + 1.0, f[0]), .09)
        for z in (-2, 1, 4): cyl("Rubber", "r" if s > 0 else "l", (s * 2.55, 2.7, z), .55, .28, 12, .08)
    e = F_[-1]; flat("White", [((-e[1], e[3], e[0]), (-e[2], e[4], e[0]), (0, e[5], e[0]), (e[2], e[4], e[0]), (e[1], e[3], e[0]))])
    flat("Wood", [tuple((-f[1], f[3] - .1, f[0]) for f in F_) + tuple((f[1], f[3] - .1, f[0]) for f in F_[::-1])])
    Z = 2.4
    ring_ = lambda y0, y1: box("White", (0, (y0 + y1) / 2, Z), (4.0, y1 - y0, 4.6), .05)
    ring_(3.5, 5.4); ring_(6.9, 7.3); box("Red", (0, 7.4, Z), (4.6, .2, 5.3), .06)
    for x in (-1.95, 1.95):
        for z in (-2.2, 0, 2.2): box("White", (x, 6.15, Z + z), (.32, 1.6, .3), .02)
    for x in (-.7, .7): box("White", (x, 6.15, Z - 2.15), (.2, 1.6, .3), .02)
    cyl("Dark", "t", (1.0, 7.5, Z + 1.2), .35, 1.8, 12, .03); strut("Steel", (-.8, 7.5, Z), (-.8, 10.4, Z), .12); strut("Steel", (-1.6, 9.6, Z), (0, 9.6, Z), .08)
    box("Steel", (0, 4.3, -4.9), (.7, .5, .5), .05)
    # Two cradles hold it up.
    for z in (-3.2, 4.2): box("Wood", (0, .3, z), (4.6, .6, .5), .04); [solid("Wood", [(s * 1.2, .6, z - .25), (s * 2.3, .6, z - .25), (s * 2.3, 1.5, z - .25), (s * 1.2, .6, z + .25), (s * 2.3, .6, z + .25), (s * 2.3, 1.5, z + .25)], .02) for s in (-1, 1)]

with prop("HideFan", weight=1.2, place="HideSites Tunnel: a fan 11.4 across, about its middle, on a wall at z 0. What turns red is a disc 9.8 across at z -.25"):
    n = 24; O, N_ = 5.75, 4.75
    with again([rz(360 / n * k) for k in range(n)]):
        a = PI / n; pt = lambda r, s, z: (r * math.sin(s * a), r * math.cos(s * a), z)
        flat("Pipe", [q[::-1] for q in ((pt(N_, -1, -.75), pt(N_, 1, -.75), pt(O, 1, -.75), pt(O, -1, -.75)), (pt(O, -1, -.75), pt(O, 1, -.75), pt(O, 1, 0), pt(O, -1, 0)), (pt(N_, 1, -.75), pt(N_, -1, -.75), pt(N_, -1, 0), pt(N_, 1, 0)))])
        with at(mv(0, 5.25, -.75)): cyl("Steel", "b", (0, 0, 0), .16, .1, 6)
    with again([rz(60 * k) for k in range(6)]):
        solid("Gate", [(-.35, .8, -.75), (.45, .8, -.42), (-1.15, 4.5, -.85), (1.05, 4.5, -.35), (-.35, .8, -.69), (.45, .8, -.36), (-1.15, 4.5, -.79), (1.05, 4.5, -.29)], .01)
    with at(mv(0, 0, 0), rx(-90)): lathe("Pipe", [(1.35, .3), (1.35, .85), (1.0, 1.15), (0, 1.25)], 18)
    for k in range(3):
        with at(rz(60 * k + 30)): box("Steel", (0, 0, -1.0), (10.6, .14, .08), 0)
    for r in (2.4, 3.6):
        P = [(r * math.sin(PI * k / 12), r * math.cos(PI * k / 12), -1.06) for k in range(25)]; beam("Steel", B(.08, .08), P, (0, 0, 1), caps=False)

with prop("HideDamTop", weight=1.4, place="HideSites Dam: the control room on top. y 0 is the foot of its glass, 15 up. The glass is 8.4 by 8.4 and 4.2 tall"):
    with again(R4):
        box("Conc", (0, -.1, -4.5), (10.6, .5, 1.4), .06); box("Gate", (0, .25, -4.32), (8.9, .4, .3), .03); box("Gate", (0, 4.1, -4.32), (8.9, .35, .3), .03)
        for x in (-4.3, -2.1, 0, 2.1): box("Gate", (x, 2.1, -4.32), (.28, 4.2, .28), .02)
        rail("Steel", -5.2, 5.2, .1, -5.1, 1.5, 2.6, .11)
        with fine():
            for x in (-3.2, -1, 1, 3.2): box("Steel", (x, 3.95, -4.5), (.12, .12, .06), 0)
    box("Conc", (0, 4.7, 0), (11, .9, 11), .12); box("SlateTile", (0, 5.2, 0), (10.2, .16, 10.2), .04)
    box("Steel", (-2.6, 5.9, 2.2), (2.4, 1.3, 2.0), .06); vent("b", 1.2, (-3.6, 5.4, -1.6, 6.4), 5, .1, .06, "Steel", "Dark")
    for x, h in ((3.2, 5.2), (3.9, 3.8)): strut("Steel", (x, 5.2, 3.6), (x, 5.2 + h, 3.6), .12)

with prop("HidePumpPipe", weight=1.3, place="HideSites Pumps: a pipe 3 across that comes out of the back wall and goes down into the canal. The origin is where it leaves the wall, 7 up; it goes to +Z"):
    q = [(0, 0, 0), (0, 0, 2.6)] + [(0, -2.4 + 2.4 * math.cos(D(t)), 2.6 + 2.4 * math.sin(D(t))) for t in (15, 30, 45, 60, 75)] + [(0, -2.4, 5.0), (0, -7.6, 5.0)]
    ro = ngon(1.35, 16); beam("Olive", [(p[0], p[1]) for p in ro], q, (1, 0, 0))
    def flange(c, k): cyl("Olive", k, c, 1.75, .3, 18, .04)
    flange((0, 0, .1), "f"); flange((0, 0, 2.1), "f"); flange((0, 0, 2.42), "f"); flange((0, -3.0, 5.0), "t"); flange((0, -3.32, 5.0), "t")
    with again([mv(0, 0, 2.1) @ rz(45 * k) for k in range(8)]): cyl("Steel", "f", (0, 1.55, -.12), .12, .86, 6, 0)
    box("Conc", (0, -6.6, 5.0), (4.4, 1.2, 4.4), .1); strut("Steel", (0, -1.4, 1.2), (0, -7, 1.2), .3); box("Conc", (0, -6.9, 1.2), (1.4, .5, 1.4), .05)
    # The wheel of a valve.
    with at(mv(0, 1.3, 1.15)):
        cyl("Steel", "t", (0, 0, 0), .3, .7, 10); P = [(.75 * math.sin(PI * k / 7), .8, .75 * math.cos(PI * k / 7)) for k in range(15)]; beam("Red", B(.12, .12), P, caps=False)
        for a in (0, 90): 
            with at(ry(a)): box("Red", (0, .8, 0), (1.5, .08, .1), 0)

def marks(mark, band, slime):
    streak = lambda g, at, x, y, z, up: g.m("MULTIPLY", g.ramp(g.noise(g.add("ShaderNodeVectorMath", operation="MULTIPLY", i={0: at, 1: (1., 1., .05)}).outputs[0], 1.3, 7.), .52, .68), .6)
    for n in ("TimberBlind", "HideClock", "HideClockTop", "HideFerryRoof", "HideBoat", "HideFan", "HideDamTop", "HidePumpPipe", "HideSignalTop"): mark(n, (.045, .040, .034), streak)
    for n, y0 in (("TimberBlind", 1.8), ("HideJetty", 1.2)): mark(n, (.045, .055, .028), lambda g, at, x, y, z, up, y0=y0: g.m("MULTIPLY", g.ramp(g.m("ADD", y, g.m("MULTIPLY", g.noise(at, 1.2), 1.5)), y0 + 1, y0 - .6), .6))
def words(word):
    for s in (-1, 1): word("HideBoat", "HOLLIS QUEEN", (s * 2.72, 3.05, 0.4 * s), (0, 0, s), (0, 1, 0), .5, (.05, .05, .055))

def shots(S, put, block, bank, far, mv, Y, MAT):
    def ground(): block((400, 1, 400), (0, -.5, 0), "earth"); far()
    def tall():
        ground(); put("HideLookout", mv(-14, 0, 4)); block((8, 3.2, 8), (-14, 37.8, 4), "water")
        block((7.6, 27, 7.6), (6, 13.5, 4), "hill"); put("HideClockTop", mv(6, 27, 4)); put("HideClock", mv(6, 23, .2)); block((3, 3.4, 6.7), (6, 30.5, 4), "water"); put("HideSemaphore", mv(18, 0, 0))
    def low():
        ground(); block((9, 11, 8.4), (-18, 5.5, 2), "hill"); put("HideSignalTop", mv(-18, 11, 2)); block((8.6, 4.6, 8), (-18, 13.9, 2), "water")
        block((23, 16.5, 9), (6, 8.25, 6), "white"); put("HideFerryRoof", mv(6, 17.3, 6)); put("HideBoat", mv(23, 0, 0)); put("HideJetty", mv(-8, 0, -3))
        for k in range(3): put("TimberBlind", mv(-1 + 7 * k, 0, 1.5), (1, 16.5 / 9, 1))
    def works():
        ground(); block((12, 15, 8), (-14, 7.5, 4), "white"); put("HideFan", mv(-14, 7.4, 0)); block((9, 15, 9), (4, 7.5, 4), "white"); put("HideDamTop", mv(4, 15, 4)); block((8.4, 4.2, 8.4), (4, 17.1, 4), "water")
        block((8, 14, 1), (18, 7, 6), "white"); put("HidePumpPipe", mv(18, 7, 5.5) @ Y(180))
    S.update({"tall": ((-2, 14, -52), (0, 21, 2), 30, tall), "low": ((0, 14, -42), (2, 10, 2), 30, low), "works": ((2, 13, -34), (2, 10, 2), 30, works)})
