"""What EON turns against the car beside the road: the leaning power pole and its strut, the barrier, the message board (server/RoadTraps.luau)."""
from forge import *
with prop("TrapPole", weight=1.6, place="RoadTraps buildPole: a timber pole 22 tall from its foot, the transformer on its +X side at 16. Leant by the game"):
    lathe("Wood", [(.62, 0), (.6, 3), (.5, 14), (.42, 21.7), (.36, 22), (0, 22.05)], 12)
    lathe("Steel", [(.66, .1), (.66, .5)], 12); lathe("Steel", [(.56, 9.9), (.6, 9.95), (.6, 10.45), (.56, 10.5)], 12)
    for z in (-.48, .48): box("Wood", (0, 19.6, z), (6.2, .5, .22), .03)
    for s in (-1, 1):
        for z in (-.62, .62): strut("Steel", (s * 1.9, 19.45, z), (s * .3, 17.9, z * .7), .1)
    for x in (-2.5, -1.2, 1.2, 2.5):
      with at(mv(x, 19.85, 0)):
        cyl("Steel", "t", (0, 0, 0), .07, .3, 6); lathe("Porcelain", [(.1, .25), (.26, .3), (.26, .4), (.15, .45), (.22, .5), (.22, .6), (.12, .65), (.16, .72), (.1, .9), (0, .92)], 10)
    with at(mv(1.75, 0, 0)):
        lathe("Grey", [(0, 14.2), (1.0, 14.25), (1.08, 14.35), (1.08, 17.6), (1.16, 17.66), (1.16, 17.8), (.9, 18.0), (0, 18.05)], 16)
        for a in range(-2, 7):
            q = PI / 8 * a; box("Grey", (1.2 * math.cos(q), 16, 1.2 * math.sin(q)), (.12, 2.6, .12), 0)
        for z in (-.45, .45): cyl("Steel", "t", (0, 18.0, z), .06, .7, 6); cyl("Porcelain", "t", (0, 18.05, z), .17, .18, 8); cyl("Porcelain", "t", (0, 18.3, z), .2, .1, 8); cyl("Porcelain", "t", (0, 18.45, z), .16, .1, 8)
        cyl("Steel", "t", (0, 14.05, 0), .2, .2, 8)
    for y in (14.9, 17.1): box("Steel", (.66, y, 0), (.5, .24, 1.0), .03)
    for z in (-.45, .45): strut("Rubber", (1.75, 18.7, z), (1.2 if z < 0 else 2.4, 20.3, z * .2), .06)
    strut("Rubber", (-.52, .2, .2), (-.44, 17.6, .15), .09); box("Steel", (-.62, 6, .2), (.16, .5, .4), .02)
    pl("White", "b", -.58, (-.36, 6.6, .36, 7.5), .04, .01)
    with fine():
        for k in range(9): strut("Steel", (-.95 if k % 2 else .95, 9 + k * .62, 0), (0, 9 + k * .62, 0), .08)
with prop("TrapStrut", weight=.8, place="RoadTraps buildPole: the strut, 11.6 long along Z about its middle, its foot at +Z. The game stretches it"):
    L = 11.6
    for k in range(9):
        z = -L / 2 + (k + .5) * L / 9; box("Yellow" if k % 2 else "Dark", (0, 0, z), (.46, .46, L / 9), .02)
    box("Steel", (0, 0, 1.2), (.62, .62, 1.0), .04); box("Steel", (0, 0, -L / 2 + .2), (1.0, .5, .5), .04); box("Steel", (0, 0, L / 2 - .3), (.6, .6, .6), .05)
    for s in (-1, 1): cyl("Steel", "r" if s > 0 else "l", (s * .3, 0, 1.2), .14, .16, 8)
with prop("TrapPost", weight=.9, place="RoadTraps buildArm: the post of the barrier, 1.1 square and 3.6 tall from its foot, the road at +X, the arm on +Z"):
    box("Conc", (0, .2, 0), (1.9, .4, 1.9), .06); box("Yellow", (0, 2.0, 0), (1.1, 3.2, 1.0), .06); box("Dark", (0, .55, 0), (1.2, .3, 1.1), .03)
    box("Yellow", (0, 3.62, 0), (1.24, .14, 1.14), .04); box("Haz", (0, 1.2, 0), (1.13, .5, 1.03), .01)
    cyl("Steel", "f", (.3, 3.1, .5), .42, .2, 14, .03); cyl("Dark", "f", (.3, 3.1, .7), .2, .1, 10, .02)
    box("Dark", (0, 2.3, -.53), (.8, 1.3, .06), .02); box("Steel", (.28, 2.3, -.58), (.08, .3, .06), .01)
    for k in range(4): box("Steel", (-.57, 2.6 + k * .16, 0), (.05, .05, .6), 0)
    with fine():
        for x in (-.75, .75):
            for z in (-.75, .75): cyl("Steel", "t", (x, .4, z), .1, .12, 6)
