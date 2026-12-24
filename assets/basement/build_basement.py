"""The basement's own models: cooling hall, food store, power house, doorways, the pole, and three things of
the hall above (the gale's fan, EON's search lamp, the loudspeaker). docs/MODELS.md holds sizes and budgets.

Run: python assets/basement/build_basement.py -- [norender | quick] [only=CoolantTank] [views=front,back] [prof] [spp=10]
"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "kit"))
from shapes import *
here(__file__)

BM = "src/server/Basement.luau "
STEELBLUE = dict(Body=("Metal", [62, 84, 86]), Glow=("Neon", [60, 205, 200]))   # as the pump and the water tank
WALLSTEEL = dict(Body=("Metal", [72, 77, 80]))
CARTON, SACK, OLIVE = ("SmoothPlastic", [126, 102, 72]), ("Fabric", [134, 122, 96]), ("Metal", [74, 78, 60])

def quad(layer, k, plane, P):
    """A flat mark on face k: two triangles, no edge. Give it .02 of air."""
    P = outline(P)
    with at(face(k, plane)):
        Q = ccw(loc(k, P)); emit(layer, [(q.x, q.y, 0) for q in Q], [(0, 0, 1)] * len(Q), [list(range(len(Q)))])
def rivets(k, plane, spots, r=.07, h=.045, layer="Metal"):
    """Round heads, six triangles each."""
    P, N, F = [], [], []
    for q in spots:
        x, y = loc(k, [q])[0]; o = len(P); P.append((x, y, h)); N.append((0, 0, 1))
        for i in range(6): a = PI / 3 * i; P.append((x + r * math.cos(a), y + r * math.sin(a), 0)); N.append((math.cos(a), math.sin(a), .5))
        F += [[o, o + 1 + i, o + 1 + (i + 1) % 6] for i in range(6)]
    with at(face(k, plane)): emit(layer, P, N, F)
def four(k, plane, R, m=.12, **kw):
    a0, b0, a1, b1 = R; rivets(k, plane, [(a0 + m, b0 + m), (a1 - m, b0 + m), (a1 - m, b1 - m), (a0 + m, b1 - m)], **kw)
def joint(r, R, t, n=8, seg=16, layer="Metal"):
    """A pipe flange along local Y with nuts on its upper and lower face."""
    lathe(layer, [(r, 0), (R - .02, 0), (R, .03), (R, t - .03), (R - .03, t), (r, t)], seg, 0)
    for k, y in (("t", t), ("d", 0)): rivets(k, y, [((r + R) / 2 * math.sin(D(360 / n * (i + .5))), (r + R) / 2 * math.cos(D(360 / n * (i + .5)))) for i in range(n)], .08, .055, layer)
def ridge(layer, a, b, w, h):
    """A pressed bead from a to b on the local XY plane."""
    a, b = V((*a, 0)), V((*b, 0)); o = V((-(b - a).y, (b - a).x, 0)).normalized() * w; u = V((0, 0, h)); P, N, F = [], [], []
    for q in (o, -o): k = len(P); P += [a + q, b + q, b + u, a + u]; N += [q.normalized() * h + V((0, 0, w))] * 4; F.append([k, k + 1, k + 2, k + 3])
    emit(layer, P, N, F)
def sector(a0, a1, r0, r1, n=3, m=1):
    """Outline of a piece of a ring, in (x, z)."""
    A = lambda n: [D(a0 + (a1 - a0) * i / n) for i in range(n + 1)]
    return [(r1 * math.sin(a), r1 * math.cos(a)) for a in A(n)] + [(r0 * math.sin(a), r0 * math.cos(a)) for a in A(m)[::-1]]

# ================================================================ cooling hall
start("CoolantTank", look=STEELBLUE, game=BM + "dressCooling", replaces=["CoolantTank", "TankFoot", "TankBand"], place="CFrame.new(3.2, DOWN, z) for z in -9.5, 1",
      note="Glow is the level glass on the front. The game's upright pipe (1.3 across) goes into the neck, 1.4 across, open from y 11.4 to 12.")
R = 3.0
S = 24
lathe("Metal", [(3.4, 0), (3.4, .13), (3.36, .16), (2.7, .16)], S, 0); lathe("Dark", [(2.72, .14), (2.72, 1.2)], S, 0)
for i in range(10):                                       # skirt gussets, a foot bolt between each two
    with at(ry(36 * i + 18)): solid("Dark", [(a, y, z) for a in (-.08, .08) for y, z in ((.16, 2.65), (.16, 3.28), (.36, 3.28), (1.2, 2.9), (1.2, 2.65))], 0)
    with at(ry(36 * i)): rivets("t", .16, [(0, 3.1)], .13, .12)
lathe("Body", [(2.6, 1.0), (2.86, 1.12), (R, 1.4), (R, 9.55), (2.93, 9.95), (2.68, 10.4), (2.2, 10.82), (1.5, 11.12), (.7, 11.3)], S, 0)
for y in (2.0, 5.6, 9.4): lathe("Dark", [(R - .01, y - .17), (R + .1, y - .13), (R + .1, y + .13), (R - .01, y + .17)], S, 0)
for y in (2.0, 5.6, 9.4):                                 # where each band is drawn together
    with at(ry(152)):
        for x in (-.16, .16): box("Dark", (x, y, R + .16), (.1, .3, .26), 0)
        bar("Metal", (-.32, y, R + .2), (.32, y, R + .2), .05, 4, True)
with at(mv(0, 11.24, 0)): lathe("Metal", [(.92, 0), (.8, .12), (.8, .5)], 16, 0)
with at(mv(0, 11.7, 0)): joint(.68, 1.1, .24)
lathe("Dark", [(.68, 11.94), (.68, 11.3), (0, 11.3)], 16, 0)
# level glass: back plate, tube between two blocks, guard bars with hoops, marks
box("Dark", (0, 5.65, R - .02), (.94, 6.2, .32), .04)
cyl("Glow", "t", (0, 3.05, R + .22), .13, 5.2, 8, 0)
for y in (2.92, 8.38): box("Metal", (0, y, R + .22), (.4, .34, .3), 0); cyl("Metal", "r", (.18, y, R + .24), .07, .2, 5, 0); box("Accent", (.4, y + .1, R + .24), (.05, .36, .1), 0)
for s in both(): bar("Metal", (.27, 2.75, R + .33), (.27, 8.55, R + .33), .04, 4)
for y in (2.75, 4.2, 5.65, 7.1, 8.55): tube("Metal", [(-.27, y, R + .1), (-.27, y, R + .33), (.27, y, R + .33), (.27, y, R + .1)], .04, 4, .04, 1)
for i in range(11): quad("Accent", "f", R + .162, (-.4, 3.38 + i * .46, -.2 if i % 5 else -.16, 3.43 + i * .46))
# gauge with its own small line
with at(ry(33)):
    pl("Dark", "f", R - .06, (-.55, 5.95, .55, 7.75), .14, .03)
    with at(mv(0, 7.1, R + .08), rx(90)): lathe("Metal", [(.44, 0), (.44, .2), (.36, .24), (.36, .18)], 14, 0); lathe("Accent", [(.36, .17), (0, .17)], 14, 0)
    with at(mv(0, 7.1, R + .27), rz(-38)): box("Dark", (0, .1, 0), (.06, .4, .03), 0)
    tube("Metal", [(0, 6.7, R + .18), (0, 6.25, R + .18), (0, 6.25, R - .1)], .05, 6, .08, 1); cyl("Metal", "f", (0, 6.25, R + .08), .1, .2, 6, 0)
    four("f", R + .08, (-.55, 5.95, .55, 7.75), .13)
# drain: stub, ball valve with a lever, elbow down, cap
with at(ry(33)):
    cyl("Metal", "f", (0, 1.36, 2.8), .2, .28, 10, 0); cyl("Metal", "f", (0, 1.36, 3.04), .3, .08, 10, 0)
    box("Dark", (0, 1.36, 3.17), (.34, .34, .26), 0); box("Accent", (.3, 1.62, 3.17), (.75, .07, .14), 0); bar("Metal", (0, 1.5, 3.17), (0, 1.62, 3.17), .06, 6)
    cyl("Metal", "d", (0, 1.2, 3.17), .13, .5, 8, 0); cyl("Metal", "d", (0, .74, 3.17), .19, .16, 8, 0)
# manhole on the viewer's left
with at(ry(-62), mv(0, 4.0, 2.66), rx(90)):
    lathe("Body", [(1.0, 0), (1.0, .42)], 20, 0); lathe("Metal", [(1.0, .36), (1.18, .36), (1.18, .48), (1.06, .5)], 20, 0); lathe("Body", [(1.08, .5), (1.08, .56), (.9, .61), (0, .63)], 20, 0)
    rivets("t", .49, [(1.1 * math.sin(D(45 * i + 22.5)), 1.1 * math.cos(D(45 * i + 22.5))) for i in range(8)], .08, .08)
with at(ry(-62)):
    grip("Metal", "f", R + .28, (-.3, 3.85), (.3, 3.85), .06, .03, n=4); quad("Accent", "f", R + .31, (-.34, 4.2, .34, 4.45))
    tube("Dark", [(1.0, 4.95, R - .3), (.95, 4.95, R + .08), (.85, 5.25, R + .2), (0, 5.25, R + .3)], .06, 6, .15, 1); bar("Dark", (0, 5.27, R + .3), (0, 4.6, R + .3), .05, 6)
# back: a blank flange low down, plate, sensor head with its cable running down in a conduit
with at(ry(180)):
    cyl("Body", "f", (0, 3.6, 2.8), .55, .34, 14, 0)
    with at(mv(0, 3.6, 3.08), rx(90)):
        lathe("Metal", [(.5, 0), (.86, 0), (.86, .17), (.83, .2), (0, .2)], 16, 0)
        rivets("t", .2, [(.7 * math.sin(D(45 * i + 22.5)), .7 * math.cos(D(45 * i + 22.5))) for i in range(8)], .08, .06)
with at(ry(105)):
    box("Body", (0, 7.0, R + .1), (.9, 1.2, .46), .05); four("f", R + .33, (-.45, 6.4, .45, 7.6), .13, r=.055); pl("Dark", "f", R + .33, (-.24, 6.95, .24, 7.35), .02, 0)
    for x in (-.2, .2): tube("Rubber", [(x, 6.45, R + .15), (x, .1, R + .15)], .07, 6)
    for y in (1.35, 3.6): box("Metal", (0, y, R + .1), (.7, .14, .28), 0)
for a in (60, 180, 300):                                  # lifting eyes on the dome
    with at(ry(a)): solid("Dark", [(x, y, z) for x in (-.07, .07) for y, z in ((10.7, 1.85), (10.3, 2.62), (10.72, 2.66), (10.98, 2.5), (11.03, 2.3), (10.96, 2.12))], 0); cyl("Metal", "r", (-.09, 10.8, 2.42), .09, .18, 6, 0)

# ================================================================ food store
def rack():
    """The empty bay: half posts at both ends, three decks between beams."""
    for s in both():
        for z in (1, -1):
            box("Body", (2.2375, 4.51, z * 1.18), (.125, 8.98, .2), 0); pl("Dark", "t", 0, (1.94, z * 1.12 - .17, 2.28, z * 1.12 + .17), .06, 0); rivets("t", .06, [(2.05, z * 1.12)], .06, .05)
            for i in range(14): quad("Dark", "f" if z > 0 else "b", z * 1.3, (2.205, .4 + i * .62, 2.27, .6 + i * .62))
        for y in (.75, 3.0, 6.0, 8.7): bar("Body", (2.24, y, -1.1), (2.24, y, 1.1), .055, 4)
        for a, c in ((.75, 3.0), (6.0, 3.0), (6.0, 8.7)): bar("Body", (2.24, a, -1.1), (2.24, c, 1.1), .05, 4)
    for y in (.4, 3.4, 6.4):
        box("Metal", (0, y + .03, 0), (4.33, .14, 2.1), 0)
        for s in (1, -1): xp("Body", [(s * 1.05, y - .16), (s * 1.26, y - .16), (s * 1.26, y + .02), (s * 1.19, y + .1), (s * 1.05, y + .1)], -2.175, 2.175, 0); quad("Dark", "f" if s > 0 else "b", s * 1.28, (-.45, y - .11, .45, y - .01))
def carton(x, y, z, w, h, d, a=0, tape=1):
    with at(mv(x, y, z), ry(a)):
        box("Accent", (0, h / 2, 0), (w, h, d), .025)
        if tape: quad("Canvas", "t", h + .02, (-.09, -d / 2, .09, d / 2)); quad("Canvas", "f", d / 2 + .02, (-.09, h - .4, .09, h)); quad("Canvas", "b", -d / 2 - .02, (-.09, h - .4, .09, h))
        for k, s in (("f", 1), ("b", -1)): quad("Canvas", k, s * (d / 2 + .02), (-w / 2 + .12, .12, min(-w / 2 + .6, -.14), min(.48, h - .45)))
def tin(x, y, z, r=.3, h=.72, lab="Body"):
    with at(mv(x, y, z)):
        prism_up("Metal", ngon(r, 10, PI / 2), h, 0)
        lathe("Canvas", [(r + .02, .12), (r + .02, h - .14)], 10, 0)
def prism_up(layer, P, h, b=.02):
    with at(face("t", 0)): prism(layer, P, h, b)

NOTE = "Middle of the bay: bays stand every 4.6, their end posts are half as wide and meet. Shelf tops at y 0.5, 3.5 and 6.5. "
RACK = dict(game=BM + "shelves", replaces=["ShelfPost", "Shelf", "Stores"], place="CFrame.new(x0 + 2.3 + 4.6 * i, DOWN, z), kinds A, B, C in turn; turn every second one half round for more variety", views=["front", "back"])
TIN = ("Fabric", [168, 158, 128])
start("RackBayA", look=dict(Accent=CARTON, Canvas=TIN, **WALLSTEEL), note=NOTE + "Canvas is labels and tape.", **RACK)
rack()
carton(-1.15, .5, -.05, 1.75, 1.35, 1.85, 1.5); carton(-1.2, 1.85, .05, 1.5, .95, 1.6, -4); carton(.95, .5, .02, 1.9, 1.9, 1.8, -1)
for y in (3.5, 4.3):                                      # two trays of big tins
    ring("Accent", "t", y, (-2.05, -.98, -.05, .42), (-1.99, -.92, -.11, .36), .3, 0, 0, .02)
    quad("Accent", "t", y + .03, (-2.0, -.95, -.1, .4))
    for i in range(3):
        for j in range(2): tin(-1.7 + i * .65, y + .04, -.62 + j * .66)
carton(1.05, 3.5, -.08, 1.45, 1.15, 1.7, 3); carton(.95, 4.65, 0, 1.2, .7, 1.3, -8)
carton(-1.3, 6.5, 0, 1.5, 1.7, 1.75, 2); carton(.25, 6.5, .1, 1.2, .8, 1.5, -2, 0); carton(.2, 7.3, .0, 1.1, .8, 1.4, 5)
for x, z in ((1.4, .55), (1.55, -.15), (1.15, -.72)): tin(x, 6.5, z)

def sack(x, y, z, w, h, d, a=0):
    """A filled sack lying along X, flat below, with a sewn end each side."""
    P, N, F, n = [], [], [], 8
    ROW = ((-1, .12, .84), (-.86, .72, .97), (-.2, 1, 1), (.2, .98, 1), (.86, .74, .97), (1, .12, .84))
    for t, hh, ww in ROW:
        for j in range(n):
            q = 2 * PI * (j + .5) / n; c, s = math.cos(q), math.sin(q); f = lambda v, e: math.copysign(abs(v) ** e, v)
            P.append((t * w / 2, h * .5 * (hh * (f(s, .7) + 1)) + (1 - hh) * h * .34, d / 2 * ww * f(c, .6))); N.append((t ** 5 * 1.2, s * 1.2, c))
    G = []                                                # the printed band round the middle
    for i in range(5):
        for j in range(n): (G if i == 2 else F).append([i*n+j, i*n+(j+1)%n, (i+1)*n+(j+1)%n, (i+1)*n+j])
    k = len(P)
    for i, s in ((0, -1), (5, 1)): P += P[i*n:i*n+n]; N += [(s, 0, 0)] * n
    F += [list(range(k, k + n)), list(range(k + n, k + 2 * n))]
    with at(mv(x, y, z), ry(a)): emit("Canvas", P, N, F); emit("Accent", P[2*n:4*n], N[2*n:4*n], [[i - 2*n for i in g] for g in G])
start("RackBayB", look=dict(Accent=("SmoothPlastic", [58, 82, 96]), Canvas=SACK, **WALLSTEEL), note=NOTE + "Accent is the water drum and the print on the sacks.", **RACK)
rack()
with at(mv(-.95, 1.62, 0), rx(90)):                       # water drum lying in a cradle, tap to the front
    lathe("Accent", [(0, -1.02), (.88, -1.02), (.94, -.94), (.94, -.42), (1.0, -.36), (1.0, -.24), (.94, -.18), (.94, .18), (1.0, .24), (1.0, .36), (.94, .42), (.94, .94), (.88, 1.02), (.8, .96), (0, .96)], 14, 0)
for z in (-.62, .62): solid("Dark", [(-.95 + s * a, y, z + q) for s in (1, -1) for a, y in ((1.0, .5), (1.0, .98), (.6, .78), (.0, .66)) for q in (-.08, .08)], 0)
cyl("Dark", "f", (-.95, 1.05, .96), .12, .12, 8, 0); tube("Metal", [(-.95, 1.05, 1.02), (-.95, 1.05, 1.18), (-.95, .84, 1.18)], .05, 6, .05, 1); box("Metal", (-.95, 1.2, 1.1), (.22, .05, .06), 0); cyl("Dark", "f", (-.95, 2.2, .96), .14, .06, 8, 0)
sack(1.05, .5, .0, 1.95, .62, 1.75, 2); sack(1.12, 1.08, .02, 1.85, .58, 1.6, -5); sack(1.0, 1.62, .05, 1.8, .56, 1.65, 4)
sack(-1.12, 3.5, 0, 1.9, .66, 1.8, -2); sack(-1.05, 4.12, .04, 1.85, .6, 1.65, 5); sack(1.0, 3.5, .0, 1.9, .64, 1.75, 3)
sack(-.1, 6.5, .0, 2.0, .66, 1.8, 4); sack(-.05, 7.12, .02, 1.85, .6, 1.6, -4)
with at(mv(1.55, 6.5, .1)): lathe("Dark", [(.42, 0), (.5, .95), (.54, .95), (.54, 1.06), (0, 1.08)], 10, 0); tube("Metal", [(-.53, .9, 0), (-.5, 1.2, .1), (.5, 1.2, .1), (.53, .9, 0)], .03, 4, .2, 1)

start("RackBayC", look=dict(Accent=OLIVE, Cans=("Metal", [94, 86, 64]), **WALLSTEEL), note=NOTE + "Accent is the crates, Cans the jerry cans.", **RACK)
def crate(x, y, z, w, h, d, a=0):
    with at(mv(x, y, z), ry(a)):
        box("Accent", (0, h / 2, 0), (w, h, d), .03)
        box("Accent", (0, h - .2, 0), (w + .08, .1, d + .08), 0)
        for s in (1, -1):
            box("Dark", (s * w * .32, h / 2, 0), (.16, h + .06, d + .06), 0)
            box("Metal", (s * w * .32, h - .24, 0), (.12, .32, d + .2), 0)
            quad("Dark", "f" if s > 0 else "b", s * (d / 2 + .02), (-w * .16, h * .22, w * .16, h * .5))
def jerry(x, y, z, a=0):
    """Narrow end to the front."""
    with at(mv(x, y, z), ry(a)):
        with at(mv(-.23, 0, 0)): xp("Cans", [(-.5, .06), (-.44, 0), (.44, 0), (.5, .06), (.5, .98), (.2, 1.24), (-.44, 1.24), (-.5, 1.18)], 0, .46, .05)
        for s in both():
            with at(face("r", .23)):
                for p, q in (((-.36, .14), (.36, .92)), ((-.36, .92), (.36, .14))): ridge("Cans", p, q, .06, .045)
        for x1 in (-.14, 0, .14): tube("Cans", [(x1, 1.2, -.36), (x1, 1.4, -.3), (x1, 1.4, .06), (x1, 1.2, .12)], .035, 3, 0, 1)
        with at(mv(0, 1.08, .38), rx(49)): cyl("Dark", "t", (0, -.02, 0), .13, .14, 8, 0)
rack()
crate(-1.05, .5, 0, 1.95, 1.3, 1.8, 1); crate(1.1, .5, .02, 1.8, 1.05, 1.75, -2); crate(1.0, 1.55, 0, 1.6, .85, 1.5, 3)
for x, a in ((-1.75, 2), (-1.2, -3), (-.62, 1)): jerry(x, 3.5, .3 if x < 0 else .15, a)
crate(1.0, 3.5, 0, 1.6, 1.5, 1.7, -3)
crate(-.75, 6.5, 0, 2.4, 1.0, 1.7, -1); jerry(1.2, 6.5, .2, 4)

start("Freezer", look=dict(Body=("Metal", [132, 140, 141]), Glow=("Neon", [150, 205, 235])), game=BM + "dressFood", replaces=["Freezer", "FreezerDoor", "FreezerHandle"], place="CFrame.new(x, DOWN, box.z0 + 2) * CFrame.Angles(0, pi, 0) for x in -32.4, -13: the front looks into the room",
      note="Glow is the thermometer beside the door. Door is shut and does not move. Keep the old Freezer block unseen to bump into.")
box("Dark", (0, .14, -.1), (5.7, .28, 3.5), 0); box("Dark", (0, 3.8, -.15), (5.84, 7.1, 3.54), 0)
for s in both():                                          # insulated panels: two a side, a corner post, joints dark
    for z0, z1 in ((-1.94, -.12), (-.04, 1.5)): pl("Body", "r", 2.87, (z0, .3, z1, 7.3), .1, .035)
    pl("Metal", "r", 2.96, (-1.9, .34, 1.46, .95), .04, 0)
box("Body", (0, 7.34, -.1), (6, .2, 3.8), .04)
for x0, x1, y0, y1 in ((-3, -2.02, .3, 7.24), (1.86, 3, .3, 7.24), (-1.98, 1.82, 6.62, 7.24)): pl("Body", "f", 1.6, (x0, y0, x1, y1), .14, .035)
ring("Metal", "f", 1.6, (-2.0, .28, 1.84, 6.64), (-1.76, .46, 1.6, 6.4), .2, .025, 0, 0); box("Metal", (-.08, .34, 1.74), (3.4, .12, .3), .02)
pl("Rubber", "f", 1.6, (-1.78, .44, 1.62, 6.42), .06, 0); pl("Body", "f", 1.66, (-1.7, .52, 1.54, 6.34), .2, .06, .1)
pl("Metal", "f", 1.86, (-1.55, .64, 1.39, 1.7), .03, 0); rivets("f", 1.89, [(x, y) for x in (-1.42, 1.26) for y in (.77, 1.57)], .06, .03)
for y in (1.35, 3.45, 5.55):                              # hinges: strap on the door, knuckle, leaf on the frame
    pl("Dark", "f", 1.86, [(-1.75, y - .2), (-1.0, y - .13), (-.8, y), (-1.0, y + .13), (-1.75, y + .2)], .07, .015); pl("Dark", "f", 1.74, (-2.4, y - .2, -1.95, y + .2), .1, 0); rivets("f", 1.84, [(-2.2, y)], .07)
    cyl("Metal", "t", (-1.87, y - .27, 1.87), .1, .54, 8, 0); rivets("f", 1.93, [(-1.5, y), (-1.12, y)], .07)
# long lever: base on the door, keeper on the frame
pl("Dark", "f", 1.86, (.98, 3.3, 1.36, 4.5), .05, .02, .08); cyl("Metal", "f", (1.17, 4.2, 1.9), .13, .1, 10, 0)
with at(mv(1.17, 4.2, 1.95), rz(-6)): box("Metal", (0, -.62, 0), (.15, 1.6, .07), .02); box("Rubber", (0, -1.1, 0), (.2, .7, .1), .04)
box("Dark", (1.72, 4.2, 1.85), (.34, .5, .24), .03); box("Metal", (1.45, 4.2, 1.91), (.36, .16, .1), 0)
# thermometer, switch and conduit on the right
box("Dark", (2.42, 5.35, 1.8), (.76, .62, .2), .03, .06); pl("Glow", "f", 1.9, (2.14, 5.36, 2.7, 5.54), .02, 0); pl("Metal", "f", 1.9, (2.14, 5.14, 2.36, 5.24), .025, 0); pl("Accent", "f", 1.9, (2.48, 5.14, 2.7, 5.24), .025, 0)
tube("Metal", [(2.42, 5.6, 1.82), (2.42, 7.6, 1.82), (2.1, 7.75, 1.6), (2.0, 7.75, 1.3)], .05, 5, .15, 1); box("Dark", (2.42, 6.6, 1.78), (.26, .1, .16), 0)
quad("Accent", "f", 1.88, [(-.6, 5.2), (.44, 5.2), (.44, 5.75), (-.6, 5.75)])
# cooling unit on the roof
box("Dark", (-.2, 7.52, -.1), (4.6, .2, 3.0), 0); box("Body", (-.2, 8.28, -.15), (4.9, 1.4, 3.0), .06, .12)
for x in (-1.35, .55):
    pl("Dark", "f", 1.35, (x - .75, 7.72, x + .75, 8.86), .05, 0, .16)
    with at(mv(x, 8.29, 1.4), rx(90)): lathe("Metal", [(.54, 0), (.52, .11), (.45, .11), (.42, .02)], 14, 0); lathe("Rubber", [(.43, .015), (0, .015)], 14, 0)
    for i in range(5):                                    # the still fan behind its guard
        with at(mv(x, 8.29, 1.425), rz(72 * i)): quad("Dark", "f", 0, [(-.05, .08), (.05, .08), (.22, .38), (-.03, .42)])
    with at(mv(x, 8.29, 1.5)):
        torus("Metal", .27, .022, 10, 3); cyl("Metal", "f", (0, 0, -.02), .09, .04, 6, 0)
        for a in (0, 60, 120):
            with at(rz(a + 20)): box("Metal", (0, 0, 0), (1.0, .04, .03), 0)
box("Metal", (1.76, 8.28, 1.38), (.6, 1.0, .1), 0); louvre("Dark", "f", 1.432, (1.52, 7.9, 2.0, 8.66), 5, .05)
for z in (-1.0, -.6): tube("Rubber", [(2.2, 8.0, z), (2.75, 8.0, z), (2.75, 7.4, z)], .11, 6, .2, 1)
for s in (-1, 1): louvre("Dark", "l" if s < 0 else "r", -2.651 if s < 0 else 2.251, (-1.2, 7.85, .9, 8.7), 5, .05)
box("Metal", (-.2, 8.985, -.15), (2.0, .03, .9), 0)

start("AirDuct", float=1, look=dict(Body=("Metal", [112, 116, 116])), views=["low", "front"], game=BM + "dressFood", replaces=["Duct"], place="CFrame.new(box.x0 + 3.375 + 6.75 * i, LID - 1.4, -17.5), flange to flange", note="The outlet's slats look down. The rods go up 1.4 from the middle, to the ceiling.")
def creased(k, plane, R, h):
    """A sheet panel folded a little proud along its diagonals."""
    a0, b0, a1, b1 = R; Q = ccw(loc(k, rect(*R))); c = sum(Q, V((0, 0))) / 4; P, N, F = [], [], []
    for i in range(4):
        a, b = V((*Q[i], 0)), V((*Q[(i + 1) % 4], 0)); m = V((*c, h)); n = (b - a).cross(m - a).normalized(); F.append([len(P), len(P) + 1, len(P) + 2]); P += [a, b, m]; N += [n] * 3
    with at(face(k, plane)): emit("Body", P, N, F)
box("Body", (0, 0, 0), (6.6, 1.6, 2.0), 0)
for x in (-3.375, 3.235): xp("Metal", [(-1.1, -.9), (1.1, -.9), (1.1, .9), (-1.1, .9)], x, x + .14, .025)
for x0, x1 in ((-3.2, -.09), (.09, 3.2)):
    for k, p, R in (("f", 1.0, (x0, -.78, x1, .78)), ("b", -1.0, (x0, -.78, x1, .78)), ("t", .8, (x0, -.98, x1, .98))): creased(k, p, R, .05)
xp("Metal", [(-1.06, -.79), (1.06, -.79), (1.06, .86), (-1.06, .86)], -.06, .06, 0)
for k, s in (("f", 1), ("b", -1)):                        # a hatch to look in, each side
    pl("Body", k, s * 1.0, (2.36, -.5, 3.06, .5), .07, .02); four(k, s * 1.07, (2.36, -.5, 3.06, .5), .1, r=.05, h=.025)
pl("Dark", "d", -.8, (-1.1, -.72, 1.1, .72), .02, 0); ring("Metal", "d", -.8, (-1.3, -.86, 1.3, .86), (-1.12, -.68, 1.12, .68), .1, .02, 0, 0)
for i in range(6):
    with at(mv(0, -.85, -.55 + i * .22), rx(38)): box("Dark", (0, 0, 0), (2.24, .03, .17), 0)
for x in (-2.1, 2.1):
    for s in (1, -1): box("Dark", (x, .01, s * 1.065), (.18, 1.8, .07), 0)
    box("Dark", (x, .87, 0), (.18, .08, 2.06), 0); box("Dark", (x, -.85, 0), (.18, .08, 2.06), 0)
    cyl("Metal", "t", (x, .9, 0), .13, .12, 6, .02); bar("Metal", (x, .95, 0), (x, 1.4, 0), .06, 6); cyl("Metal", "t", (x, 1.33, 0), .2, .07, 8, 0)

# ================================================================ power house
start("CableBox", look=dict(Glow=("Neon", [255, 170, 70]), **WALLSTEEL), views=["front", "side", "back"], game="src/server/SystemsDecor.luau buildPower", replaces=["CableBox"], place="base * CFrame.new(-5.1, 0, -0.85)", note="The three glands are at game -X, y 2.3, z -0.75, 0 and 0.75: the ends of the three PowerCables go into them. The big cover is at game +X, towards the console. Glow is the lamp.")
box("Dark", (0, .12, 0), (1.3, .24, 2.5), 0); box("Dark", (-.03, 1.54, 0), (1.14, 2.6, 2.46), 0)
pl("Body", "f", 1.2, (-.58, .3, .52, 2.78), .1, .035, .08); pl("Body", "b", -1.2, (-.58, .3, .52, 2.78), .1, .035, .08)
solid("Body", [(x, y, z) for x, y in ((-.68, 2.78), (.62, 2.78), (.62, 2.9), (-.62, 3.0)) for z in (-1.3, 1.3)], .03)
pl("Body", "l", -.6, (-1.14, .34, 1.14, 2.7), .07, .03, .1)                               # cover: hinges at the back edge, latches at the front
for y in (.8, 1.52, 2.24): pl("Dark", "l", -.67, (.86, y - .16, 1.06, y + .16), .03, 0); pl("Accent", "l", -.695, (.9, y - .12, 1.02, y + .07), .035, .012)
for y in (.75, 2.3): box("Metal", (-.65, y, -1.17), (.1, .4, .1), 0)
louvre("Dark", "l", -.671, (-.75, .6, .6, 1.2), 5, .03); quad("Accent", "l", -.69, [(-.3, 1.65), (.1, 1.65), (-.1, 2.0)])
pl("Metal", "r", .54, (-1.1, 1.92, 1.1, 2.68), .04, 0); four("r", .58, (-1.1, 1.92, 1.1, 2.68), .09, r=.05)
for z in (-.75, 0, .75):
    with at(mv(.56, 2.3, z), AX): lathe("Metal", [(.27, 0), (.27, .07), (.19, .09), (.19, .15), (.13, .15), (.13, .05)], 8, 0)
pl("Body", "r", .54, (-1.1, .34, 1.1, 1.8), .05, .025, .08); four("r", .59, (-1.1, .34, 1.1, 1.8), .12, r=.055)
pl("Dark", "f", 1.3, (-.3, 2.1, .24, 2.5), .03, 0, .05); pl("Glow", "f", 1.32, (-.2, 2.22, .14, 2.38), .03, 0); four("f", 1.3, (-.58, .3, .52, 2.78), .12, r=.055)
vent("f", 1.3, (-.36, .6, .3, 1.3), 5, .06, .025); quad("Accent", "f", 1.32, (-.3, 1.62, .24, 1.8))

# ================================================================ every room
start("BayLamp", float=1, look=dict(Glow=("Neon", [255, 240, 214]), **WALLSTEEL), views=["low", "under", "front"], game=BM + "lamp", replaces=["LampTray", "LampRod", "Lamp"], place="CFrame.new(x, ceiling, z), turned a quarter where the lamp runs along z; for lengths other than 9 scale X", note="Glow is the tube, 8.4 long: the SurfaceLight goes there, on its Bottom.")
xp("Body", [(-.7, -1.46), (-.64, -1.46), (-.34, -1.24), (.34, -1.24), (.64, -1.46), (.7, -1.46), (.38, -1.14), (-.38, -1.14)], -4.4, 4.4, 0)
for s in both():
    xp("Dark", [(-.7, -1.48), (-.38, -1.595), (.38, -1.595), (.7, -1.48), (.7, -1.4), (.4, -1.1), (-.4, -1.1), (-.7, -1.4)], 4.36, 4.5, 0); box("Dark", (4.29, -1.42, 0), (.18, .3, .34), 0)
    bar("Metal", (3.0, -1.16, 0), (3.0, -.05, 0), .05, 5); cyl("Dark", "t", (3.0, -.09, 0), .2, .09, 6, 0); box("Dark", (3.0, -1.09, 0), (.4, .1, .4), 0)
cyl("Glow", "r", (-4.2, -1.44, 0), .13, 8.4, 8, 0)
for x in (-3.4, -1.7, 0, 1.7, 3.4): tube("Metal", [(x, -1.42, -.6), (x, -1.575, -.3), (x, -1.575, .3), (x, -1.42, .6)], .025, 3, 0, 1)
for z in (-.3, .3): bar("Metal", (-4.38, -1.575, z), (4.38, -1.575, z), .025, 3)
box("Dark", (0, -1.05, 0), (1.3, .2, .44), 0); bar("Rubber", (.3, -1.0, 0), (.3, 0, 0), .04, 4)

start("DoorFrame", look=dict(Accent=("SmoothPlastic", [160, 124, 48]), **WALLSTEEL), views=["front", "low", "back"], game=BM + "buildDoorways", replaces=["Jamb", "Lintel"], place="CFrame.new(middle), turned a quarter where the way runs along x", note="For walls 1 thick: the frame grips them, 0.3 proud on each side. The way through stays 6.4 wide and 8.6 high.")
for s in both():
    with at(face("t", 0)): prism("Body", loc("t", [(3.24, -.7), (3.32, -.74), (3.94, -.74), (3.94, -.5), (3.5, -.5), (3.5, .5), (3.94, .5), (3.94, .74), (3.32, .74), (3.24, .7)]), 9.3, 0)
    box("Rubber", (3.24, 4.35, 0), (.06, 8.5, .24), 0)
    for z in (-.44, .44): box("Dark", (3.24, 4.35, z), (.05, 8.5, .1), 0)
for s in (1, -1): xp("Body", [(s * .5, 8.66), (s * .72, 8.66), (s * .74, 8.72), (s * .74, 9.29), (s * .5, 9.29)], -3.3, 3.3, 0)
xp("Body", [(-.6, 8.64), (.6, 8.64), (.6, 9.0), (-.6, 9.0)], -3.3, 3.3, 0); xp("Rubber", [(-.12, 8.61), (.12, 8.61), (.12, 8.7), (-.12, 8.7)], -3.24, 3.24, 0)
for q in (1, -1):
    k = "f" if q > 0 else "b"; p = q * .74
    for s in (1, -1):
        pl("Dark", k, p, [(s * 3.98, 9.34), (s * 2.2, 9.34), (s * 2.2, 8.98), (s * 3.24, 8.72), (s * 3.24, 8.64), (s * 3.3, 7.9), (s * 3.98, 7.2)], .035, .012)
        rivets(k, p + q * .035, [(s * 3.78, 9.14), (s * 2.42, 9.16), (s * 3.02, 9.12), (s * 3.78, 8.5), (s * 3.78, 7.72)], .1, .02)
        pl("Metal", k, p, (min(s * 3.3, s * 3.98), .02, max(s * 3.3, s * 3.98), .9), .035, 0); rivets(k, p + q * .035, [(s * 3.42, .2), (s * 3.86, .2), (s * 3.42, .72), (s * 3.86, .72)], .06, .02)
        pl("Dark", k, p, (min(s * 3.5, s * 3.74), 3.1, max(s * 3.5, s * 3.74), 6.9), .02, 0); rivets(k, p, [(s * 3.83, y) for y in (3.3, 4.5, 5.7, 6.7)], .07, .04)   # stiffener let into the face
        for i in range(3): y = 1.0 + i * .62; pl("Accent", k, p, [(s * 3.32, y), (s * 3.92, y + .3), (s * 3.92, y + .6), (s * 3.32, y + .3)], .02, 0)
for s in both():
    pl("Metal", "l", 3.24, (-.68, .02, .68, 1.3), .035, 0); rivets("l", 3.206, [(z, y) for z in (-.54, .54) for y in (.18, 1.14)], .06, .006)
    for y in (2.6, 4.5, 6.4):                             # wedges the door's dogs pull up on
        solid("Metal", [(x, y + a, z) for x, z in ((3.24, -.32), (3.24, .3), (3.205, .1), (3.205, .3)) for a in (-.3, .3)], 0)
for q in (1, -1): box("Dark", (0, 9.0, q * .65), (1.1, .5, .26), 0); rivets("f" if q > 0 else "b", q * .78, [(-.42, 9), (.42, 9)], .07, .01)

start("PoleBase", views=["front", "top"], game=BM + "buildPole", replaces=["PoleFoot"], place="CFrame.new(pole.x, pole.foot, pole.z)", note="The pole (0.5 across) stands in the collar.")
lathe("Metal", [(2.5, 0), (2.5, .27), (2.44, .33), (2.26, .33), (2.26, .15)], 24, 0); lathe("Dark", [(2.3, .2), (.8, .2)], 8, 0)
for i in range(6): pl("Rubber", "t", .16, sector(60 * i + 1.2, 60 * i + 58.8, 1.08, 2.21, 3), .22, .05)
lathe("Dark", [(.92, .18), (.92, .29), (.88, .32), (.48, .34)], 8, 0); lathe("Metal", [(.5, .3), (.5, .46), (.46, .5), (.24, .5)], 10, 0)
rivets("t", .325, [(.71 * math.sin(D(60 * i)), .71 * math.cos(D(60 * i))) for i in range(6)], .1, .08)

# ================================================================ up in the hall
MH = "src/server/MoreHazards.luau "
start("GaleFan", float=1, wall=1, look=dict(Body=("Metal", [84, 88, 84]), Glow=("Neon", [190, 44, 32])), views=["front", "side", "low"], game=MH + "buildFan", replaces=["Duct", "Housing", "Guard", "Beacon", "Boss", "Blade"], place="FAN (looks along -Z, as the model's front)", note="Origin: middle of the fan, on the wall. Glow is the beacon under the fan: keep its PointLight.",
      moving=dict(Rotor=dict(pivot=(0, 0, .6), axis=(0, 0, 1), motion="turns about Z behind the guard, 0.6 in front of the wall")))
with at(rx(90)):
    lathe("Body", [(3.44, .02), (3.9, .02), (3.9, .18), (3.66, .2), (3.66, .96), (3.88, 1.0)], 32, 0); lathe("Body", [(3.44, 1.1), (3.44, .02)], 32, 0)
    lathe("Metal", [(3.4, .98), (3.9, .98), (3.9, 1.12), (3.4, 1.12), (3.4, .98)], 32, .03)
    lathe("Rubber", [(3.46, .06), (0, .06)], 32, 0)
    for i in range(12):
        with at(ry(30 * i + 15)): solid("Dark", [(x, y, z) for x in (-.06, .06) for y, z in ((.18, 3.6), (.18, 3.86), (.5, 3.74), (.98, 3.84), (.98, 3.6))], 0)
        with at(ry(30 * i)): rivets("t", 1.12, [(0, 3.65)], .11, .08)
    for i in range(3):
        with at(ry(120 * i + 60)): box("Dark", (0, .11, 1.9), (.36, .1, 3.1), 0)
    lathe("Dark", [(.7, .06), (.7, .24), (.5, .28), (0, .28)], 14, 0)
for r, z in ((1.3, 1.31), (2.1, 1.28), (2.9, 1.245)):
    with at(mv(0, 0, z)): torus("Dark", r, .045, 24, 4)
for i in range(8):
    a = D(45 * i + 22.5); c, s = math.cos(a), math.sin(a); tube("Dark", [(3.6 * c, 3.6 * s, 1.1), (3.42 * c, 3.42 * s, 1.21), (.5 * c, .5 * s, 1.33)], .055, 4, .05, 1)
cyl("Dark", "f", (0, 0, 1.28), .62, .08, 14, .03); rivets("f", 1.36, [(.42 * math.sin(D(60 * i)), .42 * math.cos(D(60 * i))) for i in range(6)], .07, .03)
box("Dark", (0, -3.98, .4), (1.9, .3, .6), .04); box("Dark", (0, -4.3, .12), (1.8, .62, .22), .03); box("Glow", (0, -4.3, .42), (1.4, .4, .4), .05)
for x in (-.42, .42): tube("Metal", [(x, -4.05, .3), (x, -4.05, .7), (x, -4.56, .7), (x, -4.56, .2)], .035, 4, .06, 1)
bar("Metal", (-.8, -4.3, .7), (.8, -4.3, .7), .035, 4)
def blade(layer):
    """One twisted, hollow-ground blade standing up from the boss."""
    S = ((.45, .8, 46), (1.2, 1.15, 38), (2.2, 1.45, 29), (3.2, 1.5, 21)); T = .045; P, N, F = [], [], []
    rows = []
    for r, c, a in S:
        ca, sa = math.cos(D(a)), math.sin(D(a)); row = []
        for u, w in ((-.5, 0), (-.12, .12), (.5, 0)):
            x = u * c; z = w * c; row.append(V((x * ca + z * sa, r, -x * sa + z * ca)))
        rows.append((row, V((sa, 0, ca)), V((ca, 0, -sa))))
    for side in (1, -1):
        for (r0, n0, _), (r1, n1, _) in zip(rows, rows[1:]):
            for j in range(2):
                k = len(P)
                for q, n in ((r0[j], n0), (r0[j + 1], n0), (r1[j + 1], n1), (r1[j], n1)): P.append(q + n * T * side); N.append(n * side + (V((0, 0, 0))))
                F.append([k, k + 1, k + 2, k + 3])
    for j, sg in ((0, -1), (2, 1)):
        for (r0, n0, u0), (r1, n1, u1) in zip(rows, rows[1:]):
            k = len(P); P += [r0[j] + n0 * T, r1[j] + n1 * T, r1[j] - n1 * T, r0[j] - n0 * T]; N += [u0 * sg, u1 * sg, u1 * sg, u0 * sg]; F.append([k, k + 1, k + 2, k + 3])
    r, n, _ = rows[-1]
    for j in range(2): k = len(P); P += [r[j] + n * T, r[j + 1] + n * T, r[j + 1] - n * T, r[j] - n * T]; N += [V((0, 1, 0))] * 4; F.append([k, k + 1, k + 2, k + 3])
    emit(layer, P, N, F)
with group("Rotor"), at(mv(0, 0, .6)):
    for i in range(5):
        with at(rz(72 * i)): blade("Metal")
    with at(rx(90)): lathe("Dark", [(0, -.28), (.6, -.28), (.65, -.22), (.65, .22), (.5, .42), (.22, .5), (0, .5)], 16, 0)
    for i in range(5):
        with at(rz(72 * i + 36)): rivets("f", .42, [(0, .36)], .06, .06)

start("Searchlight", float=1, look=dict(Body=("Metal", [70, 74, 72]), Glow=("Neon", [255, 176, 60])), views=["front", "side", "back"], game=MH + "buildEye", replaces=["Housing", "Rim", "Fin", "Lens", "Yoke"], place="the Head's frame: at = CFrame.lookAt(from, aim); weld or put it in Head, which the client turns", note="Origin: the middle the head turns about. Glow is the lens, its face at game z -1.48.")
with at(rx(90)):
    lathe("Body", [(0, -1.09), (.5, -1.09), (.72, -1.02), (1.0, -.86), (1.12, -.68), (1.12, .95)], 24, 0)
    for z in (-.66, -.4, -.14, .12): lathe("Dark", [(1.1, z), (1.33, z), (1.33, z + .09), (1.1, z + .09)], 24, 0)
    lathe("Dark", [(1.1, .72), (1.35, .8), (1.35, 1.26), (1.24, 1.42), (1.06, 1.42), (1.02, 1.2)], 24, 0)
    lathe("Glow", [(1.05, 1.26), (.75, 1.36), (.4, 1.4), (0, 1.41)], 20, 0)
    for i in range(8):
        with at(ry(45 * i + 22.5)): rivets("t", 1.41, [(0, 1.15)], .07, .05)
    for i in range(4):                                    # clips that hold the glass
        with at(ry(90 * i)): box("Metal", (0, 1.03, 1.325), (.22, .34, .05), 0)
for x in (-.52, 0, .52): box("Dark", (x, 0, 1.445), (.05, 2 * math.sqrt(1.1 - x * x), .07), 0)
for s in both():
    solid("Dark", [(x, y, z) for x in (1.14, 1.3) for y, z in ((-.34, -.45), (.34, -.45), (-.34, .62), (.34, .62), (-.2, .76), (.2, .76))], .03)
    cyl("Metal", "r", (1.28, 0, .1), .24, .07, 8, .02)
    solid("Dark", [(x, y, z) for x, z in ((1.16, -.4), (1.3, -.4), (.94, -1.04), (1.04, -1.12)) for y in (-.2, .2)], .02)
box("Dark", (0, 0, -1.08), (2.0, .4, .1), .02); cyl("Metal", "b", (0, 0, -1.12), .2, .06, 8, .02); cyl("Rubber", "b", (0, 0, -1.16), .1, .04, 6, 0)

start("SearchlightMount", float=1, look=dict(Body=("Metal", [70, 74, 72])), views=["low", "front"], game=MH + "buildEye", replaces=["Mount", "MountPlate"], place="CFrame.new(from): origin at the lamp's middle, ceiling at 4.8", note="Stands still while the lamp turns: nothing of it is nearer than 1.6 to the origin.")
pl("Dark", "d", 4.8, (-1.2, -1.2, 1.2, 1.2), .3, .05, .22); bolts("d", 4.5, [(x, z) for x in (-.9, .9) for z in (-.9, .9)], .13, h=.08); pl("Metal", "d", 4.5, ngon(.5, 6), .08, 0)
cyl("Body", "t", (0, 3.1, 0), .3, 1.42, 10, 0)
with at(mv(0, 2.62, 0)): lathe("Dark", [(0, 0), (.72, 0), (.72, .5), (.6, .62), (.28, .66)], 12, 0)
box("Body", (0, 2.98, -.72), (.6, .5, .6), 0)
solid("Body", [(s * x, y, z) for s in (1, -1) for x, y in ((1.55, 2.66), (2.02, 2.2), (1.3, 2.2)) for z in (-.3, .3)], .04)
for s in both():
    solid("Body", [(x, y, z) for x in (1.86, 2.04) for y, z in ((2.3, -.3), (2.3, .3), (-.2, -.18), (-.2, .18))], .03); rivets("r", 2.04, [(-.12, 2.05), (.12, 2.05)], .07, .05)
    cyl("Metal", "l", (1.88, 0, 0), .15, .26, 6, 0); cyl("Metal", "r", (2.03, 0, 0), .13, .07, 6, 0)
tube("Rubber", [(.4, 4.5, -.5), (.4, 3.6, -.7), (.3, 3.2, -.85)], .05, 5, .2, 1)

start("Loudspeaker", float=1, wall=1, look=dict(Body=("Metal", [80, 84, 72])), views=["front", "side"], game="src/server/Decor.luau (SpeakerPlate) and src/server/Room.luau (Speaker)", replaces=["SpeakerPlate"], place="CFrame.new(0, 16, halfZ - 0.5): its front looks into the hall", note="The part Speaker in Room.luau carries EON's voice: keep it, unseen (Transparency 1), for the client looks for it.")
pl("Dark", "f", 0, (-4, -2.5, 4, 2.5), .14, .035, .25); four("f", .14, (-4, -2.5, 4, 2.5), .3, r=.12, h=.08); rivets("f", .14, [(0, -2.2), (0, 2.28)], .12, .08)
for s in both():
    X = 2.02; pl("Body", "f", .14, (X - 1.86, -2.02, X + 1.8, 2.02), .16, .04, .5)
    with at(mv(X, 0, 0), rx(90)):
        lathe("Body", [(1.72, .3), (1.72, .72), (1.64, .8), (1.5, .8), (1.44, .7)], 24, 0); lathe("Dark", [(1.46, .73), (1.08, .5), (.66, .36), (.66, .3)], 24, 0)
        lathe("Metal", [(.68, .34), (.5, .4), (.2, .56), (0, .6)], 14, 0)
    for i in range(7):                                    # flat bars across the mouth
        y = -1.2 + .4 * i; box("Dark", (X, y, .77), (2 * math.sqrt(1.53 ** 2 - y * y), .1, .07), 0)
    box("Dark", (X, 0, .82), (.12, 3.1, .06), 0)
    four("f", .3, (X - 1.86, -2.02, X + 1.8, 2.02), .36, r=.1, h=.07)
    tube("Rubber", [(.12, -.55, .28), (.12, -1.1, .28), (.12, -1.75, .28), (.75, -1.8, .36)], .06, 4, .15, 1)
box("Dark", (0, -.1, .34), (.5, .95, .42), .04); four("f", .55, (-.25, -.575, .25, .375), .09, r=.045); tube("Metal", [(0, .3, .3), (0, 2.5, .3)], .09, 6); box("Metal", (0, 1.4, .26), (.4, .14, .26), 0)

if __name__ == "__main__": build("basement")
