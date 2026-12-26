"""Everything small that flies or shoots: EON's drones, what they carry, the gun on the roof,
the gun on a walker's shoulder, the sidearm and the shotgun. One baked picture set (Air).

Run: tools/blender.sh -b -P assets/air/build_air.py -- <outdir> [norender] [draft] [only=AirGun,AirMagnet] [spp=48] [size=2048]
     cage: tried for the stepped lines on the lids, not looked at yet
     parts: only parts.json, for the tests
     draft: no bake and no files, only small pictures, to look at the shapes

Writes air.glb, parts.json, textures/ and renders/. The shapes are drawn with forms.py, the
surface comes from assets/kit/bake.py. A drone's origin is the middle of its Body part
(server/Hazards.luau makeDrone), a gun's the middle of its grip (shared/ItemKinds.luau).
FIT is where the rotors and claws go: src/shared/DroneLook.luau has the same numbers, and
tests_pure/air_models.spec.luau compares the two.
"""
import bpy, json, math, os, random, sys
from mathutils import Matrix, Vector
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.dirname(HERE), os.path.join(os.path.dirname(HERE), "kit")]
import bake, compat
from forms import *
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(ARGS[0]) if ARGS else HERE
opt = lambda k, d: next((a[len(k) + 1:] for a in ARGS if a.startswith(k + "=")), d)
DRAFT = "draft" in ARGS; NAME = opt("name", "Air"); SPP = int(opt("spp", 20 if DRAFT else 64)); SIZE = int(opt("size", 2048)); ONLY = opt("only", None) and opt("only", "").split(",")
bpy.ops.wm.read_factory_settings(use_empty=True)

LOOK = dict(
    Armor=bake.paint((.098, .108, .090), wear=.38, dirt=.55, rough=.52), Plate=bake.paint((.175, .180, .165), wear=.42, dirt=.6, rough=.55),
    Dark=bake.paint((.026, .028, .031), wear=.30, dirt=.45, rough=.46, metal=.3), Grey=bake.paint((.225, .245, .262), wear=.34, dirt=.6, rough=.5),
    Red=bake.paint((.26, .035, .022), wear=.5, dirt=.6, rough=.5), Hazard=bake.hazard(.16), Olive=bake.paint((.135, .150, .098), wear=.45, dirt=.65, rough=.6),
    Steel=bake.steel((.42, .42, .43), rough=.34, rust=.08), Copper=bake.steel((.56, .24, .10), rough=.36, rust=0), Brass=bake.steel((.60, .42, .17), rough=.30, rust=0, dirt=.3),
    Rubber=bake.rubber(), Carbon=bake.paint((.018, .018, .020), wear=.12, dirt=.4, rough=.38, rust=0),
    Blued=bake.paint((.052, .055, .061), wear=.36, dirt=.3, rough=.36, metal=.65, under=(.44, .44, .45), rust=.04, bump=.25), Polymer=bake.rubber((.030, .031, .033), rough=.62, dirt=.4, bump=.9),
    Hull=bake.paint((.33, .052, .034), wear=.16, dirt=.35, rough=.42, rust=0), Gap=bake.paint((.006, .006, .007), wear=0, dirt=.2, rough=.8, rust=0), Tip=bake.paint((.50, .30, .02), wear=.3, dirt=.4, rust=0), Glass=bake.paint((.008, .018, .026), wear=0, dirt=.12, rough=.07, rust=0, bump=0))
GLOW = dict(Glow=((1, .03, .012), [255, 40, 25]), Pale=((.45, .72, 1), [190, 225, 255]), Lamp=((1, .03, .012), [255, 40, 25]), Sight=((.10, 1, .30), [110, 255, 150]))
Q = [(1, 1), (1, -1), (-1, -1), (-1, 1)]
# (x, y, z, how large, which way it turns). A fan's or a rotor's own size is for 1.
FIT = dict(
    AirGun=[("AirRotor", sx * .88, .285, sz * .88, 1.28, sx * sz) for sx, sz in Q],
    AirMagnet=[("AirRotor", sx * .94, .265, sz * .94, 1.16, sx * sz) for sx, sz in Q],
    AirRam=[("AirRotor", sx * .66, .195, z, .96, s) for sx, z, s in ((1, -.30, 1), (-1, -.30, -1), (1, .78, -1), (-1, .78, 1))],
    AirBombs=[("AirRotor", math.sin(math.radians(a)) * 1.03, .21, math.cos(math.radians(a)) * 1.03, .98, (-1) ** i) for i, a in enumerate(range(0, 360, 60))],
    AirBomber=[("AirFan", s * .80, .02, .10, 1.0, s) for s in (1, -1)],
    AirSpy=[("AirFan", s * .87, .10, .10, 1.06, s) for s in (1, -1)])
CLAW = dict(at=.40, high=-.13)       # the claws' hinges: how far out, and how high

def arm(a, b, w0, w1, h0, h1, mat="Armor", mid=None, seg=8, e=3.2):
    """A boom to a rotor, with its cable along it."""
    a, b = V(a), V(b); m = V(mid) if mid else a.lerp(b, .5) + V((0, .03, 0))
    sweep(mat, [a, m, b], [(w0, h0), ((w0 + w1) * .46, (h0 + h1) * .46), (w1, h1)], seg, e, 2)
    with high(): hose("Rubber", [a + V((0, h0 * .9, 0)), m + V((0, (h0 + h1) * .46, 0)), b + V((0, h1 * .9, 0))], .014, 6, 4)
def motor(x, y, z, r=.10, tall=.13):
    """Its foot is at y. The rotor's hub sits right on it."""
    lathe("Dark", [(-.035, r * .55), (tall * .22, r), (tall * .30, r * .90), (tall * .74, r * .90), (tall, r * .66)], (x, y, z), seg=10)
    with high():
        for i in range(12): t = i / 12 * math.tau; box("Copper" if i % 2 else "Gap", (r * .20, tall * .36, .012), (x + math.sin(t) * r * .90, y + tall * .50, z + math.cos(t) * r * .90), (0, math.degrees(t), 0))

# DRONES ==================================================================================

# The one with a gun: a flat armoured body, and under its chin a gun that turns.
start("AirGun", 1.6, note="Guns behind the car (Sortie.luau), the guards of a nest (Nest.luau). Gun turns about (0, -.36, -.30).", hinge=dict(Gun=[0, -.36, -.30]))
k = Skin([(-1.16, -.09, .07, .035, .035, 2.4), (-1.02, -.07, .21, .10, .09, 2.8), (-.70, -.02, .335, .20, .15, 3.2), (-.15, 0, .40, .265, .18, 3.4), (.45, .02, .37, .25, .175, 3.4), (.90, .05, .27, .18, .12, 3.), (1.12, .07, .17, .10, .07, 2.6)])
body("Dark", k, 9, 14)
with both():
    shell("Armor", k, -1.158, -.36, 9, 88, .035, .06, 5, 4); shell("Armor", k, -.33, .50, 9, 72, .035, .06, 5, 4); shell("Armor", k, .53, 1.06, 9, 88, .030, .05, 4, 4)
    shell("Armor", k, -1.155, -.55, -84, -9, .032, .05, 4, 4); shell("Plate", k, -.10, .82, -84, -9, .030, .05, 5, 4)
    hatch(k, -.20, .34, 20, 52, off=.035, n=4, m=4); hatch(k, .62, .92, 24, 60, "Plate", off=.030, n=3, m=3)
    bolts([k.on(z, a, .035) for z, a in ((-.42, 16), (-.42, 60), (-1.0, 30), (.44, 16), (.44, 60), (.58, 16), (.98, 40))], (1, .7, 0), .017)
    with high():
        for i in range(5): shell("Gap", k, .60 + i * .055, .628 + i * .055, -60, -14, .034, .01, 1, 3)
with layer("Glow"), both(): shell("Glow", k, -1.15, -.66, -5, 7, .012, .02, 6, 1)
box("Dark", (.34, .10, .72), (0, .285, .14), bev=.035, seg=2, top=(.72, .86))                                # the spine, with its fins
for i in range(6): box("Dark", (.30, .085, .022), (0, .355, -.06 + i * .075), top=(.7, 1))
sweep("Dark", [(0, .20, -.42), (0, .30, -.36), (0, .33, -.24)], [(.13, .03), (.12, .055), (.10, .04)], 8, 3.5, 2)
with high(): box("Gap", (.17, .055, .03), (0, .285, -.405), (-32, 0, 0))
with both():
    for sz, z in ((-1, -.34), (1, .52)):
        arm((.30, .04, z), (.88, .10, sz * .88), .115, .062, .068, .048, mid=(.60, .085, z + sz * .14)); motor(.88, .11, sz * .88, .108, .14)
        rod("Steel", (.36, -.10, z + sz * .02), (.66, .055, sz * .66), .020, seg=6)
        sweep("Dark", [(.84, .08, sz * .84), (.92, -.26, sz * .91), (.96, -.72, sz * .96)], [(.034, .05), (.024, .036), (.018, .024)], 6, 3, 2); lathe("Rubber", [(0, .034), (.03, .046), (.10, .030)], (.96, -.80, sz * .96), seg=8)
