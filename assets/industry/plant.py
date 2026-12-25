"""What is large and stands: tanks, towers, the tunnel, the mill bridge's trusses, the dam."""
from forge import *

def sector(layer, prof, n, a0, a1, b=0):
    """A part of a turn about Y, open at its ends, which the next one closes. prof [(r, y)], outside on the right going up."""
    pr = [V(q) for q in prof]; seg = [c - a for a, c in zip(pr, pr[1:])]; sn = [V((s.y, -s.x)).normalized() for s in seg]
    P, N, F = [], [], []
    def ring_(q, nn):
        row = []
        for j in range(n + 1):
            a = D(a0 + (a1 - a0) * j / n); s, c = math.sin(a), math.cos(a); P.append(V((q.x * s, q.y, q.x * c))); N.append(V((nn.x * s, nn.y, nn.x * c))); row.append(len(P) - 1)
        return row
    for i, (a, c) in enumerate(zip(pr, pr[1:])):
        na = (sn[i - 1] + sn[i]).normalized() if i and sn[i - 1].dot(sn[i]) > .9 else sn[i]
        nc = (sn[i + 1] + sn[i]).normalized() if i + 1 < len(sn) and sn[i + 1].dot(sn[i]) > .9 else sn[i]
        r0, r1 = ring_(a, na), ring_(c, nc)
        for j in range(n): F.append([r0[j], r0[j + 1], r1[j + 1], r1[j]])
    emit(layer, P, N, F)
pol = lambda a, r, y: V((r * math.sin(D(a)), y, r * math.cos(D(a))))
def arc(layer, r, y, a0, a1, n, w=.1, h=None, y1=None): beam(layer, B(w, h or w), [pol(a0 + (a1 - a0) * i / n, r, y + ((y1 if y1 is not None else y) - y) * i / n) for i in range(n + 1)], caps=False)
QUARTERS = [ry(90 * i) for i in range(4)]

