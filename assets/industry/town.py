"""The town: bays that make a building of a plain box, and what stands along the roads and the rails.

A bay is 7 wide and 9 tall (a floor), stands .45 out from the wall at z 0, looks along -Z, and its origin is
the middle of its foot. The game pulls them to fit (server/Facade.luau)."""
from forge import *
OUT_ = .45

def bricks(holes, x0=-3.5, x1=3.5, y0=0, y1=9, z=-OUT_, seed=1, long=1.0, tall=.36):
    """Every brick, for the bump picture only. Rows meet those of the next bay."""
    rnd = random.Random(seed); n = round((y1 - y0) / tall); h = (y1 - y0) / n
    with fine():
        for r in range(n):
            x = x0 - (long / 2 if r % 2 else 0)
            while x < x1 - .01:
                a, b, c, d = max(x, x0) + .035, min(x + long, x1) - .035, y0 + r * h + .035, y0 + (r + 1) * h - .035; x += long
                for hx0, hy0, hx1, hy1 in holes:
                    if c < hy1 and d > hy0:
                        if a >= hx0 and b <= hx1: a = b
                        elif a < hx0 < b: b = hx0
                        elif a < hx1 < b: a = hx1
                if b - a > .08: pl(rnd.choice(("BrickA", "BrickA", "BrickB", "BrickC", "BrickD")), "b", z, (a, c, b, d), .06 + rnd.uniform(0, .025), .02)
def sash(R, frame="Timber", bars=1, rails=1, z=-.03, w=.2):
    """A window: the frame, its bars and the glass behind them."""
    a, b, c, d = R; ring(frame, "b", z, R, (a + w, b + w, c - w, d - w), .2, .02)
    pl("Glass", "b", z, (a + w, b + w, c - w, d - w), .05, 0)
    for k in range(1, bars + 1): x = a + (c - a) * k / (bars + 1); pl(frame, "b", z, (x - w * .3, b + w, x + w * .3, d - w), .14, 0)
    for k in range(1, rails + 1): y = b + (d - b) * k / (rails + 1); pl(frame, "b", z, (a + w, y - w * .45, c - w, y + w * .45), .19, 0)

W = (-1.75, 3.2, 1.75, 7.7)
with prop("BrickWindow", weight=1.25, place="Country.buildHouse: a floor of a brick wall, with a window"):
    ring("Mortar", "b", 0, (-3.5, -.01, 3.5, 9.01), W, OUT_, 0); bricks([W, (-2.25, 7.7, 2.25, 8.35), (-2.1, 2.85, 2.1, 3.2)]); sash(W)
    pl("Stone", "b", -.1, (-2.1, 2.88, 2.1, 3.2), .72, .04); pl("Stone", "b", -.1, (-2.25, 7.7, 2.25, 8.32), .5, .03)
with prop("BrickBlind", weight=1.1, place="Country.buildHouse: a floor of a brick wall, 7 or 14 wide"):
    pl("Mortar", "b", 0, (-3.5, -.01, 3.5, 9.01), OUT_, 0); bricks([(-.7, 6.6, .7, 7.6)], seed=7); vent("b", -OUT_, (-.7, 6.6, .7, 7.6), 5, .1, .07, "Steel", "Dark")
S = (-2.5, 3.0, 2.5, 7.8)
with prop("StoneWindow", weight=1.1, place="Country.buildHouse: a floor of cast panels, with a wide window"):
    ring("Panel", "b", 0, (-3.5, 0, 3.5, 9), S, OUT_, 0); sash(S, "Steel", 2, 1, -.03, .16)
    pl("Panel", "b", -OUT_, (-3.5, 8.35, 3.5, 8.95), .3, .05); pl("Stone", "b", -.1, (-2.8, 2.72, 2.8, 3.0), .75, .04)
    pl("PanelB", "b", -OUT_, (-2.5, .5, 2.5, 2.5), .07, .03)
    for x in (-3.5, 3.26): pl("Panel", "b", -OUT_, (x, 0, x + .24, 8.35), .22, .03)
    box("Steel", (1.35, 3.55, -.75), (1.6, 1.0, 1.0), .05); vent("b", -1.25, (.65, 3.12, 2.05, 3.98), 5, .08, .04, "Steel", "Dark")    # somebody's cooler
with prop("StoneBlind", weight=.9, place="Country.buildHouse: a floor of cast panels"):
    pl("Panel", "b", 0, (-3.5, 0, 3.5, 9), OUT_, 0); pl("Panel", "b", -OUT_, (-3.5, 8.35, 3.5, 8.95), .3, .05)
    for x in (-3.5, 3.26): pl("Panel", "b", -OUT_, (x, 0, x + .24, 8.35), .22, .03)
    pl("PanelB", "b", -OUT_, (-2.9, .5, -.1, 7.9), .06, .03); pl("PanelB", "b", -OUT_, (.1, .5, 2.9, 7.9), .06, .03)
with prop("StoneCracked", weight=.9, place="Country.buildHouse: StoneBlind with a crack through it, for one here and there"):
    pl("Panel", "b", 0, (-3.5, 0, 3.5, 9), OUT_, 0); pl("Panel", "b", -OUT_, (-3.5, 8.35, 3.5, 8.95), .3, .05)
    for x in (-3.5, 3.26): pl("Panel", "b", -OUT_, (x, 0, x + .24, 8.35), .22, .03)
    pl("PanelC", "b", -OUT_, (-2.9, .5, -.1, 7.9), .06, .03); pl("PanelC", "b", -OUT_, (.1, .5, 2.9, 7.9), .06, .03)
