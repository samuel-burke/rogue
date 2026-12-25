"""The army truck (server/Truck.luau): the body, the cab's inside, two doors, a tailgate, benches and one
wheel that is used six times. A flat-faced armoured cab over the front axle, steel sides, a tarpaulin."""
from shapes import *
from mathutils import noise
def strip(layer, line, x0, x1, inward=False):
    """The profile [(z, y)] run across X, each fold flat, facing away from (or to) the inside of a line that runs anticlockwise."""
    for a, b in zip(line, line[1:]):
        n = V((0, -(b[0] - a[0]), b[1] - a[1])).normalized(); n = -n if inward else n
        emit(layer, [(x0, a[1], a[0]), (x1, a[1], a[0]), (x1, b[1], b[0]), (x0, b[1], b[0])], [n] * 4, [[0, 1, 2, 3]]); PROPS[ORDER[-1]]["prims"][-1].planes = None
CAB = [(3.3, 2.5), (8.7, 2.5), (8.85, 4.75), (8.35, 7.0), (8.0, 7.3), (3.6, 7.3), (3.3, 7.0)]
INN = [(3.5, 3.38), (8.5, 3.38), (8.645, 4.75), (8.172, 6.88), (7.93, 7.1), (3.68, 7.1), (3.5, 6.92)]
ARCH = [(7.62, 2.5), (7.35, 2.85), (6.75, 3.2), (4.65, 3.2), (3.95, 2.85), (3.75, 2.5)]
OPEN = [(4.5, 4.0), (5.15, 3.4), (6.3, 3.4), (8.12, 4.0), (8.12, 6.95), (4.5, 6.95)]
ox = lambda L, k: [(z + (k if z < 5 else -k if z > 8 else 0), y + (k if y < 5 else -k)) for z, y in L]
XO, XI = 3.5, 3.28
start("TruckBody", mesh=dict(Tarp="Canvas", Strap="Canvas", Bow="Canvas"), room=dict(Canvas=.8), game="src/server/Truck.luau", floorTop=3.32, cabFloorTop=3.38, note="The truck without doors, tailgate and wheels. Glow is the headlamps, Tail the rear lamps.")
# ---- the frame, springs, axles, shafts
for s in both():
    xp("Dark", [(-8.7, 1.95), (7.6, 1.95), (8.5, 2.2), (8.5, 2.55), (-8.7, 2.55)], 1.05, 1.45, 0)
    for z in (5.7, -3.5, -6.9):
        for k, (h, y) in enumerate(((1.55, 1.86), (1.25, 1.76), (.95, 1.66))):
            P = [(z - h, y + .26), (z - h * .5, y + .07), (z, y), (z + h * .5, y + .07), (z + h, y + .26)]
            xp("Dark", P + [(a, b + .085) for a, b in P[::-1]], 1.62, 1.95, 0)
        bar("Steel", (1.52, 1.3, z - .22), (1.52, 2.1, z - .3), .045, 5); box("Dark", (1.78, 1.72, z), (.5, .42, .34), 0)
        bar("Dark", (2.2, 1.55, z + .5), (2.1, 2.7, z + .35), .11, 8)       # shock absorber
for z in (5.7, -3.5, -6.9):
    with at(mv(0, 1.5, z), AX): lathe("Dark", [(.24, -2.75), (.24, -.95), (.5, -.62), (.62, -.2), (.62, .2), (.5, .62), (.24, .95), (.24, 2.75)], 10, 0)
    with at(mv(0, 1.5, z - .3), rx(-90)): lathe("Dark", [(.46, 0), (.40, .34), (.16, .5), (.16, .7)], 10, 0)