with prop("OilTank", weight=1., place="Country.buildDepot: 26 wide and 14 tall, on the ground under its middle"):
    with again(QUARTERS):
        sector("Conc", [(13.7, 0), (13.7, .45), (12.9, .5)], 10, 0, 90)
        sector("TankPaint", [(13, .45), (13, 4.9), (12.93, 4.95), (12.93, 9.2), (12.86, 9.25), (12.86, 12.9)], 10, 0, 90)
        sector("TankPaint", [(12.86, 12.9), (13.3, 12.95), (13.3, 13.35), (12.8, 13.5), (7, 14.4), (1.1, 15.1)], 10, 0, 90)
        arc("TankPaint", 13.05, 10.9, 0, 90, 10, .3, .22)
        for a in range(0, 90, 15): strut("Rail", pol(a, 13.1, 13.3), pol(a, 13.1, 16.1), .13)
        arc("Rail", 13.1, 16.1, 0, 90, 10, .14); arc("Rail", 13.1, 14.9, 0, 90, 10, .1)
    # The stair, round the shell from the ground to the roof.
    n = 27; a0, a1, y0, y1 = 14, 112, .45, 13.4
    at_ = lambda t: (a0 + (a1 - a0) * t, y0 + (y1 - y0) * t)
    for i in range(n):
        a, y = at_((i + .5) / n)
        with at(ry(a), mv(0, y, 14.4)): box("Steel", (0, 0, 0), (1.05, .1, 2.2), 0)
    for r, w in ((13.35, .1), (15.5, .12)): arc("Rail", r, y0, a0, a1, 14, w, .62, y1)
    for up, w in ((3.1, .13), (1.75, .1)): arc("Rail", 15.5, y0 + up, a0, a1, 14, w, None, y1 + up)
    for i in range(0, n + 1, 3):
        a, y = at_(i / n); strut("Rail", pol(a, 15.5, y), pol(a, 15.5, y + 3.1), .13)
        if i % 6 == 3: strut("Rail", pol(a, 12.95, y - 2), pol(a, 15.4, y - .3), .22)
    with at(ry(a1 + 5), mv(0, 13.35, 14.3)):
        box("Steel", (0, 0, 0), (2.6, .14, 2.5), 0); strut("Rail", (-1.2, 0, 1.2), (-1.2, 3.1, 1.2), .13); strut("Rail", (1.2, 0, 1.2), (1.2, 3.1, 1.2), .13); strut("Rail", (-1.2, 3.1, 1.2), (1.2, 3.1, 1.2), .13); strut("Rail", (1.2, 3.1, 1.2), (1.2, 3.1, -1), .13)
    # At its foot: the way in, and the pipe with its valve.
    with at(ry(-22), mv(0, 2.5, 12.9)):
        cyl("TankPaint", "f", (0, 0, 0), 1.25, .55, 16, .06); cyl("Steel", "f", (0, 0, .5), 1.5, .22, 16, .04)
        with fine(): bolts("f", .72, [(1.36 * math.cos(q * PI / 8), 1.36 * math.sin(q * PI / 8)) for q in range(16)], .1, "Steel", .08)
    with at(ry(-52), mv(0, 1.55, 12.9)):
        tube("Rust", [(0, 0, 0), (0, 0, 3.4), (0, -1.6, 3.4)], .52, 10, .9, 3); cyl("Steel", "f", (0, 0, .7), .85, .22, 12, .03); cyl("Steel", "f", (0, 0, 1.75), .85, .22, 12, .03)
        cyl("Red", "f", (0, 0, .92), .68, .83, 10, .04); cyl("Red", "t", (0, .4, 1.33), .22, 1.2, 8, .02)
        with at(mv(0, 1.7, 1.33), rx(90)): torus("Red", .62, .07, 12, 4)
        strut("Red", (-.6, 1.7, 1.33), (.6, 1.7, 1.33), .08); strut("Red", (0, 1.7, .73), (0, 1.7, 1.93), .08)
        box("Conc", (0, -1.2, 2.5), (1.3, .8, 1), .06)
    for a in (-80, 160):                                    # foam to the rim, and what tells how full it is
        tube("Red" if a < 0 else "Rail", [pol(a, 13.35, .4), pol(a, 13.35, 12.4), pol(a, 13.0, 12.9)], .17, 6, .3, 1)
        for y in (3, 7, 11): box("Steel", pol(a, 13.2, y), (.5, .16, .5), 0)
    with at(ry(196), mv(0, 6, 12.97)): pl("Dark", "f", 0, (-1.7, -1.1, 1.7, 1.1), .1, .02)
    cyl("TankPaint", "t", (0, 15, 0), 1.3, .5, 14, .06); cyl("Steel", "t", (0, 15.4, 0), .45, 1.1, 10, .03); cyl("Steel", "t", (0, 16.3, 0), .95, .35, 12, .12)
    with at(ry(120), mv(0, 14.1, 9)): cyl("TankPaint", "t", (0, -.4, 0), .9, .8, 12, .05); cyl("Steel", "t", (0, .4, 0), 1.05, .14, 12, .03)

with prop("WaterTower", weight=.85, place="Country.buildTown: 22 wide, legs 16 apart, the tank from 26 to 40"):
    foot, head = V((8, 0, 8)), V((6, 26, 6)); leg = lambda y: foot + (head - foot) * (y / 26)
    side = lambda y: (V((-leg(y).x, y, leg(y).z)), V((leg(y).x, y, leg(y).z)))
    with again(QUARTERS):
        tube("TowerPaint", [(8, -.2, 8), (6, 27, 6)], .55, 8, 0, 1); box("Conc", (8, .3, 8), (2.8, .8, 2.8), .1); box("Steel", (8, .78, 8), (1.7, .16, 1.7), .02)
        for y in (9, 18): strut("TowerPaint", *side(y), .42, .5)
        for a, b in ((.9, 9), (9, 18), (18, 25.6)):
            (p, q), (s, t) = side(a), side(b); strut("Steel", p, t, .13); strut("Steel", q, s, .13)
        sector("TowerPaint", [(1.3, 22.2), (4.4, 22.6), (7.6, 23.8), (9.8, 25.6), (10.8, 27.6), (11, 28.6), (11, 33.4), (10.96, 33.45), (10.96, 38.4), (11.5, 38.5), (11.5, 38.85), (6, 40.7), (.9, 42)], 9, 0, 90)
        sector("TowerPaint", [(10.6, 27.0), (12.9, 27.0), (12.9, 27.45), (10.9, 27.5)], 9, 0, 90)
        for a in range(0, 90, 18): strut("Rail", pol(a, 12.8, 27.4), pol(a, 12.8, 30.3), .13)
        arc("Rail", 12.8, 30.3, 0, 90, 9, .13); arc("Rail", 12.8, 28.9, 0, 90, 9, .1)
    cyl("TowerPaint", "t", (0, 0, 0), 1.25, 22.6, 12, 0); cyl("Conc", "t", (0, 0, 0), 2.1, .7, 12, .08)
    for x in (-.6, .6): strut("Rail", leg(.8) + V((x - .5, 0, .9)), leg(26.6) + V((x + 1.2, 0, 4.6)), .13)
    for k in range(17): p = .04 + .92 * k / 16; a, b = (leg(.8) * (1 - p) + leg(26.6) * p + V((-.5 + 1.7 * p, 0, .9 + 3.7 * p)) + V((x, 0, 0)) for x in (-.6, .6)); strut("Rail", a, b, .09)
    cyl("Steel", "t", (0, 41.7, 0), .8, .35, 10, .03)

