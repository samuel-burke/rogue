"""What EON made for itself (server/Convoy.luau): the tall trailer its machine rides in, and the head it put on army trucks.
The trailer is drawn front +Z here and drives that way. In the game x is the way it drives: at * AHEAD."""
from shapes import *
# In the game's numbers: x (along) is z here, z (towards the side that falls open is -) is x here: left +X.
Z0, Z1, TALL = -12.5, 8.5, 13.2
XL, XR = 3.6, -4.55                      # the side that opens (left), the back wall (right)
YB, YT = 1.0, 12.95

start("TrailerBody", mesh={}, stage=(40, 0, 0), room=dict(Body=.9), game="src/server/Convoy.luau", note="Deck, back wall and both ends. x is along: place it with the truck's turn. The left side is open.")
# deck: a low frame between the wheels, tread plate on top
xp("EonPlate", [(Z0, .62), (Z1, .62), (Z1, 1.3), (Z0, 1.3)], -4.3, 2.35, .04)
for s in (-3.4, 1.4): xp("Dark", [(Z0 + .4, .5), (Z0 + 1.6, .16), (3.2, .16), (4.4, .5), (Z1 - .4, .5), (Z1 - .4, .9), (Z0 + .4, .9)], s - .22, s + .22, 0)
for z in (-11, -7.4, -3, 1.4, 7.4): box("Dark", (-1, .5, z), (6.2, .3, .3), 0)
for z in (-9.6, 4.6): 
    with at(mv(-.5, 1.7, z), AX): lathe("Dark", [(.0, -3.0), (.42, -3.0), (.42, 3.0), (.0, 3.0)], 10, 0)
# back wall: one folded armour skin, thick at the belt, leaning in above it
def wall(layer, line, z0, z1): sheet(layer, [(x, y, z0) for x, y in line[::-1]], (0, 0, z1 - z0))
WALL = [(-4.05, .62), (-4.55, 1.5), (-4.75, 4.2), (-4.75, 5.2), (-4.5, 8.95), (-4.5, 9.85), (-4.36, 12.2), (-4.0, 12.95)]
wall("Eon", WALL[::-1], Z1, Z0); wall("EonPlate", [(-4.0, 1.3), (-4.0, 12.95)][::-1], Z0, Z1)
def rib(z, w=.34, d=.20):
    for a, b in zip(WALL, WALL[1:]):
        solid("EonPlate", [(x + k, y, z + c) for x, y in (a, b) for k, c in ((-d, -w / 2 + .1), (-d, w / 2 - .1), (.05, -w / 2), (.05, w / 2))], 0)
for z in (Z0 + .35, -8.6, -5.4, -2.2, 1.0, 4.2, Z1 - .35): rib(z)
# the slit it looks out of, sunk between two lips
for y, d in ((9.12, -.1), (9.66, .1)): xp("EonPlate", [(Z0 + 1.9, y - .12), (Z1 - 1.9, y - .12), (Z1 - 1.9, y + .12), (Z0 + 1.9, y + .12)], -4.86, -4.45, .04)
box("Slit", (-4.60, 9.4, (Z0 + Z1) / 2), (.16, .26, Z1 - Z0 - 4), 0)
# wheel boxes: a black well in the wall and a guard over each pair of wheels
def guard(x0, x1, z):
    G = [(z - 3.95, 2.0), (z - 3.75, 3.1), (z - 3.2, 3.58), (z + 3.2, 3.58), (z + 3.75, 3.1), (z + 3.95, 2.0)]
    xp("EonPlate", G + [(a + (.1 if a < z else -.1), y - .13) for a, y in G[::-1]], x0, x1, .03)
for c, a, b in ((-9.6, -12.4, -5.9), (4.6, .9, 8.3)):
    box("Hole", (-4.36, 2.05, (a + b) / 2), (.80, 2.9, b - a), 0); guard(-5.3, -4.4, c); guard(3.7, 4.35, c)
    for z in (c - 3.85, c + 3.85): box("EonPlate", (3.2, 1.15, z), (1.9, .24, .2), 0); box("EonPlate", (4.0, 1.6, z), (.3, 1.1, .2), 0)