with prop("WindowSlats", weight=.8, place="Country.cladHouse: a blind pulled down behind some windows, about the middle of a pane 3.5 by 4.5"):
    pl("Slats", "b", 0, [(-1.55, -.55), (1.55, -.95), (1.55, 2.05), (-1.55, 2.05)], .03, 0)
    with fine():
        for k in range(13): pl("Slats", "b", -.03, [(-1.55, -.5 + k * .2), (1.55, -.9 + k * .228), (1.55, -.9 + k * .228 + .16), (-1.55, -.5 + k * .2 + .14)], .05, .02)
with prop("WindowCloth", weight=.8, place="Country.cladHouse: curtains behind some windows, about the middle of a pane 3.5 by 4.5"):
    for s in (-1, 1):
        pl("Cloth", "b", 0, [(s * 1.55, -2.05), (s * (.75 if s > 0 else .95), -2.05), (s * (.35 if s > 0 else .6), 2.05), (s * 1.55, 2.05)], .03, 0)
        with fine():
            for k in range(5): x = s * (1.45 - k * .19); pl("Cloth", "b", -.03, [(x - .05, -2.05), (x + .05, -2.05), (x * .92 + .05, 2.05), (x * .92 - .05, 2.05)], .07, .03)
with prop("WallTop", weight=1.1, place="Country.buildHouse: along the top of a wall, 7 long, y 0 is 2.2 under the roof, and it stands 1.9 over it"):
    pl("Panel", "b", .6, (-3.5, 0, 3.5, 3.75), 1.1, 0)
    pl("Stone", "b", -OUT_, (-3.5, .15, 3.5, .6), .3, .06); pl("Stone", "b", -OUT_, (-3.5, 1.75, 3.5, 2.05), .75, .06); pl("Stone", "b", -OUT_, (-3.5, 1.45, 3.5, 1.75), .45, .05)
    for k in range(7): pl("Stone", "b", -OUT_, (-3.2 + k, .95, -2.8 + k, 1.45), .36, .04)
    pl("Stone", "b", .85, (-3.5, 3.72, 3.5, 4.1), 1.75, .08)
with prop("ShopBay", weight=1.2, place="Country.shopFront: 5.6 wide, the ground floor of a shop"):
    for s in (-1, 1): pl("Timber", "b", 0, (min(s * 2.8, s * 2.4), 0, max(s * 2.8, s * 2.4), 8.2), .62, .05); pl("Timber", "b", 0, (min(s * 2.8, s * 2.3), 0, max(s * 2.8, s * 2.3), .7), .72, .04)
    pl("Timber", "b", 0, (-2.4, 0, 2.4, 1.9), .4, .03); ring("Timber", "b", -.4, (-2.2, .35, 2.2, 1.65), (-1.9, .6, 1.9, 1.4), .09, .02)
    pl("Stone", "b", 0, (-2.4, 1.9, 2.4, 2.1), .6, .03); sash((-2.4, 2.1, 2.4, 6.3), "Timber", 0, 0, -.05, .14); sash((-2.4, 6.3, 2.4, 7.7), "Timber", 3, 0, -.05, .14)
    pl("Timber", "b", 0, (-2.4, 7.7, 2.4, 8.2), .5, .04); pl("Timber", "b", 0, (-2.8, 8.2, 2.8, 8.5), .95, .05)
with prop("HouseEntry", weight=1.2, place="Country.buildHouse: a doorway 5 wide, on a wall"):
    for s in (-1, 1): pl("Stone", "b", 0, (min(s * 2.5, s * 1.9), 0, max(s * 2.5, s * 1.9), 8), .75, .05); pl("Stone", "b", 0, (min(s * 2.6, s * 1.8), 0, max(s * 2.6, s * 1.8), 1), .85, .05)
    pl("Stone", "b", 0, (-2.7, 8, 2.7, 8.6), 1.5, .07); pl("Stone", "b", 0, (-2.5, 8.6, 2.5, 8.9), 1.2, .05)
    pl("Hollow", "b", 0, (-1.9, .5, 1.9, 6.5), .05, 0); sash((-1.9, 6.5, 1.9, 8), "Timber", 2, 0, -.2, .14)
    for q in (-1, 1): pl("Timber", "b", 0, (min(q * 1.9, q * 1.7), .5, max(q * 1.9, q * 1.7), 6.5), .5, .03)
    pl("Stone", "b", 0, (-2.6, 0, 2.6, .5), 1.7, .05); pl("Stone", "b", 0, (-3.0, 0, 3.0, .25), 2.4, .04)

with prop("HouseLeaf", weight=1.3, place="Country.cladHouse: the door itself, 3.4 by 6 by .24, about its middle. It swings (Fixtures.luau)"):
    box("Timber", (0, 0, 0), (3.4, 6, .24), .02)
    for y0, y1 in ((-2.6, -.7),): ring("Timber", "b", -.12, (-1.35, y0, 1.35, y1), (-1.05, y0 + .3, 1.05, y1 - .3), .07, .02)
    ring("Timber", "b", -.12, (-1.3, 0, 1.3, 2.6), (-1.05, .25, 1.05, 2.35), .08, .02); pl("Glass", "b", -.12, (-1.05, .25, 1.05, 2.35), .02, 0); pl("Timber", "b", -.12, (-.06, .25, .06, 2.35), .06, 0)
    pl("Steel", "b", -.12, (-.55, -.5, .55, -.25), .05, .02)