rod("Dark", (.13, .24, .86), (.16, .62, .98), .012, .006, seg=5); rod("Dark", (-.13, .24, .86), (-.13, .50, .93), .016, .012, seg=5)
hose("Rubber", [(.26, -.06, -.62), (.31, -.21, -.55), (.23, -.30, -.42), (.15, -.29, -.32)], .022)
lathe("Steel", [(0, .19), (.05, .19)], (0, -.235, -.30), seg=18); lathe("Dark", [(0, .215), (.07, .235), (.13, .20)], (0, -.23, -.30), seg=18)
with layer("Glow"): lathe("Glow", [(0, .028), (.012, .024)], (0, .075, 1.105), (0, 0, 1), seg=8)
with layer("Gun"), place((0, -.36, -.30)):
    lathe("Dark", [(0, .13), (.07, .17), (.11, .17)], (0, .02, 0), seg=16)
    with both(): plate("Dark", rounded([(-.13, .10), (.13, .10), (.10, -.15), (.05, -.20), (-.05, -.20), (-.10, -.15)], .04), .035, at=.142, bev=.008); lathe("Steel", [(0, .055), (.05, .055), (.06, .04)], (.12, -.11, 0), (1, 0, 0), seg=10)
    g = Skin([(-.34, -.11, .075, .065, .065, 4), (-.30, -.11, .095, .09, .085, 4), (.20, -.11, .10, .095, .10, 4), (.34, -.12, .085, .07, .08, 4)]); body("Armor", g, 5, 12)
    lathe("Dark", [(0, .062), (.10, .068), (.38, .062), (.42, .045)], (0, -.11, -.32), (0, 0, -1), seg=14)              # the jacket
    lathe("Steel", [(0, .036), (.34, .030)], (0, -.11, -.70), (0, 0, -1), seg=10); tube("Dark", (0, -.11, -.98), (0, -.11, -1.16), .054, .024, 12, .01)
    with high():
        for i in range(4):
            for j in range(7): t = j / 7 * math.tau + i * .45; p = (math.sin(t) * .065, -.11 + math.cos(t) * .065, -.40 - i * .075); lathe("Gap", [(-.01, .016), (.006, .016)], p, (math.sin(t), math.cos(t), 0), seg=8)
        for i in range(2):
            for s in (-1, 1): box("Gap", (.02, .05, .03), (s * .052, -.11, -1.04 - i * .055))
    # what it sees with, at its right, and its rounds at its left
    s = Skin([(-.24, -.05, .055, .055, .055, 3), (-.20, -.05, .066, .066, .066, 3), (.10, -.05, .06, .06, .06, 3), (.16, -.05, .035, .035, .035, 3)], .205); body("Plate", s, 4, 10)
    lathe("Glass", [(0, .040), (.008, .030)], (.205, -.05, -.238), (0, 0, -1), seg=12); rod("Dark", (.10, -.06, -.02), (.18, -.05, -.02), .03, seg=8)
    lathe("Armor", [(0, .13), (.02, .155), (.16, .155), (.18, .13)], (-.17, -.12, .13), (-1, 0, 0), seg=18); lathe("Dark", [(0, .05), (.03, .04)], (-.345, -.12, .13), (-1, 0, 0), seg=10)
    sweep("Steel", [(-.25, .035, .10), (-.25, .06, .0), (-.19, .03, -.08), (-.08, -.05, -.10)], (.050, .018), 6, 5, 3)
    with high():
        for i in range(8): t = i / 8 * math.tau; box("Gap", (.02, .012, .07), (-.352, -.12 + math.sin(t) * .10, .13 + math.cos(t) * .10), (-math.degrees(t), 0, 0))
        for i in range(6): box("Gap", (.105, .02, .008), (-.25 + i * .004, .062 - i * .004, .06 - i * .026), (20, 0, 0))
    lathe("Glow", [(0, .012), (.006, .010)], (.205, .016, -.20), (0, 1, 0), seg=6) if False else None

# The one that clings: a carapace like a tick's, and between its claws a charge on a magnet.
start("AirMagnet", 1.6, note="Lands on the car, blinks and goes off (Sortie.luau, Swarm). Fuse is the ring of lamps on its charge.")
k = Skin([(-.74, .07, .16, .06, .05, 2.2), (-.60, .08, .34, .16, .09, 2.3), (-.25, .09, .47, .255, .13, 2.4), (.15, .09, .47, .265, .13, 2.4), (.52, .08, .36, .19, .10, 2.3), (.74, .07, .18, .08, .05, 2.2)])
body("Dark", k, 9, 16)
with both():
    shell("Armor", k, -.71, -.34, 12, 89, .035, .055, 4, 5); shell("Armor", k, -.38, .06, 6, 86, .060, .07, 4, 6); shell("Armor", k, .02, .42, 6, 86, .042, .06, 4, 6); shell("Armor", k, .38, .71, 12, 89, .026, .05, 4, 5)
    hatch(k, -.28, -.04, 24, 62, "Plate", off=.060, n=3, m=4)
    bolts([k.on(z, a, .06 if z < 0 else .042) for z, a in ((-.33, 20), (-.33, 70), (.10, 20), (.10, 70), (.36, 20), (.36, 70))], (1, 1, 0), .017)
    with high():
        for i in range(4): shell("Gap", k, .12 + i * .06, .145 + i * .06, 34, 60, .046, .01, 1, 3)
with layer("Glow"), both(): shell("Glow", k, -.725, -.40, 0, 9, .012, .02, 5, 1)
sweep("Dark", [(0, .32, -.36), (0, .375, -.1), (0, .37, .2), (0, .27, .50)], [(.03, .02), (.055, .035), (.055, .035), (.03, .02)], 8, 3, 3)
with both():
    for sz in (-1, 1):
        arm((.38, .10, sz * .26), (.94, .10, sz * .94), .10, .055, .06, .045, mid=(.70, .20, sz * .50)); motor(.94, .10, sz * .94, .100, .13)
        rod("Steel", (.42, .0, sz * .34), (.70, .125, sz * .60), .018, seg=6)
# underneath
lathe("Dark", [(0, .40), (.06, .44), (.12, .40)], (0, -.12, 0), seg=20); lathe("Steel", [(0, .33), (.03, .35), (.07, .35)], (0, -.18, 0), seg=20); lathe("Copper", [(0, .27), (.02, .29), (.055, .29), (.07, .27)], (0, -.24, 0), seg=20)
for i in range(4):
    with place((0, 0, 0), (0, 45 + i * 90, 0)):
        with both(): box("Dark", (.035, .12, .13), (.062, CLAW["high"] - .01, -CLAW["at"]), bev=.012)
        rod("Steel", (-.095, CLAW["high"], -CLAW["at"]), (.095, CLAW["high"], -CLAW["at"]), .024, seg=8)
hose("Rubber", [(.20, .0, .55), (.26, -.16, .50), (.20, -.25, .30), (.12, -.22, .2)], .022); hose("Rubber", [(-.20, .0, .55), (-.24, -.14, .52), (-.22, -.24, .32), (-.10, -.22, .2)], .018)
with layer("Charge"):
    lathe("Red", [(-.02, .20), (0, .235), (.07, .245), (.07, .245), (.12, .245), (.24, .245), (.28, .22)], (0, -.52, 0), seg=20); lathe("Dark", [(0, .262), (.06, .262)], (0, -.40, 0), seg=20)
    lathe("Dark", [(0, .12), (.03, .155), (.07, .155)], (0, -.585, 0), seg=16)
    for i in range(3):
        with place((0, 0, 0), (0, i * 120 + 20, 0)): box("Steel", (.06, .30, .025), (0, -.40, -.262), bev=.008)
    with high():
        for i in range(12): t = i / 12 * math.tau; box("Hazard", (.128, .055, .01), (math.sin(t) * .243, -.478, math.cos(t) * .243), (0, math.degrees(t), 0))
        for i in range(6): t = i / 6 * math.tau; rod("Steel", (math.sin(t) * .125, -.592, math.cos(t) * .125), (math.sin(t) * .125, -.57, math.cos(t) * .125), .016, seg=6)
with layer("Fuse"):
    for i in range(6):
        with place((0, 0, 0), (0, i * 60, 0)): box("Lamp", (.09, .022, .012), (0, -.370, -.262))

# One claw, from its hinge: it hangs, and grips towards +Z.
start("AirClaw", 1.6, note="Four of them on AirMagnet. The hinge is the origin.")
lathe("Dark", [(0, .045), (.09, .045)], (-.045, 0, 0), (1, 0, 0), seg=10)
sweep("Armor", [(0, 0, 0), (0, -.10, -.17), (0, -.26, -.23)], [(.036, .045), (.046, .062), (.034, .042)], 8, 4, 3, up=(0, .3, -1)); lathe("Steel", [(0, .034), (.10, .034)], (-.05, -.26, -.23), (1, 0, 0), seg=8)
sweep("Dark", [(0, -.24, -.225), (0, -.42, -.20), (0, -.55, -.10)], [(.026, .036), (.030, .042), (.020, .022)], 8, 4, 3, up=(0, .3, -1))
sweep("Steel", [(0, -.53, -.12), (0, -.60, -.05), (0, -.625, .03)], [(.022, .022), (.015, .016), (.004, .004)], 6, 2, 2, up=(0, 0, -1)); rod("Steel", (.0, -.02, .055), (.0, -.20, -.155), .014, seg=6)
box("Rubber", (.055, .10, .02), (0, -.44, -.155), (-14, 0, 0), bev=.006)

# The one that drops charges: six rotors in a guard, and a rack of four.
start("AirBombs", 1.6, note="Flies above the car and drops AirCharge (Sortie.luau, Bombs).")
k = Skin([(-.62, .05, .20, .07, .09, 4), (-.54, .05, .29, .12, .12, 5), (-.2, .06, .33, .17, .13, 5), (.35, .06, .33, .17, .13, 5), (.55, .05, .29, .12, .12, 5), (.63, .05, .22, .08, .09, 4)])
body("Dark", k, 7, 14)
with both():
    shell("Plate", k, -.60, -.13, 8, 88, .028, .05, 3, 5); shell("Plate", k, -.10, .40, 8, 88, .028, .05, 3, 5); shell("Plate", k, .43, .60, 8, 88, .024, .04, 2, 5)
    hatch(k, -.04, .32, 62, 84, "Armor", off=.028, n=3, m=3); bolts([k.on(z, a, .028) for z, a in ((-.16, 25), (-.16, 70), (.37, 25), (.37, 60), (-.5, 45))], (1, 1, 0), .016)
    with high():
        for i in range(5): shell("Gap", k, .0 + i * .06, .028 + i * .06, 14, 40, .032, .01, 1, 3)
with layer("Glow"): box("Glow", (.36, .034, .02), (0, .055, -.628))
box("Dark", (.44, .035, .05), (0, .095, -.625), bev=.01); box("Dark", (.44, .035, .05), (0, .015, -.625), bev=.01)
rim = [V((math.sin(math.radians(a)) * 1.03, .045, math.cos(math.radians(a)) * 1.03)) for a in range(0, 360, 60)]
for i, p in enumerate(rim):
    q = p.normalized(); start_ = V((q.x * .26, .05, q.z * .48)); arm(start_, p, .062, .042, .042, .034, "Dark", mid=start_.lerp(p, .5)); motor(p.x, .06, p.z, .088, .115)
    a, b = p, rim[(i + 1) % 6]; w = (b - a).normalized(); rod("Armor", a + w * .05, b - w * .05, .026, seg=8); m = (a + b) / 2
    with high(): box("Hazard" if i in (2, 5) else "Dark", (.30, .06, .06), m, (0, 90 - math.degrees(math.atan2(w.x, w.z)) + 90 + 90, 0)) if False else None
    lathe("Rubber", [(0, .03), (.05, .042), (.09, .03)], (p.x, -.04, p.z), seg=8)
with both():
    box("Steel", (.035, .055, .98), (.115, -.115, .02), bev=.008); box("Steel", (.035, .055, .98), (.345, -.115, .02), bev=.008)
    for z in (-.36, .40): box("Dark", (.44, .05, .05), (.115, -.09, z), bev=.01); hose("Rubber", [(.40, -.10, z), (.44, -.02, z * .8), (.34, .06, z * .6)], .016, 5, 3)
def charge(seg=16, fins=True):
    lathe("Red", [(-.24, .06), (-.21, .135), (-.15, .175), (.08, .180), (.13, .155)], seg=seg); lathe("Steel", [(-.29, .022), (-.27, .05), (-.23, .062)], seg=10); lathe("Dark", [(.12, .158), (.17, .10), (.29, .075)], seg=10 if seg > 12 else 8)
    if fins:
        for i in range(4):
            with place((0, 0, 0), (0, 45 + i * 90, 0)): plate("Dark", [(-.03, .10), (-.165, .17), (-.165, .30), (-.05, .30)], .014)