R0 = lambda up: 20 * (.62 + .38 * ((.72 - up) / .72) ** 2 + ((up - .72) * .35 if up > .72 else 0))
with prop("CoolTower", weight=.62, place="Country.coolingTower: 40 wide and 62 tall"):
    with again([ry(45 * i) for i in range(8)]):
        P = [(R0(y / 62), y) for y in (5.4, 9, 13, 18, 24, 31, 38, 45, 52, 58, 61)]
        sector("Lift", [(P[0][0] - .9, 5.2), (P[0][0] + .15, 5.2), (P[0][0] + .15, 6.6), (P[0][0], 6.7)] + P[1:-1] + [(R0(1) - .2, 60.4), (R0(1) + .4, 60.5), (R0(1) + .4, 62), (R0(1) - .8, 62), (R0(.9) - .9, 55), (R0(.8) - .9, 47)], 5, 0, 45)
        sector("Hollow", [(R0(.8) - .9, 47), (.01, 46.9)], 5, 0, 45); sector("Hollow", [(17.2, 0), (17.2, 5.6)], 5, 0, 45)
        sector("Conc", [(20.9, 0), (20.9, 1.3), (20.1, 1.35), (20.1, .3)], 5, 0, 45)
        for a in (0, 22.5): strut("Conc", pol(a + 11.25, 19.9, 1), pol(a + 2, P[0][0] - .45, 5.6), .75); strut("Conc", pol(a + 11.25, 19.9, 1), pol(a + 20.5, P[0][0] - .45, 5.6), .75)
    for y in range(6, 60, 6): strut("Rail", pol(2, R0(y / 62) + .5, y), pol(2, R0((y + 6) / 62) + .5, y + 6), .5, .12)

with prop("PipeRun", weight=.9, place="Country.buildDepot: 34 long along Z between two tanks, y 0 the ground"):
    tube("Rust", [(0, 1.4, -17), (0, 1.4, 17)], .56, 10, 0, 1); tube("Rail", [(1.35, 1.15, -17), (1.35, 1.15, -4), (1.35, 1.15, 17)], .27, 7, 0, 1)
    for z in (-11.5, 0, 11.5):
        for s in (-.13, .13): cyl("Steel", "f", (0, 1.4, z + s - .1), .84, .2, 12, .03)
    for z in (-15, -5.6, 5.6, 15): box("Conc", (.5, .3, z), (2.9, .75, .8), .06); strut("Girder", (-.8, .8, z), (1.8, .8, z), .3)