def ribs(holes, y1=9, w=3.5):
    """Folded sheet: its ribs, for the bump picture."""
    with fine():
        for k in range(int(2 * w / .5)):
            x = -w + .25 + k * .5; cuts = [(0, y1)]
            for a, b, c, d in holes:
                if a - .1 < x < c + .1: cuts = [q for lo, hi in cuts for q in ((lo, min(hi, b)), (max(lo, d), hi)) if q[1] - q[0] > .1]
            for lo, hi in cuts: pl("Sheet", "b", -.3, [(x - .15, lo), (x + .15, lo), (x + .15, hi), (x - .15, hi)], .1, .06)
        for y in (2.9, 5.9):
            bolts("b", -.41, [(-w + .25 + k * .5, y) for k in range(int(2 * w / .5)) if not any(a < -w + .25 + k * .5 < c and b < y < d for a, b, c, d in holes)], .06, "Steel", .04)
with prop("SheetBlind", weight=1., place="Country.buildHouse: a sheet steel wall, a bay 7 wide, foot to eaves"):
    pl("Sheet", "b", 0, (-3.5, 0, 3.5, 9), .3, 0); ribs([]); pl("Conc", "b", 0, (-3.5, 0, 3.5, .9), .5, .06); pl("Girder", "b", -.3, (-3.5, .9, -3.2, 9), .2, .03); pl("Sheet", "b", -.3, (-3.5, 8.6, 3.5, 9), .35, .05)
H = (-2.6, 5.6, 2.6, 7.8)
with prop("SheetWindow", weight=1., place="Country.buildHouse: the same with a high window"):
    ring("Sheet", "b", 0, (-3.5, 0, 3.5, 9), H, .3, 0); ribs([H]); sash(H, "Steel", 3, 1, -.03, .13); pl("Steel", "b", -.1, (-2.8, 5.4, 2.8, 5.6), .45, .03)
    pl("Conc", "b", 0, (-3.5, 0, 3.5, .9), .5, .06); pl("Girder", "b", -.3, (-3.5, .9, -3.2, 9), .2, .03); pl("Sheet", "b", -.3, (-3.5, 8.6, 3.5, 9), .35, .05)
with prop("SheetShutter", weight=1.1, place="Country.shutter: 10.5 wide and 10 tall"):
    pl("Shutter", "b", 0, (-4.6, .1, 4.6, 8.8), .36, 0)
    with fine():
        for k in range(21): y = .2 + k * .41; pl("Shutter", "b", -.36, (-4.6, y, 4.6, y + .33), .1, .08)
    for s in (-1, 1): pl("Steel", "b", 0, (min(s * 5.2, s * 4.5), 0, max(s * 5.2, s * 4.5), 9), .7, .05); pl("Haz", "b", -.7, (min(s * 5.15, s * 4.55), .3, max(s * 5.15, s * 4.55), 3.4), .04, 0)
    pl("Steel", "b", 0, (-5.25, 8.8, 5.25, 10), 1.35, .12); pl("Rubber", "b", 0, (-4.6, 0, 4.6, .25), .44, .03); pl("Steel", "b", -.4, (-1.2, .5, 1.2, .8), .2, .03)
with prop("Downpipe", weight=.7, place="Country.buildHouse: 9 tall, at the end of a wall"):
    tube("Pipe", [(0, 0.3, -1.35), (0, .75, -.95), (0, 8.2, -.95)], .24, 7, .3, 2); box("Pipe", (0, 8.55, -.85), (.95, .9, .85), .06)
    for y in (2.2, 5.2, 7.6): box("Steel", (0, y, -.75), (.75, .16, .7), .02)
with prop("RoofStack", weight=1., place="Country.roofUnit: on the roof, y 0"):
    box("Steel", (0, .2, 0), (5.4, .4, 4), .04); box("Sheet", (0, 1.7, 0), (5, 2.7, 3.6), .07)
    for k, s in (("f", 1), ("b", -1)): vent(k, s * 1.8, (-2.2, .7, .1, 2.7), 7, .1, .07, "Steel", "Dark"); pl("Sheet", k, s * 1.8, (.4, .6, 2.2, 2.8), .06, .03)
    cyl("Steel", "t", (-1.1, 3.05, 0), 1.35, .4, 16, .05); cyl("Hollow", "t", (-1.1, 3.4, 0), 1.2, .07, 16, 0)
    for a in range(4): q = PI / 2 * a + .3; strut("Steel", (-1.1, 3.5, 0), (-1.1 + 1.3 * math.cos(q), 3.5, 1.3 * math.sin(q)), .22, .06)
    tube("Rail", [(1.5, 3, .8), (1.5, 4.6, .8), (3.6, 4.6, .8), (3.6, -.4, .8)], .32, 8, .6, 2)
    cyl("Rust", "t", (4.2, 0, -1.2), .4, 4.4, 9, .04); cyl("Rust", "t", (4.2, 4.6, -1.2), .75, .3, 9, .14)