for a, b in ((4.7, -2.4), (-4.5, -5.9)): bar("Dark", (0, 1.95, a), (0, 1.62, b), .13, 8)
box("Dark", (0, 2.3, 4.2), (1.7, 1.3, 1.8), .1, .2)                          # gearbox
for z in (1.6, -1.2, -5.2, -8.5): box("Dark", (0, 2.25, z), (2.2, .4, .22), 0)
# ---- the cab: skin, lining, and the doorway between the two
b = .13
SO = [(3.3 + b, 2.5)] + ARCH[::-1] + [(8.7 - b, 2.5), (8.85 - b, 4.75), (8.35 - b, 7.0 - b * .6), (8.0 - b * .5, 7.3 - b), (3.6 + b * .5, 7.3 - b), (3.3 + b, 7.0 - b * .5)]
for s in both():
    holed("Olive", [[(XO, y, z) for z, y in SO], [(XO, y, z) for z, y in OPEN]], (1, 0, 0))
    e0 = [(8.7 - b, 2.5), (8.85 - b, 4.75), (8.35 - b, 7.0 - b * .6), (8.0 - b * .5, 7.3 - b), (3.6 + b * .5, 7.3 - b), (3.3 + b, 7.0 - b * .5), (3.3 + b, 2.5)]; e1 = CAB[1:] + CAB[:1]
    for (a, c), (d, e) in zip(zip(e0, e0[1:]), zip(e1, e1[1:])):
        n = V((0, -(c[0] - a[0]), c[1] - a[1])).normalized(); emit("Olive", [(XO, a[1], a[0]), (XO, c[1], c[0]), (XO - b, e[1], e[0]), (XO - b, d[1], d[0])], [(n + V((1, 0, 0))).normalized()] * 4, [[0, 1, 2, 3]]); PROPS["TruckBody"]["prims"][-1].planes = None
    holed("Dark", [[(XI, y, z) for z, y in INN], [(XI, y, z) for z, y in OPEN]], (-1, 0, 0))
    mz, my = 6.3, 5.4
    patch("Rubber", [[(XO, y, z) for z, y in OPEN + OPEN[:1]], [(XI, y, z) for z, y in OPEN + OPEN[:1]]], lambda q: V((0, my - q.y, mz - q.z)))
    strip("Dark", ARCH, 1.95, XO, True); holed("Dark", [[(1.95, y, z) for z, y in ARCH]], (1, 0, 0))
    # wing: a thick rubber lip round the arch, then a step with a tread and a grab bar
    lip = [(3.52, 2.36), (3.74, 2.92), (4.52, 3.42), (6.88, 3.42), (7.62, 2.96), (7.86, 2.2)]; inn_ = [(7.62, 2.2), (7.38, 2.80), (6.76, 3.2), (4.64, 3.2), (3.94, 2.80), (3.76, 2.36)]
    xp("Rubber", lip + inn_, 2.95, 3.82, .05)
    box("Dark", (3.42, 1.72, 8.18), (.66, .10, .72), 0); box("Dark", (3.42, 2.28, 8.24), (.5, .08, .5), 0)
    for z in (7.9, 8.46): bar("Dark", (3.68, 1.72, z), (3.5, 2.6, z), .035, 4)
    tube("Dark", [(3.45, 6.62, 8.25), (3.98, 6.7, 8.55), (3.98, 5.3, 8.6), (3.45, 5.15, 8.45)], .035, 5, .12, 2)
    box("Dark", (3.70, 6.12, 8.72), (.46, .98, .13), .04); pl("Lamp", "b", 8.655, (3.51, 5.69, 3.89, 6.55), .006, 0)
    box("Dark", (3.70, 5.42, 8.70), (.42, .30, .12), .04); pl("Lamp", "b", 8.64, (3.53, 5.30, 3.87, 5.54), .006, 0)
    for y in (4.45, 6.35): cyl("Dark", "t", (3.56, y, 8.2), .06, .34, 8, 0)        # hinge barrels on the pillar
    # lamp cluster: a steel box, a deep bowl, a blackout lamp, an indicator
    box("Dark", (2.72, 3.30, 8.76), (1.30, .98, .30), .04, .1)
    with at(mv(2.75, 3.35, 8.905), rx(90)): lathe("Steel", [(.40, 0), (.40, .07), (.345, .085), (.30, .045), (.0, .02)], 18, 0)
    cyl("Glow", "f", (2.75, 3.35, 8.965), .26, .025, 14, 0)
    with at(mv(2.28, 3.0, 8.905), rx(90)): lathe("Dark", [(.13, 0), (.13, .08), (.0, .08)], 10, 0)
    with at(mv(3.18, 2.97, 8.905), rx(90)): lathe("Amber", [(.12, 0), (.12, .06), (.0, .085)], 10, 0)
strip("Olive", CAB[3:] + CAB[:1], -XO + b, XO - b)
FRONT = mv(0, 2.5, 8.7), rx(math.degrees(math.atan(.15 / 2.25))); FH = math.hypot(.15, 2.25)
GR = [(-1.62, .62), (1.62, .62), (1.88, .92), (1.88, 1.72), (1.62, 2.02), (-1.62, 2.02), (-1.88, 1.72), (-1.88, .92)]
with at(*FRONT):
    e = XO - b; holed("Olive", [[(-e, 0, 0), (e, 0, 0), (e, FH, 0), (-e, FH, 0)], [(x, y, 0) for x, y in GR]], (0, 0, 1))
    patch("Dark", [[(x, y, 0) for x, y in GR + GR[:1]], [(x * .98, 1.32 + (y - 1.32) * .97, -.26) for x, y in GR + GR[:1]]], lambda q: V((-q.x * .4, 1.32 - q.y, 0)))
    holed("Hole", [[(x * .98, 1.32 + (y - 1.32) * .97, -.26) for x, y in GR]], (0, 0, 1))
    for i in range(6):
        y = .74 + i * .218; w = 1.62 + .24 * min(1, (y - .62) / .3, (2.02 - y) / .3)
        solid("Olive", [(q * w, y + c, d) for q in (-1, 1) for c, d in ((0, -.03), (.03, -.03), (.13, -.17), (.10, -.17))], 0)
    for x in (-.95, 0, .95): box("Dark", (x, 1.32, -.19), (.06, 1.36, .08), 0)
    with baked():
        ring("Lid", "f", 0, (-2.05, .46, 2.05, 2.18), (-1.92, .58, 1.92, 2.06), .03, .012)
        bolts("f", .03, [(x, y) for y in (.52, 2.12) for x in (-1.9, -1.14, -.38, .38, 1.14, 1.9)] + [(x, y) for x in (-1.985, 1.985) for y in (.95, 1.65)], .04, "Steel", .025)
        pl("Hole", "f", 0, (-3.36, 2.205, 3.36, 2.23), .008, 0); pl("Hole", "f", 0, (-3.36, .24, 3.36, .26), .008, 0)