# THE TUNNEL. The front looks along -Z, the opening is 26 wide and 17 high.
ARCH = [(13, 9.5), (12.6, 11.8), (11.5, 13.8), (9.6, 15.4), (7, 16.5), (3.6, 16.95), (0, 17.05)]
def arch(off=0, low=-.5): L = [(13 + off, low)] + [(x + off * (x / 13) ** .6, y + off * (1 - ((x / 13) ** 3) * (0 if y > 9.6 else 1))) for x, y in ARCH]; return L + [(-x, y) for x, y in L[::-1][1:]]
with prop("TunnelMouth", weight=.95, place="Country.buildTunnel: the middle of a mouth, -Z out of the hill"):
    pl("Form", "b", 1.5, [(29, 25), (29, -.5)] + arch() + [(-29, -.5), (-29, 25)], 3.1, .05)
    pl("Conc", "b", -1.6, arch(1.7) + arch()[::-1], .5, .08)
    pl("Conc", "b", -2.1, [(1.0, 16.9), (1.35, 19.1), (-1.35, 19.1), (-1.0, 16.9)], .22, .06)
    for s in (-1, 1):
        for x in (16.9, 27.4):
            box("Conc", (s * x, 11.9, -1.75), (2.6, 25, 1.1), .1); box("Conc", (s * x, 1.1, -1.9), (3.1, 3.2, 1.5), .12); box("Conc", (s * x, 23.7, -1.85), (3.0, .9, 1.4), .08)
        box("Haz", (s * 13.8, 2.5, -2.2), (1.5, 5, .22), .03)
        for x in (20.4, 24): cyl("Rust", "b", (s * x, 9.5, -1.6), .3, .8, 8, .04)
        # A lamp in a cage, and its pipe.
        with at(mv(s * 9.6, 19.6, -1.9)):
            box("Dark", (0, .5, .1), (1.5, .35, 1.0), .06); box("Glow", (0, 0, -.1), (1.0, .7, .55), .08)
            for x in (-.6, 0, .6): strut("Steel", (x, .4, -.55), (x, -.5, -.5), .07)
            strut("Steel", (-.65, -.45, -.5), (.65, -.45, -.5), .07)
        tube("Rail", [(s * 10.4, 20.2, -1.68), (s * 14.6, 20.2, -1.68), (s * 14.6, 0, -1.68)], .13, 5, .5, 1)
        with at(mv(s * 21.9, 4, -1.6)):                     # a grey box of switches
            box("Dark", (0, 0, -.35), (2.2, 3, .8), .06); vent("b", -.76, (-.8, .2, .8, 1.2), 4, .08, .05, "Dark", "Dark")
    box("Conc", (0, 25.2, -.4), (59.4, .9, 4.6), .14); box("Conc", (0, 24.5, -1.6), (58.4, .6, 1.0), .08)
    for k in range(9): x = -28 + k * 7; strut("Rail", (x, 25.6, -1.9), (x, 28.2, -1.9), .16)
    strut("Rail", (-28, 28.2, -1.9), (28, 28.2, -1.9), .16); strut("Rail", (-28, 26.9, -1.9), (28, 26.9, -1.9), .12)
with prop("TunnelBay", weight=.9, place="Country.buildTunnel: 11.6 of the tunnel along X, about its middle"):
    line = [(x - .2, y) for x, y in ARCH]
    with again([M.Identity(4), ry(180)]):
        def skin(layer, L, x0=-5.8, x1=5.8):
            for a, b in zip(L, L[1:]): flat(layer, [[(x0, a[1], a[0]), (x1, a[1], a[0]), (x1, b[1], b[0]), (x0, b[1], b[0])]])
        skin("Tile", [(12.75, .4), (12.75, 6.6)]); skin("Form", [(12.6, 6.6)] + [(x - .4, y) for x, y in ARCH[:-1]] + [(0, 16.7)]); skin("Conc", [(12.75, 6.6), (12.6, 6.6)])
        beam("Conc", B(1.1, .7), [(-5.2, 0, 12.7), (-5.2, 9.2, 12.7)] + [(-5.2, y - .1, x - .5) for x, y in ARCH[1:]], (1, 0, 0), caps=False)
        box("Conc", (0, .2, 12.35), (11.6, .42, 1.2), .05)
        box("Steel", (0, 8.6, 12.25), (11.6, .1, .95), 0)
        for z, r in ((12.5, .13), (12.2, .16), (11.95, .11)): tube("Dark", [(-5.8, 8.72 + r, z), (0, 8.66 + r, z), (5.8, 8.72 + r, z)], r, 5, 1, 1)
        tube("Red", [(-5.8, 7.5, 12.35), (5.8, 7.5, 12.35)], .24, 7, 0, 1)
        for x in (-3, 3): strut("Steel", (x, 8.5, 12.6), (x, 8.5, 11.8), .14); cyl("Steel", "f", (x, 7.5, 12.35), .3, .14, 8, 0)
        beam("Rail", [(-p[0], p[1]) for p in WLIGHT], [(-5.8, 2.6, 12.2), (5.8, 2.6, 12.2)], caps=False)
        for x in (-3.9, 0, 3.9): strut("Rail", (x, .4, 12.45), (x, 3, 12.45), .3)