# ALONG THE ROADS ------------------------------------------------------------------------------------
with prop("LinePole", weight=.9, place="Country.buildTown: 25 tall, the arm along Z, the wires at y 23.2, z +-3"):
    lathe("Wood", [(.52, 0), (.47, 6), (.40, 16), (.33, 24.8), (.12, 25.1)], 9)
    for x in (-.42, .42): box("Wood", (x, 22.55, 0), (.24, .5, 7.2), .03)
    for s in (-1, 1):
        strut("Rust", (.5, 22.4, s * 2.2), (.36, 20.6, s * .1), .12)
        for z in (3, 1.5): cyl("Rust", "t", (0, 22.6, s * z), .08, .3, 6, 0)
        for z in (3, 1.5):
            with at(mv(0, 22.8, s * z)): lathe("Porcelain", [(.10, 0), (.24, .02), (.24, .12), (.15, .18), (.2, .24), (.17, .4), (.05, .45)], 8)
    box("Steel", (0, 22.55, 0), (1.15, .2, .2), .02)
    for y in (1.2, 21.7): cyl("Rust", "t", (0, y, 0), .5 if y < 9 else .4, .18, 9, .02)
    for i in range(12): s = i % 2 * 2 - 1; strut("Rust", (0, 6 + i * 1.2, s * .3), (0, 6 + i * 1.2, s * .85), .09)
    tube("Rail", [(-.47, 0, .1), (-.47, 9, .1)], .11, 6); pl("Yellow", "l", -.44, (-.22, 5, .22, 5.7), .05, 0)
with prop("PoleDrum", weight=.7, place="Country.buildTown: the transformer on some of them, its foot at y 17.5 of the pole, .75 thick, at the origin"):
    lathe("Grey", [(.1, 0), (.66, .02), (.75, .12), (.75, 2.45), (.80, 2.5), (.80, 2.65), (.5, 2.85), (.1, 2.95)], 14)
    for a in range(0, 360, 45):
        with at(ry(a)): box("Grey", (0, 1.2, .82), (.07, 1.7, .22), 0)
    for z in (-.35, .35):
        with at(mv(0, 2.7, z)): lathe("Porcelain", [(.12, 0), (.2, .1), (.12, .2), (.2, .3), (.12, .4), (.18, .5), (.05, .75)], 8)
    for y in (.5, 2.1): box("Rust", (-.85, y, 0), (.5, .16, .9), .02)
    tube("Rubber", [(0, 3.3, .35), (-.3, 4.2, .7), (-1.0, 4.9, 1.4)], .06, 5, .4, 2)
with prop("SignFrame", weight=.8, place="Country.sign: two posts 8 apart, 10.8 tall, behind a board whose back is at z -.25"):
    for s in (-1, 1):
        beam("Rail", I(.36, .42, .07, .06), [(s * 4, .1, 0), (s * 4, 10.75, 0)], up=(0, 0, 1)); cyl("Conc", "t", (s * 4, -.2, 0), .8, .42, 10, .08); box("Rail", (s * 4, .26, 0), (.85, .1, .85), .02)
        strut("Rail", (s * 4, 5.2, .15), (s * 4, .3, 2.0), .16); box("Conc", (s * 4, .1, 2.1), (.8, .35, .8), .06)
        with fine(): [bolts("b", -.02, [(s * 4 - .3, .3), (s * 4 + .3, .3)], .06, "Steel", .08)]
    for y in (6.5, 8.4, 10.3): xp("Rail", rect(-.25, y - .15, -.17, y + .15), -5.4, 5.4, .02)
with prop("SolarTable", weight=1., place="Country.buildSolar: 16 by 9, leaning 28 degrees, its middle at y 4.2"):
    with at(mv(0, 4.2, 0), rx(-28)):
        box("Rail", (0, 0, 0), (16, .3, 9), .02); pl("Solar", "t", .15, (-7.9, -4.4, 7.9, 4.4), .06, 0)
        with fine():
            for k in range(9): pl("Rail", "t", .21, (-8 + k * 2 - .06, -4.5, -8 + k * 2 + .06, 4.5), .05, .01)
            for z in (-4.42, 0, 4.42): pl("Rail", "t", .21, (-8, z - .06, 8, z + .06), .05, .01)
            for k in range(8):
                for m in range(1, 6): pl("Rail", "t", .21, (-8 + k * 2 + m / 3 - .012, -4.4, -8 + k * 2 + m / 3 + .012, 4.4), .006, 0)
        for z in (-2.6, 2.6): beam("Rail", I(.3, .4, .06, .06), [(-7.6, -.36, z), (7.6, -.36, z)])
        box("Dark", (3, -.3, 3.3), (1.2, .3, .8), .03)
    for x in (-5, 5):
        beam("Rail", I(.36, .36, .06, .06), [(x, -.1, .6), (x, 3.5, .6)], up=(0, 0, 1)); strut("Rail", (x, 1.0, .6), (x, 5.0, 2.55), .2); strut("Rail", (x, 1.3, .6), (x, 2.75, -2.3), .18)
    tube("Dark", [(3, 4.9, 2.3), (4.6, 3.3, .9), (4.7, 0, .9)], .09, 5, .5, 2)
