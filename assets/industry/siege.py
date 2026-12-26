"""EON's siege walker (server/Siege.luau): four legs, a gun as long as a bus, plates that come off. Near black and hazard yellow, red where it looks."""
from forge import *
LT, LS = 10., 16.   # thigh and shin, as in shared/SiegeRules.luau

with prop("SiegeHull", weight=1.2, place="server/Siege: about the middle of its body, 17 over the ground, the front at -Z; hips at x 6, y -1.5, z 5.5"):
    # The keel, the engine and the back that the plates cover.
    sec = [(-8.2, 3.2, 2.0, .2), (-6.4, 4.6, 3.0, 0), (-2.5, 5.2, 3.5, .1), (3.0, 5.2, 3.6, .2), (6.6, 4.2, 3.0, .5), (8.4, 2.8, 1.9, .8)]
    for (z0, w0, h0, y0), (z1, w1, h1, y1) in zip(sec, sec[1:]):
        box("Hull", (0, (y0 + y1) / 2, (z0 + z1) / 2), (w0 + w1, h0 + h1, z1 - z0 + .1), .35)
    box("Dark", (0, -3.5, 0), (5.6, 1.2, 12.5), .25); box("Steel", (0, -4.2, 0), (2.2, .5, 10), .1)
    for z in (-4, 0, 4):
        with at(mv(0, -3.4, z)): box("Dark", (0, -.5, 0), (7.4, .8, 1.1), .12)
    # What is under the plates: pipes, a frame.
    for sx in (-1, 1):
        for y in (-1.6, -.5, .6, 1.7): strut("Pipe", (sx * 5.35, y, -4.6), (sx * 5.35, y, 4.6), .42)
        for z in (-4.8, -1.6, 1.6, 4.8): box("Steel", (sx * 5.35, 0, z), (.8, 5.6, .5), .06)
        for y in (-1.1, .1, 1.2): box("Glow", (sx * 5.28, y, 0), (.3, .22, 7.6), 0)
    # Hips: a drum each.
    for sx in (-1, 1):
        for sz in (-1, 1):
            cyl("Dark", "r" if sx > 0 else "l", (sx * 4.6, -1.5, sz * 5.5), 1.9, 1.5, 20, .15)
            cyl("Steel", "r" if sx > 0 else "l", (sx * 5.9, -1.5, sz * 5.5), 1.25, .35, 18, .06)
    # The neck the gun hangs in, and the eye above it.
    box("Dark", (0, -.3, -8.2), (5.2, 3.8, 1.2), .3); box("Steel", (0, -.3, -8.9), (4.2, 3.0, .5), .12)
    box("Hull", (0, 3.6, -5.2), (4.4, 1.8, 4.2), .3); box("Dark", (0, 3.7, -7.35), (3.6, .9, .3), .08); box("Glow", (0, 3.7, -7.53), (3.0, .26, .1), 0)
    for sx in (-1, 1): box("Glow", (sx * 1.6, 2.3, -7.05), (.5, .5, .12), 0)
    # The back: stacks, a grille, the mortar with four tubes.
    for x in (-1.9, 1.9):
        with at(mv(x, 3.2, 5.6)): lathe("Dark", [(.8, 0), (.8, 2.6), (.95, 2.7), (.95, 3.4), (.65, 3.4), (.6, 2.4), (0, 2.4)], 18)
    for k in range(6): box("Steel", (0, 1.2 - k * .5, 8.75), (4.4, .2, .3), .03)
    box("Dark", (0, 4.2, .8), (3.8, 1.2, 3.8), .2)
    for x in (-1, 1):
        for z in (0, 1.8):
            with at(mv(x, 4.7, z) @ rx(24)): lathe("Steel", [(.72, 0), (.72, 1.7), (.5, 1.7), (.48, .5), (0, .5)], 16); lathe("Haz", [(.75, 1.2), (.75, 1.5)], 16)
    for sx in (-1, 1):
        box("Haz", (sx * 3.4, 3.72, -.5), (.7, .14, 6), .03)
        strut("Steel", (sx * 2.6, 4.4, -3.6), (sx * 3.0, 8.2, -3.0), .09)
    with fine():
        for sx in (-1, 1):
            for z in range(-6, 7): lathe_at = None; cyl("Steel", "t", (sx * 2.7, 3.55, z), .09, .08, 6, 0)