# THE MILL BRIDGE. One bay is 11 long along X, 24 is between the sides.
def riveted(layer, a, b, w, d, n):
    """Two flat sides and the lacing between them."""
    a, b = V(a), V(b)
    for s in (-1, 1): beam(layer, B(.16, d), [a + V((0, 0, s * w / 2)), b + V((0, 0, s * w / 2))], (0, 1, 0) if abs((b - a).normalized().y) < .9 else (1, 0, 0))
    for k in range(n):
        p, q = a + (b - a) * (k / n), a + (b - a) * ((k + 1) / n); s = 1 if k % 2 else -1; strut(layer, p + V((0, 0, s * w * .45)), q - V((0, 0, s * w * .45)), .12, .3)
with prop("TrussBay", weight=1., place="Country.buildMillBridge: at the foot of a post, one bay along +X, the brace goes up along it"):
    box("Truss", (5.5, 1.0, 0), (11, 4.7, .22), 0); box("Truss", (5.5, 3.42, 0), (11, .2, 1.3), .02); box("Truss", (5.5, -1.42, 0), (11, .2, 1.3), .02)
    for x in (2.75, 5.5, 8.25):
        for s in (-1, 1): box("Truss", (x, 1, s * .32), (.16, 4.6, .45), 0)
    riveted("Truss", (0, 3.5, 0), (0, 15, 0), .9, .75, 7); riveted("Truss", (.3, 3.6, 0), (10.7, 14.6, 0), .55, .6, 9); box("Truss", (0, 1, 0), (.95, 4.9, 1.1), .03)
    for s in (-1, 1): box("Truss", (5.5, 15, s * .42), (11, 1.25, .16), 0)
    box("Truss", (5.5, 15.65, 0), (11, .14, 1.15), 0); strut("Truss", (0, 14.45, 0), (11, 14.45, 0), .8, .1)
    for s in (-1, 1):
        k = "f" if s > 0 else "b"
        for x0, P in ((0, [(-1.1, 3.4), (1.3, 3.4), (1.9, 5.6), (.7, 6), (-.7, 5.6)]), (11, [(1.1, 15.4), (-1.9, 15.4), (-2, 13.6), (-.8, 12.8), (.7, 13.6)]), (0, [(-1, 15.4), (1.2, 15.4), (.8, 13.6), (-.6, 13.6)])):
            pl("Truss", k, s * .47, [(x + x0, y) for x, y in P], .1, .015)
            with fine(): bolts(k, s * .57, [(x0 + sum(p[0] for p in P) / len(P) * (1 - t) + p[0] * t, sum(p[1] for p in P) / len(P) * (1 - t) + p[1] * t) for p in P for t in (.42, .78)], .1, "Truss", .09)
    with fine():
        for s, k in ((1, "f"), (-1, "b")): bolts(k, s * .12, [(.7 + i * .74, y) for i in range(14) for y in (-1.05, 3.1)], .1, "Truss", .09)
with prop("TrussRoof", weight=.9, place="Country.buildMillBridge: the middle between the sides at a post, one bay along +X"):
    for y in (14.55, 15.45): box("Truss", (0, y, 0), (.8, .14, 24), 0)
    for k in range(10): z = -12 + 2.4 * k; s = k % 2; strut("Truss", (0, 14.6 + .8 * s, z), (0, 15.4 - .8 * s, z + 2.4), .16, .3)
    for a, b in (((0, 15, -12), (11, 15, 12)), ((0, 14.85, 12), (11, 14.85, -12))): strut("Truss", a, b, .4, .3)
    for s in (-1, 1): solid("Truss", [(x, y, s * z) for x in (-.12, .12) for y, z in ((14.5, 11.7), (12.4, 11.7), (14.5, 9.4))], .02)
    beam("Truss", I(1.1, 1.9, .16, .14), [(0, -1.5, -12.4), (0, -1.5, 12.4)])
    for z in (-7.5, 0, 7.5): beam("Truss", I(.8, 1.2, .14, .12), [(0, -1.5, z), (11, -1.5, z)], caps=False)