with prop("CoverBlock", weight=1.1, place="Nest and HideSites, the walls to crouch behind: 8 wide, 5 tall, 1.6 deep, on the ground"):
    xp("Lift", [(-1.2, 0), (1.2, 0), (1.2, .7), (.86, 1.25), (.80, 4.9), (-.80, 4.9), (-.86, 1.25), (-1.2, .7)], -4, 4, .09)
    for s in (-1, 1):
        tube("Rust", [(s * 2.4 - .3, 4.7, 0), (s * 2.4 - .3, 5.3, 0), (s * 2.4 + .3, 5.3, 0), (s * 2.4 + .3, 4.7, 0)], .07, 5, .16, 2)
        for k in "fb": pl("Dark", k, (1 if k == "f" else -1) * 1.2, (s * 2 - .6, .02, s * 2 + .6, .42), .012, 0)
        box("Steel", (s * 3.98, 2.9, 0), (.14, .5, .7), .02)
with prop("CrossingSignal", weight=.8, place="Country.buildDepot: 9 tall, read from -Z, its lamps at y 5.45"):
    lathe("White", [(.3, 0), (.3, 1), (.26, 1.05), (.24, 9)], 8); cyl("Conc", "t", (0, -.2, 0), .8, .5, 10, .06); cyl("Dark", "t", (0, 9, 0), .3, .14, 8, .04)
    for a in (40, -40):
        with at(mv(0, 8, -.36 - (a > 0) * .1), rz(a)): box("White", (0, 0, 0), (5, .8, .08), .02); [box("Red", (q * 2.15, 0, -.03), (.5, .8, .06), 0) for q in (-1, 1)]
    cyl("Dark", "b", (0, 5.45, -.22), 1.05, .1, 16, .02); ring("Dark", "b", -.3, (-.62, 4.8, .62, 6.1), (-.5, 4.92, .5, 5.98), .45, .02)
    box("Steel", (0, 3.4, .1), (.9, 1.3, .8), .04)
# THE RAILWAY ------------------------------------------------------------------------------------------
for name, coat, floor_ in (("WagonRed", "WagonRed", 0), ("WagonGreen", "WagonGreen", 0)):
    with prop(name, weight=.75, place="Country.buildDepot: 9 wide, 34 long along Z, 11 tall, on the ground. Its doors are parts, they slide"):
        box(coat, (0, 6.5, 0), (8.96, 8.5, 33.9), .05)
        with again([mv(0, 0, 0), ry(180)]):
            for z in (-16.8, -13.6, -10.4, -7.2, 7.2, 10.4, 13.6, 16.8): pl(coat, "r", 4.48, (z - .16, 2.4, z + .16, 10.5), .26, .03)
            pl(coat, "r", 4.48, (-16.95, 2.2, 16.95, 2.62), .3, .03); pl(coat, "r", 4.48, (-16.95, 10.3, 16.95, 10.75), .3, .03)
            pl("Steel", "r", 4.48, (-6.2, 10.08, 15.2, 10.3), .42, .02); pl("Steel", "r", 4.48, (-6.2, 2.42, 15.2, 2.6), .36, .02)
            for x in (-3, 0, 3): pl(coat, "f", 16.95, (x - .18, 2.3, x + .18, 10.7), .2, .03)
            for y in range(3, 11): strut("Rail", (3.3, y, 17.32), (4.4, y, 17.32), .1)
            for x in (3.3, 4.4): strut("Rail", (x, 2.4, 17.32), (x, 10.7, 17.32), .12)
            # The bogie, the coupling, the pipes of the brake.
            for z in (9.4, 14.6):
                for x in (-2.6, 2.6): cyl("Rust", "r", (x - .28, 1.72, z), 1.28, .5, 16, .06); cyl("Steel", "r", (x + (.22 if x > 0 else -.78), 1.72, z), .42, .5, 10, .04)
                cyl("Rust", "r", (-2.6, 1.72, z), .22, 5.2, 8, 0)
            for x in (-3.25, 3.25):
                pl("Dark", "r", x - .2, [(8.3, 1.5), (9.8, 1.2), (14.2, 1.2), (15.7, 1.5), (15.4, 2.2), (13.2, 2.5), (10.8, 2.5), (8.6, 2.2)], .4, .05)
                for z in (11.5, 12.5): cyl("Rust", "t", (x, 1.45, z), .3, 1.1, 8, .03)
            box("Dark", (0, 1.9, 12), (6, .8, 1.6), .06); box("Dark", (0, 1.9, 17.4), (1.3, .9, 1.6), .08); cyl("Dark", "f", (0, 1.9, 18.1), .5, .5, 10, .06)
            for x in (-2.7, 2.7): cyl("Dark", "f", (x, 2.3, 17), .32, .9, 8, .03); cyl("Dark", "f", (x, 2.3, 17.8), .68, .16, 12, .04)
        box("Dark", (0, 2.05, 0), (3, .5, 33), .05); box("Dark", (-2.6, 1.55, 0), (2, 1.1, 4.5), .06); cyl("Dark", "f", (2.6, 1.5, -2), .55, 4, 10, .05)
        with fine():
            for k in range(33): xp("RoofTin", rect(-16.5 + k - .12, 10.98, -16.5 + k + .12, 11.04), -4.5, 4.5, .02)
        xp("RoofTin", rect(-17.15, 10.72, 17.15, 11.0), -4.7, 4.7, .04)