# ends: armour with a hatch behind, coolers in front
E_ = [(3.35, .62), (3.35, 12.2), (3.0, 12.95), (-4.0, 12.95), (-4.36, 12.2), (-4.5, 9.4), (-4.75, 5.2), (-4.75, 4.2), (-4.55, 1.5), (-4.05, .62)]
for z, q in ((Z0, -1), (Z1, 1)):
    with at(mv(0, 0, z), ry(0 if q > 0 else 180)):
        P = [(x * q, y) for x, y in E_]; prism("Eon", P, .22, .05); 
    holed("EonPlate", [[(x, y, z - q * .28) for x, y in E_]], (0, 0, -q)); patch("Dark", [[(x, y, z) for x, y in E_ + E_[:1]], [(x, y, z - q * .28) for x, y in E_ + E_[:1]]], lambda v: V((v.x + .6, v.y - 6.8, 0)))
ring("EonPlate", "b", Z0 - .22, (-2.9, 1.7, 1.7, 7.6), (-2.6, 2.0, 1.4, 7.3), .10, .03, .2); pl("Eon", "b", Z0 - .22, (-2.6, 2.0, 1.4, 7.3), .05, .02)
for y in (2.9, 4.6, 6.3): box("Dark", (-2.75, y, Z0 - .36), (.34, .5, .16), .03); box("Dark", (1.1, y, Z0 - .36), (.7, .18, .16), .03)
for y in (8.4, 9.9, 11.4): 
    ring("EonPlate", "f", Z1 + .22, (-3.6, y - .62, 2.4, y + .62), (-3.4, y - .46, 2.2, y + .46), .12, .02); louvre("Dark", "f", Z1 + .22, (-3.4, y - .46, 2.2, y + .46), 5, .09)
box("Slit", (-.6, 8.7, Z0 - .24), (3.2, .22, .12), 0); box("EonPlate", (-.6, 8.95, Z0 - .30), (3.8, .16, .24), .03); box("EonPlate", (-.6, 8.45, Z0 - .30), (3.8, .16, .24), .03)
for x in (-3.9, 2.6): box("Slit", (x, 1.15, Z0 - .24), (.7, .16, .10), 0)
# cable trunks from the coolers along the top, a ladder, hydraulic rams for the side
tube("Dark", [(-4.62, 11.4, Z1 - 1), (-4.62, 11.4, -5), (-4.72, 7.4, -5.2), (-4.95, 6.2, -5.2)], .11, 6, .4, 3); tube("Dark", [(-4.60, 11.75, Z1 - 1), (-4.60, 11.75, -8.2), (-4.95, 4, -8.2)], .09, 6, .4, 3)
for x in (2.35, 3.0): bar("Steel", (x, 1.2, Z0 - .42), (x, 12.6, Z0 - .42), .05, 5)
for i in range(11): bar("Steel", (2.35, 1.9 + i, Z0 - .42), (3.0, 1.9 + i, Z0 - .42), .04, 4)
for z in (Z0 + .8, Z1 - .8): bar("Dark", (2.9, 1.4, z), (3.1, 4.6, z), .15, 8); bar("Steel", (3.1, 4.6, z), (3.25, 7.6, z), .09, 8)
with baked():
    for z in (-10.6, -7.0, -3.8, -.6, 2.6, 6.2):
        with at(mv(0, 0, z)):
            sk = Skin("TrailerBody", ["Eon"])
            ribbon("Hole", sk, [(-9, 1.7, 0), (-9, 12.0, 0)], (1, 0, 0), .03, .01, .5, far=6)
            for y in (2.2, 3.6, 5.8, 7.4, 10.4, 11.8): spot("Steel", sk, (-9, y, -.14), (1, 0, 0), .05, .03, 6); spot("Steel", sk, (-9, y, .14), (1, 0, 0), .05, .03, 6)
    sk = Skin("TrailerBody", ["Eon"])
    for y in (3.1, 6.9, 10.9): ribbon("Hole", sk, [(-9, y, Z0 + .6), (-9, y, Z1 - .6)], (1, 0, 0), .025, .01, .6, far=6)
    for z in (-10.2, 2.4): ribbon("EonPlate", sk, [(-9, 2.2, z - .9), (-9, 2.2, z + .9), (-9, 3.8, z + .9), (-9, 3.8, z - .9)], (1, 0, 0), .10, .04, .3, True, far=6)
    for i in range(20): z = Z0 + .7 + i * 1.03; pl("Dark", "t", 1.3, (-3.9, z - .03, 2.3, z + .03), .02, 0)
    bolts("b", Z0 - .22, [(x, y) for x in (-4.0, 2.95) for y in range(2, 13)], .05, "Steel", .03)
