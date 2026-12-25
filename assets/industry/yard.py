"""The small things of the yards that were still blocks: doors that slide and swing, crates, planks.
All of them are looked at from close by. The origin is the middle of the foot, the front looks along -Z."""
from forge import *

def wagon_door(name, coat):
    with prop(name, weight=1.2, place="Country: the sliding door of a wagon, 9 wide and 7.6 tall, one on each side"):
        pl(coat, "b", 0, (-4.5, 0, 4.5, 7.6), .10, .02)
        ring(coat, "b", -.10, (-4.5, 0, 4.5, 7.6), (-4.1, .4, 4.1, 7.2), .14, .03)
        pl(coat, "b", -.10, (-.16, .4, .16, 7.2), .12, .03); pl(coat, "b", -.10, (-4.1, 3.6, 4.1, 3.95), .12, .03)
        # Pressed ribs, and the braces across the lower half.
        for s in (-1, 1):
            for k in range(3): x = s * (1.0 + k * 1.15); pl(coat, "b", -.10, (x - .22, 4.15, x + .22, 7.0), .09, .06)
            a, b = (s * .3, .5), (s * 4.0, 3.5); w = .15
            pl(coat, "b", -.10, [(a[0], a[1]), (a[0] + s * .42, a[1]), (b[0], b[1] - .35), (b[0], b[1]), (b[0] - s * .42, b[1]), (a[0], a[1] + .35)], .08, .02)
        # The rollers it hangs on, the bar with its lock, the grips.
        for x in (-3.3, 3.3): box("Steel", (x, 7.35, -.30), (.55, .7, .16), .03); cyl("Dark", "b", (x, 7.5, -.34), .2, .12, 12)
        strut("Steel", (-4.2, 3.0, -.32), (.8, 3.0, -.32), .13); box("Steel", (-3.6, 3.0, -.30), (.5, .6, .2), .04); box("Dark", (-3.6, 2.62, -.36), (.26, .36, .16), .05)
        for x in (-2.9, 3.5): grip("Steel", "b", -.24, (x, 1.5), (x, 2.6), .16, .05)
        with fine():
            for k in range(12):
                for y in (.2, 7.4): cyl(coat, "b", (-4.1 + k * .745, y, -.24), .06, .03, 6)
            for y in (1.2, 2.2, 3.2, 4.6, 5.6, 6.6):
                for x in (-4.3, 4.3): cyl(coat, "b", (x, y, -.24), .06, .03, 6)
wagon_door("WagonDoorRed", "WagonRed"); wagon_door("WagonDoorGreen", "WagonGreen")

with prop("HallFrame", weight=.8, place="Country.cladHouse: round the small steel door of a hall, with its lamp and its step. The wall is at z .05"):
    ring("Girder", "b", .05, (-1.95, 0, 1.95, 7.6), (-1.62, -.1, 1.62, 7.22), .34, .03)
    box("Conc", (0, .06, -.62), (4.2, .24, 1.0), .04)
    box("Dark", (0, 8.05, -.42), (.6, .22, .7), .04); box("Yellow", (0, 7.9, -.55), (.4, .12, .4), .04)
    with fine():
        for s in (-1, 1):
            for y in (.8, 2.8, 4.8, 6.8): cyl("Steel", "b", (s * 1.79, y, -.29), .05, .03, 6)
with prop("HallLeaf", weight=1.0, place="Country.cladHouse: that door, 3.24 by 7.14, about its middle, .17 thick from z .085 to -.085. It opens (Fixtures.luau)"):
    with at(mv(0, -3.63, .035)):
        pl("Gate", "b", .05, (-1.61, .06, 1.61, 7.2), .17, .03)
        pl("Gate", "b", -.12, (-1.25, .5, 1.25, 3.1), .05, .04); pl("Gate", "b", -.12, (-1.25, 3.5, 1.25, 4.4), .05, .04)
        ring("Steel", "b", -.12, (-.75, 4.9, .75, 6.5), (-.58, 5.07, .58, 6.33), .09, .02); pl("Glass", "b", -.12, (-.58, 5.07, .58, 6.33), .02, 0)
        pl("Steel", "b", -.12, (-1.4, .12, 1.4, .42), .04, .01)
        box("Steel", (-1.22, 3.3, -.16), (.3, .8, .08), .02); strut("Steel", (-1.22, 3.35, -.32), (-.75, 3.35, -.32), .1); strut("Steel", (-1.22, 3.35, -.14), (-1.22, 3.35, -.34), .09)
        for y in (1.1, 3.7, 6.3): cyl("Steel", "t", (1.55, y - .22, -.16), .08, .44, 8)
        with fine():
            for x in (-.66, .66):
                for y in (5.0, 5.7, 6.4): cyl("Steel", "b", (x, y, -.21), .035, .02, 6)

with prop("WoodCrate", weight=1.1, place="Country: a crate 4.5 wide, 3 tall and 2.4 deep"):
    box("Hollow", (0, 1.5, 0), (4.2, 2.8, 2.1), 0)
    rnd = random.Random(5)
    for k in range(5):
        y0, y1 = .12 + k * .56, .12 + k * .56 + .53
        for s, f in ((-1, "b"), (1, "f")): pl("CrateWood", f, s * 1.05, (-2.2, y0, 2.2, y1), .08 + rnd.uniform(0, .02), .02)
        for s, f in ((-1, "l"), (1, "r")): pl("CrateWood", f, s * 2.1, (-1.1, y0, 1.1, y1), .08 + rnd.uniform(0, .02), .02)
    for k in range(4): z = -1.15 + k * .58; pl("CrateWood", "t", 2.9, (-2.22, z, 2.22, z + .55), .1, .02)
    for s in (-1, 1):
        for x in (-2.0, 2.0): box("CrateWood", (x, 1.5, s * 1.2), (.42, 2.95, .1), .02)
        for y in (.22, 2.78): box("CrateWood", (0, y, s * 1.2), (3.6, .4, .1), .02)
        box("CrateWood", (0, .08, s * .8), (4.4, .22, .4), .02)
    for x in (-1.1, 1.1): box("Steel", (x, 1.5, 0), (.16, 3.06, 2.56), .01)
    with fine():
        for s in (-1, 1):
            for x in (-2.0, 2.0):
                for y in (.4, .95, 1.5, 2.05, 2.6): cyl("Steel", "f" if s > 0 else "b", (x, y, s * 1.25), .04, .015, 6)