with prop("YardCrane", weight=1.2, place="Country.buildDepot: legs 40 apart along X, 27 to the middle of its beam, on the ground; the hook hangs at x 4"):
    for x in (-20, 20):
        for s in (-1, 1):
            beam("Crane", rect(-.72, -.72, .72, .72), [(x, .9, s * 5.87), (x, 27, s * 2)], up=(1, 0, 0)); box("Dark", (x, .6, s * 6), (1.7, .9, 3), .08)
            for z in (-.85, .85): cyl("Rust", "r", (x - .35, .55, s * 6 + z), .55, .7, 12, .04)
        for y, z in ((6, 5.1), (14, 3.9)): strut("Crane", (x, y, -z), (x, y, z), .7)
        for s in (-1, 1): strut("Crane", (x, 6, s * 5.1), (x, 14, -s * 3.9), .4)
        for y in range(2, 27): z = 5.87 - (y - .9) / 26.1 * 3.87; strut("Rail", (x + .85, y, z - .5), (x + .85, y, z + .5), .09)
    for s in (-1, 1):
        beam("Crane", I(1.1, 2.6, .18, .14), [(-25, 27, s * 1.35), (25, 27, s * 1.35)])
        with fine():
            for k in range(17): box("Crane", (-24 + k * 3, 27, s * 1.62), (.12, 2.2, .35), .02)
        strut("Rail", (-25, 28.42, s * 1.35), (25, 28.42, s * 1.35), .24)
    for x in (-24.6, 24.6): box("Crane", (x, 27, 0), (.6, 2.5, 3.6), .05)
    xp("Deck", rect(2.0, 28.1, 3.7, 28.25), -25, 25, .02)
    for y in (29.7, 31.2): strut("Rail", (-25, y, 3.6), (25, y, 3.6), .12)
    for k in range(11): strut("Rail", (-25 + k * 5, 28.2, 3.6), (-25 + k * 5, 31.2, 3.6), .13)
    box("Dark", (4, 29.2, 0), (4.6, 1.3, 3.6), .08); cyl("Grey", "f", (4.6, 30.4, -1.3), .85, 2.6, 14, .06); box("Grey", (2.7, 30.4, 0), (1.3, 1.1, 1.6), .06)
    for x, z in ((3.6, -.35), (4.4, -.35), (3.6, .35), (4.4, .35)): strut("Dark", (x, 18.4, z), (x, 28.6, z), .11)
    box("Yellow", (4, 17.6, 0), (1.7, 1.9, 1.1), .12); [cyl("Steel", "f", (x, 17.9, -.62), .5, 1.24, 12, .03) for x in (3.6, 4.4)]
    tube("Steel", [(4, 16.7, 0), (4, 15.9, 0), (4.65, 15.4, 0), (4.5, 14.6, 0), (3.8, 14.5, 0), (3.4, 15.0, 0)], .2, 7, .3, 2, caps=True)
    box("Crane", (-13, 24.2, -2.8), (4, 4, 3.4), .1); ring("Dark", "b", -4.5, (-14.8, 23.3, -11.2, 25.9), (-14.6, 23.5, -11.4, 25.7), .06, .02); pl("Glass", "b", -4.5, (-14.6, 23.5, -11.4, 25.7), .03, 0)
# WATER AND POWER ---------------------------------------------------------------------------------------
with prop("Jetty", weight=.9, place="River.build: from the edge out over the water along -Z, 17 long and 5 wide, its top at y 0"):
    for x in (-2.35, 2.35): beam("Girder", I(.3, .55, .08, .08), [(x, -.32, 0), (x, -.32, -17)])
    for k in range(5): box("Girder", (0, -.38, -.4 - k * 4.05), (4.5, .35, .25), .02)
    box("Deck", (0, -.05, -8.5), (4.7, .1, 17), .01)
    with fine():
        for k in range(56): box("DeckBar", (0, 0, -.2 - k * .3), (4.6, .05, .07), .01)
    for x in (-2, 2):
        for z in (-16, -8): cyl("Rust", "t", (x, -16, z), .42, 15.7, 9, .03)
    for z in (-16, -8): strut("Rust", (-2, -7.4, z), (2, -1, z), .24); strut("Rust", (2, -7.4, z), (-2, -1, z), .24)
    for x in (-2, 2): strut("Rust", (x, -7, -16), (x, -1.2, -8), .22)
    for x in (-2.55, 2.55): cyl("Rubber", "t", (x, -3, -16.4), .35, 2.6, 9, .06)
    for x in (-2.1, 2.1): cyl("Rust", "t", (x, 0, -13), .2, .5, 8, .02); cyl("Rust", "r", (x - .4, .42, -13), .13, .8, 6, .03)
with prop("ShoreLamp", weight=.6, place="River.build: 5 tall, a cage round the lamp at y 5.3"):
    lathe("Dark", [(.4, 0), (.4, .1), (.17, .2), (.13, 4.6), (.42, 4.72), (.42, 4.84)], 8)
    for a in range(4): q = PI / 2 * a + PI / 4; strut("Dark", (.44 * math.cos(q), 4.8, .44 * math.sin(q)), (.44 * math.cos(q), 5.85, .44 * math.sin(q)), .06)
    lathe("Dark", [(.62, 5.8), (.6, 5.88), (.2, 6.1), (.05, 6.14)], 10)
