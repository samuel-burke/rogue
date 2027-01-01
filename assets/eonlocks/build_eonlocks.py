"""What stands round a plug box for the ways of src/shared/PlugMore.luau: a bay with a breaker
in it, the meter on the roof, EON's laser, the mirrors, and the shutters round its core. To be
uploaded as RogueEonLocks, atlas "EonLocks". src/server/PlugMoreGear.luau puts them there, and
parts of the same size as long as they are not.

Run: tools/blender.sh -b -P build_eonlocks.py -- <outdir> [norender | quick] [only=EonMeter] [size=1024]

The tools, paints and the way out are those of assets/eon/build_eon.py, so it all looks as if
one factory made it. Read its head for the axes and for `swap`.
"""
import os
HERE = os.path.dirname(os.path.abspath(__file__))
KIT = os.path.join(os.path.dirname(HERE), "eon", "build_eon.py")
SRC = open(KIT).read()
HEAD, REST = SRC.split("# THE CORE ---", 1)
TAIL = "# MESHES ---" + REST.split("# MESHES ---", 1)[1].split("# PICTURES ---", 1)[0]
exec(compile(HEAD.replace('opt("size", 2048)', 'opt("size", 1024)'), KIT, "exec"))

# A BREAKER IN ITS BAY -----------------------------------------------------------------------------
# 1.7 wide, so that two or three make a switchboard. From the ground, which is 3.2 under its middle.
# The handle, the lamp over it and the plate with its load are the game's own.
prop("EonBreaker", place="gear.at (PlugMoreGear.luau buildBreaker)")
G = -3.2
for x in both():
    box("Frame", (.16, 1.5, .22), (x*.66, G + .85, .34), bev=.02); box("Frame", (.42, .10, 1.05), (x*.60, G + .05, .34), bev=.02)
box("Frame", (1.68, .12, .2), (0, G + .30, .34), bev=.02)
# the cabinet: a folded front with a deep well for the breaker
loft("Armor", [[(-.84, -1.95, z), (.84, -1.95, z), (.84, 1.56, z), (-.84, 1.56, z)] for z in (.62, .16)], bev=.03)
for x in both(): box("Armor", (.13, 3.44, .30), (x*.775, -.19, .06), bev=.03)
for y, h in ((1.44, .20), (-1.80, .24), (-.60, .10)): box("Armor", (1.50, h, .28), (0, y, .06), bev=.03)
# a hood that keeps the rain off
loft("Armor", [[(-.85, 1.50, .62), (.85, 1.50, .62), (.85, 1.66, .62), (-.85, 1.66, .62)], [(-.85, 1.56, -.30), (.85, 1.56, -.30), (.85, 1.62, -.30), (-.85, 1.62, -.30)], [(-.85, 1.46, -.42), (.85, 1.46, -.42), (.85, 1.50, -.44), (-.85, 1.50, -.44)]], bev=.01)
# the breaker itself: a moulded case, its arc chutes, and the slot for the handle
prism("Frame", [(-.56, -.50), (.56, -.50), (.56, 1.10), (-.56, 1.10)], -.16, .14, .05)
for x in both(): box("Frame", (.15, 1.12, .10), (x*.34, .32, -.19), bev=.03)
for y in (-.28, .94): box("Frame", (.82, .12, .10), (0, y, -.19), bev=.03)
box("Rubber", (.50, 1.06, .03), (0, .33, -.165), bev=0)
for x in (-.38, 0, .38): rod("Bronze", (x, 1.06, -.02), (x, 1.34, -.02), .07, seg=8, bev=.01)
for x in (-.38, .38): hose("Rubber", [(x, -.46, -.02), (x*1.02, -.60, -.06), (x*1.05, -.74, .0)], .07, 6, 3)
# where the lamp and the plate sit
box("Frame", (1.0, .18, .10), (0, 1.36, -.10), bev=.03); box("Frame", (1.36, .90, .08), (0, -1.05, .0), bev=.03)
# a pipe out of the top, and hinges
rod("Galv", (.45, 1.56, .42), (.45, 1.95, .42), .09, seg=10); rod("Galv", (.45, 1.84, .42), (.45, 1.98, .42), .13, seg=10, bev=.02)
with fine():
    [rod("Steel", (x*.775, y, -.08), (x*.775, y, -.13), .035, seg=6) for x in both() for y in (-1.78, -.62, .5, 1.44)]
    [box("Frame", (.9, .04, .05), (0, .74 + .09*i, -.165), bev=0) for i in range(2)]
    [rod("Steel", (x*.60, y, -.03), (x*.60, y, -.07), .04, seg=6) for x in both() for y in (-1.38, -.72)]
    for y in (-1.2, .2): box("Steel", (.06, .30, .10), (.84, y, .40), bev=.01)