with prop("TrapBar", weight=1.0, place="RoadTraps buildArm: the arm, 15 long along X about its middle, its hinge at -X. The game stretches it"):
    n = 13
    for k in range(n): box("Red" if k % 2 else "White", (-7.5 + (k + .5) * 15 / n, 0, 0), (15 / n, .5, .26), .015)
    box("Steel", (-7.0, 0, 0), (1.5, .7, .36), .04); box("Dark", (-7.9, -.05, 0), (.9, 1.0, .5), .05)
    for k in range(6): strut("Steel", (-4.6 + k * 2.2, -.2, 0), (-4.6 + k * 2.2, -1.5, 0), .06)
    box("White", (.9, -1.5, 0), (11.4, .12, .1), 0); box("Steel", (7.46, 0, 0), (.12, .56, .32), .02)
with prop("TrapSign", weight=1.2, place="RoadTraps buildSign: a message board on two legs from the ground, its face 7.4 x 3 at 6.2 up, seen from -Z"):
    for x in (-2.6, 2.6):
        box("Steel", (x, 3.9, .32), (.26, 7.6, .26), .02); box("Conc", (x, .12, .3), (1.5, .24, 1.9), .05); strut("Steel", (x, 3.6, .4), (x, .25, 1.2), .12)
    box("Steel", (0, 2.6, .32), (5.2, .14, .14), .01)
    box("Dark", (0, 6.2, .06), (7.7, 3.3, .34), .05)
    ring("Steel", "b", .1, (-3.95, -1.75 + 6.2, 3.95, 1.75 + 6.2), (-3.7, -1.5 + 6.2, 3.7, 1.5 + 6.2), .42, .03)
    box("Steel", (0, 7.99, -.32), (7.9, .07, .5), .01)
    box("Dark", (0, 5.6, .5), (2.4, 1.3, .6), .05)
    for x in (-1.8, 1.8): cyl("Steel", "t", (x, 7.95, .1), .05, .35, 6)
    for x in (-1.8, 1.8):
        with at(mv(x, 8.3, .1)): lathe("Lens", [(0, 0), (.2, 0), (.22, .12), (.12, .3), (0, .32)], 10)

def marks(mark, band, slime):
    streak = lambda g, at, x, y, z, up: g.m("MULTIPLY", g.ramp(g.noise(g.add("ShaderNodeVectorMath", operation="MULTIPLY", i={0: at, 1: (1.2, .12, 1.2)}).outputs[0], 1.3, 7.), .52, .7), .55)
    for p in ("TrapPost", "TrapSign", "TrapPole"): mark(p, (.05, .038, .03), streak)
    mark("TrapPole", (.045, .042, .038), lambda g, at, x, y, z, up: g.m("MULTIPLY", g.ramp(g.m("ADD", y, g.m("MULTIPLY", g.noise(at, .6), 2.)), 3.2, .5), .7))
def words(word):
    word("TrapPole", "DANGER", (0, 7.2, -.63), (-1, 0, 0), (0, 1, 0), .16, (.35, .03, .02)); word("TrapPole", "7200 V", (0, 6.9, -.63), (-1, 0, 0), (0, 1, 0), .17, (.03, .03, .03))
def shots(S, put, block, bank, far, mv, Y, MAT):
    def side():
        block((300, 1, 300), (0, -.5, 0), "earth"); far(); put("TrapPole", mv(-9, 0, 0)); put("TrapStrut", mv(-15, 3, 0)); put("TrapPost", mv(-1, 0, 0)); put("TrapBar", mv(7.5, 3.1, 1)); put("TrapSign", mv(6, 0, 8))
    S["side"] = ((0, 9, -26), (-1, 8, 0), 28, side); S["pole"] = ((-3, 14, -9), (-8, 17.5, 0), 32, side)