with both():
    for z in (-.19, .24):
        with place((.23, -.41, z)): charge(12, False); lathe("Steel", [(0, .030), (.09, .030)], (0, .22, 0), seg=8)

# A charge on its way down, its nose below.
start("AirCharge", 2.2, note="Falls from AirBombs to the red ring on the road (client/AirFigure.luau).")
charge(18)
tube("Dark", (0, .22, 0), (0, .30, 0), .175, .160, 18)
with high():
    for i in range(10): t = i / 10 * math.tau; box("Hazard", (.114, .05, .01), (math.sin(t) * .178, .02, math.cos(t) * .178), (0, math.degrees(t), 0))
with layer("Fuse"): lathe("Lamp", [(0, .176), (0, .1835), (.022, .1835), (.022, .176)], (0, .065, 0), seg=18, ring=True)

# The small one that comes in swarms and rams: a dart with its warhead in front.
start("AirRam", 1.8, note="Dives at the car (Sortie.luau, Ram). Also what a drone is that nobody gave a look.")
k = Skin([(-1.02, -.02, .115, .115, .115, 2), (-.80, -.01, .165, .155, .150, 2.2), (-.30, .0, .195, .185, .165, 2.5), (.35, .01, .185, .185, .160, 2.6), (.95, .03, .125, .125, .110, 2.4), (1.26, .045, .065, .065, .06, 2)])
body("Dark", k, 9, 14)
with both(): shell("Armor", k, -.98, -.50, 14, 89, .020, .04, 4, 4); shell("Armor", k, -.98, -.42, -88, -9, .020, .04, 4, 4); shell("Armor", k, -.38, .36, -88, -9, .020, .04, 5, 4); shell("Armor", k, .40, 1.20, 12, 89, .018, .04, 5, 4); shell("Armor", k, .40, 1.15, -88, -9, .018, .04, 5, 4)
with layer("Glow"), both(): shell("Glow", k, -1.0, -.56, -5, 10, .008, .02, 4, 1)
lathe("Red", [(0, .118), (.12, .108), (.27, .060), (.30, .034)], (0, -.02, -1.0), (0, 0, -1), seg=16); lathe("Steel", [(0, .036), (.05, .030), (.055, .016), (.21, .013)], (0, -.02, -1.29), (0, 0, -1), seg=8)
lathe("Dark", [(0, .126), (.03, .126)], (0, -.02, -1.01), (0, 0, 1), seg=16)
box("Rubber", (.27, .13, .66), (0, .20, -.02), bev=.04, seg=2, top=(.82, .92))                                # its battery, strapped on
for z in (-.22, .17): sweep("Plate", [(.205, .10, z), (.155, .262, z), (0, .280, z), (-.155, .262, z), (-.205, .10, z)], (.010, .034), 4, 8, 2, up=(0, 0, 1), turn=.5)
hose("Rubber", [(.05, .23, .30), (.06, .26, .42), (.03, .20, .52)], .018)
with both():
    for sz, z in ((-1, -.30), (1, .78)):
        z0 = .02 if sz < 0 else .44
        sweep("Armor", [(.14, .02, z0), (.40, .045, (z0 + z) / 2 + .02), (.66, .055, z)], [(.10, .030), (.07, .026), (.05, .024)], 8, 3, 3); motor(.66, .06, z, .076, .10)
    with place((0, 0, 0), (0, 0, -34)): plate("Dark", rounded([(.90, .08), (1.30, .44), (1.51, .44), (1.30, .06)], .02), .022, bev=.007)
    bolts([k.on(z, a, .020) for z, a in ((-.55, 40), (-.47, -40), (.30, -30), (.46, 40), (1.05, 40))], (1, .3, 0), .014)
rod("Dark", (0, .16, .98), (0, .44, 1.12), .008, .004, seg=5)

# The bomber: one wing, two fans in it to stand still on, and its bomb.
start("AirBomber", 1.7, note="Drones.luau makes it 1.7 as large. Bomb is what counts double.")
k = Skin([(-1.30, -.02, .08, .03, .03, 2.2), (-1.14, -.02, .22, .09, .07, 2.4), (-.75, .01, .34, .20, .12, 2.6), (-.10, .04, .40, .28, .14, 2.8), (.55, .06, .37, .25, .13, 3), (.98, .07, .27, .16, .10, 3.4), (1.20, .07, .20, .10, .08, 4)])
body("Dark", k, 10, 16)
holes = [turned([(-.5, .405), (.5, .405)], (s * .80, 0, .10), seg=28) for s in (1, -1)]
W = [(0, .0, -.62, 1.00, .14), (.34, .0, -.56, .92, .125), (.82, .01, -.44, .80, .105), (1.24, .03, -.02, .86, .05), (1.53, .05, .36, .84, .020)]
wing("Armor", [(-x, *r) for x, *r in W[:0:-1]] + W, cutters=holes)
with both():
    shell("Armor", k, -1.26, -.50, 8, 89, .026, .05, 6, 5); shell("Armor", k, .24, 1.12, 8, 89, .026, .05, 5, 5); shell("Plate", k, -1.24, -.66, -86, -8, .022, .04, 4, 4)
    hatch(k, .34, .72, 34, 74, "Plate", off=.026, n=3, m=4); hatch(k, -.92, -.66, 30, 66, "Plate", off=.026, n=3, m=3)
    with place((.80, 0, .10)):
        lathe("Dark", [(-.12, .375), (-.12, .425), (.10, .435), (.125, .415), (.11, .375)], seg=28, ring=True); lathe("Dark", [(-.10, .085), (-.05, .10), (-.02, .10)], seg=12)
        for i in range(3):
            with place((0, 0, 0), (0, i * 120 + 30, 0)): box("Dark", (.03, .06, .32), (0, -.075, -.23), bev=.008)
        with high():
            for i in range(9): t = i / 9 * math.tau; rod("Steel", (math.sin(t) * .418, .10, math.cos(t) * .418), (math.sin(t) * .418, .124, math.cos(t) * .418), .014, seg=6)
    with place((1.18, .03, .52), (0, 0, -24)): plate("Armor", rounded([(-.16, -.02), (.12, .46), (.36, .46), (.34, -.02)], .03), .032, bev=.011); box("Dark", (.05, .07, .5), (0, .0, .09), bev=.015)
    with high():
        for x0, x1 in ((.44, .78), (.84, 1.20)): box("Gap", (x1 - x0, .012, .013), ((x0 + x1) / 2, .055, .66 if x0 < .8 else .69), (6, 0, 0))
        for x in (.44, .81, 1.20): box("Gap", (.012, .012, .15), (x, .045, .74), (6, 0, 0))
    box("Dark", (.06, .15, .16), (.16, -.17, -.32), (0, 0, 10), bev=.015); box("Dark", (.06, .15, .16), (.16, -.17, .36), (0, 0, 10), bev=.015)          # what holds the bomb
with layer("Glow"), both(): shell("Glow", k, -1.27, -.70, -6, 6, .010, .02, 6, 1)
sweep("Dark", [(0, .24, -.55), (0, .345, -.34), (0, .36, .0), (0, .30, .34)], [(.15, .05), (.165, .085), (.13, .07), (.05, .03)], 10, 3.4, 3)
with high(): box("Gap", (.25, .10, .03), (0, .30, -.50), (-38, 0, 0))
tube("Steel", (0, .075, 1.10), (0, .075, 1.27), .125, .10, 16, .012); lathe("Gap", [(0, .102), (.01, .102)], (0, .075, 1.16), (0, 0, 1), seg=16); rod("Dark", (.0, .33, .30), (0, .58, .42), .010, .005, seg=5)
with layer("Bomb"), place((0, -.52, 0)):
    lathe("Red", [(-.45, .235), (-.40, .258), (.22, .258), (.40, .20), (.56, .115)], axis=(0, 0, 1), seg=20)
    lathe("Dark", [(-.775, .045), (-.73, .10), (-.60, .19), (-.46, .243), (-.44, .243)], axis=(0, 0, 1), seg=20); lathe("Steel", [(-.41, .268), (-.35, .268)], axis=(0, 0, 1), seg=20); lathe("Steel", [(.10, .268), (.16, .268)], axis=(0, 0, 1), seg=20)
    lathe("Dark", [(.54, .12), (.775, .085)], axis=(0, 0, 1), seg=12)
    for i in range(4):
        with place((0, 0, 0), (0, 0, 45 + 90 * i)): plate("Dark", [(.40, .17), (.62, .414), (.77, .414), (.77, .07), (.52, .10)], .02)
    with high():
        for i in range(12): t = i / 12 * math.tau; box("Hazard", (.137, .012, .10), (math.sin(t) * .256, math.cos(t) * .256, -.22), (0, 0, -math.degrees(t)))

# The spy: a ball full of lenses under a small hull, between two fans in rings.
start("AirSpy", 1.7, note="Glow is the ring round its lens: the colour of its beam (Drones.luau).")
k = Skin([(-.62, .06, .10, .10, .09, 2.2), (-.46, .07, .19, .20, .16, 2.4), (-.10, .09, .235, .27, .21, 2.6), (.30, .10, .20, .24, .18, 2.6), (.72, .13, .10, .11, .09, 2.4), (1.22, .16, .045, .05, .045, 2.2)])
body("Dark", k, 9, 14)
with both(): shell("Grey", k, -.58, -.06, 10, 89, .024, .045, 4, 5); shell("Grey", k, -.02, .62, 10, 89, .024, .045, 5, 5); shell("Grey", k, .02, 1.16, -88, -10, .018, .04, 6, 4); hatch(k, .06, .40, 24, 62, off=.024, mat="Plate", n=3, m=4); hatch(k, -.40, -.14, 30, 64, off=.024, mat="Grey", n=3, m=4)
lathe("Grey", [(0, .125), (.05, .128), (.11, .10), (.15, .05), (.16, 0)], (0, .355, -.02), seg=16); lathe("Dark", [(0, .14), (.03, .14)], (0, .335, -.02), seg=16)
for x, z, h in ((.07, .30, .26), (-.07, .36, .34)): rod("Dark", (x, .28, z), (x * 1.6, .32 + h, z + .06), .009, .005, seg=5)
with both():
    wing("Grey", [(.14, .10, -.16, .34, .045), (.32, .10, -.12, .30, .036), (.47, .10, -.08, .26, .028)])
    with place((.87, .10, .10)):
        lathe("Grey", [(-.13, .425), (-.09, .455), (.05, .475), (.11, .460), (.125, .435), (.09, .405), (-.10, .400)], seg=28, ring=True); lathe("Dark", [(-.10, .06), (-.04, .085), (-.015, .085)], seg=10)
        for i in range(4):
            with place((0, 0, 0), (0, i * 90 + 45, 0)): box("Dark", (.022, .045, .35), (0, -.065, -.24), bev=.006)
        with high(): lathe("Gap", [(0, .460), (0, .484), (.014, .484), (.014, .460)], (0, .035, 0), seg=84, ring=True)
    with place((.04, .17, 1.06), (0, 0, -52)): plate("Grey", rounded([(-.10, .0), (.06, .36), (.20, .36), (.15, .0)], .02), .018, bev=.006)
    plate("Dark", rounded([(-.80, -.02), (-.66, .06), (-.42, .10), (-.42, -.03), (-.62, -.10), (-.74, -.22), (-.84, -.18)], .03), .036, at=.262, bev=.01); lathe("Steel", [(0, .05), (.03, .05), (.04, .035)], (.262, -.10, -.735), (1, 0, 0), seg=10)