word("E-04", "l", -4.62, (-10.1, 7.6), 1.1, (.42, .42, .40)); word("E-04", "b", Z0 - .22, (-.6, 11.2), 1.1, (.42, .42, .40)); word("NO CREW", "b", Z0 - .30, (-.6, 6.5), .62, (.42, .42, .40))

start("TrailerRoof", mesh={}, stage=(40, 0, 0), game="src/server/Convoy.luau", note="Comes off when it opens. Its lamp is the beacon.")
RF = [(3.4, 12.7), (2.7, 13.18), (-3.3, 13.18), (-4.1, 12.92), (-4.1, 12.80), (3.2, 12.80)]
xp("Eon", [(0, 0), (1, 0), (1, 1)], 0, .001, 0) if False else None
with at(mv(0, 0, Z0 - .1)): prism("Eon", [(x, y) for x, y in RF], Z1 - Z0 + .2, .05, 0, True)
for z in (Z0 + .9, -7.0, -2.0, 3.0, Z1 - .9): box("EonPlate", (-.3, 13.22, z), (6.0, .16, .4), .03)
for z in (-4.5, .5):
    with at(mv(-.4, 13.16, z)): lathe("Dark", [(1.35, 0), (1.35, .22), (1.2, .3), (1.05, .22)], 20, 0); lathe("Hole", [(1.05, .12), (0, .12)], 20, 0); [box("EonPlate", (0, .2, 0), (2.2, .06, .12), 0), box("EonPlate", (0, .2, 0), (.12, .06, 2.2), 0)]
box("EonPlate", (-.5, 13.3, 6.5), (2.0, .3, 2.0), .06, .3); box("Dark", (-.5, 14.15, 6.5), (1.5, .16, 1.5), .04, .25)
for a in (45, 135, 225, 315):
    with at(mv(-.5, 13.4, 6.5), ry(a)): box("Dark", (0, .34, .88), (.12, .84, .08), 0)
box("Slit", (-.5, 13.76, 6.5), (1.16, .60, 1.16), 0)
bar("Dark", (-3.2, 13.1, -11), (-3.5, 15.4, -11.4), .05, 5); bar("Dark", (2.2, 13.1, -11), (2.4, 14.6, -11.4), .04, 5)
with baked():
    for z in (-9.8, -.9, 5.0): bolts("t", 13.18, [(x * .55 - .3, z) for x in range(-5, 6)], .05, "Steel", .03)
    for z in (-9.6, 4.6): pl("Hole", "t", 13.18, (-3.2, z - .015, 2.7, z + .015), .008, 0)

start("TrailerSide", mesh={}, stage=(40, 0, 30), hinge=dict(pivot=[-3.4, .7, 0], axis=[0, 0, 1], degrees=88), game="src/server/Convoy.luau", note="The side that falls open. Its slit is Slit.")
LINE = [(3.55, 1.35), (3.72, 1.9), (3.88, 4.2), (3.88, 5.2), (3.68, 8.95), (3.68, 9.85), (3.55, 12.0), (3.32, 12.65)]
wall("Eon", LINE, Z1 - .3, Z0 + .3); 
IN = [(3.36, 1.35), (3.30, 12.65)]; wall("EonPlate", IN, Z0 + .3, Z1 - .3)
for z, q in ((Z0 + .3, -1), (Z1 - .3, 1)): holed("Dark", [[(x, y, z) for x, y in LINE + IN[::-1]]], (0, 0, q))
patch("Dark", [[(3.55, 1.35, Z0 + .3), (3.55, 1.35, Z1 - .3)], [(3.36, 1.35, Z0 + .3), (3.36, 1.35, Z1 - .3)]], (0, -1, 0)); patch("Dark", [[(3.32, 12.65, Z0 + .3), (3.32, 12.65, Z1 - .3)], [(3.30, 12.65, Z0 + .3), (3.30, 12.65, Z1 - .3)]], (0, 1, 0))
for z in (Z0 + .9, -8.6, -5.4, -2.2, 1.0, 4.2, Z1 - .9):
    for a, b in zip(LINE, LINE[1:]): solid("EonPlate", [(x + k, y, z + c) for x, y in (a, b) for k, c in ((.20, -.07), (.20, .07), (-.05, -.17), (-.05, .17))], 0)