def plate(w, h, bend):
    """Origin in the middle of its back, its face at -Z."""
    box("Armour", (0, 0, -.45), (w * .62, h, .8), .16)
    for sx in (-1, 1):
        with at(mv(sx * w * .30, 0, -.42) @ ry(-sx * bend)): box("Armour", (sx * w * .10, 0, 0), (w * .22, h * .92, .72), .14)
        box("Dark", (sx * w * .22, 0, -.92), (.35, h * .8, .16), .05)
    box("Haz", (0, -h * .40, -.88), (w * .56, h * .12, .08), .02); box("Dark", (0, h * .18, -.88), (w * .34, h * .22, .1), .03)
    for sx in (-1, 1):
        for sy in (-1, 1): cyl("Steel", "f", (sx * w * .26, sy * h * .42, -.82), .2, .16, 8, .03)
    box("Steel", (0, 0, .05), (w * .5, h * .5, .3), .06)
with prop("SiegePlateSide", weight=1.3, place="server/Siege: on a side, turned so that its -Z looks out, at x 6, y .2, z 0"): plate(10.6, 6.4, 24)
with prop("SiegePlateFront", weight=1.4, place="server/Siege: over the shoulders at the front, left and right of the gun, x 3.4, y .8, z -7.6"): plate(4.6, 5.4, 26)

with prop("SiegeVent", weight=1., place="server/Siege: what a plate covered, its back at the origin, its face at -Z"):
    with at(rx(-90)):
        lathe("Dark", [(2.1, 0), (2.1, .55), (1.75, .7), (1.6, .3), (0, .3)], 20, .05); lathe("Steel", [(.5, .3), (.5, .62), (0, .7)], 12, .04)
        lathe("Glow", [(1.58, .31), (1.58, .36), (.52, .36), (.52, .31)], 20, 0)
    for k in range(8):
        with at(rz(k * 45) @ mv(0, 1.05, -.48) @ ry(28)): box("Steel", (0, 0, 0), (.16, 1.15, .42), .02)

with prop("SiegeCannon", weight=1.4, place="server/Siege: from its pivot at y -.6, z -9 of the hull, along -Z"):
    cyl("Dark", "f", (0, 0, .4), 1.7, 3.0, 22, .2); cyl("Steel", "f", (0, 0, -2.2), 1.3, 1.0, 22, .08)
    for sx in (-1, 1):
        box("Hull", (sx * 1.15, 0, -6.4), (.7, 1.9, 8.2), .12); box("Glow", (sx * .74, 0, -6.6), (.14, .5, 7.4), 0)
        for k in range(5): box("Dark", (sx * 1.2, 0, -3.4 - k * 1.5), (.95, 2.2, .45), .08)
    box("Dark", (0, 1.05, -6.0), (1.7, .4, 7.6), .1); box("Dark", (0, -1.05, -6.0), (1.7, .4, 7.6), .1)
    with at(mv(0, 0, -9.7) @ rx(-90)):
        lathe("Steel", [(1.0, 0), (1.62, .1), (1.62, .7), (1.45, .8), (1.45, 1.3), (1.62, 1.4), (1.62, 1.8), (1.05, 1.8), (1.0, .5), (0, .5)], 22, .06); lathe("Haz", [(1.47, .85), (1.5, .87), (1.5, 1.23), (1.47, 1.25)], 22, 0)
        lathe("Glow", [(.8, .52), (.8, .9), (0, 1.0)], 16, 0)