with prop("SwitchMast", weight=.8, place="Country.buildPlant: a lattice mast 24 tall"):
    w0, w1 = .85, .62; at_y = lambda y: w0 + (w1 - w0) * y / 24
    for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)): beam("Rail", rect(-.1, -.1, .1, .1), [(sx * w0, .3, sz * w0), (sx * w1, 24, sz * w1)], up=(1, 0, 0))
    for k in range(9):
        a, b = .5 + k * 2.6, .5 + (k + 1) * 2.6; p, q = at_y(a), at_y(b); s = k % 2 * 2 - 1
        for t in (-1, 1): strut("Rail", (s * p, a, t * p), (-s * q, b, t * q), .12); strut("Rail", (t * p, a, -s * p), (t * q, b, s * q), .12)
    box("Conc", (0, .1, 0), (2.6, .5, 2.6), .08)
with prop("SwitchBeam", weight=.8, place="Country.buildPlant: 23 long along X, about its middle, three strings of insulators under it"):
    for y in (-.5, .5):
        for z in (-.5, .5): xp("Rail", rect(z - .08, y - .08, z + .08, y + .08), -11.5, 11.5, 0)
    for k in range(12):
        a, b, s = -11.5 + k * 23 / 12, -11.5 + (k + 1) * 23 / 12, (k % 2 * 2 - 1) * .5
        for t in (-.5, .5): strut("Rail", (a, s, t), (b, -s, t), .1)
        strut("Rail", (a, .5, s), (b, .5, -s), .1)
    with again([mv(x, -.55, 0) for x in (-8, 0, 8)]):
        lathe("Porcelain", [(.06, -1.5), (.3, -1.42), (.12, -1.25), (.3, -1.15), (.12, -.98), (.3, -.88), (.12, -.7), (.3, -.6), (.12, -.43), (.3, -.33), (.06, -.1)], 8); strut("Dark", (0, 0, 0), (0, -1.75, 0), .07)
with prop("PlantWalk", weight=1., place="Country.buildPlant: the walkway, 66 long along X, its deck at y 13, legs at z 1.9"):
    for z in (-2.35, 2.35): beam("Girder", I(.3, .7, .08, .08), [(-33, 12.55, z), (33, 12.55, z)])
    box("Deck", (0, 12.93, 0), (66, .1, 4.9), .01)
    with again([mv(x, 0, 0) for x in (-22, 0, 22)]):
        for z in (-2.4, 2.4):
            for y in (14.6, 16.2): strut("Rail", (-11, y, z), (11, y, z), .16)
            strut("Yellow", (-11, 13.2, z), (11, 13.2, z), .06, .4)
            for k in range(6): strut("Rail", (-10 + k * 4, 12.6, z), (-10 + k * 4, 16.2, z), .15)
        for k in range(6): box("Girder", (-10 + k * 4, 12.6, 0), (.22, .4, 4.5), .02)
    with again([mv(-31 + k * 62 / 3, 0, 0) for k in range(4)]):
        beam("Girder", I(.9, .9, .12, .1), [(0, .2, 1.9), (0, 12.3, 1.9)], up=(0, 0, 1)); box("Conc", (0, .1, 1.9), (2.2, .5, 2.2), .08); strut("Girder", (0, 9.2, 1.9), (0, 12.3, -2), .4); box("Girder", (0, .4, 1.9), (1.5, .14, 1.5), .02)

def marks(mark, band, slime):
    streak = lambda g, at, x, y, z, up: g.m("MULTIPLY", g.ramp(g.noise(g.add("ShaderNodeVectorMath", operation="MULTIPLY", i={0: at, 1: (1., 1., .05)}).outputs[0], 1.3, 7.), .52, .68), .6)
    for n in ("BrickWindow", "StoneWindow", "StoneBlind", "WallTop", "SheetBlind", "SheetWindow", "SheetShutter", "CoverBlock", "WagonRed", "WagonGreen", "PoleDrum"): mark(n, (.05, .047, .04), streak)
    # Dust thrown up from the ground.
    for n, h in (("WagonRed", 4.6), ("WagonGreen", 4.6), ("CoverBlock", 1.6), ("SheetBlind", 1.6), ("SheetWindow", 1.6), ("ShopBay", 1.2)):
        mark(n, (.11, .095, .075), lambda g, at, x, y, z, up, h=h: g.m("MULTIPLY", g.ramp(g.m("ADD", y, g.m("MULTIPLY", g.noise(at, 1.2), 1.5)), h + .8, .4), .55))
    mark("CoverBlock", (.40, .24, .04), lambda g, at, x, y, z, up: g.m("MULTIPLY", g.m("MULTIPLY", band(g, y, 3.9, 4.6), g.m("GREATER_THAN", g.m("FRACT", g.m("MULTIPLY", g.m("ADD", x, y), .9)), .5)), g.ramp(g.noise(at, 1.8, 6.), .36, .5)))
def words(word):
    word("WagonRed", "HRL 4417", (-4.5, 8.6, 12), (0, 0, 1), (0, 1, 0), 1., (.42, .40, .34)); word("WagonRed", "HRL 4417", (4.5, 8.6, -12), (0, 0, -1), (0, 1, 0), 1., (.42, .40, .34))
    word("WagonGreen", "HRL 4424", (-4.5, 8.6, 12), (0, 0, 1), (0, 1, 0), 1., (.42, .40, .34)); word("WagonGreen", "HRL 4424", (4.5, 8.6, -12), (0, 0, -1), (0, 1, 0), 1., (.42, .40, .34))
    word("YardCrane", "SWL 20 T", (-6, 27, -1.45), (-1, 0, 0), (0, 1, 0), 1.2, (.03, .03, .03))