box("Dark", (.52, .07, .14), (0, .02, -.50), bev=.02)
with place((0, -.10, -.735)):
    lathe("Dark", [(math.sin(math.radians(a)) * .245, math.cos(math.radians(a)) * .245) for a in range(-90, 61, 15)], axis=(0, 0, -1), seg=20)
    lathe("Grey", [(0, .245), (0, .252), (.10, .234), (.10, .22)], axis=(0, 0, 1), seg=20, ring=True)
    tube("Dark", (0, 0, -.18), (0, 0, -.262), .150, .108, 20, .01); lathe("Glass", [(0, .11), (.018, .085), (.03, .045), (.034, 0)], (0, 0, -.205), (0, 0, -1), seg=16)
    for x, y, r in ((.135, .115, .048), (-.135, .115, .036), (-.15, -.09, .042)): tube("Dark", (x, y, -.13), (x * 1.02, y * 1.02, -.212), r, r * .7, 10); lathe("Glass", [(0, r * .72), (.01, r * .4)], (x, y, -.19), (0, 0, -1), seg=10)
    with layer("Glow"): lathe("Pale", [(0, .112), (0, .134), (.012, .134), (.012, .112)], (0, 0, -.262), (0, 0, -1), seg=20, ring=True)

# What turns.
def blade(mat, rows, tip=None):
    """rows: (how far out, how wide, how steep in degrees, half as thick, how far back)."""
    bm = bmesh.new(); L = []
    for x, wide, deg, t, back in rows:
        a = math.radians(deg); L.append([bm.verts.new((x, (c - .35) * wide * -math.sin(a) + h * t * math.cos(a), (c - .35) * wide * math.cos(a) + back + h * t * math.sin(a))) for c, h in ((0, 0), (.3, 1), (1, .1), (.35, -.7))])
    for a, b in zip(L, L[1:]):
        for i in range(4): bm.faces.new((a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i]))
    if tip: put(tip, bm, shut=False)
    else: bm.faces.new(L[0]); bm.faces.new(L[-1][::-1]); put(mat, bm)
start("AirRotor", 1.8, note="Two blades, half a stud long. Its middle is the hub's.")
lathe("Dark", [(-.035, .045), (-.02, .062), (.015, .062), (.03, .04)], seg=12); lathe("Steel", [(0, .022), (.02, .02)], (0, .028, 0), seg=6)
for i in range(2):
    with place((0, 0, 0), (0, i * 180, 0)): blade("Carbon", [(.03, .055, 12, .014, 0), (.11, .085, 24, .012, 0), (.24, .10, 17, .010, .004), (.40, .078, 11, .008, .012)]); blade("Carbon", [(.40, .078, 11, .008, .012), (.435, .066, 9.5, .007, .017), (.485, .045, 8, .005, .026), (.50, .015, 8, .003, .04)], tip="Tip")
start("AirFan", 1.8, note="Seven blades, .37 long: for a ring round it.")
lathe("Dark", [(-.05, .075), (.02, .085), (.055, .065), (.085, .03), (.09, 0)], seg=14)
for i in range(7):
    with place((0, 0, 0), (0, i * 360 / 7, 0)): blade("Carbon", [(.06, .085, 42, .010, 0), (.20, .125, 32, .008, -.01), (.33, .14, 24, .006, -.03), (.37, .12, 22, .004, -.035)])

# THE GUN ON THE ROOF =====================================================================

start("RoofGunMount", .8, note="Stands on AirShots.MOUNT and does not turn.")
lathe("Olive", [(0, 2.12), (.16, 2.16), (.26, 2.10), (.34, 1.86), (.38, 1.5)], seg=28); lathe("Dark", [(0, 1.16), (.10, 1.16)], (0, .36, 0), seg=24)
lathe("Olive", [(0, .98), (.12, .92), (1.0, .70), (1.7, .66), (1.95, .82), (2.05, .98)], (0, .42, 0), seg=24); lathe("Steel", [(0, 1.02), (.18, 1.02)], (0, 2.46, 0), seg=28); lathe("Dark", [(0, 1.10), (.06, 1.10)], (0, 2.52, 0), seg=28)
for i in range(6):
    with place((0, 0, 0), (0, i * 60 + 30, 0)): plate("Olive", [(-.62, .34), (-1.72, .34), (-1.66, .46), (-.70, 1.35), (-.62, 1.35)], .11, bev=.025)
with high():
    for i in range(24): t = i / 24 * math.tau; box("Gap", (.09, .13, .03), (math.sin(t) * 1.02, 2.545, math.cos(t) * 1.02), (0, math.degrees(t), 0))
    for i in range(12): t = (i + .5) / 12 * math.tau; rod("Steel", (math.sin(t) * 1.97, .24, math.cos(t) * 1.97), (math.sin(t) * 1.97, .335, math.cos(t) * 1.97), .075, .065, seg=6)
box("Dark", (.62, .86, .34), (0, 1.22, .82), (-4, 0, 0), bev=.06, seg=2); box("Hazard", (.5, .09, .02), (0, 1.52, 1.0), (-4, 0, 0)); hose("Rubber", [(.18, .84, .92), (.30, .50, 1.35), (.22, .30, 1.9), (.24, .10, 2.3)], .065, 8, 4); hose("Rubber", [(-.12, .84, .92), (-.02, .48, 1.40), (.02, .30, 1.9), (.0, .10, 2.3)], .055, 8, 4)

start("RoofGunYoke", .8, note="Turns about the middle with the head's yaw. Origin: AirShots.PIVOT.")
lathe("Dark", [(0, 1.0), (.10, 1.06), (.26, 1.06), (.34, .92)], (0, -2.0, 0), seg=28)
with both():
    plate("Olive", rounded([(-.62, -1.72), (-.44, -.30), (-.32, .34), (.32, .34), (.46, -.34), (.72, -1.72)], [.08, .3, .3, .3, .3, .08]), .22, at=1.13, bev=.045, seg=2)
    lathe("Dark", [(0, .36), (.06, .40), (.20, .40), (.26, .33)], (1.16, 0, 0), (1, 0, 0), seg=20); lathe("Steel", [(0, .15), (.05, .13)], (1.42, 0, 0), (1, 0, 0), seg=10)
    # its rounds: a box on each side, and the belt up into the breech
    box("Olive", (.62, .92, 1.36), (1.62, -.98, .30), bev=.07, seg=2, low=(.92, .96)); box("Dark", (.66, .10, 1.40), (1.62, -.62, .30), bev=.03)
    for z in (-.18, .78): box("Steel", (.05, .22, .12), (1.945, -.66, z), bev=.012)
    sweep("Dark", [(1.50, -.55, .34), (1.46, -.02, .36), (1.12, .42, .30), (.74, .32, .22)], [(.25, .09), (.25, .09), (.24, .085), (.22, .08)], 8, 6, 4, up=(0, 0, 1))
    with high():
        for i in range(4): box("Olive", (.03, .05, 1.0), (1.94, -.86 - i * .13, .30))
        for i in range(7): t = i / 7 * math.tau; rod("Steel", (1.36, math.cos(t) * .30, math.sin(t) * .30), (1.445, math.cos(t) * .30, math.sin(t) * .30), .035, seg=6)
box("Olive", (2.30, .30, 1.30), (0, -1.62, .04), bev=.06, seg=2); box("Dark", (1.16, .66, .54), (0, -1.28, .72), bev=.08, seg=2); hose("Rubber", [(.42, -1.1, .92), (.60, -.60, 1.02), (.62, -.20, .72), (.50, -.10, .5)], .05, 8, 4); hose("Rubber", [(.30, -1.1, .95), (.44, -.52, 1.12), (.40, -.18, .85), (.36, -.12, .6)], .04, 8, 4)
with high():
    for i in range(6): box("Gap", (.8, .035, .02), (0, -1.47 + i * .07, .992))

start("RoofGunHead", .8, note="Looks along -Z from AirShots.PIVOT. The barrels go into it at x -.5 and .5.")
k = Skin([(-1.02, .02, .60, .30, .30, 5), (-.90, .02, .74, .38, .38, 6), (-.2, .02, .80, .42, .44, 6), (.75, .02, .80, .40, .42, 6), (1.16, .02, .70, .28, .32, 5), (1.30, .02, .58, .20, .24, 5)]); body("Olive", k, 7, 16)
lathe("Steel", [(0, .20), (2.18, .20)], (-1.09, 0, 0), (1, 0, 0), seg=14)
with both():
    hatch(k, -.02, .72, 52, 82, "Olive", n=3, m=3); lathe("Dark", [(0, .30), (.10, .32), (.36, .30), (.42, .25)], (.5, .1, -.86), (0, 0, -1), seg=18); lathe("Dark", [(0, .22), (.50, .22), (.60, .15)], (.5, .08, 1.10), (0, 0, 1), seg=14)
    rod("Steel", (.5, -.24, -.9), (.5, -.24, -1.75), .055, seg=8); rod("Dark", (.5, -.24, -.86), (.5, -.24, -1.3), .095, seg=10)
    plate("Olive", rounded([(-1.16, -.66), (-1.36, .02), (-1.12, .70), (-1.05, .70), (-1.28, .02), (-1.08, -.66)], .04), .50, at=1.12 - .02, bev=.012)
    bolts([k.on(z, a) for z in (-.8, -.3, .3, .9) for a in (14, -14)], (1, 0, 0), .035, tall=.04)
# its eyes: a day and a night one, and a small dish between them
box("Dark", (.34, .30, .60), (0, .50, .30), bev=.05, seg=2, top=(.8, .8)); s = Skin([(-.62, .86, .26, .16, .16, 5), (-.54, .86, .33, .22, .22, 6), (.22, .86, .33, .22, .22, 6), (.38, .86, .24, .15, .15, 5)]); body("Olive", s, 4, 14)
for x, r in ((-.15, .13), (.16, .095)): tube("Dark", (x, .87, -.58), (x, .87, -.76), r + .025, r, 14, .01); lathe("Glass", [(0, r + .005), (.02, r * .6)], (x, .87, -.64), (0, 0, -1), seg=14)
box("Olive", (.74, .035, .46), (0, 1.10, -.50), (-5, 0, 0), bev=.01); rod("Dark", (.24, 1.0, .2), (.26, 1.9, .3), .02, .01, seg=5)