with prop("TrussPortal", weight=1., place="Country.buildMillBridge: at each end, -Z out of the bridge"):
    for y in (12.6, 15.6): box("Truss", (0, y, 0), (25.4, .2, 1.3), .02)
    for k in range(12): x = -12 + 2 * k; s = k % 2; strut("Truss", (x, 12.7 + 2.8 * s, 0), (x + 2, 15.5 - 2.8 * s, 0), .2, .4)
    for s in (-1, 1):
        riveted("Truss", (s * 12.6, 0, 0), (s * 12.6, 15.6, 0), 1.0, .8, 9)
        solid("Truss", [(s * x, y, z) for z in (-.14, .14) for x, y in ((12.2, 12.6), (12.2, 9), (8.6, 12.6))], .02)
        box("Haz", (s * 12.6, 2.4, -.75), (1.5, 4.4, .16), .02)
    box("Dark", (0, 13.9, -.75), (5.4, 2.1, .14), .03); box("Haz", (0, 12.45, -.72), (17, .55, .14), .02)

with prop("DamBay", weight=.95, place="Country.buildDamRoad: in the line of the parapet at a pillar, 19.5 along Z, +X out over the water"):
    xp("Form", [(q[0], q[1]) for q in [(-9.75, -1.6)]] + [(9.75, -1.6), (9.75, 3.1), (-9.75, 3.1)], -.7, .7, .04)
    box("Conc", (0, 3.3, 0), (1.9, .42, 19.5), .06); box("Conc", (0, -1.75, 0), (2.2, .9, 19.5), .08)
    solid("Conc", [(x, y, z) for y in (-17, 3.9) for x, z in ((-1.4, -1.6), (-1.4, 1.6), (2.0, -1.6), (2.0, 1.6), (3.0, -.6), (3.0, .6))], .08); box("Conc", (.7, 3.75, 0), (4.4, .5, 3.7), .06)
    for s in (-1, 1):                                       # half of the gate to each side
        box("Gate", (.35, -6.9, s * 5.75), (.3, 9.4, 8.1), 0)
        for y in (-3.2, -5.4, -7.6, -9.8): box("Gate", (.75, y, s * 5.75), (.55, .3, 8.1), 0)
        for z in (3.6, 6.4, 9.6): box("Gate", (.65, -6.9, s * z), (.35, 9.4, .28), 0)
        box("Steel", (.6, -6.6, s * 1.8), (.9, 10.4, .4), .02); tube("Steel", [(.9, -2.2, s * 6.4), (.9, -1, s * 6.4), (.9, 4.4, s * 6.4)], .16, 6, 0, 1)
        box("Dark", (.4, 4.0, s * 6.4), (1.7, 1.0, 2.2), .06); cyl("Steel", "t", (.9, 4.4, s * 6.4), .3, .5, 8, .03)
        cyl("Rust", "r", (.7, .4, s * 7.8), .3, .7, 8, .03)

def marks(mark, band, slime):
    mark("OilTank", (.12, .05, .025), lambda g, at, x, y, z, up: g.m("MULTIPLY", g.ramp(g.m("SUBTRACT", y, g.m("MULTIPLY", g.noise(at, .7, 8.), 5.)), .2, -1.8), .85))
    mark("CoolTower", (.10, .095, .085), lambda g, at, x, y, z, up: g.m("MULTIPLY", g.ramp(g.m("SUBTRACT", y, g.m("MULTIPLY", g.noise(g.add("ShaderNodeVectorMath", operation="MULTIPLY", i={0: at, 1: (.35, .35, .02)}).outputs[0], 1.), 44.)), 22, 40), .75))
    mark("WaterTower", (.13, .055, .03), lambda g, at, x, y, z, up: g.m("MULTIPLY", g.m("MULTIPLY", band(g, y, 22, 31, 2.5), g.ramp(g.noise(g.add("ShaderNodeVectorMath", operation="MULTIPLY", i={0: at, 1: (1., 1., .12)}).outputs[0], .9, 7.), .48, .62)), .85))
    mark("TunnelMouth", (.05, .05, .042), lambda g, at, x, y, z, up: g.m("MULTIPLY", g.ramp(g.noise(g.add("ShaderNodeVectorMath", operation="MULTIPLY", i={0: at, 1: (.8, .8, .035)}).outputs[0], 1.1, 7.), .50, .64), g.m("MULTIPLY", g.ramp(y, 4, 24), .8)))
    mark("TunnelBay", (.045, .042, .036), lambda g, at, x, y, z, up: g.m("MULTIPLY", g.m("MAXIMUM", g.ramp(y, 3.4, .4), g.ramp(g.noise(at, .5, 6.), .55, .75)), .75))
