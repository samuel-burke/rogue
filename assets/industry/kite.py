"""The crew's own drone and its stand (server/Kite.luau): white and orange, nothing of EON's black. Rotors are AirRotor's (shared/DroneLook.luau, KITE)."""
from forge import *
with prop("KiteDrone", weight=2.2, place="server/DroneBody, look Kite: about the middle of its body, its nose at -Z, four rotors at x, z 1.16 and y .34"):
    pl_ = [(-1.25, .10, .10), (-1.1, .26, .17), (-.6, .42, .25), (.1, .46, .27), (.7, .36, .22), (1.15, .20, .13)]
    for (z0, w0, h0), (z1, w1, h1) in zip(pl_, pl_[1:]):
        z = (z0 + z1) / 2; box("White", (0, .02, z), (w0 + w1, h0 + h1, z1 - z0 + .02), .05)
    box("Orange", (0, .27, .1), (.34, .05, 1.3), .02); box("Dark", (0, .2, -.72), (.44, .12, .5), .03)
    box("Dark", (0, -.27, .15), (.6, .2, 1.1), .04); box("Steel", (0, -.38, .15), (.5, .04, .9), .01)
    for sx in (-1, 1):
        for sz in (-1, 1):
            strut("White", (sx * .3, .08, sz * .35), (sx * 1.16, .16, sz * 1.16), .19)
            strut("Dark", (sx * .3, -.03, sz * .35), (sx * 1.1, .05, sz * 1.1), .09)
            with at(mv(sx * 1.16, 0, sz * 1.16)):
                lathe("Dark", [(0, .02), (.15, .03), (.17, .1), (.17, .26), (.12, .3), (0, .31)], 14)
                lathe("Orange", [(.176, .13), (.176, .18)], 14)
                strut("Dark", (0, .05, 0), (sx * .1, -.52, sz * .1), .07); box("Rubber", (sx * .1, -.54, sz * .1), (.16, .06, .22), .02)
        # A barrel on each side, under the nose.
        cyl("Dark", "b", (sx * .5, -.16, -.3), .1, .7, 10, .02); cyl("Steel", "b", (sx * .5, -.16, -1.0), .045, .55, 8, .01); cyl("Dark", "b", (sx * .5, -.16, -1.5), .065, .14, 8, .01)
        box("Dark", (sx * .4, -.08, -.55), (.3, .1, .3), .02)
        box("White", (sx * .2, .4, 1.05), (.05, .42, .34), .015); box("Orange", (sx * .2, .58, 1.06), (.06, .08, .35), .01)
    strut("Steel", (.12, .2, .6), (.12, .75, .72), .025)
    with at(mv(0, -.3, -.95)): lathe("Dark", [(0, -.2), (.12, -.18), (.19, -.08), (.2, .02), (.15, .1), (0, .12)], 14)
    cyl("Glass", "b", (0, -.34, -1.12), .09, .06, 12, .01)
    box("Glow", (0, .05, -1.36), (.16, .06, .04), 0)
    for sx in (-1, 1): box("Glow", (sx * 1.16, .06, 1.34), (.12, .05, .04), 0)
with prop("KiteStand", weight=1.4, place="server/Kite: from the ground, the pad 4.4 wide with its top at y 1, the desk with the stick at z -3.1, whoever flies stands at -Z of it"):
    box("Conc", (0, .1, 0), (4.8, .2, 4.8), .05)
    box("Grey", (0, .5, 0), (4.2, .7, 4.2), .06); box("Dark", (0, .93, 0), (4.4, .14, 4.4), .04)
    for q in range(4):
        with at(ry(q * 90)):
            box("Haz", (0, .5, -2.12), (3.4, .3, .04), .01)
            for x in (-1.9, 1.9): box("Steel", (x, .5, -2.12), (.16, .7, .08), .02)
            box("Glow", (1.9, 1.02, 1.9), (.22, .05, .22), 0)
            strut("Steel", (1.0, 1.0, 1.26), (1.26, 1.08, 1.26), .12)
    lathe("White", [(1.45, 1.0), (1.45, 1.015), (1.25, 1.015), (1.25, 1.0)], 28); box("White", (0, 1.005, 0), (.16, .02, 1.1), 0); box("White", (.34, 1.005, 0), (.16, .02, 1.1), 0); box("White", (.17, 1.005, 0), (.3, .02, .16), 0)
    box("Conc", (0, .1, -3.1), (2.0, .2, 1.4), .05)
    box("White", (0, 1.5, -3.0), (1.3, 2.7, .6), .05); box("Dark", (0, .35, -3.02), (1.36, .3, .66), .02); box("Orange", (0, 2.6, -3.02), (1.33, .12, .62), .01)
    for k in range(4): box("Dark", (0, .9 + k * .14, -3.31), (.8, .05, .04), 0)
    with at(mv(0, 2.95, -3.15) @ rx(-28)):
        box("Dark", (0, 0, 0), (1.5, .22, 1.0), .04); box("Steel", (0, .12, .1), (1.3, .03, .6), .01)
        for x in (-.45, .45):
            with at(mv(x, .12, -.15)): lathe("Rubber", [(.14, 0), (.11, .05), (.05, .09), (.035, .1), (.035, .28), (.06, .3), (.06, .36), (0, .38)], 10)
        for k in range(3): cyl("Orange" if k == 1 else "Steel", "t", (-.18 + k * .18, .13, -.3), .05, .05, 8, .01)
    with at(mv(0, 3.5, -2.8) @ rx(-10)):
        box("Dark", (0, .1, 0), (1.4, .95, .16), .03); box("Glow", (0, .12, -.09), (1.2, .7, .02), 0); box("Dark", (0, .62, -.2), (1.46, .05, .5), .01)
    strut("Rubber", (.5, .3, -2.8), (.9, .15, -2.1), .1); strut("Steel", (.6, 2.8, -2.85), (.6, 6.2, -2.85), .05)

def marks(mark, band, slime): pass
def words(word):
    word("KiteStand", "KEEP CLEAR", (0, .72, -2.15), (-1, 0, 0), (0, 1, 0), .14, (.03, .03, .03))
def shots(S, put, block, bank, far, mv, Y, MAT):
    def stand(): block((300, 1, 300), (0, -.5, 0), "earth"); put("KiteStand", mv(0, 0, 0)); put("KiteDrone", mv(0, 1.62, 0) @ Y(180))
    def air(): block((300, 1, 300), (0, -6, 0), "earth"); far(); put("KiteDrone", mv(0, 0, 0))
    S["stand"] = ((-6, 5, -9), (0, 1.8, -1), 34, stand); S["kite"] = ((-3.2, 1.5, -4.2), (0, 0, 0), 40, air); S["back"] = ((6, 4.2, 8), (0, 1.6, 0), 34, stand)