RAKE = mv(0, 4.75, 8.85), rx(-math.degrees(math.atan(.5 / 2.25))); FULL = math.hypot(.5, 2.25)
WS = rect(-3.06, .32, 3.06, 1.94)
with at(*RAKE):
    holed("Olive", [[(-e, 0, 0), (e, 0, 0), (e, FULL, 0), (-e, FULL, 0)], [(x, y, 0) for x, y in WS]], (0, 0, 1))
    ring("Dark", "f", 0, (-3.24, .16, 3.24, 2.10), (-3.06, .32, 3.06, 1.94), .05, .015, .1, -.2)
    box("Dark", (0, 1.13, -.05), (.22, 1.64, .22), .015)
    for a, c in ((-3.05, -.10), (.10, 3.05)): box("Glass", ((a + c) / 2, 1.13, -.07), (c - a, 1.62, .03), 0)
    for x in (-1.75, 1.45):
        bar("Dark", (x, .10, .07), (x + .75, .98, .075), .025, 4); bar("Rubber", (x + .42, .42, .06), (x + .95, 1.62, .06), .022, 4); cyl("Dark", "f", (x, .10, .0), .07, .09, 8, 0)
    y0, y1 = .0445, 2.226; holed("Dark", [[(-XI, y0, -.2), (XI, y0, -.2), (XI, y1, -.2), (-XI, y1, -.2)], [(x, y, -.2) for x, y in WS]], (0, 0, -1))
    with baked(): bolts("f", .05, [(x, y) for y in (.24, 2.02) for x in (-2.9, -2.1, -1.3, -.5, .5, 1.3, 2.1, 2.9)] + [(x, y) for x in (-3.15, 3.15) for y in (.7, 1.13, 1.56)], .042, "Steel", .03)
strip("Dark", [INN[0], INN[1], INN[2]], -XI, XI, True); strip("Dark", INN[3:] + INN[:1], -XI, XI, True)
for z0, z1, x in ((3.3, 3.75, 3.5), (7.62, 8.7, 3.5), (3.75, 7.62, 1.95)): strip("Dark", [(z0, 2.5), (z1, 2.5)], -x, x)
# ---- bumper: a pressed steel beam with cut ends, two hooks, a towing eye, a plate
solid("Dark", [(q * 3.62, y, 8.46) for q in (-1, 1) for y in (1.72, 2.46)] + [(q * 3.62, y, 8.66) for q in (-1, 1) for y in (1.80, 2.40)] + [(q * 3.05, y, 8.97) for q in (-1, 1) for y in (1.80, 2.40)] + [(q * 3.05, y, 8.6) for q in (-1, 1) for y in (1.68, 2.48)], .03)
for x in (-1.55, 1.55):
    box("Steel", (x, 1.96, 8.95), (.16, .52, .07), 0)
    with at(mv(x, 1.70, 8.86), ry(90)): torus("Steel", .15, .045, 10, 5)
box("Dark", (0, 2.1, 8.965), (1.15, .30, .03), 0)
with baked():
    bolts("f", 8.97, [(x, y) for x in (-2.8, -2.45, 2.45, 2.8, -.9, .9) for y in (1.95, 2.25)], .05, "Steel", .03)
    for x in (-2.0, 2.0): cyl("Hole", "f", (x, 2.1, 8.965), .11, .008, 14, 0)
# ---- roof: hatch, vent, marker lamps, aerial feet
with at(mv(1.6, 7.3, 5.6)):
    lathe("Dark", [(1.02, 0), (1.02, .10), (.92, .13)], 20, 0); lathe("Olive", [(.92, .13), (.88, .24), (.6, .31), (0, .33)], 20, 0)
    box("Steel", (0, .20, -.98), (.6, .14, .22), 0); tube("Dark", [(-.3, .30, .3), (-.3, .39, .3), (.3, .39, .3), (.3, .30, .3)], .03, 5, .04, 1)
box("Dark", (-1.5, 7.36, 5.4), (1.1, .12, 1.3), .03); box("Dark", (-1.5, 7.45, 5.4), (.8, .10, 1.0), .03)
for x in (-2.6, -1.3, 0, 1.3, 2.6): solid("Amber", [(x + a, 7.27, 7.86 + c) for a in (-.12, .12) for c in (-.08, .08)] + [(x + a, 7.37, 7.84 + c) for a in (-.09, .09) for c in (-.04, .04)], 0)
for s in both():
    cyl("Dark", "t", (3.0, 7.28, 3.95), .11, .16, 10, .02); cyl("Rubber", "t", (3.0, 7.42, 3.95), .06, .2, 8, 0)
with baked():
    for z in (4.45, 6.85): pl("Hole", "t", 7.3, (-3.3, z - .012, 3.3, z + .012), .006, 0)
    for z in (3.8, 7.55): bolts("t", 7.3, [(x * .55, z) for x in range(-5, 6)], .035, "Steel", .02)
# ---- between cab and bed: exhaust with its heat shield, air intake
bar("Dark", (-2.6, 2.6, 3.08), (-2.6, 7.5, 3.08), .09, 8); bar("Steel", (-2.6, 3.4, 3.08), (-2.6, 6.4, 3.08), .17, 12, True); bar("Dark", (-2.6, 7.4, 3.08), (-2.6, 7.62, 2.95), .09, 8, True)
box("Dark", (2.55, 5.1, 3.10), (.8, 3.9, .28), .06, .08); box("Olive", (2.55, 7.18, 3.10), (1.0, .5, .32), .06, .1)
with baked():
    for i in range(9):
        for j in range(3): cyl("Hole", "b", (-2.6 + (j - 1) * .08, 3.7 + i * .3, 2.915), .025, .02, 6, 0)
    louvre("Hole", "b", 2.95, (2.15, 7.0, 2.95, 7.36), 4, .04)