for y in (9.12, 9.66): xp("EonPlate", [(Z0 + 1.9, y - .12), (Z1 - 1.9, y - .12), (Z1 - 1.9, y + .12), (Z0 + 1.9, y + .12)], 3.62, 4.03, .04)
for a, b in ((-12.1, -5.9), (.9, 8.1)): box("Hole", (3.62, 2.42, (a + b) / 2), (.56, 2.1, b - a), 0)
box("Slit", (3.78, 9.4, (Z0 + Z1) / 2), (.16, .26, Z1 - Z0 - 4), 0)
for z in (-10.2, -7, -3.8, -.6, 2.6, 6.2):                                       # girders on the inside, seen when it lies open
    box("Dark", (3.28, 7, z), (.12, 11, .3), 0)
for z in (-9.9, -2, 5.9): box("Dark", (3.52, 1.35, z), (.4, .5, 1.1), .05)
with baked():
    sk = Skin("TrailerSide", ["Eon"])
    for y in (3.1, 6.9, 10.9): ribbon("Hole", sk, [(9, y, Z0 + .6), (9, y, Z1 - .6)], (-1, 0, 0), .025, .01, .6, far=6)
    for z in (-10.6, -7.0, -3.8, -.6, 2.6, 6.2):
        ribbon("Hole", sk, [(9, 1.7, z), (9, 12.0, z)], (-1, 0, 0), .03, .01, .5, far=6)
        for y in (2.2, 3.6, 5.8, 7.4, 10.4, 11.8): [spot("Steel", sk, (9, y, z + d), (-1, 0, 0), .05, .03, 6) for d in (-.14, .14)]
    for y in (3.5, 7, 10.5): pl("Dark", "l", 3.33, (-12, y - .1, 8, y + .1), .03, .01)
word("E-04", "r", 3.75, (-10.1, 7.6), 1.1, (.42, .42, .40))

start("SensorMast", mesh={}, stage=(26, 0, 0), game="src/server/Convoy.luau", note="What steers a truck with nobody in it, in the truck's own space: a mast behind the cab, a head with a slit all round.")
ZM = 2.6
solid("EonPlate", [(x, 7.2, ZM + z) for x in (-1.0, 1.0) for z in (-.55, .55)] + [(x, 7.5, ZM + z) for x in (-.7, .7) for z in (-.4, .4)], .03)
with at(mv(0, 7.4, ZM)): lathe("Dark", [(.34, 0), (.30, .5), (.22, .6), (.22, 1.75), (.36, 1.9), (.36, 2.0)], 12, 0)
for s in both(): bar("Dark", (.8, 7.45, ZM), (.14, 8.7, ZM), .06, 6); tube("Dark", [(.3, 7.5, ZM - .3), (.42, 8.2, ZM - .34), (.24, 9.2, ZM - .2)], .045, 5, .3, 2)
HEAD = [(-1.5, .28), (-1.05, .74), (1.05, .74), (1.5, .28), (1.5, -.28), (1.05, -.74), (-1.05, -.74), (-1.5, -.28)]
with at(mv(0, 9.22, ZM)):
    for a, b, t in (((0, 1), .46, .1), ((.64, 1), .42, 0)):
        pass
    prism_at = lambda y, h, k0, k1: solid("Eon", [(x * k0, y, z * k0) for x, z in HEAD] + [(x * k1, y + h, z * k1) for x, z in HEAD], .03)
    prism_at(0, .40, .86, 1.0); prism_at(.66, .36, 1.0, .74); solid("Slit", [(x * .93, y, z * .93) for x, z in HEAD for y in (.40, .66)], 0)
    for s in both(): box("EonPlate", (1.42, .53, 0), (.16, .5, .5), .03)
    with at(mv(-.6, 1.0, 0)): lathe("Dark", [(.26, 0), (.26, .16), (.2, .22), (0, .22)], 12, 0)
    bar("Dark", (.7, 1.0, -.2), (.76, 1.75, -.3), .03, 4)
with baked():
    bolts("t", 7.5, [(x, ZM + z) for x in (-.6, .6) for z in (-.3, .3)], .05, "Steel", .03)
    bolts("f", ZM + .70, [(x, 9.42) for x in (-.8, -.4, 0, .4, .8)], .035, "Steel", .03)