def words(word):
    word("OilTank", "DIESEL", V((0, 6.3, 0)) + pol(196, 13.1, 0), pol(196 + 90, 1, 0), (0, 1, 0), .9, (.55, .5, .38))
    word("OilTank", "NO SMOKING", V((0, 5.35, 0)) + pol(196, 13.1, 0), pol(196 + 90, 1, 0), (0, 1, 0), .45, (.55, .10, .05))
    word("TrussPortal", "5.0 M", (0, 13.9, -.84), (-1, 0, 0), (0, 1, 0), 1.4, (.6, .58, .5))
    word("TunnelMouth", "1968", (0, 18.1, -2.4), (-1, 0, 0), (0, 1, 0), .75, (.08, .075, .065))

def shots(S, put, block, bank, far, mv, Y, MAT):
    def ground(): block((900, 1, 900), (0, -.5, 0), "earth"); far()
    def tunnel():
        block((900, 1, 900), (0, -.5, 0), "grass"); block((22, .1, 300), (0, .0, -140), "road"); put("TunnelMouth", mv(0, 0, 0))
        block((120, 26, 50), (89, 13, 27), "hill"); block((120, 26, 50), (-89, 13, 27), "hill"); block((300, 14, 50), (0, 32, 28), "hill"); block((30, 1, 60), (0, 17.6, 30), "earth")
        for i in range(5): put("TunnelBay", mv(0, 0, 7.3 + i * 11.6) @ Y(90))
        far()
    def mill():
        bank(-150, -33, 60, 22); bank(33, 180, 60, 22); block((400, .1, 66), (0, -7.9, 0), "water"); block((24, 1.5, 66), (0, -.8, 0), "road")
        g = Y(90)
        for s in (-1, 1):
            for b in range(6): put("TrussBay", g @ (mv(-33 + b * 11, 0, s * 12.6) if b < 3 else mv(-22 + b * 11, 0, s * 12.6) @ Y(180)))
            put("TrussPortal", g @ mv(s * 33, 0, 0) @ Y(-90 * s)); put("BridgePier", g @ mv(s * 17, 0, 0))
        for b in range(6): put("TrussRoof", g @ mv(-33 + b * 11, 0, 0))
        far()
    def dam():
        bank(-150, -47, 60, 20); bank(47, 180, 60, 20); block((400, .1, 94), (0, -7.9, 0), "water"); block((24, 1.5, 94), (0, -.8, 0), "road")
        for s in (-1, 1):
            for b in range(5): put("DamBay", mv(s * 12.7, 0, -39 + b * 19.5) @ Y(0 if s > 0 else 180))
        far()
    S.update({
        "tank": ((-4, 6, -36), (-2, 7, 0), 27, lambda: (ground(), put("OilTank", mv(0, 0, 0) @ Y(150)), put("OilTank", mv(36, 0, 14) @ Y(40), (1.15, 1.21, 1.15)), put("PipeRun", mv(18, 0, 6) @ Y(66), (1, 1, .4)))),
        "tower": ((-26, 5, -48), (0, 21, 0), 26, lambda: (ground(), put("WaterTower", mv(0, 0, 0)))),
        "cool": ((-50, 6, -88), (6, 27, 0), 25, lambda: (ground(), put("CoolTower", mv(0, 0, 0)), put("CoolTower", mv(48, 0, 16), (.85, .87, .85)))),
        "tunnel": ((9, 7, -46), (-2, 11, 0), 24, tunnel), "inside": ((4, 7, 3), (-2, 8, 40), 22, tunnel),
        "mill": ((8, 7, -66), (0, 7, 0), 26, mill), "millside": ((62, 6, -34), (0, 2, 0), 26, mill), "millin": ((3, 6, -28), (0, 7, 10), 22, mill), "dam": ((58, 6, -30), (0, -2, 4), 26, dam), "damroad": ((3, 7, -52), (4, 2, 0), 24, dam),
    })