def shots(S, put, block, bank, far, mv, Y, MAT):
    def street():
        block((900, 1, 900), (0, -.5, 0), "earth"); far(); block((300, .1, 20), (0, .05, -22), "road")
        def wall(at_, wide, floors, names, h):
            n = round(wide / 7); w = wide / n
            for f in range(floors):
                for i in range(n):
                    name = names[(i * 3 + f * 5 + i // 2) % len(names)] if f or i != n // 2 else names[0].replace("Window", "Blind")
                    put("StoneCracked" if name == "StoneBlind" and (f * 3 + i * 5) % 6 == 0 else name, at_ @ mv((i - (n - 1) / 2) * w, f * h, 0), (w / 7, h / 9, 1))
                    if "Window" in name and (i + f * 2) % 3 == 0: put(("WindowSlats", "WindowCloth")[(i + f) % 2], at_ @ mv((i - (n - 1) / 2) * w, f * h + (5.45 if "Brick" in name else 5.4) * h / 9, -.09), (w / 7 * (1 if "Brick" in name else 5 / 3.5), h / 9 * (1 if "Brick" in name else 4.8 / 4.5), 1))
            for i in range(n): put("WallTop", at_ @ mv((i - (n - 1) / 2) * w, floors * h, 0), (w / 7, 1, 1))
        for x, wide, deep, floors, h, names in ((-34, 30, 24, 2, 9, ["BrickWindow", "BrickWindow", "BrickWindow", "BrickBlind"]), (2, 34, 24, 2, 9.4, ["StoneWindow", "StoneWindow", "StoneWindow", "StoneBlind"])):
            block((wide, floors * h + 2.2, deep), (x, (floors * h + 2.2) / 2, 0), "white")
            wall(mv(x, 0, -deep / 2), wide + .9, floors, names, h); wall(mv(x, 0, 0) @ Y(90) @ mv(0, 0, -wide / 2), deep, floors, names, h); wall(mv(x, 0, 0) @ Y(-90) @ mv(0, 0, -wide / 2), deep, floors, names, h)
            put("HouseEntry", mv(x, 0, -deep / 2 - .45)); put("Downpipe", mv(x + wide / 2 - .6, 0, -deep / 2), (1, (floors * h) / 9, 1)); put("RoofStack", mv(x + 4, floors * h + 2.2, 0))
        block((36, 13, 22), (42, 6.5, 0), "white")
        for i, n in enumerate(("SheetBlind", "SheetWindow", "SheetBlind", "SheetWindow", "SheetBlind")): put(n, mv(42 + (i - 2) * 7.2, 0, -11), (7.2 / 7, 13 / 9, 1))
        put("SheetShutter", mv(38, 0, -11.35))
        for i in range(5): put("ShopBay", mv(-70 + i * 5.6, 0, -12))
    def rail():
        block((900, 1, 900), (0, -.5, 0), "earth"); far()
        for x in (-2.6, 2.6): block((.4, .5, 200), (x, .3, 0), "white")
        put("WagonRed", mv(0, 0, 0)); put("WagonGreen", mv(0, 0, 38)); block((9.3, 7.6, 9), (0, 6.4, 0), "white"); block((9.3, 7.6, 9), (0, 6.4, 38), "white"); put("YardCrane", mv(4, 0, 58)); put("CrossingSignal", mv(-11, 0, -30))
        for i in range(3): put("CoverBlock", mv(-22, 0, -12 + i * 14) @ Y(80 + i * 20))
    def road():
        block((900, 1, 900), (0, -.5, 0), "earth"); far(); block((22, .1, 400), (0, .05, 0), "road")
        for i in range(4): put("LinePole", mv(17, 0, -40 + i * 42) @ Y(90))
        put("PoleDrum", mv(17, 17.5, -1.1)); put("SignFrame", mv(-15, 0, -34)); block((11, 5.2, .2), (-15, 8.6, -34.35), "grass")
        for r in range(4):
            for c in range(3): put("SolarTable", mv(-44 - c * 19, 0, -30 + r * 16))
        for i in range(2): put("SwitchMast", mv(34 + i * 23, 0, 10))
        put("SwitchBeam", mv(45.5, 23.4, 10)); put("PlantWalk", mv(66, 0, -4))
    def jetty():
        bank(-150, -20, 60, 8); bank(40, 180, 60, 8); block((400, .1, 60), (0, -7.9, 10), "water"); put("Jetty", mv(0, 0, -20) @ Y(180)); put("ShoreLamp", mv(3, 0, -3.6)); far()
    S.update({
        "street": ((-20, 6, -44), (6, 8, 0), 22, street), "wall": ((-38, 6, -34), (-26, 8, -10), 24, street), "hall": ((30, 6, -36), (40, 5, -10), 24, street), "shop": ((-66, 5.5, -30), (-60, 5, -10), 24, street),
        "wagon": ((-24, 6, -30), (0, 5, 2), 24, rail), "crane": ((-30, 5, 20), (2, 17, 58), 24, rail), "cover": ((-34, 5, -14), (-20, 2, 4), 28, rail),
        "road": ((3, 5.5, -72), (4, 9, 0), 24, road), "solar": ((-22, 7, -52), (-60, 3, 0), 24, road), "yard": ((26, 6, -30), (56, 12, 6), 22, road), "jetty": ((16, 4, -20), (0, -2, -8), 24, jetty),
    })