start("RoofGunBarrel", .8, note="Two of them, at (.5, .1, 0) and (-.5, .1, 0) in the head. They run back when it fires.")
ax = dict(axis=(0, 0, -1))
lathe("Dark", [(.6, .16), (1.30, .16), (1.34, .20), (1.42, .20), (1.46, .155), (2.4, .150), (2.5, .125), (3.9, .112), (5.35, .100)], seg=16, **ax)
bm = turned([(5.24, .11), (5.34, .165), (5.42, .175), (6.0, .215), (6.0, .150), (5.5, .085)], seg=16, ring=False, **ax); put("Dark", bm, shut=True); lathe("Gap", [(5.995, .149), (6.001, .149)], seg=16, **ax)
lathe("Steel", [(3.0, .132), (3.06, .150), (3.14, .150), (3.20, .128)], seg=16, **ax)
with high():
    for i in range(11): lathe("Steel", [(1.52 + i * .075, .150), (1.535 + i * .075, .172), (1.560 + i * .075, .172), (1.575 + i * .075, .150)], seg=20, **ax)
    for j in range(3):
        for i in range(7): t = (i + j * .5) / 7 * math.tau; r = .183 + j * .014; lathe("Gap", [(-.02, .036), (.012, .036)], (math.sin(t) * r, math.cos(t) * r, -5.52 - j * .16), (math.sin(t), math.cos(t), 0), seg=8)

# A WALKER'S SHOULDER ======================================================================

start("AirTurret", 1.5, note="In place of Turret_* of the walking machine (Scenes/Figures.luau). Its joint is the origin, it fires from (0, .22, -1.42).")
lathe("Steel", [(0, .21), (.10, .21)], (0, -.16, 0), seg=18); lathe("Dark", [(0, .25), (.05, .27), (.10, .23)], (0, -.08, 0), seg=18)
k = Skin([(-.46, .20, .16, .12, .12, 3.4), (-.34, .20, .27, .20, .18, 3.6), (.05, .22, .34, .26, .22, 3.8), (.42, .22, .30, .22, .20, 3.6), (.62, .20, .20, .13, .13, 3.2)]); body("Dark", k, 7, 14)
with both():
    shell("Armor", k, -.44, .02, 6, 87, .035, .06, 4, 5); shell("Armor", k, .05, .58, 6, 87, .035, .06, 4, 5); shell("Armor", k, -.36, .52, -74, -6, .032, .05, 5, 4); hatch(k, .14, .44, 22, 58, "Plate", off=.035, n=3, m=3)
    bolts([k.on(z, a, .035) for z, a in ((-.05, 22), (-.05, 64), (.10, 64), (.52, 40), (-.3, -40), (.44, -40))], (1, .6, 0), .018)
    with place((.115, .22, 0)):
        lathe("Dark", [(.40, .085), (.44, .098), (.86, .092), (.92, .060)], seg=14, **ax); lathe("Steel", [(.90, .048), (1.26, .042)], seg=10, **ax); tube("Dark", (0, 0, -1.20), (0, 0, -1.42), .074, .034, 12, .012)
        with high():
            for i in range(4):
                for j in range(6): t = (j + i * .5) / 6 * math.tau; lathe("Gap", [(-.01, .020), (.0035, .020)], (math.sin(t) * .095, math.cos(t) * .095, -.52 - i * .095), (math.sin(t), math.cos(t), 0), seg=8)
            for j in range(2): box("Gap", (.16, .03, .035), (0, 0, -1.27 - j * .07))
box("Dark", (.40, .20, .12), (0, .22, -.47), bev=.035, seg=2); s = Skin([(-.44, .50, .085, .055, .055, 3.4), (-.38, .50, .105, .072, .07, 3.6), (-.02, .50, .10, .068, .07, 3.6), (.10, .48, .05, .03, .04, 3)]); body("Plate", s, 4, 12)
tube("Dark", (.0, .50, -.42), (.0, .50, -.475), .066, .048, 14)
with layer("Glow"): lathe("Glow", [(0, .049), (.012, .036)], (0, .50, -.435), (0, 0, -1), seg=14)
sweep("Dark", [(.20, .06, .52), (.30, -.14, .60), (.22, -.36, .52), (.08, -.42, .40)], (.075, .038), 6, 5, 3); hose("Rubber", [(-.10, .16, .60), (-.20, -.06, .72), (-.14, -.36, .62), (-.04, -.44, .42)], .035)

# WHAT THE CREW HOLDS =======================================================================

def bead(at, r=.012): lathe("Sight", [(0, r), (.004, r * .8)], at, (0, 0, 1), seg=8)
start("AirSidearm", 5, note="Slide and SlideGlow run back .24 (ItemKinds.luau). The counter is the game's own part.")
with layer("Slide"):
    cross = rounded([(-.118, .328), (-.118, .520), (-.088, .583), (.088, .583), (.118, .520), (.118, .328)], [.01, .03, .02, .02, .03, .01], 2)
    port = cube((.16, .20, .285), (.10, .545, -.30), bev=.02); tools = [port, turned([(0, .088), (.3, .088)], (0, .468, -1.08), (0, 0, 1), seg=18)]
    for s in (-1, 1):
        for i in range(7): tools.append(cube((.028, .30, .017), (s * .122, .46, .235 - i * .034), (9, 0, 0)))
        for i in range(5): tools.append(cube((.028, .30, .017), (s * .122, .46, -.80 - i * .034), (9, 0, 0)))
        tools.append(cube((.10, .5, .30), (s * .160, .45, -1.05), (0, s * -14, 0)))                                      # its nose is drawn in
    tools.append(cube((.5, .10, .34), (0, .640, -1.06), (13, 0, 0)))
    put("Blued", cut(slab(cross, 1.32, "z", bev=.010, at=-.38), tools), shut=True)
    box("Steel", (.115, .15, .262), (.030, .500, -.30), bev=.014); box("Blued", (.012, .030, .16), (.112, .575, -.09), (0, 0, 35), bev=.003)
    plate("Dark", [(-.085, .578), (-.075, .652), (-.022, .655), (-.018, .612), (.018, .612), (.022, .655), (.075, .652), (.085, .578)], .085, "z", at=.165, bev=.006); plate("Dark", rounded([(-1.0, .575), (-.955, .652), (-.905, .655), (-.885, .575)], .012), .042, bev=.005)
    with high():
        for i in range(3): box("Gap", (.050 - i * .0, .004, .09), (0, .5845, -.50 - i * .13))
        box("Gap", (.006, .003, .36), (.1195, .372, -.56)); box("Gap", (.006, .003, .36), (-.1195, .372, -.56))
with layer("SlideGlow"): bead((0, .636, -.904)); bead((.049, .634, .208), .009); bead((-.049, .634, .208), .009)
lathe("Steel", [(.96, .074), (1.09, .074), (1.095, .066), (1.175, .066), (1.18, .058), (1.18, .042), (1.02, .040)], (0, .468, 0), seg=18, **ax); lathe("Gap", [(1.03, .041), (1.034, .041)], (0, .468, 0), seg=12, **ax)
lathe("Blued", [(1.10, .085), (1.115, .092), (1.150, .092), (1.165, .082)], (0, .468, 0), seg=18, **ax)
frame = rounded([(-.985, .335), (-.985, .222), (-.950, .190), (-.60, .186), (-.17, .180), (-.10, .10), (.12, .08), (.21, .145), (.325, .190), (.325, .222), (.235, .262), (.225, .335)], [.012, .04, .03, .01, .04, .06, .05, .06, .02, .02, .03, .01], 3)
plate("Polymer", frame, .206, bev=.016, seg=2)
loop = rounded([(-.60, .20), (-.625, .02), (-.575, -.062), (-.20, -.062), (-.10, .06), (-.10, .20)], [.02, .06, .07, .10, .05, .02], 5); eye = rounded([(-.555, .165), (-.572, .035), (-.545, -.020), (-.225, -.020), (-.150, .055), (-.150, .165)], [.03, .05, .05, .08, .05, .03], 5)
put("Polymer", cut(slab(loop, .118, bev=.014, seg=2), [slab(eye, .4)]), shut=True)
sweep("Blued", [(0, .19, -.300), (0, .10, -.338), (0, .03, -.312), (0, -.005, -.285)], [(.030, .030), (.032, .022), (.030, .018), (.024, .012)], 8, 3, 3, up=(0, 0, -1))
g = [(0, .24, -.018), (0, .08, -.010), (0, -.08, .022), (0, -.24, .066), (0, -.345, .098)]; sweep("Polymer", g, [(.100, .150), (.099, .146), (.106, .158), (.105, .150), (.104, .160)], 18, 3.4, 3, up=(0, 0, -1))
with place((0, -.375, .105), (-16, 0, 0)): box("Polymer", (.226, .075, .35), bev=.022, seg=2); box("Gap", (.20, .02, .31), (0, .042, 0))
with both():
    with high():
        for i in range(15):
            for j in range(7):
                y = .10 - i * .027; x = .0 + (.022 if y > -.05 else .05 if y > -.2 else .085) - .09 + j * .024 + (.012 if i % 2 else 0) - (y + .05) * .10; z = x
                lathe("Polymer", [(-.030, .0085), (.0025, .0070)], (.1035, y, z), (1, 0, 0), seg=4)
    lathe("Steel", [(0, .020), (.008, .020), (.011, .015)], (.099, .225, -.085), (1, 0, 0), seg=10); lathe("Steel", [(0, .015), (.008, .015)], (.099, .215, .13), (1, 0, 0), seg=8)
with place((-.104, .262, -.17), (3, 0, 0)): box("Blued", (.020, .036, .24), bev=.006); box("Blued", (.032, .022, .09), (-.004, .012, .06), bev=.005)          # the slide's catch
with place((.104, .272, -.47)): box("Blued", (.022, .040, .07), bev=.006)
lathe("Blued", [(0, .032), (.022, .030)], (-.095, .095, -.115), (-1, 0, 0), seg=10); box("Blued", (.026, .036, .11), (-.108, .285, .13), (-12, 0, 0), bev=.006)
# rail and lamp
with both():
    for i in range(4): box("Polymer", (.030, .040, .052), (.072, .176, -.945 + i * .086), bev=.006)
k = Skin([(-.925, .100, .066, .064, .064, 3.2), (-.905, .100, .080, .078, .078, 3.4), (-.70, .100, .080, .076, .076, 3.6), (-.655, .095, .070, .066, .062, 4)]); body("Blued", k, 4, 14); tube("Blued", (0, .100, -.90), (0, .100, -.955), .070, .054, 18, .006)
lathe("Glass", [(0, .056), (.012, .044), (.020, .018)], (0, .100, -.925), (0, 0, -1), seg=14)
with both(): lathe("Polymer", [(0, .022), (.016, .020)], (.074, .092, -.685), (1, 0, 0), seg=8)
seam(k, -.80, .0, .008)