# ---- on the frame: tank on the left, batteries and air on the right
def round_box(z0, z1, x0, x1, y0, y1, r, n=4):
    L = []
    for cx, cy, a0 in ((x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180), (x1 - r, y0 + r, 270)):
        for i in range(n + 1): a = D(a0 + 90 * i / n); L.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return z0, z1, L
z0, z1, L = round_box(-.85, 1.95, 2.0, 3.48, 1.25, 2.62, .32)
with at(mv(0, 0, z0)): prism("Olive", Round(L), z1 - z0, .05, 0, True)
for z in (-.4, 1.5):
    _, _, L2 = round_box(0, 0, 1.97, 3.51, 1.22, 2.65, .34)
    with at(mv(0, 0, z - .07)): prism("Steel", Round(L2), .14, 0, 0, True)
with at(mv(3.15, 2.55, .95)): lathe("Dark", [(.17, 0), (.17, .14), (.12, .19), (0, .19)], 12, 0)
box("Dark", (-2.75, 2.06, 1.2), (1.45, 1.15, 1.35), .04)
for y in (1.62, 2.3):
    with at(mv(-2.8, y, -.95), rx(90)): lathe("Olive", [(0, -.02), (.2, .0), (.30, .12), (.30, 1.18), (.2, 1.3), (0, 1.32)], 14, 0)
with baked():
    pl("Lid", "l", -3.475, (.62, 1.58, 1.78, 2.56), .04, .012, .06)
    for z in (.85, 1.55): latch("l", -3.515, (z, 2.5), .13, .2, "Steel")
# ---- the bed
ZB = -8.82
for z in (2.3, .9, -.6, -2.1, -3.6, -5.1, -6.6, -8.2): xp("Dark", [(z - .1, 2.55), (z + .1, 2.55), (z + .1, 3.08), (z - .1, 3.08)], -3.4, 3.4, 0)
box("Olive", (0, 3.2, (3.0 + ZB) / 2), (7.4, .24, 3.0 - ZB), .03)
for s in both():
    pl("Olive", "r", 3.55, (ZB, 3.3, 2.95, 4.55), .12, .02, 0, 0, True)
    for i in range(7):                                                        # pressed ribs with a flat top
        z = -8.62 + i * 1.875
        solid("Olive", [(3.64, y, z + d) for y in (3.12, 4.56) for d in (-.16, .16)] + [(3.755, y, z + d) for y in (3.2, 4.5) for d in (-.09, .09)], 0)
    box("Olive", (3.70, 4.50, (2.9 + ZB) / 2), (.17, .13, 2.9 - ZB), .02); box("Dark", (3.66, 3.18, (2.9 + ZB) / 2), (.14, .16, 2.9 - ZB), 0)
    box("Dark", (3.12, 2.28, -8.7), (1.15, .46, .2), .02); box("Tail", (3.0, 2.3, -8.82), (.26, .26, .06), 0)
    with at(mv(3.36, 2.3, -8.80), rx(-90)): lathe("Amber", [(.13, 0), (.13, .05), (0, .07)], 10, 0)
    with at(mv(2.68, 2.3, -8.80), rx(-90)): lathe("Red", [(.10, 0), (.10, .05), (0, .07)], 10, 0)
    xp("Rubber", [(-8.62, 2.5), (-8.68, 2.5), (-8.72, .9), (-8.66, .9)], 2.62, 3.72, 0)
    cyl("Steel", "r", (3.7, 4.3, -8.74), .07, .1, 6, .01)
    for x in (1.1, 3.1): cyl("Dark", "r", (x, 3.24, -8.85), .07, .3, 8, 0)            # tailgate hinge
    for z in (-5.2,): bar("Dark", (3.2, 3.05, z - 3.05), (3.2, 3.05, z + 3.0), .05, 4)
    xp("Rubber", [(-1.75, 2.75), (-2.3, 3.02), (-8.2, 3.02), (-8.5, 2.75), (-8.5, 2.68), (-8.2, 2.95), (-2.3, 2.95), (-1.75, 2.68)], 2.6, 3.74, 0)
    with baked():
        for y in (3.62, 3.95, 4.24): pl("Olive", "r", 3.67, (-8.4, y - .035, 2.7, y + .035), .03, .014)
        bolts("r", 3.755, [(z_, y) for i in range(7) for z_ in (-8.62 + i * 1.875,) for y in (3.4, 4.3)], .04, "Steel", .025)
        for y in (3.55, 3.95, 4.35): pl("Lid", "l", 3.55, (-8.6, y - .06, 2.8, y + .06), .025, .012)
pl("Olive", "f", 2.85, (-3.6, 3.3, 3.6, 4.9), .12, .03, 0, 0, True)
with baked():
    for i in range(13): x = -3.3 + i * .55; pl("Dark", "t", 3.32, (x - .02, -8.7, x + .02, 2.8), .012, 0)
    for z in (2.0, -.6, -3.2, -5.8, -8.4): bolts("t", 3.32, [(-3.3 + (i + .5) * .55, z) for i in range(12)], .035, "Steel", .015)
    for x in (-2.4, 0, 2.4): pl("Olive", "f", 2.97, (x - .5, 3.5, x + .5, 4.7), .04, .02, .1)
