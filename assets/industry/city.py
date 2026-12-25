"""The city in the films (client/Scenes/City.luau): three towers to pull to size, and a street lamp.
A tower is 30 wide and 50 deep about its foot, a ground floor of 8, floors of 6, a top of 4. Its wall is at the
box's face, the glass .5 behind it. 6 windows in front (-Z), 10 along the sides; the back is plain."""
from forge import *
W, D = 30., 50.
SIDES = [(ry(0), W, D / 2, 6), (ry(90), D, W / 2, 10), (ry(-90), D, W / 2, 10)]
@contextmanager
def apart(spots, slot=[0]):
    """again(), each made in a place of its own: what lies inside another there would be cut away as hidden."""
    slot[0] += 1; o = 200 * slot[0]
    with again([m @ mv(-o, 0, 0) for m in spots]):
        with at(mv(o, 0, 0)): yield
def tower(name, floors, wall, trim, every, low, weight):
    H = 8 + floors * 6 + 4
    with prop(name, weight=weight, place=f"client/Scenes/City: {H} tall, {floors} floors"):
        ups = [8 + 6 * k for k in range(floors)]
        for i, (turn, w, d, n) in enumerate(SIDES):
            if i == 2: continue
            both = [turn] if i == 0 else [ry(90), ry(-90)]; bay = (w - 1.6) / n
            with apart([t @ mv(0, y, 0) for t in both for y in ups]):
                pl("Glass", "b", -d + .55, (-w / 2, low, w / 2, 6), .05, 0)
                box(wall, (0, low / 2, -d + .3), (w, low, .6), 0); box(trim, (0, low + .08, -d + .28), (w, .22, .56), 0)
            with apart([t @ mv(-w / 2 + .8 + bay * k, y, 0) for t in both for y in ups for k in range(0, n + 1, every)]):
                box(wall, (0, 3, -d + .29), (1.1, 6, .54), 0)
            if every > 1:
                with apart([t @ mv(-w / 2 + .8 + bay * k, y, 0) for t in both for y in ups for k in range(n + 1) if k % every]):
                    box("Dark", (0, low / 2 + 3, -d + .4), (.24, 6 - low, .3), 0)
            # The ground floor: shops, their fronts and a band over them.
            with apart([t @ mv(-w / 2 + .8 + bay * (k + .5), 0, 0) for t in both for k in range(n)]):
                pl("Glass", "b", -d + .8, (-bay / 2, .9, bay / 2, 6.2), .05, 0); box("Dark", (0, .45, -d + .5), (bay, .9, .8), 0); box("Dark", (0, 4.7, -d + .7), (bay, .16, .2), 0)
            with apart([t @ mv(-w / 2 + .8 + bay * k, 0, 0) for t in both for k in range(0, n + 1, 2)]): box(trim, (0, 3.2, -d + .4), (1.3, 6.4, .78), 0)
            with apart(both):
                box(trim, (0, 7.1, -d + .4), (w, 1.8, .8), 0); box(wall, (0, H - 2.2, -d + .4), (w, 3.6, .8), 0); box(trim, (0, H - .3, -d + .5), (w, .6, 1.0), 0)
        box(wall, (0, H / 2 - .3, D / 2 - .2), (W, H - .6, .4), 0)
        box("Stone", (0, H - 1.6, 0), (W - 1, .3, D - 1), 0)
        rnd = random.Random(floors)
        box(wall, (-6, H + 2.2, 6), (9, 7, 12), .05); box(trim, (-6, H + 5.8, 6), (9.6, .4, 12.6), .03)
        for x, z in ((6, -12), (9, -5), (4, 12)):
            box("Grey", (x, H, z), (4, 3.4, 5), .05); cyl("Dark", "t", (x, H + 1.7, z), 1.3, .3, 12)
        if floors > 9:
            strut("Steel", (-6, H + 6, 6), (-6, H + 17, 6), .3); strut("Steel", (-3.4, H + 6, 6), (-3.4, H + 12, 6), .2)
        else:
            with at(mv(7, H - 1.4, 20 - 4)): lathe("Wood", [(2.6, 3), (2.6, 8.4), (2.7, 8.5), (0, 10.4)], 14)
            for x in (5.4, 8.6):
                for z in (14.4, 17.6): strut("Steel", (x, H - 1.4, z), (x, H + 1.7, z), .3)
tower("CityLow", 8, "BrickA", "Stone", 1, 2.0, 1.)
tower("CityMid", 13, "Stone", "Panel", 2, 1.9, 1.)
tower("CityHigh", 18, "PanelB", "Dark", 5, 1.5, 1.)
with prop("CityLamp", weight=1., place="client/Scenes/City: 9 tall from its foot, its arm 3.4 out along -Z, the lamp's underside at y 8.75, z -3"):
    lathe("Dark", [(.5, 0), (.5, .9), (.3, 1.1), (.2, 1.4), (.13, 8.6), (.13, 9.0), (0, 9.05)], 10)
    strut("Dark", (0, 8.4, 0), (0, 8.95, -2.4), .14); box("Dark", (0, 8.95, -2.9), (.5, .26, 1.4), .05)

def marks(mark, band, slime):
    streak = lambda g, at, x, y, z, up: g.m("MULTIPLY", g.ramp(g.noise(g.add("ShaderNodeVectorMath", operation="MULTIPLY", i={0: at, 1: (.5, .06, .5)}).outputs[0], 1., 7.), .5, .7), .6)
    for p in ("CityLow", "CityMid", "CityHigh"): mark(p, (.05, .045, .04), streak)
def words(word): pass
def shots(S, put, block, bank, far, mv, Y, MAT):
    def town():
        block((600, 1, 600), (0, -.5, 0), "earth"); put("CityLow", mv(-36, 0, 0)); put("CityMid", mv(0, 0, 0)); put("CityHigh", mv(38, 0, 0)); put("CityLamp", mv(-15, 0, -29))
    S["city"] = ((-52, 34, -120), (0, 52, 0), 44, town); S["street"] = ((-24, 5, -48), (-6, 14, -20), 30, town)