start("AirShotgun", 3.4, note="Pump runs back .32 (ItemKinds.luau). The counter is the game's own part.")
cross = rounded([(-.125, .275), (-.125, .600), (-.085, .682), (.085, .682), (.125, .600), (.125, .275), (.095, .250), (-.095, .250)], [.01, .05, .04, .04, .05, .01, .01, .01], 3)
tools = [cube((.12, .155, .37), (.135, .535, -.345), bev=.018), cube((.15, .10, .34), (0, .262, -.40), bev=.03)]
for s in (-1, 1): tools.append(cube((.05, .012, .72), (s * .137, .435, -.20)))
put("Blued", cut(slab(cross, .92, "z", bev=.014, seg=1, at=-.20), tools), shut=True)
box("Steel", (.05, .12, .355), (.065, .535, -.345), bev=.01); lathe("Red", [(0, .046), (.20, .046)], (.078, .535, -.20), (0, 0, -1), seg=10); box("Dark", (.12, .02, .30), (0, .283, -.40), (4, 0, 0), bev=.004)
# barrel, tube, guard, muzzle
lathe("Blued", [(.62, .094), (.70, .094), (.74, .080), (1.93, .078)], (0, .58, 0), seg=16, **ax); lathe("Blued", [(.62, .088), (1.64, .088), (1.65, .099), (1.78, .099), (1.80, .085), (1.80, 0)], (0, .395, 0), seg=16, **ax)
k = Skin([(-1.74, .58, .122, .118, .02, 2.), (-.70, .58, .122, .118, .02, 2.)]); shell("Dark", k, -1.62, -.70, 6, 174, .0, .02, 1, 10)
with high():
    for i in range(9):
        for a in (28, 60, 90, 120, 152): p = k.on(-.80 - i * .092, a); w = (p - V((0, .58, p.z))).normalized(); box("Gap", (.030, .010, .062), p + w * .001, (0, 0, a - 90), bev=.0)
tube("Blued", (0, .58, -1.90), (0, .58, -2.12), .106, .062, 16, .01); lathe("Gap", [(2.03, .063), (2.034, .063)], (0, .58, 0), seg=14, **ax)
with high():
    for i in range(3):
        for j in range(6): t = (j + .5) / 6 * math.tau; box("Gap", (.030, .014, .034), (math.sin(t) * .106, .58 + math.cos(t) * .106, -1.955 - i * .052), (0, 0, -math.degrees(t)))
    for i in range(12): t = i / 12 * math.tau; box("Gap", (.012, .008, .10), (math.sin(t) * .099, .395 + math.cos(t) * .099, -1.715), (0, 0, -math.degrees(t)))
plate("Blued", rounded([(-.055, .700), (.055, .700), (.085, .60), (.060, .490), (.108, .40), (.060, .285), (-.060, .285), (-.108, .40), (-.060, .490), (-.085, .60)], .03), .075, "z", at=-1.68, bev=.008)
with layer("Pump"):
    p = Skin([(-1.335, .378, .118, .100, .112, 3.2), (-1.31, .378, .138, .108, .128, 3.4), (-1.22, .378, .146, .110, .136, 3.6), (-1.02, .375, .132, .108, .126, 3.4), (-.86, .372, .140, .108, .140, 3.6), (-.80, .372, .132, .102, .132, 3.4)]); body("Polymer", p, 9, 18)
    with high():
        for i in range(9): z = -1.27 + i * .052; shell("Gap", p, z, z + .018, -160, -20, .003, .008, 1, 14); shell("Polymer", p, z + .020, z + .048, -158, -22, .010, .014, 1, 14)
    with both(): box("Steel", (.014, .040, .42), (.112, .435, -.66), bev=.004)
# grip, trigger, stock
loop = rounded([(-.63, .27), (-.655, .11), (-.60, .035), (-.24, .035), (-.12, .12), (-.12, .27)], [.02, .06, .07, .10, .05, .02], 5); eye = rounded([(-.585, .24), (-.602, .125), (-.572, .076), (-.265, .076), (-.175, .14), (-.175, .24)], [.03, .05, .05, .08, .05, .03], 5)
put("Polymer", cut(slab(loop, .120, bev=.014, seg=2), [slab(eye, .4)]), shut=True); plate("Polymer", rounded([(-.62, .272), (-.62, .235), (.24, .215), (.26, .272)], .01), .19, bev=.012)
sweep("Blued", [(0, .25, -.330), (0, .17, -.366), (0, .105, -.342), (0, .080, -.318)], [(.028, .028), (.030, .022), (.028, .017), (.022, .012)], 8, 3, 3, up=(0, 0, -1))
sweep("Polymer", [(0, .27, -.05), (0, .12, -.035), (0, -.04, .018), (0, -.19, .070), (0, -.315, .115)], [(.095, .135), (.092, .128), (.101, .142), (.098, .134), (.102, .146)], 16, 3.2, 3, up=(0, 0, -1))
with both(), high():
    for i in range(13):
        for j in range(7): y = .10 - i * .030; lathe("Polymer", [(-.030, .0098), (.0025, .0080)], (.0975, y, -.055 - (y - .1) * .33 + j * .026 - .055 + (.013 if i % 2 else 0)), (1, 0, 0), seg=4)
with both(): rod("Steel", (.066, .500, .22), (.066, .500, .60), .021, seg=10); lathe("Steel", [(0, .022), (.010, .018)], (.122, .305, -.10), (1, 0, 0), seg=8); lathe("Steel", [(0, .022), (.010, .018)], (.122, .305, -.60), (1, 0, 0), seg=8)
box("Dark", (.215, .215, .10), (0, .435, .285), bev=.022, seg=2)
plate("Dark", rounded([(.555, .555), (.555, .10), (.60, .055), (.655, .055), (.665, .555)], [.02, .03, .03, .02, .02], 2), .150, bev=.02, seg=2); plate("Rubber", rounded([(.650, .565), (.650, .045), (.700, .040), (.718, .30), (.700, .570)], .02), .176, bev=.02, seg=2)
with high():
    for i in range(7): box("Gap", (.15, .012, .012), (0, .11 + i * .065, .714))
# rail and sights
box("Blued", (.095, .030, .84), (0, .690, -.22), bev=.004)
for i in range(11): box("Blued", (.112, .026, .046), (0, .715, .165 - i * .077), top=(.86, .84))
box("Blued", (.120, .040, .085), (0, .728, .085), bev=.006); put("Blued", cut(slab(rounded([(-.062, .73), (-.062, .812), (.062, .812), (.062, .73)], .02), .032, "z", at=.085, bev=.004), [turned([(-.1, .030), (.1, .030)], (0, .775, .085), (0, 0, 1), seg=14)]), shut=True)
box("Blued", (.058, .060, .12), (0, .680, -1.965), bev=.008); plate("Blued", rounded([(-2.015, .700), (-1.985, .772), (-1.955, .772), (-1.925, .700)], .008), .026, bev=.003)
with layer("Glow"): bead((0, .768, -1.952), .013)
# five more on its left side
box("Dark", (.030, .185, .56), (-.137, .468, -.095), bev=.008)
for i in range(5):
    z = .120 - i * .106; lathe("Hull", [(0, .043), (.17, .043), (.185, .034)], (-.190, .415, z), seg=10); lathe("Brass", [(0, .050), (.012, .050), (.016, .0445), (.062, .0445)], (-.190, .356, z), seg=10)
    plate("Dark", [(-.150, z - .050), (-.150, z + .050), (-.240, z + .030), (-.240, z - .030)], .060, "y", at=.475)
tube("Steel", (0, .42, .335), (0, .42, .352), .001, .0005, 4) if False else None
box("Blued", (.020, .045, .08), (.132, .335, -.05), bev=.005)