prop("EonHandle", swap=True, place="a Handle (buildBreaker), .42 by .55 by .62, what is held to -Z")
loft("Steel_", [[(-.10, -.12, .31), (.10, -.12, .31), (.10, .12, .31), (-.10, .12, .31)], [(-.09, -.10, -.05), (.09, -.10, -.05), (.09, .10, -.05), (-.09, .10, -.05)]], bev=.02)
loft("Yellow", [[(-.14, -.20, .02), (.14, -.20, .02), (.14, .20, .02), (-.14, .20, .02)], [(-.21, -.275, -.12), (.21, -.275, -.12), (.21, .275, -.12), (-.21, .275, -.12)], [(-.20, -.26, -.31), (.20, -.26, -.31), (.20, .26, -.31), (-.20, .26, -.31)]], bev=.05)
with fine(): [box("Frame", (.44, .035, .06), (0, -.15 + .1*i, -.26), bev=0) for i in range(4)]

# THE METER -----------------------------------------------------------------------------------------
# An old moving-iron gauge, as large as a window. Its face is the game's: 3.5 by 2.1, .06 before this.
prop("EonMeter", place="PlugMore.METER_AT, the middle of the face")
FW, FH = 1.75, 1.05
prism("Frame", octo(FW + .24, FH + .24, .22), -.02, .70, .05)
# the bezel, rolled, and glass clips at the corners
rim = [(FW + .30, FH + .30, .02), (FW + .30, FH + .30, -.20), (FW + .20, FH + .20, -.30), (FW + .04, FH + .04, -.26), (FW + .02, FH + .02, -.06)]
loft("Armor", [[(x, y, z) for x, y in octo(w, h, .24)] for w, h, z in rim], shut=False, bev=0)
for x in both():
    for y in both(): box("Steel", (.20, .20, .07), (x*(FW - .10), y*(FH - .10), -.23), (0, 0, 45), bev=.02)
# the back: a round case for the coil, its terminals and the leads down into the box
with at(0, .1, 0): lathe("Armor", [(0, -1.02), (.66, -1.02), (.74, -.95), (.80, -.66), (0, -.66)], 20, "z")
for x in both(): rod("Bronze", (x*.34, -.52, .68), (x*.34, -.52, .90), .09, seg=10, bev=.02); hose("Rubber", [(x*.34, -.52, .86), (x*.38, -.75, .98), (x*.42, -1.05, .92), (x*.44, -1.25, .8)], .07, 6, 3)
for x in both(): loft("Frame", [[(x*(1.1 + a), -FH - .16, b) for a, b in ((-.28, .02), (.28, .02), (.28, .62), (-.28, .62))], [(x*(1.1 + a), -FH - .05 - .30, b) for a, b in ((-.40, -.06), (.40, -.06), (.40, .74), (-.40, .74))]], bev=.02)
# a hood over the top
loft("Armor", [[(-FW - .32, FH + .26, .60), (FW + .32, FH + .26, .60), (FW + .32, FH + .34, .60), (-FW - .32, FH + .34, .60)], [(-FW - .32, FH + .32, -.55), (FW + .32, FH + .32, -.55), (FW + .32, FH + .37, -.55), (-FW - .32, FH + .37, -.55)], [(-FW - .32, FH + .22, -.66), (FW + .32, FH + .22, -.66), (FW + .32, FH + .25, -.69), (-FW - .32, FH + .25, -.69)]], bev=.01)
with fine():
    [rod("Steel", (x, y*(FH + .15), -.27), (x, y*(FH + .15), -.33), .05, seg=6) for x in (-1.5, -.5, .5, 1.5) for y in both()]
    [rod("Steel", (x*(FW + .15), y, -.27), (x*(FW + .15), y, -.33), .05, seg=6) for x in both() for y in (-.5, .5)]