box("Dark", (0, 2.0, -8.75), (4.6, .38, .3), .04); box("Steel", (0, 2.0, -8.95), (.42, .42, .10), .03)
with at(mv(0, 1.98, -9.0)): torus("Steel", .14, .045, 10, 5)
# ---- tarpaulin over five hoops, open at the back, with an inside of its own
def arch(z, k, i=0):
    L = [(3.58, 4.45), (3.58 - .1 * k, 5.4), (3.55 - .08 * k, 6.5), (3.3 - .06 * k, 7.2 - .06 * k), (2.6, 7.55 - .1 * k), (1.2, 7.68 - .14 * k), (0, 7.7 - .15 * k)]
    L = [(x * (1 - i / 3.4), y - i * min(1, max(0, (y - 5.5) / 1.7))) for x, y in L]
    L = L + [(-x, y) for x, y in L[-2::-1]]; return [(x, y, z) for x, y in L]
zs = [2.9 - i * .985 for i in range(13)]; ks = [[0, .8, 1][min(i % 3, 3 - i % 3)] if i % 3 else 0 for i in range(13)]
loft("Tarp", [arch(z, k) for z, k in zip(zs, ks)][::-1]); loft("Tarp", [arch(z, k, .05) for z, k in zip(zs, ks)])
for z, q in ((zs[0], 1), (zs[-1], -1)): patch("Tarp", [arch(z, 0), arch(z, 0, .05)], (0, 0, q))
FL = [(x, y) for x, y, _ in arch(0, 0, .02)]                                  # the front of it is shut, down to the headboard
FL = [(x, y) for x, y in FL if y > 4.8]; FL = [(3.52, 4.85)] + FL + [(-3.52, 4.85)]
holed("Tarp", [[(x, y, 2.86) for x, y in FL]], (0, 0, 1)); holed("Tarp", [[(x, y, 2.80) for x, y in FL]], (0, 0, -1))
def cloth():
    """The same skin, fine, with its folds: hanging from the hoops, pulled at the lashings."""
    rows = [arch(z, k) for z, k in zip(zs, ks)]; R = []
    for i in range(0, 12 * 14 + 1):
        t = i / 14; a = min(11, int(t)); f = t - a; row = []
        for j in range(0, 12 * 12 + 1):
            u = j / 12; c = min(11, int(u)); g = u - c
            p = (V(rows[a][c]).lerp(V(rows[a][c + 1]), g)).lerp(V(rows[a + 1][c]).lerp(V(rows[a + 1][c + 1]), g), f)
            m = V((p.x, max(p.y - 5.4, .1) * .9 if p.y > 6.6 else .15 * (p.y - 5.4), 0)).normalized()
            hoop = abs(((t + 1.5) % 3) - 1.5); low = max(0, min(1, (5.6 - p.y) / 1.1))
            q = V((p.z * .75 + p.y * .28 * (1 if p.x > 0 else -1), p.y * .30, p.x * .22))
            fold = 1 - abs(noise.noise(q * 1.5)) * 2.6; fold = max(0, fold) ** 2
            lash = max(0, math.cos(2 * PI * (p.z - 2.4) / 1.35)) ** 3 * low
            seam = 1 if abs(hoop) < .05 else 0
            lift = .010 + .034 * fold * min(1, hoop * 1.4 + .25) + .018 * lash + .014 * seam + .012 * (noise.noise(q * 5) + .5)
            row.append(p + m * min(.075, lift))
        R.append(row)
    loft("Tarp", R[::-1])
with baked(): cloth()
for s in both():
    with baked(): pl("Strap", "r", 3.55, (-8.9, 4.60, 2.9, 4.66), .06, 0)
for i in range(0, 13, 3): tube("Bow", [(x, y, zs[i] - (.12 if i < 12 else -.1)) for x, y, _ in arch(0, 0, .11)], .055, 4, 1e-7, 1)
tube("Tarp", [(x, y, -8.72) for x, y, _ in arch(0, 0, .26)][2:11], .16, 7, 1e-7, 1, True)       # rear flap, rolled up and tied
for x in (-2.0, -.7, .7, 2.0): box("Strap", (x, 7.43 if abs(x) < 1 else 7.35, -8.72), (.1, .37, .37), 0)
for i in range(9):
    for s in (1, -1): z = 2.4 - i * 1.35; bar("Strap", (s * 3.62, 4.72, z), (s * 3.80, 4.44, z + .12), .022, 3); bar("Strap", (s * 3.62, 4.72, z), (s * 3.80, 4.44, z - .12), .022, 3)
word("07", "r", 3.5, (3.95, 6.35), .42); word("07", "l", -3.5, (3.95, 6.35), .42)
word("DIESEL", "r", 3.48, (.4, 2.05), .20); word("24V", "l", -3.5, (1.2, 2.1), .22)
word("SG 12-07", "f", 8.985, (0, 2.1), .22); word("MAX 40", "r", 3.7, (1.9, 4.0), .22)