# The rifle came later (Samuel, Dec 26) and has a picture set of its own:
#   tools/blender.sh -b -P assets/air/build_air.py -- assets/rifle only=AirRifle name=Rifle
if ONLY and "AirRifle" in ONLY:
    start("AirRifle", 3.4, note="Bolt runs back .24 (ItemKinds.luau). The counter is the game's own part.")
    # receiver: the upper with its port, the lower with the well for the magazine
    cross = rounded([(-.112, .420), (-.112, .610), (-.070, .668), (.070, .668), (.112, .610), (.112, .420)], [.01, .04, .03, .03, .04, .01], 3)
    put("Blued", cut(slab(cross, 1.02, "z", bev=.012, at=-.20), [cube((.11, .115, .34), (.120, .535, -.250), bev=.016), cube((.05, .012, .80), (.124, .455, -.20)), cube((.05, .012, .80), (-.124, .455, -.20))]), shut=True)
    lower = rounded([(-.735, .425), (-.735, .175), (-.700, .130), (-.420, .130), (-.385, .200), (-.10, .215), (.10, .205), (.30, .300), (.325, .425)], [.01, .03, .03, .03, .04, .04, .06, .04, .01], 3)
    plate("Polymer", lower, .200, bev=.016, seg=2)
    with both():
        plate("Polymer", rounded([(-.715, .395), (-.715, .165), (-.420, .165), (-.420, .395)], .03), .018, bev=.006, at=.106)
        lathe("Steel", [(0, .022), (.010, .018)], (.100, .330, .235), (1, 0, 0), seg=8); lathe("Steel", [(0, .022), (.010, .018)], (.100, .245, -.360), (1, 0, 0), seg=8)
        rod("Blued", (.098, .325, .055), (.120, .325, .055), .030, seg=12); box("Blued", (.020, .024, .105), (.118, .332, .020), (-14, 0, 0), bev=.005)
        with high():
            for i in range(5): box("Gap", (.006, .010, .22), (.1165, .205 + i * .038, -.567))
    plate("Hazard", [(-.22, .372), (-.22, .392), (.20, .392), (.20, .372)], .204, bev=0) if False else None
    with layer("Bolt"):
        box("Steel", (.060, .096, .325), (.074, .535, -.250), bev=.010); box("Steel", (.080, .040, .046), (.146, .560, -.120), bev=.012)
        with high():
            for i in range(4): box("Gap", (.004, .070, .012), (.105, .535, -.33 + i * .034))
    box("Blued", (.030, .060, .090), (.118, .480, -.030), (0, 20, 0), bev=.010)          # throws the empties forward
    # the handguard: eight sided, with slots, and the barrel in it
    k = Skin([(-1.700, .545, .098, .098, .100, 2.6), (-1.680, .545, .112, .114, .114, 2.7), (-.760, .545, .118, .120, .124, 2.7), (-.700, .545, .112, .114, .116, 2.7)]); body("Dark", k, 8, 16)
    for a in (0, 50, 180, 130):
        with both():
            with high():
                for i in range(6):
                    p = k.on(-.86 - i * .145, a); w = (p - V((0, .545, p.z))).normalized(); box("Gap", (.040, .012, .095), p + w * .001, (0, 0, a - 90), bev=.0)
    shell("Armor", k, -1.60, -.80, 72, 108, .004, .022, 6, 4); shell("Armor", k, -1.60, -.80, 252, 288, .004, .022, 6, 4)
    lathe("Blued", [(1.66, .058), (1.98, .054), (1.985, .070), (2.02, .074)], (0, .560, 0), seg=16, **ax)
    tube("Blued", (0, .560, -2.00), (0, .560, -2.25), .082, .040, 18, .010); lathe("Gap", [(2.12, .041), (2.124, .041)], (0, .560, 0), seg=12, **ax)
    with high():
        for i in range(3):
            for a in (45, 135, 225, 315): t = math.radians(a); box("Gap", (.050, .012, .030), (math.sin(t) * .082, .560 + math.cos(t) * .082, -2.065 - i * .055), (0, 0, -a))
    # rail along the top, and what is on it
    box("Blued", (.092, .028, 1.86), (0, .678, -.74), bev=.004)
    for i in range(24): box("Blued", (.108, .024, .044), (0, .702, .150 - i * .0775), top=(.86, .84))
    box("Blued", (.112, .050, .300), (0, .728, -.150), bev=.010)
    for x in (-.088, .088): plate("Blued", rounded([(-.300, .740), (-.280, .985), (-.250, 1.010), (-.070, 1.010), (-.020, .960), (0, .740)], .02), .018, bev=.005, at=x)
    box("Blued", (.194, .018, .235), (0, 1.008, -.168), bev=.006); box("Polymer", (.150, .060, .110), (0, .770, -.055), bev=.012)
    lathe("Steel", [(0, .026), (.022, .024)], (.097, .790, -.080), (1, 0, 0), seg=12); lathe("Steel", [(0, .018), (.014, .016)], (-.097, .790, -.150), (-1, 0, 0), seg=10)
    box("Blued", (.050, .050, .090), (0, .725, -1.580), bev=.008); plate("Blued", rounded([(-1.620, .740), (-1.595, .800), (-1.570, .800), (-1.540, .740)], .008), .022, bev=.003)     # folded down
    with layer("Glow"): lathe("Glow", [(0, .0075), (.003, .005)], (0, .890, -.215), (0, 0, 1), seg=10)
    # magazine, bent a little forward
    m = [(0, .20, -.568), (0, .02, -.575), (0, -.16, -.602), (0, -.330, -.650)]; sweep("Polymer", m, [(.076, .135), (.076, .133), (.076, .132), (.078, .134)], 14, 5, 4, up=(0, 0, -1))
    with place((0, -.350, -.657), (15, 0, 0)): box("Polymer", (.182, .050, .300), bev=.016, seg=2)
    with both(), high():
        for i in range(6): box("Gap", (.006, .014, .20), (.0765, .085 - i * .058, -.548 - i * .0135), (6 + i * 2, 0, 0))
    with both(): box("Glass", (.006, .200, .034), (.0765, -.080, -.490), (8, 0, 0), bev=.002)
    # grip, trigger, guard
    loop = rounded([(-.40, .22), (-.42, .10), (-.375, .040), (-.18, .040), (-.09, .11), (-.09, .22)], [.02, .05, .06, .08, .04, .02], 5); eye = rounded([(-.365, .20), (-.380, .110), (-.355, .075), (-.200, .075), (-.135, .13), (-.135, .20)], [.02, .04, .04, .06, .04, .02], 5)
    put("Polymer", cut(slab(loop, .110, bev=.012, seg=2), [slab(eye, .4)]), shut=True)
    sweep("Blued", [(0, .22, -.245), (0, .16, -.272), (0, .115, -.256), (0, .095, -.238)], [(.026, .026), (.028, .020), (.026, .016), (.020, .011)], 8, 3, 3, up=(0, 0, -1))
    sweep("Polymer", [(0, .24, -.03), (0, .10, -.015), (0, -.05, .030), (0, -.20, .080), (0, -.320, .120)], [(.090, .130), (.090, .126), (.099, .140), (.096, .132), (.100, .144)], 16, 3.2, 3, up=(0, 0, -1))
    with both(), high():
        for i in range(12):
            for j in range(7): y = .08 - i * .031; lathe("Polymer", [(-.030, .0098), (.0025, .0080)], (.0955, y, -.040 - (y - .1) * .33 + j * .026 - .055 + (.013 if i % 2 else 0)), (1, 0, 0), seg=4)
    # the front hand's stop
    plate("Polymer", rounded([(-1.38, .430), (-1.33, .300), (-1.26, .265), (-1.18, .275), (-1.02, .430)], [.02, .04, .03, .05, .02], 4), .100, bev=.018, seg=2)
    # stock: a tube, and a frame round it
    lathe("Blued", [(-.31, .070), (-.60, .070)], (0, .500, 0), seg=16, **ax)
    frame = rounded([(.375, .590), (.375, .395), (.470, .330), (.590, .060), (.760, .040), (.775, .590)], [.02, .03, .06, .05, .03, .03], 4); hole = rounded([(.520, .385), (.615, .150), (.705, .140), (.710, .385)], .03, 4)
    put("Polymer", cut(slab(frame, .152, bev=.018, seg=2), [slab(hole, .4)]), shut=True); plate("Polymer", rounded([(.365, .560), (.365, .640), (.400, .655), (.680, .655), (.700, .560)], .03), .120, bev=.02, seg=2)
    plate("Rubber", rounded([(.765, .600), (.765, .025), (.805, .020), (.822, .30), (.805, .605)], .02), .160, bev=.02, seg=2)
    with high():
        for i in range(8): box("Gap", (.14, .012, .012), (0, .075 + i * .064, .818))
    with both(): lathe("Steel", [(0, .026), (.008, .026), (.012, .018)], (.076, .490, .66), (1, 0, 0), seg=10)
    # a lamp on its left side
    q = Skin([(-1.62, .0, .046, .046, .046, 2.), (-1.60, .0, .056, .056, .056, 2.), (-1.46, .0, .052, .052, .052, 2.), (-1.28, .0, .042, .042, .042, 2.)])
    with place((-.172, .545, 0)): body("Blued", q, 5, 14); box("Blued", (.08, .05, .10), (.055, 0, -1.40), bev=.01); lathe("Glass", [(0, .040), (.010, .030), (.015, .012)], (0, 0, -1.615), (0, 0, -1), seg=12)

# OBJECTS ==================================================================================

def plain(name, col, rough=.5, metal=0., glow=0.):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"); b.inputs["Base Color"].default_value = (*col, 1); b.inputs["Roughness"].default_value = rough; b.inputs["Metallic"].default_value = metal
    if glow: compat.plug(b, "Emission").default_value = (*col, 1); b.inputs["Emission Strength"].default_value = glow
    return m
MATS = {n: plain(n, L["col"], L["rough"], L["metal"]) for n, L in LOOK.items()}; MATS.update({n: plain(n, c, .4, 0, 6) for n, (c, _) in GLOW.items()})
if DRAFT:                               # round edges, so that a draft shows them as the bake will
    for n in LOOK:
        nt = MATS[n].node_tree; b = next(x for x in nt.nodes if x.type == "BSDF_PRINCIPLED"); v = nt.nodes.new("ShaderNodeBevel"); v.inputs[0].default_value = .012; nt.links.new(v.outputs[0], b.inputs["Normal"])
OBJ, HIGHS, INFO = {}, {}, {}
for prop in ORDER:
    if ONLY and prop not in ONLY and not any(f[0] == prop for o in ONLY for f in FIT.get(o, [])) and not (prop == "AirClaw" and "AirMagnet" in ONLY) and not (prop.startswith("RoofGun") and "RoofGunHead" in ONLY): continue
    p = PROPS[prop]; meshes = {}
    for lay, prims in p["low"].items():
        name = f"{prop}_{lay}"; o = make(name, prims, MATS); OBJ[(prop, lay)] = o; me = o.data; me.calc_loop_triangles()
        lo = [min(v.co[i] for v in me.vertices) for i in range(3)]; hi = [max(v.co[i] for v in me.vertices) for i in range(3)]; glow = next((m for m, *_ in prims if m in GLOW), None)
        meshes[name] = dict(triangles=len(me.loop_triangles), size=[round(hi[0] - lo[0], 4), round(hi[2] - lo[2], 4), round(hi[1] - lo[1], 4)], center=[round((hi[0] + lo[0]) / 2, 4), round((hi[2] + lo[2]) / 2, 4), round(-(hi[1] + lo[1]) / 2, 4)],
                            color=GLOW[glow][1] if glow else [255, 255, 255], material="Neon" if glow else "SmoothPlastic", **(dict(plain=True) if glow else {}))
        if lay in p["high"]: HIGHS[name] = [make(name + "_high", p["high"][lay], MATS, tidy=False)]
    INFO[prop] = dict(p["info"], triangles=sum(m["triangles"] for m in meshes.values()), meshes=meshes)
for prop, i in INFO.items(): print(f"  {prop:14}{i['triangles']:6}  " + "  ".join(f"{n.split('_')[1]} {m['triangles']} {m['size']}" for n, m in i["meshes"].items()))
print("TRIANGLES", sum(i["triangles"] for i in INFO.values()), "MESHES", sum(len(i["meshes"]) for i in INFO.values()), "MOST", max(m["triangles"] for i in INFO.values() for m in i["meshes"].values()), flush=True)