# THE LASER -------------------------------------------------------------------------------------------
# A cutter on a yoke: a long barrel with cooling rings, its pump behind. It fires to -Z.
prop("EonLaser", place="the middle of its barrel, 3 over the ground (buildLaser)")
prism("Frame", octo(.95, .95, .28), -3.0, -2.82, .03, "y")
with at(0, 0, .4):
    lathe("Armor", [(0, -2.84), (.62, -2.84), (.62, -2.66), (.44, -2.52), (.36, -2.2), (.36, -1.25), (.52, -1.08), (.52, -.92), (0, -.92)], 20)
    lathe("Steel", [(.37, -1.9), (.43, -1.86), (.43, -1.72), (.37, -1.68), (.3, -1.8), (.37, -1.9)], 20)
    for x in both():
        loft("Armor", [[(x*.30, -1.0, -.34), (x*.44, -1.0, -.34), (x*.44, -1.0, .34), (x*.30, -1.0, .34)], [(x*.72, -.74, -.32), (x*.86, -.74, -.32), (x*.86, -.74, .32), (x*.72, -.74, .32)], [(x*.74, .08, -.22), (x*.88, .08, -.22), (x*.88, .08, .22), (x*.74, .08, .22)], [(x*.76, .26, -.10), (x*.86, .26, -.10), (x*.86, .26, .10), (x*.76, .26, .10)]], bev=.025)
        rod("Steel", (x*.66, 0, 0), (x*.94, 0, 0), .15, seg=12, bev=.03)
lathe("Shell", [(0, -1.45), (.38, -1.45), (.56, -1.32), (.64, -1.12), (.66, -.3), (.66, .18), (.58, .30), (.50, .34), (.50, .62), (.56, .68), (.56, .80), (.48, .86), (.44, 1.06), (.50, 1.10), (.50, 1.14), (.36, 1.16), (.33, 1.06), (0, 1.02)], 24, "z")
for z in (.36, .46, .56): lathe("Steel", [(.50, z - .02), (.60, z - .018), (.60, z + .018), (.50, z + .02)], 24, "z", caps=False)
box("Armor", (.46, .30, 1.1), (0, .70, .45), bev=.05); box("Frame", (.30, .10, .9), (0, .88, .45), bev=.02)
for x in both(): hose("Rubber", [(x*.24, .1, 1.40), (x*.34, .0, 1.72), (x*.36, -.5, 1.78), (x*.28, -1.1, 1.3), (x*.2, -1.3, .82)], .075, 6, 4)
for x in both(): rod("Bronze", (x*.24, .1, 1.34), (x*.24, .1, 1.50), .11, seg=10, bev=.02)
with layer("Ember"):
    for x in both(): box("Glow", (.03, .07, .85), (x*.665, .12, .72), bev=0)
with fine():
    for i in range(10): a = rad(36*i); rod("Steel", (.46*sin(a), .46*cos(a), -1.10), (.46*sin(a), .46*cos(a), -1.15), .035, seg=6)
    for x in both(): [rod("Steel", (x*.72, -2.84, z), (x*.72, -2.77, z), .06, seg=6) for z in (-.72, .72)]
    for i in range(6): box("Shell", (.9, .05, .04), (0, .30, .55 + .11*i), bev=0)

# A MIRROR -------------------------------------------------------------------------------------------------
prop("EonMirror", place="gear.at, on the ground (buildMirror)")
lathe("Frame", [(0, 0), (1.0, 0), (1.0, .10), (.90, .18), (.62, .22), (.46, .36), (.40, .52), (0, .52)], 22)
lathe("Armor", [(.40, .50), (.34, .62), (.34, 1.42), (.44, 1.56), (.44, 1.70), (.30, 1.78), (0, 1.78)], 18)
lathe("Steel", [(.45, 1.58), (.50, 1.60), (.50, 1.66), (.45, 1.68), (.38, 1.63), (.45, 1.58)], 20)
# what turns it: a gear motor on the side, and its cable
box("Armor", (.46, .62, .44), (.50, .98, 0), bev=.05); rod("Steel", (.50, 1.28, 0), (.50, 1.44, 0), .17, seg=12, bev=.02)
hose("Rubber", [(.70, .84, .05), (.92, .74, .12), (1.0, .4, .2), (1.02, .08, .34)], .06, 6, 3)
with fine():
    for i in range(8): a = rad(45*i + 20); rod("Steel", (.80*sin(a), .14, .80*cos(a)), (.80*sin(a), .24, .80*cos(a)), .055, seg=6)
    for i in range(5): box("Armor", (.05, .5, .05), (.74, .98, -.16 + .08*i), bev=0)