# ---- cab doors, shut in the opening. Driver's side is left, +X here and -X in the game.
for s, n in ((1, "L"), (-1, "R")):
    start("TruckDoor" + n, mesh={}, game="src/server/Truck.luau", hinge=dict(pivot=[-s * 3.55, 4.9, -8.2], axis=[0, 1, 0], degrees=-65 * s), seat=[-s * 1.6, 3.6, -5.1], note=("Left, the driver's" if s > 0 else "Right") + " cab door, hinged at its front edge.")
    with at(M.Identity(4) if s > 0 else MX):
        D0 = ox(OPEN, .03); D1 = ox(OPEN, .06); W = [(4.85, 5.2), (7.72, 5.2), (7.72, 6.68), (4.85, 6.68)]; W2 = [(z + (.05 if z < 6 else -.05), y + (.05 if y < 6 else -.05)) for z, y in W]
        XF, XB = 3.59, 3.31; at_x = lambda L, x: [(x, y, z) for z, y in L]; loop = lambda L: L + L[:1]; mz, my = 6.3, 5.3
        away = lambda q: V((0, q.y - my, q.z - mz)); into = lambda q: V((0, 5.94 - q.y, 6.28 - q.z))
        holed("Olive", [at_x(D1, XF), at_x(W, XF)], (1, 0, 0)); patch("Olive", [loop(at_x(D1, XF)), loop(at_x(D0, XF - .03))], lambda q: away(q).normalized() + V((1, 0, 0)))
        patch("Olive", [loop(at_x(D0, XF - .03)), loop(at_x(D0, XB))], away)
        holed("Dark", [at_x(D0, XB), at_x(W, XB)], (-1, 0, 0))
        patch("Rubber", [loop(at_x(W, XF)), loop(at_x(W2, XF - .05)), loop(at_x(W2, XB + .05)), loop(at_x(W, XB))], into)
        box("Glass", (3.45, 5.94, 6.285), (.03, 1.42, 2.8), 0)
        for z in (5.6, 6.9): xp("Olive", [(z - .12, 4.12), (z + .12, 4.12), (z + .08, 4.95), (z - .08, 4.95)], XF, XF + .025, .012, False)   # pressed ribs
        # outside: handle in a dished plate, lock, hinge leaves
        pl("Dark", "r", XF, (4.68, 4.45, 5.28, 4.75), .02, .01, .05); tube("Steel", [(XF, 4.6, 4.78), (XF + .12, 4.6, 4.8), (XF + .12, 4.6, 5.16), (XF, 4.6, 5.18)], .035, 6, .05, 1)
        for y in (4.45, 6.35): box("Dark", (XF + .015, y + .15, 7.94), (.05, .24, .3), 0); 
        # inside: padded panel, armrest, pull, release, window winder, pocket, latch
        pl("Pad", "l", XB, [(4.72, 4.18), (5.3, 3.72), (6.35, 3.72), (7.86, 4.2), (7.86, 4.95), (4.72, 4.95)], .05, .025)
        solid("Rubber", [(3.28, 4.62, 5.0), (3.28, 4.62, 6.5), (3.28, 4.38, 5.05), (3.28, 4.38, 6.4), (3.04, 4.62, 5.05), (3.04, 4.62, 6.4), (3.07, 4.46, 5.1), (3.07, 4.46, 6.3)], .03)
        tube("Steel", [(3.27, 4.78, 5.3), (3.12, 4.8, 5.35), (3.12, 4.8, 6.0), (3.27, 4.78, 6.05)], .035, 6, .05, 1)
        pl("Steel", "l", 3.26, (4.85, 4.7, 5.15, 4.84), .05, .015); cyl("Dark", "l", (3.26, 4.6, 7.1), .1, .05, 8, .01); bar("Steel", (3.2, 4.6, 7.1), (3.18, 4.35, 7.28), .03, 5); cyl("Dark", "l", (3.19, 4.35, 7.28), .05, .12, 6, .01)
        box("Dark", (3.24, 4.02, 6.7), (.1, .36, 1.3), 0); box("Steel", (3.42, 4.55, 4.51), (.12, .3, .05), 0)

        with baked():
            HO = [(4.62, 5.0), (7.98, 5.0), (7.98, 6.86), (4.62, 6.86)]
            for a, c in zip(HO, HO[1:] + HO[:1]): bolts("r", XF, [(a[0] + (c[0] - a[0]) * i / 5, a[1] + (c[1] - a[1]) * i / 5) for i in range(5)], .035, "Steel", .025)
            for (za, ya), (zc, yc) in zip(D1, D1[1:] + D1[:1]):
                pass
            ring("Lid", "r", XF, (4.70, 5.06, 7.88, 6.82), (4.80, 5.16, 7.78, 6.72), .03, .01)
            bolts("r", XF + .04, [(7.86, y) for y in (4.54, 4.66, 6.44, 6.56)], .03, "Steel", .02)
            pl("Hole", "r", XF, (4.88, 4.80, 4.98, 4.90), .012, 0)
        if s > 0: word("07", "r", XF + .025, (6.25, 4.55), .5)
        else: word("07", "r", XF + .025, (6.25, 4.55), .5)

start("TruckTailgate", mesh={}, game="src/server/Truck.luau", hinge=dict(pivot=[0, 3.3, 8.85], axis=[1, 0, 0], degrees=95), note="Hinged along its foot, folds down and out.")
pl("Olive", "b", -8.85, (-3.66, 3.33, 3.66, 4.55), .11, .02, 0, 0, True)
for x in (-3.4, -1.75, 0, 1.75, 3.4): solid("Olive", [(x + d, y, -8.95) for d in (-.17, .17) for y in (3.36, 4.52)] + [(x + d, y, -9.06) for d in (-.09, .09) for y in (3.42, 4.46)], 0)
box("Olive", (0, 4.49, -9.0), (7.28, .12, .14), .02)
for s in both(): box("Steel", (3.55, 4.38, -9.09), (.2, .16, .10), 0); cyl("Steel", "b", (3.55, 4.2, -9.04), .05, .1, 6, 0)
tube("Steel", [(-.45, 4.3, -9.0), (-.45, 4.3, -9.13), (.45, 4.3, -9.13), (.45, 4.3, -9.0)], .035, 6, .05, 1)
for x in (-2.6, 2.6): box("Dark", (x, 3.55, -9.07), (1.0, .10, .16), 0)
with baked():
    for y in (3.68, 4.05): pl("Olive", "b", -8.96, (-3.5, y - .04, 3.5, y + .04), .03, .014)
    for y in (3.55, 3.94, 4.33): pl("Lid", "f", -8.85, (-3.5, y - .06, 3.5, y + .06), .025, .012)
    bolts("b", -9.06, [(x, y) for x in (-3.4, -1.75, 1.75, 3.4) for y in (3.6, 4.3)], .04, "Steel", .025)
