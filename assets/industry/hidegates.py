"""The shutter over the bay EON hides in, the frames of the windows that turn red, and the tunnel's stacks (server/HideSites.luau)."""
from forge import *
with prop("HideGate", weight=2.2, place="HideSites: the shutter, 21 wide, 15.4 tall and .5 deep, about its middle. The game squashes it when it rolls up"):
    n = 26; h = 14.6 / n; y0 = -6.9
    box("Shutter", (0, .4, .1), (20.9, 14.6, .24), 0)
    for k in range(n):
        y = y0 + k * h
        xp("Shutter", [(-.02, y + .02), (-.25, y + .12), (-.25, y + h - .16), (-.02, y + h - .03)], -10.45, 10.45, .015)
    box("Girder", (0, -7.3, 0), (21, .8, .5), .04); box("Rubber", (0, -7.66, 0), (20.8, .08, .4), 0)
    for s in (-1, 1):
        box("Haz", (s * 7.5, -7.3, -.24), (5.4, .56, .06), .01); box("Steel", (s * 10.3, 0, -.1), (.4, 15.3, .34), .02)
        box("Dark", (s * 2.2, -6.2, -.28), (1.2, .5, .08), .03); box("Steel", (s * 2.2, -6.2, -.36), (.8, .12, .12), .02)
    with fine():
        for s in (-1, 1):
            for k in range(20): cyl("Steel", "b", (s * 10.3, -7.2 + k * .75, -.27), .07, .03, 6)
with prop("HideFrame", weight=.9, place="HideSites: round a window 3 wide and 5 tall, about its middle, on a wall at z 0. Its bars stand .75 out, before the pane"):
    ring("Steel", "b", 0, (-1.8, -2.8, 1.8, 2.8), (-1.45, -2.45, 1.45, 2.45), .62, .03)
    for x in (-.48, .48): box("Steel", (x, 0, -.68), (.12, 5.0, .1), 0)
    for y in (-.82, .82): box("Steel", (0, y, -.68), (3.0, .12, .1), 0)
    box("Conc", (0, -2.95, -.36), (4.1, .34, .9), .05); box("Conc", (0, 2.95, -.3), (4.1, .36, .7), .05)
with prop("HideStack", weight=1.0, place="HideSites Tunnel: what blows the air out, 3.4 across and 8 tall, from its foot"):
    lathe("Pipe", [(1.7, 0), (1.7, .25), (1.5, .3), (1.5, 3.9), (1.62, 3.95), (1.62, 4.15), (1.5, 4.2), (1.5, 6.4), (1.7, 6.5), (1.7, 6.7), (1.4, 6.7)], 20)
    with again([ry(90 * k) for k in range(4)]): box("Steel", (0, 7.0, -1.45), (.14, .7, .1), 0)
    lathe("RoofTin", [(0, 7.2), (2.1, 7.2), (2.1, 7.35), (.3, 8.0), (0, 8.0)], 20); lathe("Hollow", [(1.4, 6.6), (0, 6.6)], 12)
    for s in (-.35, .35): strut("Steel", (s, .3, -1.72), (s, 6.6, -1.72), .08)
    for k in range(9): box("Steel", (0, .8 + k * .68, -1.72), (.7, .07, .07), 0)

def marks(mark, band, slime):
    streak = lambda g, at, x, y, z, up: g.m("MULTIPLY", g.ramp(g.noise(g.add("ShaderNodeVectorMath", operation="MULTIPLY", i={0: at, 1: (1., 1., .05)}).outputs[0], 1.3, 7.), .5, .68), .7)
    mark("HideGate", (.075, .045, .028), streak); mark("HideStack", (.05, .045, .04), streak); mark("HideFrame", (.06, .045, .035), streak)
    mark("HideGate", (.05, .047, .042), lambda g, at, x, y, z, up: g.m("MULTIPLY", g.ramp(g.m("ADD", y, g.m("MULTIPLY", g.noise(at, .6), 3.)), -3.5, -7.2), .7))
def words(word):
    word("HideGate", "KEEP CLEAR", (0, -2.2, -.27), (-1, 0, 0), (0, 1, 0), 1.9, (.40, .38, .33))
def shots(S, put, block, bank, far, mv, Y, MAT):
    def gate(): block((300, 1, 300), (0, -.5, 0), "earth"); far(); put("HideGate", mv(0, 7.7, 0)); block((5, 12, 5), (15, 6, 3), "white"); put("HideFrame", mv(15, 6, .5)); put("HideStack", mv(-14, 0, 0))
    S["gate"] = ((3, 8, -32), (1, 7, 0), 30, gate)