if not DRAFT or "parts" in ARGS:
    os.makedirs(OUT, exist_ok=True)
    json.dump(dict(convention="Studs, Roblox axes, front -Z. A mesh goes at the thing's CFrame * CFrame.new(center). Studio's importer turns a GLB half round about Y.", atlas=NAME,
                   fit={n: [dict(prop=q[0], at=[round(c, 4) for c in q[1:4]], large=q[4], way=q[5]) for q in f] for n, f in FIT.items()}, claw=CLAW, props=INFO), open(os.path.join(OUT, "parts.json"), "w"), indent=1)
    if "parts" in ARGS: sys.exit()
    # Each stands by itself for the bake, and larger or smaller, so that wear is in proportion.
    where = {}
    for i, prop in enumerate(INFO): where[prop] = Matrix.Translation(((i % 5) * 26, (i // 5) * 26, 0)) @ Matrix.Scale(PROPS[prop]["scale"], 4)
    everything = [(prop, o) for (prop, lay), o in OBJ.items()] + [(prop, h) for prop in INFO for lay in PROPS[prop]["low"] for h in HIGHS.get(f"{prop}_{lay}", [])]
    for prop, o in everything: o.data.transform(where[prop]); o.data.update()
    def side(prop, at, tall, right=True, ahead=False):
        """Where a word goes: on the right side of a thing, or the left, or on its top."""
        s = PROPS[prop]["scale"]; w = where[prop] @ V((at[0], -at[2], at[1])); x, z = ((0, 1, 0), (1, 0, 0)) if right else ((0, -1, 0), (-1, 0, 0)); y = (0, 0, 1)
        if ahead: x, y, z = (-1, 0, 0), (0, -1, 0), (0, 0, 1)
        return Matrix(((x[0], y[0], z[0], w[0]), (x[1], y[1], z[1], w[1]), (x[2], y[2], z[2], w[2]), (0, 0, 0, 1))), tall * s
    PALE = (.52, .52, .48); words = [("G-41", "AirGun", (.40, -.085, .32), .080, True), ("G-41", "AirGun", (-.40, -.085, .32), .080, False), ("M7", "AirMagnet", (.50, .16, .20), .10, True), ("B-2", "AirBomber", (.42, .16, .93), .09, True), ("B-2", "AirBomber", (-.42, .16, .93), .09, False),
             ("ARMED", "AirBomber", (.26, -.50, -.03), .070, True), ("ARMED", "AirBomber", (-.26, -.50, -.03), .070, False), ("02", "RoofGunHead", (.80, .14, .30), .34, True), ("02", "RoofGunHead", (-.80, .14, .30), .34, False),
             ("BASE SECURITY", "AirSidearm", (.118, .425, -.55), .032, True), ("9 MM  016", "AirSidearm", (-.118, .47, -.42), .040, False), ("12 GA", "AirShotgun", (.125, .345, -.42), .05, True),
             ("BASE SECURITY", "AirRifle", (.112, .600, .16), .030, True), ("5.56 MM", "AirRifle", (-.112, .560, -.30), .042, False), ("016", "AirRifle", (-.112, .490, -.30), .036, False)]
    decals = []
    for text, prop, at, tall, right in words:
        if prop in INFO: f, t = side(prop, at, tall, right); decals.append((text, f, t, (.42, .42, .40) if prop in ("AirSidearm", "AirShotgun", "AirRifle") else PALE))
    # What has no plain mesh of its own to be seen by is not unfolded.
    bake.atlas([o for (prop, lay), o in OBJ.items() if not any(m.get("plain") for n, m in INFO[prop]["meshes"].items() if n == o.name)], LOOK, OUT, NAME, SIZE, highs=HIGHS, reach=.05, decals=decals, margin=4, angle=70, cage="cage" in ARGS, samples=int(opt("bake", 24)))
    for prop, o in everything: o.data.transform(where[prop].inverted()); o.data.update()
    bpy.ops.object.select_all(action="DESELECT")
    for o in OBJ.values(): o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, NAME.lower() + ".glb"), export_format="GLB", use_selection=True, export_yup=True)
if "norender" in ARGS: sys.exit()

# PICTURES =================================================================================

S = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1))); shown = []
def show(prop, M=Matrix(), moved={}, scale=1.):
    """A thing with all that belongs to it. M is in Roblox axes. moved: how a layer or the claws are turned."""
    M = M @ Matrix.Scale(scale, 4)
    for (p, lay), o in OBJ.items():
        if p != prop: continue
        for q in [o, *HIGHS.get(o.name, [])] if DRAFT else [o]:
            c = q.copy(); bpy.context.scene.collection.objects.link(c); c.hide_render = False; c.matrix_world = S @ M @ moved.get(lay, Matrix()) @ S.inverted(); shown.append(c)
    for q, x, y, z, large, way in FIT.get(prop, []): show(q, M @ Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(moved.get("spin", 35) * way + 40 * x), 4, "Y"), scale=large)
    if prop == "AirMagnet":
        for i in range(4): show("AirClaw", M @ Matrix.Rotation(math.radians(45 + 90 * i), 4, "Y") @ Matrix.Translation((0, CLAW["high"], -CLAW["at"])) @ Matrix.Rotation(math.radians(moved.get("open", 0)), 4, "X"))
def about(p, rot): return Matrix.Translation(p) @ Euler([math.radians(a) for a in rot], "XYZ").to_matrix().to_4x4() @ Matrix.Translation(-V(p))
sc = bpy.context.scene; bake._gpu(sc); sc.render.engine = "CYCLES"; sc.cycles.samples = SPP; sc.cycles.use_denoising = True; compat.filmic(sc, .35)
for o in list(OBJ.values()) + [h for hs in HIGHS.values() for h in hs]: o.hide_render = True
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; bg = w.node_tree.nodes["Background"]; bg.inputs[0].default_value = (.16, .19, .24, 1); bg.inputs[1].default_value = .7
bpy.ops.mesh.primitive_plane_add(size=300); floor = bpy.context.object; floor.data.materials.append(plain("Floor", (.10, .105, .115), .55)); lamps = []
def lamp(at, e, size, col):
    l = bpy.data.lights.new("l", "AREA"); l.energy, l.size, l.color = e, size, col; o = bpy.data.objects.new("l", l); sc.collection.objects.link(o); lamps.append((o, V(at), e, size))
lamp((5, 7, 8), 1500, 4, (1, .94, .85)); lamp((-8, 3, 4), 800, 5, (.68, .82, 1)); lamp((-3, -9, 7), 1500, 4, (.8, .9, 1)); lamp((6, -6, 2.5), 300, 3, (1, .6, .45))
cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co
def shot(name, things, eye, to, big=1., size=(1400, 900), lens=60, ground=-1.):
    """things: [(prop, Matrix, moved, scale)]. eye and to in Roblox axes. big: how large it all is, for the lamps."""
    want = opt("shots", None)
    if (want and name not in want.split(",")) or any(t[0] not in INFO for t in things): return
    for t in things: show(*t)
    if DRAFT: size = [int(v * .55) for v in size]
    for o, at, e, r in lamps: o.location = S @ V(to) + at * big; o.data.energy = e * big * big; o.data.size = r * big; o.rotation_euler = (-at).to_track_quat("-Z", "Y").to_euler()
    floor.location = (0, 0, ground); cam.lens = lens; co.location = S @ V(eye); co.rotation_euler = (S @ V(to) - S @ V(eye)).to_track_quat("-Z", "Y").to_euler(); cam.clip_start = .01
    sc.render.resolution_x, sc.render.resolution_y = size; sc.render.filepath = os.path.join(OUT, "renders", name + ".png"); bpy.ops.render.render(write_still=True)
    for o in shown: bpy.data.objects.remove(o)
    shown.clear()
T = lambda x=0, y=0, z=0, *rot: Matrix.Translation((x, y, z)) @ Euler([math.radians(a) for a in (rot or (0, 0, 0))], "XYZ").to_matrix().to_4x4()
aim = dict(Gun=about((0, -.36, -.30), (-12, 10, 0)))
shot("gun", [("AirGun", T(), aim)], (2.4, .75, -3.0), (0, -.10, -.05), lens=44); shot("gun_low", [("AirGun", T(), aim)], (-1.7, -.72, -2.3), (0, -.15, -.2), lens=36)
shot("magnet", [("AirMagnet", T(0, .1, 0, -6, 0, 0), dict(open=30))], (2.3, .55, -3.0), (0, -.10, 0), lens=44); shot("magnet_low", [("AirMagnet", T(0, .4, 0, 24, 0, 0), dict(open=34))], (.9, -.65, -3.2), (0, .15, 0), lens=42)
shot("bombs", [("AirBombs", T())], (2.4, 1.0, -3.2), (0, -.12, 0), lens=44); shot("ram", [("AirRam", T(0, 0, 0, -8, 0, 5))], (2.6, .8, -2.4), (0, 0, 0), lens=42); shot("charge", [("AirCharge", T(0, -.4, 0))], (.9, -.1, -1.4), (0, -.4, 0), .5)
shot("bomber", [("AirBomber", T(0, 0, 0, 4, 0, -6))], (2.6, .9, -3.2), (0, -.05, 0), lens=44); shot("bomber_top", [("AirBomber", T(0, 0, 0))], (-1.6, 2.6, 3.0), (0, -.05, .1), lens=42)
shot("spy", [("AirSpy", T())], (1.7, .35, -3.0), (0, .05, 0), lens=48); shot("roof", [("RoofGunMount", T()), ("RoofGunYoke", T(0, 4.6, 0, 0, 30, 0)), ("RoofGunHead", T(0, 4.6, 0, 0, 30, 0) @ T(0, 0, 0, 24, 0, 0)), *[("RoofGunBarrel", T(0, 4.6, 0, 0, 30, 0) @ T(0, 0, 0, 24, 0, 0) @ T(x, .1, 0)) for x in (-.5, .5)]], (9.5, 5.6, -11), (-.5, 3.9, -1.6), 2.6, ground=0., lens=36)
shot("roof_back", [("RoofGunMount", T()), ("RoofGunYoke", T(0, 4.6, 0)), ("RoofGunHead", T(0, 4.6, 0, 14, 0, 0)), *[("RoofGunBarrel", T(0, 4.6, 0, 14, 0, 0) @ T(x, .1, 0)) for x in (-.5, .5)]], (5.5, 7.4, 8), (0, 3.8, -.8), 2.2, ground=0., lens=52)
shot("turret", [("AirTurret", T())], (1.7, .75, -2.1), (0, .15, -.3), .8, ground=-.6)
shot("sidearm", [("AirSidearm", T())], (1.55, .55, -1.75), (0, .08, -.42), .5, ground=-.42, lens=44); shot("sidearm_left", [("AirSidearm", T())], (-1.5, .75, 1.35), (0, .10, -.42), .5, ground=-.42, lens=44)
shot("shotgun", [("AirShotgun", T())], (2.4, .95, -2.3), (0, .22, -.70), .8, ground=-.4, lens=42); shot("shotgun_left", [("AirShotgun", T())], (-2.3, .95, .75), (0, .22, -.66), .8, ground=-.4, lens=38)
shot("rifle", [("AirRifle", T())], (2.5, 1.0, -2.4), (0, .30, -.72), .8, ground=-.5, lens=42); shot("rifle_left", [("AirRifle", T())], (-2.4, 1.1, .9), (0, .30, -.66), .8, ground=-.5, lens=38)
shot("hand_rifle", [("AirRifle", T(.62, -1.02, -1.35, 1, 3.5, 0))], (0, 0, 0), (0, 0, -5), .7, lens=24, ground=-8); shot("aim_rifle", [("AirRifle", T(0, -.89, -.95))], (0, 0, 0), (0, 0, -5), .7, lens=24, ground=-8)
# as the game shows them: from the eye, with the grip where GunPose.luau has it
shot("hand_sidearm", [("AirSidearm", T(.62, -.92, -1.75, 1.5, 3, 0))], (0, 0, 0), (0, 0, -5), .7, lens=24, ground=-8); shot("hand_shotgun", [("AirShotgun", T(.62, -1.02, -1.35, 1, 3.5, 0))], (0, 0, 0), (0, 0, -5), .7, lens=24, ground=-8)
