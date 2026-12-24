"""The comms tower, its hut and board, the control room's things and the road's: 22 models (docs/MODELS.md).

python assets/tower/build_tower.py -- [norender | quick] [only=RadioHut] [views=front,back] [prof] [spp=16]
Tools, axes and layers: assets/kit/shapes.py. X to the viewer's right, Y up, front +Z; the game has it turned half round.
"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "kit"))
from shapes import *
here(__file__)

CT, CR, OUTS = "src/server/CommsTower.luau ", "src/server/ControlRoom.luau ", "src/server/Outside.luau "
YARD = ("Metal", [84, 90, 76]); STEEL = ("Metal", [72, 77, 80]); RED = ("Metal", [146, 38, 28])
WHITE, WARN, AMBER = ("Neon", [206, 228, 255]), ("Neon", [255, 58, 44]), ("Neon", [255, 176, 74])

def angle(layer, a, b, n, w=.28, t=.07, flip=1, off=0):
    """Angle steel from a to b: a flat w wide lying across n, and one leg standing up along n (flip -1: along -n)."""
    a, b = V(a), V(b); d = (b - a).normalized(); n = V(n); n = (n - d * n.dot(d)).normalized() * flip; v = n.cross(d); L = (b - a).length
    m = M((v, n, d)).transposed().to_4x4(); h = w / 2
    with at(M.Translation(a + n * off) @ m): prism(layer, [(-h, 0), (h, 0), (h, t), (t - h, t), (t - h, w), (-h, w)], L, 0, 0, True)
def slab(layer, P, o, u, v, t, b=0):
    """A plate with outline P in the plane of u and v at o, t thick, half to each side."""
    u, v = V(u).normalized(), V(v); v = (v - u * v.dot(u)).normalized(); w = u.cross(v)
    with at(M.Translation(V(o) - w * t / 2) @ M((u, v, w)).transposed().to_4x4()): prism(layer, P, t, b, 0, True)
def plain(layer, k, plane, P, t): pl(layer, k, plane, P, t, 0)
def hexes(o, u, v, spots, r=.09, h=.09, layer="Dark"):
    """Bolt heads on the plane of u and v at o."""
    u, v = V(u).normalized(), V(v); v = (v - u * v.dot(u)).normalized(); w = u.cross(v)
    for x, y in spots:
        with at(M.Translation(V(o)) @ M((u, v, w)).transposed().to_4x4(), mv(x, y, 0)): cone(layer, r, h)

# ================================================================ the mast
LEVELS = [0, 12, 23, 33, 41, 47]
half = lambda y: 4.5 - 2.7 * y / 47
LAMPS33 = [[a * (half(33) + .85), 33.35, c * (half(33) + .85)] for a in (1, -1) for c in (1, -1)]
B23 = half(23) + 1.0
start("TowerMast", look=dict(Metal=("Metal", [116, 121, 124]), Dark=("Metal", [52, 56, 60])), views=["front", "low", "close"], game=CT + "buildMast", replaces=["Footing", "Leg", "Brace", "Girt", "LadderSide", "Rung", "Cable (up to the deck)"],
      place="CFrame.new(CommsTower.MAST)", beacons=[[0, 23.42, -B23], [0, 23.42, B23], [-B23, 23.42, 0], [B23, 23.42, 2.0]], lamps=LAMPS33,
      note="47 high, the deck stands on it. The caged ladder is on game +X, outside the braces. 'beacons' are the four shelves for WarnBeacon at the level of 23, from this prop's foot in the game's axes: the one on the ladder's side is 2 to the side of the ladder, not in the middle. 'lamps' are the four shelves for MastLamp at 33, just outside the legs. The two cables start at (1, 3.9, +-0.5), over MastCabinet's glands. The parts Leg and Footing stay unseen as colliders.")
for a in (1, -1):
    for c in (1, -1):
        leg = lambda y: V((a * half(y), y, c * half(y)))
        bar("Metal", leg(.9), leg(23), .36, 8); bar("Metal", leg(23), leg(47), .3, 8, True)
        x, z = a * 4.5, c * 4.5
        pl("Concrete", "t", 0, (x - 1.1, z - 1.1, x + 1.1, z + 1.1), .96, .1); f = leg(1)
        box("Dark", (f.x, 1.04, f.z), (1.5, .16, 1.5), .03)
        for sx in (1, -1):
            for sz in (1, -1): bolts("t", 1.12, [(f.x + sx * .56, f.z + sz * .56)], .13, h=.17)
        for i in range(4):                               # stiffeners between the plate and the leg
            with at(mv(f.x, 0, f.z), ry(90 * i)): slab("Metal", [(.3, 1.1), (.68, 1.1), (.68, 1.3), (.42, 2.0), (.24, 2.0)], (0, 0, 0), (1, 0, 0), (0, 1, 0), .1)
        for y in LEVELS[1:5]:                            # a leg is bolted together a little over each level
            with at(run(leg(y + 1.25), leg(y + 2))):
                R = .62 if y < 23 else .55
                lathe("Metal", [(.28, 0), (R, 0), (R, .3), (.28, .3)], 10, 0)
                for i in range(4):
                    with at(ry(90 * i + 20)): bolts("t", .3, [(0, R - .13)], .08, h=.09)
UP = V((0, 2.7 / 47, 1)).normalized()
for i in range(4):
    with at(ry(90 * i)):
        p = lambda s, y: V((s * half(y), y, half(y)))
        lad = i == 3                                     # the ladder's side
        for k, (y0, y1) in enumerate(zip(LEVELS, LEVELS[1:])):
            lo = y0 or 1.5; w = (.36, .34, .32, .3, .28)[k]; y1 = min(y1, 46.85)
            angle("Metal", p(-1, lo), p(1, y1), UP, w, .08, 1, .05); angle("Metal", p(1, lo), p(-1, y1), UP, w, .08, -1, .05)
            t = half(lo) / (half(lo) + half(y1)); c = V((0, lo + (y1 - lo) * t, 0)); c.z = half(c.y)
            with at(mv(*c), rx(-math.degrees(math.asin(UP.y)))): prism("Dark", ngon(.42 if k < 3 else .34, 8, PI / 8), .17, 0) 
            g = .4 if k < 4 else .36
            angle("Dark", p(-1, y1 if k < 4 else 46.8), p(1, y1 if k < 4 else 46.8), UP, g, .09, -1, .14)
        for k, y in enumerate(LEVELS[:5]):
            y = y or 1.9; S = (1.25, 1.2, 1.05, .95, .85)[k]
            for s in (1, -1):
                G = [(0, -.95), (.5, -.95), (1.25, -.28), (1.25, .28), (.5, .95), (0, .95)] if k else [(0, -.3), (.8, -.3), (1.25, .3), (.5, 1.25), (0, 1.25)]
                P = [(-s * a * S, b * S) for a, b in G]
                slab("Metal", P, p(s, y) + UP * .02, (1, 0, 0), (0, 1, -2.7 / 47), .08)
                if k < 3: hexes(p(s, y) + UP * .06, (1, 0, 0), (0, 1, -2.7 / 47), [(-s * .55 * S, .66 * S), (-s * .85 * S, .34 * S)] + ([(-s * .55 * S, -.66 * S)] if k in (1, 2) else []), .1, .1)
        for y in LEVELS[1:4]:                            # a diamond across the mast holds each level square
            a = half(y) - .1; angle("Metal", (0, y - .3, a), (a, y - .3, 0), (0, 1, 0), .26, .07, -1)
        # shelf for the warning lamp
        x = -2.0 if lad else 0
        z = half(23); box("Dark", (x, 23.34, z + .82), (1.16, .16, 1.36), .03)
        for q in (-.42, .42): solid("Metal", [(x + q + e, y, zz) for e in (-.04, .04) for y, zz in ((23.27, z + .1), (23.27, z + 1.4), (22.5, z + .1))], 0)
        # outriggers under the deck
        for s in (1, -1): angle("Metal", (s * 1.62, 44.4, half(44.4) + .1), (s * 1.62, 46.6, 4.0), (1, 0, 0), .3, .08, s)
for s in (1, -1):
    box("Dark", (0, 46.8, s * 1.62), (8.5, .38, .3), .03)
    box("Dark", (s * 1.62, 46.72, 0), (.3, .38, 8.5), .03)
for a, y, c in LAMPS33:                                  # shelves for the white lamps
    h = half(33); s, q = (1 if a > 0 else -1), (1 if c > 0 else -1)
    with at(mv(s * h, 0, q * h), ry(math.degrees(math.atan2(s, q)))):
        box("Dark", (0, 33.27, 1.2), (1.0, .14, 1.0), .03); solid("Metal", [(e, yy, zz) for e in (-.06, .06) for yy, zz in ((33.21, .2), (33.21, 1.6), (32.3, .2))], 0)
        box("Metal", (0, 32.75, .02), (.86, .9, .5), 0)
# ladder on -X with its cage
with at(ry(-90)):
    out = .62; L = lambda y, x=0, z=0: (x, y, half(y) + out + z)
    for s in (1, -1): bar("Metal", L(.5, s * .68), L(46.6, s * .68), .12, 6); box("Dark", (s * .68, .25, half(.3) + out), (.4, .5, .4), 0)
    for i in range(45): bar("Metal", L(1.3 + i, -.66), L(1.3 + i, .66), .075, 4)
    CROSS = [lo + (hi - lo) * half(lo) / (half(lo) + half(hi)) for lo, hi in ((1.5, 12), (12, 23), (23, 33), (33, 41), (41, 46.85))]
    for y in LEVELS[1:5] + CROSS:
        if y in LEVELS:
            for s in (1, -1): box("Dark", (s * .68, y + .02, half(y) + .4), (.16, .3, .6), 0)
        else: box("Dark", (0, y, half(y) + out - .1), (1.6, .28, .1), 0); box("Dark", (0, y, half(y) + .27), (.26, .26, .5), 0)
    ARC = [(.7, 0), (.95, .55), (.6, 1.2), (0, 1.42), (-.6, 1.2), (-.95, .55), (-.7, 0)]
    for i in range(14): y = 8 + i * 2.88; tube("Metal", [L(y, x, z) for x, z in ARC], .075, 4, 0, 1)
    for x, z in ARC[1:-1]: bar("Metal", L(7.9, x * .97, z * .97), L(45.5, x * .97, z * .97), .065, 4)
# cables up the middle, clamped at the diamonds
for s in (1, -1):
    q = lambda y: (-1 + .55 * (y - 4) / 43, y, s * (.5 - .12 * (y - 4) / 43)); bar("Rubber", q(3.9), q(47), .17, 7)
for y in (12, 23, 33, 41):
    x = -1 + .55 * (y - 4) / 43; box("Dark", (x, y - .22, 0), (.5, .22, 1.5), .02)
    a = half(y); box("Dark", (x, y - .44, 0), (.24, .2, 2 * (a - abs(x)) - .1), 0)

# ================================================================ on top of the mast
DECK = dict(Metal=("Metal", [116, 121, 124]), Dark=("Metal", [52, 56, 60]), Body=("Metal", [98, 103, 98]), Accent=("SmoothPlastic", [116, 101, 68]))
start("TowerDeck", float=1, look=DECK, views=["front", "back", "low"], game=CT + "buildMast", replaces=["Deck", "DeckRail", "DeckPost", "Neck", "NeckStay"], place="CFrame.new(MAST + Vector3.new(0, 47, 0))",
      beacons=[[a * 4.18, 3.66, c * 4.18] for a in (1, -1) for c in (1, -1)], lamps=[[3.2, .42, -3.2], [-3.2, .42, 3.2]],
      note="The Deck part stays unseen as collider. 'beacons' are the corner posts' plates for WarnBeacon and 'lamps' the two free spots for MastLamp, from this prop's origin in the game's axes. The neck is square up to 11 and round from there to 12, inside DishDrive's ring, so nothing sticks up into the turning dish.")
for s in (1, -1):
    box("Dark", (0, .2, s * 4.36), (9, .4, .28), .03); box("Dark", (s * 4.36, .2, 0), (.28, .4, 8.44), .03)
    for z in (1.45, 3.0): box("Dark", (0, .08, s * z), (8.44, .15, .2), 0)
box("Dark", (0, .21, 0), (8.5, .12, 8.5), 0)
for i in range(16): x = -3.9 + .52 * i; box("Metal", (x, .33, 0), (.12, .12, 8.44), 0)
# hatch over the ladder
box("Dark", (-3.02, .4, 0), (1.95, .1, 1.95), .02); pl("Body", "t", .44, (-3.87, -.85, -2.17, .85), .07, .03, .12)
for z in (-.55, .55): cyl("Metal", "f", (-2.1, .52, z - .15), .07, .3, 6, 0)
tube("Metal", [(-3.6, .5, -.3), (-3.6, .7, -.3), (-3.6, .7, .3), (-3.6, .5, .3)], .05, 5, .06, 1)
for i in range(4):
    with at(ry(90 * i)):
        E = 4.18
        box("Metal", (E, 1.98, E), (.26, 3.2, .26), .03); box("Dark", (E, 3.6, E), (.62, .1, .62), 0); box("Dark", (E, .46, E), (.55, .12, .55), 0)
        for x in (-1.4, 1.4): box("Metal", (x, 1.98, E), (.18, 3.1, .18), 0); box("Dark", (x, .5, E), (.34, .2, .3), 0)
        for y in (3.5, 2.05): bar("Metal", (-E, y, E), (E, y, E), .11, 6)
        box("Accent", (0, .72, E + .02), (8.1, .5, .07), 0)
        # stay from the deck to the neck
        with at(ry(45)):
            bar("Metal", (0, .6, 3.62), (0, 7.75, 1.02), .2, 8)
            box("Dark", (0, .47, 3.62), (.8, .12, .8), 0); solid("Metal", [(e, y, z) for e in (-.07, .07) for y, z in ((.5, 3.3), (.5, 3.95), (1.05, 3.75), (1.05, 3.2))], 0)
            solid("Metal", [(e, y, z) for e in (-.07, .07) for y, z in ((7.2, .95), (7.2, 1.35), (7.9, 1.2), (8.1, .95))], 0)
# neck
box("Dark", (0, .55, 0), (2.5, .16, 2.5), .03); bolts("t", .63, [(a * 1.08, c * .55) for a in (1, -1) for c in (1, -1)], .09, h=.09); bolts("t", .63, [(a * .55, c * 1.08) for a in (1, -1) for c in (1, -1)], .09, h=.09)
box("Body", (0, 5.7, 0), (1.5, 10.2, 1.5), .04)
for a in (1, -1):
    for c in (1, -1): box("Metal", (a * .7, 5.7, c * .7), (.3, 10.1, .3), 0)
for y in (4.2, 7.9): box("Dark", (0, y, 0), (1.84, .34, 1.84), .03)
box("Dark", (0, 10.85, 0), (2.1, .3, 2.1), .04); lathe("Metal", [(.8, 11.0), (.8, 11.95), (0, 11.95)], 16, .02)
pl("Dark", "f", .75, (-.42, 1.5, .42, 3.4), .07, .02, .06); pl("Body", "f", .82, (-.34, 1.58, .34, 3.32), .05, .02, .06); latch("f", .87, (.18, 2.4), .16, .28, "Metal")
for y in range(6): tube("Metal", [(.75, 1.5 + y * .95, -.28), (1.1, 1.5 + y * .95, -.28), (1.1, 1.5 + y * .95, .28), (.75, 1.5 + y * .95, .28)], .05, 4, 0, 1)
for x in (-.3, .3): bar("Rubber", (x, .5, -.92), (x, 11.2, -.92), .12, 6)
for y in (2.0, 6.0, 9.2): box("Dark", (0, y, -.86), (1.0, .18, .4), 0)
# radio boxes at the rail, and small aerials outside on it
def cab(x, z, w, h, d, k):
    with at(mv(x, .4, z), ry(k)):
        for q in (-1, 1): box("Dark", (q * (w / 2 - .15), .12, 0), (.14, .26, d - .1), 0)
        box("Body", (0, .22 + h / 2, 0), (w, h, d), .05, .08); pl("Dark", "f", d / 2, (-w / 2 + .14, .4, w / 2 - .14, h + .04), .05, .02, .06); louvre("Metal", "f", d / 2 + .055, (-w / 2 + .3, h * .55, w / 2 - .3, h * .55 + .55), 4, .05)
        latch("f", d / 2 + .05, (w / 2 - .32, h * .38), .16, .26, "Metal"); box("Dark", (0, .28 + h, .05), (w + .1, .1, d + .14), .02)
cab(2.5, 3.5, 1.9, 2.1, .9, 180); cab(-.2, -3.5, 1.6, 1.7, .9, 0)
for x, y0, z, k in ((-1.4, 2.3, E, 0), (1.4, 2.1, E, 0), (1.4, 2.3, E, 180), (-1.4, 2.1, E, 90)):
    with at(ry(k)):
        box("Body", (x, y0 + .15, 4.39), (.5, 2.5, .2), .04); bar("Rubber", (x, y0 - 1.05, 4.36), (x, .6, 4.32), .05, 5)
        for q in (-.7, .8): box("Dark", (x, y0 + q + .15, 4.24), (.3, .14, .2), 0)

start("DishDrive", float=1, look=DECK, views=["front", "back", "side"], game=CT + "buildDish", replaces=["Turntable", "Motor"], place="CFrame.new(HINGE), turned with the turning pieces",
      note="Goes round with 'turn'. The dish tilts between the cheeks; the gear housing's top is cut to a curve, so the dish's counterweight swings past it.")
lathe("Metal", [(.84, -3.8), (1.28, -3.8), (1.28, -3.42), (.84, -3.42)], 16, 0)
for i in range(18):
    with at(ry(20 * i)): solid("Metal", [(x, y, z) for y in (-3.78, -3.56) for x, z in ((-.12, 1.26), (.12, 1.26), (-.07, 1.43), (.07, 1.43))], 0)
box("Dark", (0, -3.38, 0), (2.3, .1, 2.3), 0); pl("Dark", "t", -3.34, (-1.5, -1.5, 1.5, 1.5), .32, .05, .42); lathe("Metal", [(.95, -3.03), (.95, -2.94), (.0, -2.94)], 14, 0)
bolts("t", -3.02, [(1.24 * math.cos(D(a)), 1.24 * math.sin(D(a))) for a in (60, 120, 240, 300)], .07, h=.08)
for s in both():
    solid("Body", [(x, y, z) for x in (.98, 1.3) for y, z in ((-3.02, -1.1), (-3.02, 1.1), (-2.5, 1.0), (-.5, .52), (0, .5), (0, -.5), (-.5, -.52), (-2.5, -1.0))], .04)
    with at(face("r", 1.3)): lathe_n = Round((.36 * math.cos(PI * i / 8), -.36 * math.sin(PI * i / 8)) for i in range(9)); prism("Dark", [(x, y - .01) for x, y in lathe_n], .1, .02)
    solid("Metal", [(x, y, z) for z in (-.08, .08) for x, y in ((1.29, -3.03), (1.5, -3.03), (1.5, -2.85), (1.36, -1.0), (1.29, -1.0))], 0)
    bolts("r", 1.3, [(z, -2.7) for z in (-.7, .7)], .1, h=.08); box("Metal", (1.14, -3.0, 0), (.62, .12, 2.5), .02)
# gear housing and motor, behind
prof = [(-1.62, -3.4), (-1.62, -2.76), (-2.24, -2.3), (-2.74, -1.66), (-3.0, -1.0), (-3.4, -1.0), (-3.4, -3.4)]
with at(): solid("Body", [(x, y, z) for x in (-.78, .78) for z, y in prof], .06)
box("Dark", (0, -3.24, -1.5), (1.5, .3, .7), .03)
for s in both():
    pl("Dark", "r", .78, [(z * .86 - .42, y * .86 - .36) for z, y in prof], .06, .02); cyl("Metal", "r", (.84, -2.75, -2.9), .32, .06, 10, 0)
    bolts("r", .84, [(-3.15, -1.4), (-1.95, -3.08)], .07, h=.06)
for y in (-1.35, -1.7): box("Dark", (0, y, -3.42), (1.2, .1, .1), 0)
with at(mv(0, -2.62, -3.38), rx(-90)): lathe("Dark", [(.52, 0), (.52, .14), (.4, .22), (0, .22)], 10, 0)

start("WarnBeacon", float=1, look=dict(Glow=WARN), views=["front", "top"], game=CT + "buildMast", replaces=["WarnLamp"], place="on TowerMast's and TowerDeck's 'beacons'", note="Glow is the lens: PointLight goes there. It has its own battery and never goes out.")
pl("Dark", "t", 0, (-.6, -.6, .6, .6), .14, 0, .2, closed=True); lathe("Metal", [(.5, .14), (.46, .3), (.0, .3)], 8, 0)
lathe("Glow", [(.4, .3), (.4, .46), (.35, .5), (.4, .54), (.4, .72), (.35, .76), (.36, .84), (.22, 1.08), (0, 1.12)], 8, 0)
for i in range(4):
    with at(ry(90 * i + 45)): tube("Metal", [(0, .12, .55), (0, .84, .55), (0, 1.2, .1)], .045, 3, 0, 1)
lathe("Dark", [(.2, 1.15), (.2, 1.24), (.0, 1.3)], 8, 0)

start("MastLamp", float=1, look=dict(Glow=WHITE), views=["front", "top"], game=CT + "buildMast", replaces=["MastLamp", "DishLamp"], place="on TowerMast's and TowerDeck's 'lamps'", note="Glow is the lens on top, shining up: put the light there.")
box("Dark", (0, .06, 0), (.8, .12, .5), 0)
with at(face("t", .14)): prism("Body", cutc(rect(-.44, -.44, .44, .44), .1), .34, 0, -.08)
ring("Dark", "t", .46, (-.55, -.55, .55, .55), (-.4, -.4, .4, .4), .24, .03, 0, .1); pl("Glow", "t", .58, (-.4, -.4, .4, .4), .06, 0)
for s in both():
    solid("Metal", [(x, y, z) for x in (.44, .54) for y, z in ((.02, -.2), (.02, .2), (.46, .1), (.46, -.1))], 0)
for z in (-.27, 0, .27): box("Metal", (0, .66, z), (.86, .06, .05), 0)
for z in (-.2, .2): box("Dark", (0, .3, z), (1.0, .2, .05), 0)

# ================================================================ the board at its foot
start("ControlBoard", look=dict(Body=YARD, Glow=WHITE), views=["front", "back", "low"], game=CT + "buildBoard", replaces=["Board", "BoardPost", "BoardRoof", "BoardLamp"], place="BOARD, turned so this front is its -Z: CFrame.new(73, PAD, 135) * CFrame.Angles(0, pi/2, 0)",
      dummy=[((-6.4, 4.5, .85), (6.1, 8.8, 2.3), ry(0)), ((-1, 3.9, 1.5), (2.7, 2.7, .3), ry(0)), ((3, 3.9, 1.5), (2.7, 2.7, .3), ry(0)), ((7.2, 3.9, .4), (2, 2.2, .8), ry(0)), ((7.2, 6.6, .12), (4.8, 1.7, .14), ry(0)), ((-1, 6.7, .1), (3.2, .9, .12), ry(0)), ((3, 6.7, .1), (3.2, .9, .12), ry(0))],
      note="The face is at z 0. Left of the front to the right stand BreakerUnit, two ValveWheels and KeyBox, as before. Glow is the strip under the roof's edge.")
box("Body", (0, 4.3, -.2), (19.9, 8, .4), .03)
box("Dark", (0, 8.4, -.18), (20, .26, .6), .04); box("Dark", (0, .17, -.18), (20, .3, .6), .04)
for s in both(): box("Dark", (9.82, 4.3, -.17), (.36, 8.1, .58), .04); bolts("f", .12, [(9.82, y) for y in (.9, 2.6, 4.3, 6.0, 7.7)], .09, h=.06)
for x in (-2.95, 1.0, 4.87): plain("Dark", "f", 0, (x - .06, .32, x + .06, 8.27), .03); bolts("f", 0, [(x + q, y) for y in (.7, 7.9) for q in (-.22, .22)], .07, h=.05)
for x in (-1, 3):                                        # a worn painted field round each wheel
    for q in (-1.74, 1.66): plain("Accent", "f", 0, (x + q, 1.7, x + q + .08, 5.9), .03)
    for y in (1.7, 5.82): plain("Accent", "f", 0, (x - 1.66, y, x + 1.66, y + .08), .03)
    plain("Dark", "f", 0, (x - 1.3, .75, x + 1.3, 1.35), .03); bolts("f", .03, [(x - 1.1, 1.05), (x + 1.1, 1.05)], .06, h=.02)
for q in (-1.5, 1.42): plain("Accent", "f", 0, (7.2 + q, 2.2, 7.2 + q + .08, 5.4), .03)
for y in (2.2, 5.32): plain("Accent", "f", 0, (7.2 - 1.42, y, 7.2 + 1.42, y + .08), .03)
P4 = (-9.75, -3.0, 5.0, 9.75)
for x in P4:
    box("Metal", (x, 5.25, -.66), (.44, 10.3, .44), .03); pl("Dark", "t", 0, (x - .5 if x > -9 else x - .25, -1.15, x + .5 if x < 9 else x + .25, -.2), .14, .03)
    bolts("t", .14, [(x + q * (1 if abs(x) < 9 else .4), -1.0) for q in (-.36, .36)], .08, h=.08)
    solid("Metal", [(x + e, y, z) for e in (-.07, .07) for z, y in ((-.5, 8.95), (-.5, 10.42), (2.15, 10.42), (2.15, 10.22), (.1, 9.0))], .015)
    bolts("r", x + .07, [(-.1, 9.4), (-.1, 9.9)], .07, h=.05)
solid("Body", [(x, y, z) for x in (-9.97, 9.97) for z, y in ((-1.1, 10.4), (-1.1, 10.52), (2.38, 10.72), (2.38, 10.42))], .02)
box("Dark", (0, 10.54, 2.34), (20, .52, .12), .03); box("Dark", (0, 10.44, -1.12), (20, .22, .14), .03)
for i in range(9):
    with at(mv(-9.0 + 2.25 * i, 10.63, .62), rx(-3.3)): box("Metal", (0, 0, 0), (.12, .1, 3.36), 0)
box("Dark", (0, 10.38, 1.9), (18.3, .12, .6), .02); pl("Glow", "d", 10.32, (-9, 1.7, 9, 2.1), .07, .015)
for x in (-6, 0, 6): box("Dark", (x, 10.3, 1.9), (.12, .13, .56), 0)
# behind it: stiffeners, a tray of cable, boxes and conduit
for y in (1.4, 7.2): box("Metal", (0, y, -.5), (19.0, .3, .2), 0)
box("Dark", (0, 8.86, -1.0), (19.4, .06, .4), 0)
for z in (-1.2, -.82): box("Dark", (0, 8.95, z), (19.4, .22, .05), 0)
for z, r in ((-1.08, .08), (-.93, .07)): bar("Rubber", (-9.6, 8.96, z), (9.6, 8.96, z), r, 6, True)
for x, w in ((-6.4, 2.6), (-1, 1.3), (2.6, 1.3), (7.2, 1.5)):
    box("Dark", (x, 4.1, -.62), (w, 1.7, .46), .04); pl("Body", "b", -.85, (x - w / 2 + .1, 3.35, x + w / 2 - .1, 4.85), .05, .02, .08); corners("b", -.9, (x - w / 2 + .1, 3.35, x + w / 2 - .1, 4.85), .16, r=.05)
    for q in (-.25, .25): bar("Metal", (x + q, 4.9, -.62), (x + q, 8.85, -1.0 + .3), .1, 6)
for x in (-7.0, -6.4, -5.8): tube("Rubber", [(x, 3.3, -.65), (x, .5, -.65), (x, .06, -1.05)], .12, 6, .3, 1)
for y in (2.4,): box("Metal", (-6.4, y, -.66), (1.9, .14, .34), 0)

start("KeyBox", wall=1, float=1, look=dict(Body=YARD, Key=("SmoothPlastic", [150, 126, 74])), views=["front", "side"], dummy=[((0, .75, .85), (.4, .4, .2), ry(0))], game=CT + "buildKey", replaces=["Box", "Lock", "Blade", "Grip"], place="BOARD * CFrame.new(KEY_X, 3.9, 0)", note="KeyLamp stays: 0.4 by 0.4 at (0, 0.75), in the square bezel.",
      moving=dict(Key=dict(pivot=(0, -.2, .85), axis=(0, 0, 1), motion="stands upright; a quarter turn about Z sends")))
pl("Dark", "f", 0, (-1.0, -1.1, 1.0, 1.1), .1, .02, .1); pl("Body", "f", .08, (-.94, -1.04, .94, 1.04), .64, .05)
pl("Dark", "f", .72, (-.84, -.94, .84, .94), .04, 0, .06); pl("Body", "f", .75, (-.8, -.9, .8, .9), .07, .025, .06)
corners("f", .82, (-.8, -.9, .8, .9), .13, r=.06)
ring("Dark", "f", .81, (-.34, .41, .34, 1.0), (-.23, .52, .23, .98), .13, 0, 0, 0); solid("Dark", [(x, y, z) for x in (-.4, .4) for y, z in ((1.0, .8), (1.06, .8), (1.0, 1.08), (1.04, 1.08))], .01)
with at(mv(0, -.2, .8), rx(90)):
    lathe("Metal", [(.52, .0), (.5, .07), (.34, .12), (.34, .05), (.0, .05)], 18, 0)
plain("Dark", "f", .845, (-.07, -.4, .07, 0), .012)
plain("Accent", "f", .82, (-.035, .33, .035, .38), .02); plain("Accent", "f", .82, (.56, -.235, .68, -.165), .02)
for y in (-.6, .55): cyl("Metal", "t", (-.86, y - .15, .76), .07, .3, 6, 0)
with group("Key"), at(mv(0, -.2, 0)):
    box("Metal", (0, 0, 1.0), (.1, .3, .36), 0); cyl("Metal", "f", (0, 0, 1.08), .16, .16, 10, 0)
    pl("", "r", -.08, [(1.2, -.2), (1.38, -.46), (1.7, -.46), (1.7, .46), (1.38, .46), (1.2, .2)], .16, .03, .05, closed=True)
    for y in (-.28, 0, .28): box("Metal", (0, y, 1.5), (.2, .07, .26), 0)

# ================================================================ hut, gate, lamp, cabinet
start("RadioHut", look=dict(Body=YARD, Concrete=("Concrete", [112, 114, 110])), views=["front", "back", "side"], game=CT + "buildHut", replaces=["Hut", "HutRoof", "HutPlinth", "HutDoor", "HutGrip", "HutSlat", "HutCooler"], place="CFrame.new(93, PAD, 122.5) * CFrame.Angles(0, pi/2, 0): the door looks west, at the gate",
      dummy=[((-1.5, 8, 6.25), (1.6, .3, .4), ry(0))], note="HutLamp stays, 1.6 by 0.3 by 0.4 at y 8 over the door, under the hood. The cable from the mast enters by the box low on this prop's right, at its front end.")
box("Concrete", (0, 4.5, 0), (8.8, 8.2, 11.8), .06); pl("Dark", "t", 0, (-4.6, -6.1, 4.6, 6.1), .55, .08)
for s in both():
    for z in (-5.7, 0, 5.7): box("Concrete", (4.35, 4.6, z), (.4, 8.1, .6), .05)
for x in (-4.2, 4.2): box("Concrete", (x, 4.6, 5.85), (.6, 8.1, .4), .05); box("Concrete", (x, 4.6, -5.85), (.6, 8.1, .4), .05)
box("Concrete", (0, 8.22, 0), (9.22, .5, 12.22), .05)
box("Dark", (0, 8.78, 0), (10, .4, 13), .06); box("Body", (0, 9.03, 0), (9.6, .14, 12.6), .03)
for z in (-5.2, -3.9, 1.0, 2.6, 4.2, 5.6): box("Metal", (0, 9.12, z), (9.4, .1, .14), 0)
# door
ring("Dark", "f", 5.9, (-3.62, .5, .62, 7.72), (-3.26, .56, .26, 7.4), .26, .04, 0, 0); pl("Body", "f", 5.95, (-3.26, .56, .26, 7.4), .1, .02)
for a, b_ in ((.85, 2.9), (3.2, 4.9), (5.2, 7.1)): pl("Body", "f", 6.05, (-2.98, a, -.02, b_), .05, .03, .12)
louvre("Dark", "f", 6.101, (-2.4, 1.2, -.6, 2.5), 6, .05); pl("Metal", "f", 6.05, (-3.2, .58, .2, .82), .03, 0)
pl("Dark", "f", 6.05, (-.02, 3.35, .2, 4.25), .09, .02); tube("Metal", [(.09, 3.95, 6.12), (.09, 3.95, 6.3), (-.5, 3.95, 6.3)], .055, 6, .05, 1); cyl("Metal", "f", (.09, 3.55, 6.13), .07, .03, 8, 0)
for y in (1.3, 3.9, 6.5): cyl("Metal", "t", (-3.28, y - .22, 6.13), .09, .44, 8, 0)
solid("Dark", [(x, y, z) for x in (-2.7, -.3) for y, z in ((8.2, 6.0), (8.42, 6.0), (8.2, 6.72), (8.26, 6.72))], .015)
for x in (-2.66, -.34): solid("Dark", [(x + e, y, z) for e in (-.04, .04) for y, z in ((7.85, 6.0), (8.25, 6.0), (8.25, 6.65))], 0)
# louvre and a meter box under it
vent("f", 5.98, (.98, 4.1, 3.62, 7.0), 8, .17, .16, "Body", "Dark", 0, .03); plain("Rubber", "f", 5.9, (1.1, 4.25, 3.5, 6.85), .03); bolts("f", 6.14, [(x, y) for x in (1.07, 3.53) for y in (4.2, 6.9)], .06)
solid("Dark", [(x, y, z) for x in (.9, 3.7) for y, z in ((7.0, 5.95), (7.16, 5.95), (7.0, 6.45), (7.05, 6.45))], .01)
box("Dark", (2.3, 2.3, 6.08), (1.3, 1.6, .4), .04); pl("Body", "f", 6.28, (1.75, 1.6, 2.85, 3.0), .05, .02, .08); pl("Glass", "f", 6.33, (2.02, 2.35, 2.58, 2.8), .02, 0); latch("f", 6.33, (2.65, 1.9), .14, .24, "Metal")
for x in (2.0, 2.6): bar("Metal", (x, 1.5, 6.05), (x, .5, 6.05), .1, 6)
# right side: the cable from the mast; a gutter and its pipe
box("Dark", (4.8, 1.05, 4.0), (.62, 1.5, 1.6), .05); pl("Body", "r", 5.1, (3.35, .45, 4.65, 1.65), .05, .02, .08); corners("r", 5.15, (3.35, .45, 4.65, 1.65), .16, r=.06)
for q in (-.4, 0, .4): bar("Metal", (4.72, 1.75, 4 + q), (4.72, 8.0, 4 + q), .1, 6)
for y in (3.4, 6.2): box("Dark", (4.7, y, 4.0), (.36, .16, 1.3), 0)
sheet("Metal", [(4.98, 8.96, -6.4), (5.0, 8.66, -6.4), (5.26, 8.66, -6.4), (5.28, 8.96, -6.4)][::-1], (0, 0, 12.8)) ; box("Metal", (5.14, 8.72, 0), (.3, .22, 12.8), 0)
tube("Metal", [(5.14, 8.7, -5.7), (5.14, 8.25, -5.7), (4.72, 7.9, -5.7), (4.72, .3, -5.7)], .13, 6, .1, 1)
# back and left: vent, earth strip, small hatch
vent("b", -5.88, (-2.2, 4.4, 2.2, 6.6), 7, .16, .16, "Body", "Dark", 0, .03); plain("Rubber", "b", -5.85, (-2.1, 4.5, 2.1, 6.5), .04)
box("Dark", (-3.0, 2.3, -6.02), (1.2, 1.8, .36), .05); tube("Metal", [(-3.0, 3.2, -6.05), (-3.0, 8.4, -6.05)], .1, 6)
vent("l", -4.38, (-4.6, 5.0, -1.4, 6.6), 5, .15, .14, "Body", "Dark", 0, .03); plain("Rubber", "l", -4.35, (-4.5, 5.1, -1.5, 6.5), .04)
# cooler on the roof
for z in (-3.4, -.6): box("Dark", (0, 9.24, z), (3.0, .3, .3), 0)
box("Body", (0, 10.1, -2), (2.9, 1.5, 3.3), .06); box("Dark", (0, 10.88, -2), (3.0, .1, 3.4), .02)
vent("f", -.35, (-1.25, 9.5, 1.25, 10.7), 5, .1, .06, "Dark", "Metal"); vent("r", 1.45, (-3.4, 9.5, -.6, 10.7), 5, .1, .06, "Dark", "Metal")
with at(mv(0, 10.9, -2)):
    lathe("Dark", [(1.2, 0), (1.2, .1), (1.02, .1), (1.02, .02)], 20, 0); lathe("Rubber", [(1.02, .025), (0, .025)], 16, 0); PROPS["RadioHut"]["prims"][-1].planes = []
    for i in range(5):
        with at(ry(72 * i), mv(0, .045, .55), rz(14)): box("Metal", (0, 0, 0), (.42, .03, .84), 0)
    for r in (.4, .75): tube("Metal", [(r * math.cos(D(a)), .1, r * math.sin(D(a))) for a in range(0, 361, 30)], .03, 3, 0, 1)
    for i in range(3):
        with at(ry(60 * i)): bar("Metal", (-1.1, .1, 0), (1.1, .1, 0), .03, 4)
for x in (-.3, .1): tube("Rubber", [(x, 9.6, -3.6), (x, 9.6, -4.1), (x, 9.1, -4.3)], .12, 6, .2, 1)
with at(mv(2.6, 9.08, 4.0)): lathe("Metal", [(.22, 0), (.22, .7)], 10, 0); lathe("Dark", [(.4, .62), (.4, .74), (.0, .95)], 10, 0)

start("PersonGate", look=dict(Body=YARD, Accent=("SmoothPlastic", [176, 142, 62])), views=["front", "back"], dummy=[((0, 10.2, .45), (6, .25, .12), ry(0))], game=CT + "buildLot", replaces=["GatePost", "GateBeam"], place="CFrame.new(62, PAD, 127) * CFrame.Angles(0, pi/2, 0): the front looks west, at whoever comes in", note="GateLamp stays, 6 by 0.25 by 0.12 on the beam's front, between the lips. The way stays 7.2 wide.")
for s in both():
    box("Body", (4, 4.98, 0), (.8, 9.8, .8), .05); pl("Dark", "t", 0, (3.62, -.75, 4.7, .75), .14, .03); bolts("t", .14, [(4, z) for z in (-.58, .58)], .09, h=.1)
    box("Dark", (4, 9.8, 0), (.88, .2, .88), 0)
    for z in (.4, -.4):
        k = "f" if z > 0 else "b"; o = 1 if z > 0 else -1
        for y in (.5, 1.05, 1.6): pl("Accent", k, z, [(3.68, y), (4.32, y + .36), (4.32, y + .62), (3.68, y + .26)], .025, 0)
        solid("Metal", [(x, y, z * .7 + e) for e in (-.05, .05) for x, y in ((3.65, 8.9), (3.65, 9.88), (2.75, 9.88), (2.75, 9.75))], 0)
    for y in (3.0, 6.4): box("Dark", (4, y, 0), (.88, .16, .88), 0)
box("Body", (0, 10.2, 0), (8.8, .7, .8), .05)
for y in (10.02, 10.38): pl("Dark", "f", .4, (-3.2, y - .04, 3.2, y + .04), .14, .01)
for s in both(): pl("Dark", "f", .4, (3.1, 9.98, 3.2, 10.42), .14, 0); bolts("f", .4, [(3.88, 10.2)], .09); pl("Metal", "b", -.4, (.3, 9.95, 3.6, 10.45), .04, 0, .08)
# reader on the right-hand post
box("Dark", (4, 4.1, .52), (.62, 1.3, .32), .04); pl("Body", "f", .68, (3.75, 3.5, 4.25, 4.7), .04, .015, .05); pl("Rubber", "f", .72, (3.82, 4.2, 4.18, 4.6), .02, 0)
with at(mv(4, 3.86, .72)): keys("Metal", [(x, y) for x in (-.12, 0, .12) for y in (-.1, .04, .18)], .09, .1, .03, .01)
solid("Dark", [(x, y, z) for x in (3.66, 4.34) for y, z in ((4.74, .4), (4.84, .4), (4.72, .95), (4.77, .95))], 0)
tube("Metal", [(4.12, 4.7, .46), (4.12, 9.7, .46)], .06, 6)
# camera under the beam's left end
box("Dark", (-2.1, 9.8, .1), (.34, .14, .34), 0); bar("Dark", (-2.1, 9.75, .1), (-2.1, 9.42, .25), .07, 6)
with at(mv(-2.1, 9.32, .45), ry(18), rx(16)):
    box("Body", (0, 0, .1), (.34, .32, .9), 0); box("Dark", (0, .19, .16), (.4, .05, 1.04), 0); cyl("Dark", "f", (0, 0, .55), .13, .07, 8, 0); cyl("Glass", "f", (0, 0, .6), .09, .03, 8, 0)

start("RoadLamp", look=dict(Body=("Metal", [72, 77, 80]), Glow=WHITE), views=["front", "low", "side"], game=OUTS + "streetLamp, CommsTower.luau buildRoad and LaunchSite.luau LampPost", replaces=["LampPost", "RoadLamp", "LampHead"], place="CFrame.new(x, 0, z), turned so this front reaches over the road", note="Glow is the lens under the head: the light goes there, facing down; plain and dark where the lamp is dead. LaunchSite's are 18 high: 18/14 of this size.")
pl("Dark", "t", 0, (-.6, -.6, .6, .6), .14, .03, .12); corners("t", .14, (-.6, -.6, .6, .6), .17, r=.09, h=.12)
lathe("Body", [(.36, .12), (.33, 3.4), (.3, 3.5)], 12, 0); lathe("Metal", [(.31, 3.42), (.36, 3.46), (.36, 3.62), (.27, 3.7)], 12, 0); lathe("Body", [(.27, 3.6), (.17, 13.7)], 10, 0)
for i in range(4):
    with at(ry(90 * i + 45)): solid("Dark", [(a, y, z) for a in (-.05, .05) for y, z in ((.13, .3), (.13, .62), (.9, .36), (.9, .3))], 0)
pl("Dark", "b", -.28, (-.19, 1.1, .19, 2.3), .1, .02, .05); pl("Body", "b", -.38, (-.14, 1.16, .14, 2.24), .03, 0, .04); bolts("b", -.41, [(0, 1.27), (0, 2.13)], .025, h=.02)
lathe("Metal", [(.17, 12.9), (.24, 12.95), (.24, 13.5), (.19, 13.6)], 10, 0)
solid("Dark", [(x, y, z) for x in (-.22, .22) for y, z in ((13.55, -.24), (13.55, .24), (13.9, .62), (13.95, -.36))], .03)
solid("Body", [(x * w, y, z) for x in (-1, 1) for y, w, z in ((13.86, 1.0, -.4), (13.86, 1.0, 2.0), (13.99, 1.0, 2.0), (13.99, 1.0, -.4), (14.15, .72, 1.7), (14.15, .72, -.3))], .03)
for x in (-.4, 0, .4): box("Dark", (x, 14.12, .2), (.1, .1, .9), 0)
ring("Dark", "d", 13.88, (-.94, .62, .94, 1.94), (-.8, .74, .8, 1.82), .08, .015, 0, .02); pl("Glow", "d", 13.86, (-.8, .74, .8, 1.82), .035, 0)

start("MastCabinet", look=dict(Body=YARD), views=["low", "front", "back"], game=CT + "buildMast", replaces=["Riser"], place="CFrame.new(MAST + Vector3.new(1, 0, 0))", note="Doors look at game +X. The mast's two cables come out of the glands on top, at z +-0.5; the cable over the ground ends in the plinth, at the middle of the door side.")
pl("Dark", "t", 0, (-1.16, -1.46, 1.16, 1.46), .42, .04); box("Body", (0, 2.0, 0), (2.2, 3.3, 2.8), .05)
solid("Dark", [(x, y, z) for z in (-1.5, 1.5) for x, y in ((-1.2, 3.58), (-1.2, 3.66), (1.2, 3.58), (1.2, 3.84))], .03)
for s in (1, -1):
    with at(mv(0, 3.76, .5 * s)): lathe("Metal", [(.32, -.06), (.32, .08), (.24, .12), (.24, .24), (0, .24)], 10, 0)
    a, b_ = sorted((s * .04, s * 1.34)); pl("Body", "l", -1.1, (a, .55, b_, 3.42), .07, .03, .06); ring("Body", "l", -1.17, (a + .2, 2.45, b_ - .2, 3.2), (a + .28, 2.53, b_ - .28, 3.12), .05, 0); louvre("Dark", "l", -1.171, (a + .28, 2.53, b_ - .28, 3.12), 4, .04); louvre("Dark", "l", -1.171, (a + .28, .75, b_ - .28, 1.2), 3, .04)
    for y in (.95, 3.0): cyl("Metal", "t", (-1.14, y - .14, s * 1.36), .06, .28, 6, 0)
    pl("Dark", "l", -1.17, (s * .26 - .1, 1.45, s * .26 + .1, 2.15), .05, 0)
box("Metal", (-1.25, 1.8, .26), (.06, .5, .09), 0); box("Metal", (-1.25, 1.95, -.26), (.05, .1, .1), 0)
plain("Accent", "l", -1.17, [(.6, 1.52), (1.04, 1.52), (.82, 1.9)], .02)
with at(mv(-1.16, .24, 0), rz(90)): lathe("Metal", [(.23, 0), (.21, .06), (0, .06)], 10, 0)
for k in (1, -1):
    kk = "f" if k > 0 else "b"; pl("Body", kk, 1.4 * k, (-.9, .6, .9, 3.3), .05, 0, .08); corners(kk, 1.45 * k, (-.9, .6, .9, 3.3), .16, r=.05)
for z in (-.75, .75): tube("Metal", [(1.12, .3, z), (1.12, 3.5, z)], .1, 6)
for y in (1.1, 2.7): box("Dark", (1.12, y, 0), (.2, .14, 2.0), 0)

# ================================================================ the control room
start("ControlDoor", look=dict(Body=STEEL), views=["front", "back"], game=CR + "buildWalls", replaces=["Door", "DoorBar"], place="against the outside of the west wall where the block stands: middle of the leaf's foot, this front away from the wall", note="Leaf 0.24 thick about the origin; the bar stands 0.24 in front of it, and nothing behind it reaches further back than 0.2, where the wall is. Hinges at game +X.")
with at(MX):                                              # it stands open against the wall: the hinges are at the front's left
    box("Body", (0, 3.9, 0), (3.5, 7.8, .19), .02)
    for k in (1, -1):
        kk = "f" if k > 0 else "b"; o = .095 * k
        ring("Dark", kk, o, (-1.05, 5.05, 1.05, 7.15), (-.83, 5.27, .83, 6.93), .05, .015, .1, 0); pl("Glass", kk, o, (-.83, 5.27, .83, 6.93), .012, 0)
        bolts(kk, .145 * k, [(x, y) for x in (-.94, .94) for y in (5.16, 7.04)], .045)
        pl("Metal", kk, o, (-1.55, .15, 1.55, 1.15), .03, 0); pl("Body", kk, o, (-1.4, 1.45, 1.4, 3.0), .03, .02, .08)
        plain("Dark", kk, .107 * k, (-.83, 6.07, .83, 6.13), .02)
    for x in (-1.32, 1.28): box("Dark", (x, 3.55, .19), (.3, .5, .18), 0)
    box("Dark", (0, 3.55, .15), (2.4, .3, .1), 0); box("Metal", (0, 3.55, .3), (2.55, .16, .12), .02)
    pl("Dark", "b", -.095, (-1.5, 3.2, -1.2, 3.95), .05, 0); cyl("Metal", "b", (-1.35, 3.7, -.14), .07, .05, 8, 0); box("Metal", (-1.12, 3.7, -.17), (.56, .09, .05), 0)
    for y in (.9, 3.9, 6.9): cyl("Metal", "t", (1.72, y - .25, 0), .12, .5, 5, 0)
    box("Dark", (.9, 7.5, .16), (1.1, .24, .14), 0); solid("Metal", [(.45, 7.46, .24), (.45, 7.54, .24), (.45, 7.46, .3), (.45, 7.54, .3), (-.3, 7.46, .2), (-.3, 7.54, .2), (-.3, 7.46, .26), (-.3, 7.54, .26)], 0); box("Dark", (-.3, 7.5, .16), (.2, .16, .14), 0)

start("Cupboard", look=dict(Body=STEEL), views=["front", "back"], game=CR + "cupboard", replaces=["Cupboard", "CupboardTop", "CupboardDoor", "CupboardGrip"], place="side by side along the wall, the front into the room", note="Top at 2.82, where the things on it stand.")
box("Dark", (0, .2, -.06), (2.3, .4, 1.5), 0); box("Body", (0, 1.5, -.03), (2.38, 2.3, 1.68), 0)
pl("Dark", "t", 2.62, (-1.2, -.9, 1.2, .9), .2, .035)
for s in both():
    pl("Body", "f", .81, (.03, .42, 1.15, 2.56), .06, .02); pl("Dark", "f", .87, (.16, 2.12, .34, 2.4), .02, 0)
    tube("Metal", [(.22, 1.66, .86), (.22, 1.66, .97), (.22, 2.06, .97), (.22, 2.06, .86)], .035, 4, .03, 1)
    pl("Body", "f", .87, (.42, .6, 1.02, 2.36), .02, .015, .04); louvre("Dark", "f", .891, (.54, .72, .9, 1.02), 3, .03)
    for y in (.75, 2.2): pl("Metal", "f", .84, (1.13, y - .11, 1.19, y + .11), .05, 0)
pl("Accent", "f", .892, (-.86, 1.9, -.6, 2.1), .015, 0)

start("FieldRadio", look=dict(Body=("Metal", [82, 88, 66]), Glow=AMBER), views=["front", "back", "close"], game=CR + "dress", replaces=["Radio", "RadioLamp", "RadioAerial"], place="on the cupboard, the front into the room", note="Glow is the display. The whip reaches y 3.")
box("Body", (0, .35, -.03), (1.62, .6, .86), .035); box("Dark", (0, .04, -.03), (1.36, .06, .7), 0)
for x in (-.62, .62): box("Rubber", (x, .045, 0), (.2, .09, .84), 0)
ring("Body", "f", .34, (-.82, .05, .82, .67), (-.75, .11, .75, .61), .14, .02, .06, 0); pl("Dark", "f", .39, (-.75, .11, .75, .61), .03, 0)
F = .42
ring("Metal", "f", F, (-.3, .4, .22, .58), (-.27, .43, .19, .55), .03, .006, 0, 0); pl("Glow", "f", F, (-.27, .43, .19, .55), .012, 0)
for x, y, r in ((-.58, .46, .09), (-.6, .23, .065), (.4, .47, .075), (.62, .47, .06)):
    cyl("Metal", "f", (x, y, F), r, .09, 8, .015); pl("Rubber", "f", F + .09, (x - .012, y, x + .012, y + r * .7), .01, 0)
for x in (.36, .5, .64): cyl("Metal", "f", (x, .3, F), .035, .03, 6, 0); bar("Metal", (x, .3, F), (x, .34, F + .08), .014, 4)
with at(mv(0, .3, F)): keys("Metal", [(-.33 + .12 * i, .0 - .1 * j) for i in range(4) for j in range(2)], .09, .07, .03, .008)
louvre("Metal", "f", F, (.14, .14, .3, .34), 4, .02)
for x in (.42, .62): cyl("Metal", "f", (x, .19, F), .05, .05, 8, 0)
for s in both():
    tube("Metal", [(.79, .12, .44), (.79, .12, .5), (.79, .6, .5), (.79, .6, .44)], .025, 5, .04, 1)
    pl("Dark", "r", .81, (-.3, .18, .3, .54), .02, 0, .04); tube("Metal", [(.82, .42, -.16), (.85, .42, -.16), (.85, .42, .16), (.82, .42, .16)], .02, 4, 0, 1)
for z in (-.3, .2): box("Metal", (0, .65, z), (1.3, .03, .05), 0)
for x in (-.5, -.3, -.1, .1, .3, .5): box("Dark", (x, .35, -.47), (.05, .46, .06), 0)
# handset in its clips on top, with a coiled lead
with at(mv(-.12, .7, .02), ry(6)):
    for x in (-.28, .28): box("Metal", (x, 0, 0), (.06, .1, .26), 0)
    solid("Rubber", [(x, y, z) for x in (-.36, .36) for y, z in ((.03, -.06), (.03, .06), (.11, -.05), (.11, .05))], .015)
    for x in (-.4, .4): solid("Rubber", [(x + a, y, b) for a, b in ((-.11, -.1), (.11, -.1), (.11, .1), (-.11, .1)) for y in (-.02, .15)], .03)
coil = [(-.58, .7, .05), (-.7, .667, .12), (-.7, .667, .36)] + [(-.66 - .045 * math.cos(D(a)), .7 - .56 * a / 2160, .52 + .045 * math.sin(D(a))) for a in range(0, 2161, 108)] + [(-.62, .13, .44)]
tube("Rubber", coil, .016, 3, 0, 1)
with at(mv(.6, .64, -.22)):
    lathe("Metal", [(.085, 0), (.085, .05), (.05, .07), (.05, .16), (.035, .18)], 8, 0); lathe("Rubber", [(.045, .16), (.03, .34), (.02, .36)], 6, 0)
    bar("Metal", (0, .3, 0), (0, 1.4, 0), .02, 4); bar("Metal", (0, 1.38, 0), (0, 2.34, 0), .016, 4, True); box("Dark", (0, 1.4, 0), (.05, .08, .05), 0)

start("RelayHousing", look=dict(Body=STEEL, Glow=WARN), views=["front", "back"], game=CR + "buildRoof", replaces=["Housing", "Whip", "WhipLamp"], place="on the roof over the relay's rack", note="Glow is the two lamps at the whips' tips, y 8.6.")
pl("Dark", "t", 0, (-3.4, -1.65, 3.4, 1.65), .1, .02); box("Body", (0, .68, 0), (6.5, 1.2, 3.0), .05)
solid("Dark", [(x, y, z) for x in (-3.4, 3.4) for y, z in ((1.18, -1.65), (1.24, -1.65), (1.18, 1.65), (1.26, 1.65), (1.42, 0))], .02)
for x in (-1.1, 1.1): solid("Metal", [(x + e, y, z) for e in (-.06, .06) for y, z in ((1.2, -1.6), (1.3, -1.6), (1.2, 1.6), (1.32, 1.6), (1.48, 0))], 0)
for k in (1, -1):
    kk = "f" if k > 0 else "b"
    for a in (-3.05, -.98, 1.09): vent(kk, 1.5 * k, (a, .25, a + 1.96, 1.05), 5, .1, .07, "Body", "Dark", 0, 0)
for s in both(): pl("Body", "r", 3.25, (-1.2, .22, 1.2, 1.08), .06, 0, .08); corners("r", 3.31, (-1.2, .22, 1.2, 1.08), .13, r=.045)
for z in (-.7, -.35, .35, .7):
    with at(mv(3.3, .42, z), rz(-90)): lathe("Metal", [(.13, 0), (.13, .06), (.08, .1)], 8, 0)
for s in both():
    with at(mv(2.4, 1.3, 0)):
        lathe("Dark", [(.36, -.06), (.36, .14), (.2, .2), (.2, .3)], 12, .0); lathe("Rubber", [(.17, .28), (.22, .34), (.12, .42), (.2, .5), (.11, .58), (.17, .66), (.09, .74)], 10, 0)
        bar("Metal", (0, .7, 0), (0, 3.2, 0), .085, 6); lathe("Dark", [(.08, 3.1), (.16, 3.16), (.16, 3.9), (.08, 3.96)], 8, 0); bar("Metal", (0, 3.9, 0), (0, 7.0, 0), .065, 6)
        lathe("Dark", [(.07, 6.8), (.17, 6.86), (.17, 6.96), (.0, 6.96)], 8, 0); lathe("Glow", [(.15, 6.95), (.15, 7.18), (.08, 7.3), (0, 7.3)], 8, 0)

start("MapRoll", look=dict(Accent=("SmoothPlastic", [176, 168, 142])), views=["front", "top"], game=CR + "dress", replaces=["Map"], place="on the cupboard's top, along Z", note="Lies on y 0, 2.4 long.")
def roll(x, y, r, L, k, layer="Accent"):
    with at(mv(x, y, 0), ry(k), mv(0, 0, -L / 2), rx(90)): lathe(layer, [(r * .7, .08), (r * .78, .0), (r, .0), (r, L), (r * .78, L), (r * .7, L - .08)], 8, 0); lathe("Dark", [(r * .75, .07), (0, .07)], 5, 0); lathe("Dark", [(r * .75, L - .07), (0, L - .07)], 6, 0)
roll(-.32, .17, .17, 2.36, 3); roll(-.02, .13, .13, 2.1, -4)
for z in (-.1,):
    with at(mv(-.32, .17, 0), ry(3), mv(0, 0, z), rx(90)): lathe("Rubber", [(.165, 0), (.182, .01), (.165, .07)], 8, 0)
curl = [(.2, .02), (.42, .012), (.66, .012), (.78, .05), (.83, .13), (.79, .22), (.7, .25), (.62, .2), (.62, .12)]
with at(ry(2)):
    sheet("Accent", [(x, y + .012, -1.1) for x, y in curl], (0, 0, 2.2)); sheet("Accent", [(x, y - .012, -1.1) for x, y in curl][::-1], (0, 0, 2.2))
    for x in (.36, .52): plain("Dark", "t", .028, (x - .011, -1.0, x + .011, 1.0), .012)
    for z in (-.7, -.1, .5): plain("Dark", "t", .026, (.25, z - .011, .64, z + .011), .012)

start("Mug", look=dict(Accent=("SmoothPlastic", [178, 180, 172]), Dark=("SmoothPlastic", [34, 40, 48])), views=["front", "top"], game=CR + "dress", replaces=["Mug"], place="on the cupboard's top")
lathe("Accent", [(.155, 0), (.18, .03), (.18, .395)], 14, 0); PROPS["Mug"]["prims"][-1].planes = []; lathe("Dark", [(.18, .385), (.187, .4), (.158, .42)], 14, 0); lathe("Accent", [(.16, .418), (.155, .3)], 14, 0); lathe("Dark", [(.157, .3), (0, .3)], 14, 0)
tube("Accent", [(.17, .33, 0), (.3, .32, 0), (.29, .13, 0), (.17, .1, 0)], .022, 4, .04, 1)

start("FlushLamp", float=1, look=dict(Body=STEEL, Glow=("Neon", [255, 244, 226])), views=["low", "under"], game=CR + "buildLamps", replaces=["LampTray", "Lamp"], place="CFrame.new(31, room.y1, z)", note="Origin on the ceiling. Glow is the pane: the SurfaceLight goes on it, facing down.")
pl("Dark", "d", 0, (-3.5, -.8, 3.5, .8), .1, 0); pl("Body", "d", -.08, (-3.42, -.72, 3.42, .72), .27, .05, .1)
ring("Dark", "d", -.33, (-3.3, -.6, 3.3, .6), (-3.18, -.47, 3.18, .47), .09, .02, 0, 0); pl("Glow", "d", -.34, (-3.18, -.47, 3.18, .47), .11, .02)
for x in (-1.6, 0, 1.6): box("Dark", (x, -.43, 0), (.09, .06, 1.04), 0)
for s in both(): box("Metal", (3.46, -.2, 0), (.1, .22, .5), 0); 
for x in (-2.4, 2.4):
    for z in (.72, -.72): box("Metal", (x, -.2, z), (.3, .24, .08), 0)

# ================================================================ the road
start("Sawhorse", float=1, look=dict(Body=("SmoothPlastic", [178, 172, 156]), Accent=("SmoothPlastic", [126, 52, 34])), views=["front", "back"], game=OUTS + "buildRoadblock", replaces=["Roadblock", "RoadblockStripe"], place="the same CFrame as the old Roadblock part", note="Origin in the middle of the boards. A lamp of 0.7 can stand on the top board at y 0.8. The third one lies on its side: turn it as the block was.")
for y0, y1 in ((.12, .8), (-.8, -.16)):
    box("Body", (0, (y0 + y1) / 2, 0), (9, y1 - y0, .3), .03)
    for k in (1, -1):
        for i in range(5):
            x = -4.0 + 1.75 * i; h = y1 - y0 - .08; pl("Accent", "f" if k > 0 else "b", .15 * k, [(x, y0 + .04), (x + .78, y0 + .04), (x + .78 + h * .8, y1 - .04), (x + h * .8, y1 - .04)], .025, 0)
for x in (-3.5, 3.5):
    for k in (1, -1): angle("Metal", (x, .7, .16 * k), (x, -2.22, 1.05 * k), (0, .29, k), .3, .07, -1); box("Rubber", (x, -2.2, 1.05 * k), (.4, .1, .4), 0)
    box("Metal", (x, -1.62, 0), (.14, .16, 1.7), 0); bolts("f", .15, [(x - .0, y) for y in (.46, -.48)], .08, h=.06); bolts("b", -.15, [(x, .46)], .08, h=.06)
box("Metal", (0, -1.62, 0), (7.0, .14, .1), 0)
with at(mv(-2.75, -1.42, .02), ry(8), rz(-4)):          # a sandbag laid over the bar
    solid("Canvas", [(x * a, y, z * b) for x in (-1, 1) for z in (-1, 1) for a, b, y in ((.66, .5, -.3), (.76, .6, -.16), (.72, .5, .06), (.5, .22, .22))], .05)
    solid("Canvas", [(x, y, z) for x, w in ((.7, .2), (.95, .36)) for y in (-.16, -.08) for z in (-w, w)], 0); box("Dark", (.79, -.12, 0), (.06, .12, .5), 0)

start("LeverBox", float=1, look=dict(Body=("Metal", [82, 88, 66]), Lever=RED), views=["front", "back"], game="src/server/Errands.luau buildMasts", replaces=["Post", "Cabinet", "Lever"], place="CFrame.new(at) turned so this front looks where the lever stands (game +X)", note="Origin in the middle of the cabinet; the foot is at y -3.75. The errand's lamp has room on top at y 1.2.",
      moving=dict(Lever=dict(pivot=(0, 0, .5), axis=(1, 0, 0), motion="shown straight up; up is 24 degrees towards the player, down is 156, about X")))
box("Dark", (0, -2.3, -.2), (.4, 2.86, .4), 0); pl("Dark", "t", -3.75, (-.5, -.6, .5, .2), .12, 0, .08, closed=True); bolts("t", -3.63, [(x, -.2) for x in (-.36, .36)], .07, h=.06)
box("Body", (0, 0, -.03), (1.5, 2.0, .7), .05); solid("Dark", [(x, y, z) for x in (-.8, .8) for y, z in ((.98, -.4), (1.02, -.4), (.98, .5), (1.06, .0), (1.0, .5))], .01)
pl("Body", "f", .32, (-.66, -.88, .66, .88), .08, .03, .08); corners("f", .4, (-.66, -.88, .66, .88), .13, r=.05)
ring("Dark", "f", .4, (-.3, -.62, .3, .62), (-.13, -.5, .13, .5), .05, .015, .06, 0); plain("Dark", "f", .4, (-.13, -.5, .13, .5), .01)
for s in both(): box("Metal", (.19, 0, .5), (.08, .3, .24), 0)
for y in (-.55, .55): cyl("Metal", "t", (-.72, y - .16, .34), .06, .32, 6, 0)
latch("f", .4, (.5, -.0), .16, .3, "Metal"); pl("Accent", "f", .4, [(-.56, .5), (-.36, .5), (-.46, .68)], .015, 0)
for x in (-.45, .45): cyl("Metal", "d", (x, -1.0, -.1), .12, .08, 8, 0)
tube("Metal", [(-.45, -1.0, -.1), (-.45, -1.4, -.1), (-.28, -1.7, -.15), (-.28, -3.65, -.15)], .07, 6, .15, 1); tube("Dark", [(.45, -1.0, -.1), (.45, -1.5, -.1), (.3, -1.8, -.15), (.3, -3.65, -.15)], .06, 5, .15, 1)
for y in (-2.0, -3.1): box("Metal", (0, y, -.19), (.74, .1, .5), 0)
for s in both(): louvre("Dark", "r", .751, (-.2, .2, .26, .7), 4, .04)
with group("Lever"), at(mv(0, 0, .5)):
    cyl("Metal", "r", (-.15, 0, 0), .12, .3, 8, 0); solid("Metal", [(x, y, z) for x in (-.05, .05) for y, z in ((-.08, -.07), (-.08, .07), (.7, -.05), (.7, .05))], .01)
    with at(mv(0, .42, 0)): lathe("", [(.0, 0), (.09, .0), (.1, .06), (.085, .2), (.1, .5), (.07, .58), (0, .58)], 8, 0)

build("tower")