word("NO RIDERS ON GATE", "b", -8.99, (-.87, 3.87), .19); word("CHOCK WHEELS", "b", -8.99, (.88, 3.87), .19)

# ---- the wheel, drawn as a left one about its own hub: a big soft tyre with bars, a dished rim, a hub gear
start("TruckWheel", mesh={}, default="Rubber", stage=(-14, 1.5, 0), room=dict(Rubber=1.7), game="src/server/Truck.luau", note="Used six times on the truck and eight times under EON's trailer. The mesh is called Rubber because Truck.luau looks for the tyre by that name.")
with at(AX):
    lathe("Tyre", [(.84, -.40), (.90, -.50), (1.12, -.55), (1.34, -.52), (1.45, -.42), (1.465, 0), (1.45, .42), (1.34, .52), (1.12, .55), (.90, .50), (.84, .40)], 28, 0)
    lathe("Olive", [(.84, .40), (.90, .46), (.86, .50), (.79, .44), (.75, .12), (.62, .06), (.42, .14)], 24, 0); lathe("Olive", [(.42, .14), (.40, .40), (.33, .50), (.17, .53), (.15, .55), (0, .55)], 16, 0)
    lathe("Dark", [(0, -.36), (.80, -.36), (.84, -.40)], 16, 0)
    for i in range(16):
        for q in (-1, 1):
            with at(ry(22.5 * i + (0 if q > 0 else 11.25)), mv(0, 0, 1.44), rz(q * 24)):
                P = [(-.115, q * .02, .10), (.115, q * .02, .10), (.125, q * .47, .075), (-.125, q * .47, .075), (-.14, q * -.02, 0), (.14, q * -.02, 0), (.15, q * .55, -.09), (-.15, q * .55, -.09)]
                c = V((0, q * .25, -.1)); fs = [[0, 1, 2, 3], [0, 1, 5, 4], [2, 3, 7, 6], [1, 2, 6, 5], [3, 0, 4, 7]]; pp, nn, ff = [], [], []
                for f in fs:
                    v = [V(P[k]) for k in f]; n_ = (v[1] - v[0]).cross(v[2] - v[0]).normalized(); n_ = n_ if n_.dot(sum(v, V()) / 4 - c) > 0 else -n_
                    k0 = len(pp); pp += v; nn += [n_] * 4; ff.append([k0, k0 + 1, k0 + 2, k0 + 3])
                emit("Tyre", pp, nn, ff); PROPS[ORDER[-1]]["prims"][-1].planes = None
    for i in range(10):
        with at(ry(36 * i)): cyl("Steel", "t", (0, .07, .545), .045, .09, 6, 0)
    with baked():
        for i in range(10):
            with at(ry(36 * i + 18)): cyl("Hole", "t", (0, .075, .67), .055, .012, 12, 0)
        for i in range(8):
            with at(ry(45 * i)): cyl("Steel", "t", (0, .50, .27), .032, .03, 6, 0)
        for rr, w in ((1.28, .012), (.97, .014)): lathe("Letter", [(rr + w, .50), (rr + w, .575), (rr - w, .575), (rr - w, .50)], 64, 0)
        ring_text("Letter", "TERRAIN XL", 1.12, .55, .15, 90, 70, .016); ring_text("Letter", "14.00 R20", 1.12, .55, .13, -90, 56, .016)
        for i in range(48):
            with at(ry(7.5 * i), mv(0, .505, 1.38)): box("Tyre", (0, 0, 0), (.03, .05, .12), 0)

# ---- inside of the cab
start("TruckCab", mesh=dict(Glow="Glow"), game="src/server/Truck.luau", seats=dict(driver=[-1.6, 3.6, -5.1], passenger=[1.6, 3.6, -5.1]), note="Seats, dash, steering wheel and engine cover. Cushion tops at y 3.8.")
pl("Rubber", "t", 3.38, (-3.2, 3.6, 3.2, 8.35), .02, 0)
for x in (-1.6, 1.6):
    box("Dark", (x, 3.52, 5.05), (1.3, .26, 1.5), 0); box("Pad", (x, 3.71, 5.05), (1.75, .2, 1.9), .07)
    with at(mv(x, 3.8, 4.22), rx(-7)):
        box("Pad", (0, 1.05, 0), (1.65, 2.0, .28), .08); box("Dark", (0, 1.05, -.17), (1.45, 1.8, .06), 0)
        for q in (-.4, .4): bar("Steel", (q, 1.95, -.03), (q, 2.35, -.03), .035, 5)
        box("Pad", (0, 2.45, 0), (1.0, .5, .24), .07)
        for q in (-.62, .62): box("Strap", (q, 1.05, .146), (.1, 1.9, .014), 0)