prop("EonMirrorHead", swap=True, place="a Head (buildMirror), 2.7 by 2.3 by .44. The glass is the game's, on both sides of it")
# a yoke from below, and a cast frame round the glass
MW, MH = 1.15, .75
ring_ = lambda w, h, c: octo(w, h, c)
rows = [(MW + .18, MH + .18, .20, -.14), (MW + .20, MH + .20, .22, 0), (MW + .18, MH + .18, .20, .14), (MW + .02, MH + .02, .10, .22), (MW - .02, MH - .02, .08, .12), (MW - .02, MH - .02, .08, -.12), (MW + .02, MH + .02, .10, -.22)]
with at(0, .20, 0):
    loft("Armor", [[(x, y, z) for x, y in ring_(w, h, c)] for w, h, c, z in rows], ring=True)
    for x in both(): rod("Steel", (x*(MW + .10), 0, 0), (x*(MW + .20), 0, 0), .16, seg=12, bev=.02)
loft("Armor", [[(-.34, -1.15, -.16), (.34, -1.15, -.16), (.34, -1.15, .16), (-.34, -1.15, .16)], [(-.55, -.86, -.14), (.55, -.86, -.14), (.55, -.86, .14), (-.55, -.86, .14)], [(-.70, -.66, -.10), (.70, -.66, -.10), (.70, -.66, .10), (-.70, -.66, .10)]], bev=.03)
with fine():
    for z in both():
        with at(0, .20, 0): [rod("Steel", (x, y*(MH + .11), z*.18), (x, y*(MH + .11), z*.24), .04, seg=6) for x in (-.9, 0, .9) for y in both()]

# THE SHUTTERS ------------------------------------------------------------------------------------------------
prop("EonShutter", place="PlugMore.CORE_AT, the middle of the core (buildCore)")
LOW = -1.48                                                # the roof of the box
lathe("Armor", [(0, LOW - .02), (2.20, LOW - .02), (2.34, LOW + .06), (2.34, LOW + .20), (2.26, LOW + .27), (1.50, LOW + .27), (1.42, LOW + .20), (0, LOW + .20)], 40)
lathe("Steel", [(1.96, LOW + .26), (2.14, LOW + .26), (2.14, LOW + .31), (1.96, LOW + .31), (1.96, LOW + .26)], 40); lathe("Steel", [(1.60, LOW + .26), (1.78, LOW + .26), (1.78, LOW + .31), (1.60, LOW + .31), (1.60, LOW + .26)], 36)
# the lid: pressed, with a motor on it and four lifting eyes
lathe("Armor", [(0, 1.42), (1.45, 1.42), (1.50, 1.36), (2.24, 1.36), (2.32, 1.43), (2.32, 1.60), (2.20, 1.70), (1.3, 1.84), (.72, 1.88), (0, 1.88)], 40)
lathe("Frame", [(.70, 1.84), (.70, 2.06), (.62, 2.16), (.40, 2.20), (0, 2.20)], 20); lathe("Steel", [(.72, 1.94), (.76, 1.95), (.76, 2.02), (.72, 2.03)], 20, caps=False)
for i in range(4): a = rad(90*i + 45); hose("Steel", [(1.75*sin(a - .09), 1.74, 1.75*cos(a - .09)), (1.75*sin(a - .06), 1.92, 1.75*cos(a - .06)), (1.75*sin(a + .06), 1.92, 1.75*cos(a + .06)), (1.75*sin(a + .09), 1.74, 1.75*cos(a + .09))], .035, 6, 3)
# what holds the core: a stem from above and from below, each with three fingers
for s, y in ((1, 1.42), (-1, LOW + .2)):
    rod("Steel", (0, y, 0), (0, s*1.02, 0), .20, .15, seg=12); lathe("Frame", [(0, s*.98), (.40, s*.98), (.44, s*1.05), (.30, s*1.14), (0, s*1.14)], 16)
    for i in range(3): a = rad(120*i + (60 if s < 0 else 0)); hose("Steel", [(.34*sin(a), s*1.04, .34*cos(a)), (.74*sin(a), s*.78, .74*cos(a)), (.95*sin(a), s*.30, .95*cos(a))], .05, 6, 3)