with prop("SiegeThigh", weight=1.1, place="server/Siege: from the hip, along -Y, 10 long; -Z is outwards, away from the body"):
    cyl("Dark", "l", (.9, 0, 0), 1.5, 1.8, 20, .15, 0, True)
    box("Hull", (0, -LT / 2, -.15), (1.7, LT - 1.4, 2.0), .3); box("Armour", (0, -LT / 2, -1.25), (2.1, LT - 3.4, .6), .16)
    for sx in (-1, 1): strut("Steel", (sx * .75, -1.6, 1.15), (sx * .75, -LT + 1.4, 1.15), .34)
    box("Haz", (0, -LT / 2 - 2.6, -1.58), (1.7, .7, .06), .02)
    cyl("Dark", "l", (1.15, -LT, 0), 1.35, 2.3, 20, .15, 0, True); cyl("Steel", "l", (1.25, -LT, 0), .7, 2.5, 14, .06, 0, True)
with prop("SiegeShin", weight=1.2, place="server/Siege: from the knee, along -Y, 16 to the ground; -Z is outwards"):
    box("Hull", (0, -3.4, 0), (1.5, 6.2, 1.9), .3); box("Armour", (0, -3.6, -1.15), (2.0, 5.4, .6), .16); box("Hull", (0, -9.6, 0), (1.15, 7.2, 1.4), .24)
    cyl("Steel", "b", (0, -1.0, .9), .3, .8, 10, .03); strut("Steel", (0, -1.8, 1.3), (0, -10.6, 1.0), .42); strut("Dark", (0, -1.4, 1.3), (0, -6.4, 1.15), .72)
    box("Glow", (0, -9.4, -.74), (.3, 3.2, .1), 0)
    with at(mv(0, -LS, 0)):
        lathe("Dark", [(2.5, 0), (2.6, .5), (2.1, 1.1), (1.2, 1.5), (1.0, 2.9), (0, 3.0)], 12)
        for q in range(3):
            with at(ry(q * 120)): box("Steel", (0, .5, -2.9), (1.3, .9, 1.7), .2); box("Dark", (0, .22, -3.7), (1.0, .44, .7), .1)

def marks(mark, band, slime): pass
def words(word):
    word("SiegePlateSide", "EON 01", (0, .6, -.96), (-1, 0, 0), (0, 1, 0), 1.0, (.42, .42, .40))
def shots(S, put, block, bank, far, mv, Y, MAT):
    from mathutils import Matrix
    import math
    def stand():
        block((300, 1, 300), (0, -.5, 0), "earth"); far(); up = mv(0, 17, 0)
        put("SiegeHull", up); put("SiegeCannon", up @ mv(0, -.6, -9))
        for s in (-1, 1):
            put("SiegePlateSide", up @ mv(s * 5.9, .2, 0) @ Y(-s * 90)); put("SiegePlateFront", up @ mv(s * 3.4, .8, -7.6))
            for z in (-1, 1):
                hip = V((s * 6., 15.5, z * 5.5)); foot = V((s * 11., 0, z * 9.)); d = foot - hip; L = d.length
                a = math.acos((LT * LT + L * L - LS * LS) / (2 * LT * L)); out = V((d.x, 0, d.z)).normalized()
                down = d.normalized(); side = (out - down * out.dot(down)).normalized(); knee = hip + down * LT * math.cos(a) + side * LT * math.sin(a)
                def frame(p, q):
                    y = (p - q).normalized(); r = y.cross(-out).normalized(); b = r.cross(y); m = Matrix((r, y, b)).transposed().to_4x4(); m.translation = p; return m
                put("SiegeThigh", frame(hip, knee)); put("SiegeShin", frame(knee, foot))
    S["siege"] = ((-30, 5, -46), (0, 11, -2), 26, stand); S["siegeside"] = ((58, 12, -8), (0, 11, 0), 28, stand); S["siegerear"] = ((30, 22, 42), (0, 12, 0), 28, stand)