with prop("CrossingPlanks", weight=1.0, place="Country: between and beside the rails, 9 wide in X and 24 long in Z. y 0 is the middle of the old block"):
    rnd = random.Random(9)
    for a, b, n in ((-4.5, -3.0, 2), (-2.1, 2.1, 6), (3.0, 4.5, 2)):
        w = (b - a) / n
        for k in range(n):
            for z in (-1, 1): box("Wood", (a + (k + .5) * w, rnd.uniform(-.02, .02), z * 6.02), (w - .05, .3, 11.95 - rnd.uniform(0, .1)), .03)
    with fine():
        for x in (-4.1, -3.4, -1.7, -1.0, -.35, .35, 1.0, 1.7, 3.4, 4.1):
            for z in (-11.5, -7.5, -3.5, -.5, .5, 3.5, 7.5, 11.5): cyl("Rust", "t", (x, .15, z), .07, .03, 6)

with prop("NailedBoards", weight=1.0, place="Country: planks nailed over a broken window, 4 wide and 4.5 tall, about its middle, the wall behind it at z 0"):
    rnd = random.Random(3); y = -2.2
    for k in range(6):
        h = rnd.uniform(.62, .74); t = rnd.uniform(-.09, .09); l, r = -2.0 - rnd.uniform(0, .12), 2.0 + rnd.uniform(0, .12)
        pl("Board", "b", -.02 - .02 * (k % 2), [(l, y - t), (r, y + t), (r + rnd.uniform(-.1, .1), y + h + t), (l + rnd.uniform(-.1, .1), y + h - t)], .12, .02)
        with fine():
            for x in (-1.8, -1.65, 1.65, 1.8): cyl("Rust", "b", (x, y + h / 2 + t * x / 2, -.16), .04, .02, 6)
        y += .75
    pl("Board", "b", -.15, [(-1.9, -2.1), (-1.35, -2.25), (1.95, 2.05), (1.4, 2.25)], .12, .02)

def marks(mark, band, slime):
    streak = lambda g, at, x, y, z, up: g.m("MULTIPLY", g.ramp(g.noise(g.add("ShaderNodeVectorMath", operation="MULTIPLY", i={0: at, 1: (1., 1., .05)}).outputs[0], 1.3, 7.), .52, .68), .6)
    for n in ("WagonDoorRed", "WagonDoorGreen", "HallFrame", "HallLeaf"): mark(n, (.05, .047, .04), streak)
    grain = lambda along: lambda g, at, x, y, z, up: g.m("MULTIPLY", g.ramp(g.noise(g.add("ShaderNodeVectorMath", operation="MULTIPLY", i={0: at, 1: along}).outputs[0], 2.2, 8.), .48, .66), .7)
    mark("WoodCrate", (.035, .026, .018), grain((.12, 1., 1.6))); mark("NailedBoards", (.035, .026, .018), grain((.12, 1., 1.6))); mark("CrossingPlanks", (.03, .024, .018), grain((1.6, .06, 1.)))
    for n in ("WagonDoorRed", "WagonDoorGreen"): mark(n, (.11, .095, .075), lambda g, at, x, y, z, up: g.m("MULTIPLY", g.ramp(g.m("ADD", y, g.m("MULTIPLY", g.noise(at, 1.2), 1.5)), 2.6, .4), .55))
def words(word):
    word("WoodCrate", "RATIONS", (0, 1.55, -1.16), (-1, 0, 0), (0, 1, 0), .5, (.03, .028, .025)); word("WoodCrate", "RATIONS", (0, 1.55, 1.16), (1, 0, 0), (0, 1, 0), .5, (.03, .028, .025))
    word("WagonDoorGreen", "KEEP SHUT", (2.1, 5.6, -.2), (-1, 0, 0), (0, 1, 0), .42, (.40, .38, .32))

def shots(S, put, block, bank, far, mv, Y, MAT):
    def yard():
        block((300, 1, 300), (0, -.5, 0), "earth"); far(); block((60, 14, .6), (0, 7, .32), "white")
        put("WagonDoorRed", mv(-13, 1, 0)); put("WagonDoorGreen", mv(-3, 1, 0)); put("HallFrame", mv(5, 0, 0)); put("HallLeaf", mv(5, 3.63, -.035)); put("NailedBoards", mv(11, 5, 0)); put("NailedBoards", mv(16, 5, 0), (.8, 1.1, 1))
        put("WoodCrate", mv(9, 0, -4) @ Y(12)); put("WoodCrate", mv(-8, 0, -4) @ Y(-20)); put("CrossingPlanks", mv(2, .1, -20) @ Y(90))
    S.update({"yard": ((-1, 6, -30), (0, 4.5, 0), 26, yard), "near": ((3, 4.5, -13), (8, 3.2, 0), 26, yard), "gates": ((-13, 5, -14), (-8, 4.5, 0), 26, yard)})