box("Dark", (0, 3.75, 6.0), (1.0, .74, 3.6), .08, .1); box("Rubber", (0, 4.14, 5.4), (.8, .06, 1.6), .02)
bar("Steel", (.28, 4.1, 6.7), (.34, 4.95, 6.5), .035, 6); lathe_at = (.34, 4.95, 6.5)
with at(mv(*lathe_at)): lathe("Rubber", [(0, -.06), (.08, -.02), (.08, .05), (0, .1)], 8, .01)
bar("Steel", (-.28, 4.1, 6.6), (-.28, 4.6, 6.45), .03, 5); box("Strap", (-.28, 4.65, 6.44), (.09, .16, .09), .02)
xp("Dark", [(7.55, 4.62), (7.75, 4.35), (8.45, 4.35), (8.5, 4.95), (8.3, 5.08), (7.75, 5.05), (7.55, 4.92)], -3.2, 3.2, .04)
with at(mv(1.6, 5.02, 7.78), rx(-24)):                        # instruments in front of the driver
    box("Dark", (0, .1, .1), (1.7, .5, .3), .04, .06)
    for x, r in ((-.42, .19), (.12, .19), (.56, .12)): cyl("Steel", "b", (x, .1, -.05), r + .025, .03, 10, 0); cyl("Dial", "b", (x, .1, -.08), r, .008, 10, 0)
with at(mv(-.05, 4.72, 7.55)):                              # radio and switches
    box("Olive", (0, .02, -.03), (1.0, .34, .14), .02)
    for x in (-.33, .33): cyl("Dark", "b", (x, .02, -.1), .08, .07, 8, .01)
    box("Dark", (0, .02, -.11), (.36, .18, .02), 0)
for i in range(5): box("Strap" if i == 4 else "Steel", (-1.0 - i * .22, 4.76, 7.53), (.08, .14, .07), 0)
tube("Steel", [(-2.9, 5.0, 7.62), (-2.9, 5.22, 7.5), (-1.4, 5.22, 7.5), (-1.4, 5.0, 7.62)], .04, 6, .08, 1)      # grab rail
bar("Dark", (1.6, 4.5, 7.75), (1.6, 5.02, 7.05), .07, 7)
with at(mv(1.6, 5.05, 7.0), rx(-52)):
    torus("Rubber", .62, .055, 18, 5); cyl("Dark", "b", (0, 0, .06), .15, .12, 10, .02)
    for a in (90, 210, 330): c, q = math.cos(D(a)), math.sin(D(a)); bar("Steel", (.1 * c, .1 * q, 0), (.6 * c, .6 * q, 0), .03, 4)
for x in (1.25, 1.7, 2.05): box("Rubber", (x, 3.62, 8.0), (.2, .3, .08), 0); bar("Dark", (x, 3.62, 8.02), (x, 4.4, 8.3), .025, 4)
box("Dark", (0, 6.98, 7.0), (1.6, .16, .7), .03); box("Glow", (0, 6.89, 7.0), (.7, .03, .24), 0)
for s in both(): box("Pad", (1.6, 6.66, 7.86), (1.5, .4, .05), 0)

with baked():
    for x in (-1.6, 1.6):
        for i in range(5): pl("Pad", "t", 3.81, (x - .75, 4.35 + i * .32, x + .75, 4.40 + i * .32), .03, .012)
        with at(mv(x, 3.8, 4.22), rx(-7)):
            for i in range(6): pl("Pad", "f", .14, (-.75, .25 + i * .3, .75, .31 + i * .3), .03, .012)
    for i in range(16): pl("Rubber", "t", 3.40, (-3.1, 3.7 + i * .28, 3.1, 3.78 + i * .28), .02, 0)
    with at(mv(1.6, 5.02, 7.78), rx(-24)):
        for x, r_ in ((-.42, .19), (.12, .19), (.56, .12)):
            for a in range(-120, 121, 30): c, q = math.sin(D(a)), math.cos(D(a)); tube("Hole", [(x + c * r_ * .7, .1 + q * r_ * .7, -.09), (x + c * r_ * .92, .1 + q * r_ * .92, -.09)], .008, 4)
            tube("Red", [(x, .1, -.092), (x - r_ * .5, .1 + r_ * .5, -.092)], .01, 4)
    for x in (-2.4, -1.2): pl("Hole", "b", 7.55, (x - .5, 4.66, x + .5, 4.86), .01, 0)
word("ROLL OVER RISK  MAX 80", "b", 7.55, (-1.85, 4.76), .13)

start("TruckBenches", mesh={}, stage=(0, 0, 0), game="src/server/Truck.luau", seats=[[s * 2.5, 3.6, z] for z in (4.6, 1.8, -1) for s in (-1, 1)], note="Two slatted benches facing each other, slat tops at y 3.8.")
for s in both():
    for i in range(4): box("Plank", (2.02 + i * .34, 3.74, -1.8), (.29, .11, 8.6), 0)
    for y in (4.75, 5.12): box("Plank", (3.32, y, -1.8), (.08, .28, 8.6), 0)
    for z in (-5.7, -3.1, -.5, 2.1):
        box("Dark", (2.53, 3.65, z), (1.3, .07, .14), 0); bar("Dark", (2.1, 3.65, z), (2.1, 3.32, z), .05, 5); bar("Dark", (2.95, 3.65, z), (2.95, 3.32, z), .05, 5)
        box("Dark", (3.4, 4.6, z), (.06, 1.3, .12), 0)
        box("Strap", (3.26, 4.4, z + 1.2), (.03, .5, .12), 0)