for i in range(4): a = rad(90*i + 20); hose("Rubber", [(1.15*sin(a), LOW + .22, 1.15*cos(a)), (.9*sin(a), LOW + .46, .9*cos(a)), (.45*sin(a), LOW + .42, .45*cos(a)), (.17*sin(a), LOW + .55, .17*cos(a))], .06, 6, 3)
with fine():
    for i in range(20): a = rad(18*i); rod("Steel", (2.26*sin(a), LOW + .2, 2.26*cos(a)), (2.26*sin(a), LOW + .27, 2.26*cos(a)), .045, seg=6); rod("Steel", (2.08*sin(a), 1.68, 2.08*cos(a)), (2.08*sin(a), 1.755, 2.08*cos(a)), .045, seg=6)

prop("EonShutterPlate", swap=True, place="a Shut (buildCore), one ninth of a shutter: 1.24 by 2.7 by .24, the outside to -Z")
# bent, so that nine of them are round
def bent(x, z): a = x/2.05; return ((2.05 - z)*sin(a), .12 - (2.05 - (2.05 - z)*cos(a)) + .0)
def slab(mat, x0, x1, y0, y1, z0, z1, bev, n=5):
    xs = [x0 + (x1 - x0)*i/n for i in range(n + 1)]
    f = lambda x, d: (2.05 + d, x)
    out = lambda x, d: ((2.05 + d)*sin(x/2.05), 2.05 - (2.05 + d)*cos(x/2.05) - .02)
    line = [out(x, z1) for x in xs] + [out(x, z0) for x in reversed(xs)]
    loft(mat, [[(px, y, pz) for px, pz in line] for y in (y0, y1)], bev=bev)
slab("Armor", -.62, .62, -1.35, 1.35, -.10, 0, .012)
for y in (-1.20, 1.20): slab("Armor", -.62, .62, y - .13, y + .13, -.02, .055, .012)
for x in (-.50, .50): slab("Armor", x - .10, x + .10, -1.1, 1.1, -.02, .045, .012, 1)
with fine():
    [slab("Frame", -.34, .34, y - .04, y + .04, -.02, .02, 0) for y in (-.5, -.3, -.1, .1, .3, .5)]
    for x in both(): [rod("Steel", ((2.05 + .03)*sin(x*.5/2.05), y, 2.05 - (2.05 + .03)*cos(x*.5/2.05)), ((2.05 + .09)*sin(x*.5/2.05), y, 2.05 - (2.05 + .09)*cos(x*.5/2.05) - .02), .04, seg=6) for y in (-1.2, -.9, 0, .9, 1.2)]

WORDS = '''words = [("EON", left("EonLaser", -.67, -.16, -.3), .2, (.42, .40, .34)), ("LASER  CLASS 4", left("EonLaser", -.67, -.42, -.15), .11, (.45, .07, .035)), ("LASER  CLASS 4", side("EonLaser", .67, -.42, -.15), .11, (.45, .07, .035)), ("AMPERES", front("EonMeter", 0, FH + .15, -.31), .13, (.42, .40, .34))]
'''
a, b = TAIL.index("    pale = (.42"), TAIL.index("    words = [w for w in words")
TAIL = TAIL[:a] + "    " + WORDS + TAIL[b:]
a = TAIL.index("weight=dict("); TAIL = TAIL[:a] + "weight=dict(EonHandle_Body=1.5, EonMeter_Body=1.3, EonShutterPlate_Body=1.4, EonBreaker_Body=1.3)" + TAIL[TAIL.index("))", a) + 1:]
TAIL = TAIL.replace('"Eon", SIZE', '"EonLocks", SIZE').replace('atlas="Eon"', 'atlas="EonLocks"').replace('"eon.glb"', '"eonlocks.glb"')
exec(compile(TAIL, KIT, "exec"))
