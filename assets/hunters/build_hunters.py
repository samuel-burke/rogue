"""EON's hunters: ten machines, each with its own way to kill. Same family as assets/machine.

Run: tools/blender.sh -b -P build_hunters.py -- <outdir> [only=stalker,maw] [spp=40]
Pictures only for now: renders/<name>.png. A grey figure stands beside each for its size.
"""
import bpy, math, os, sys, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from hunter_kit import *
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(ARGS[0]) if ARGS else os.path.dirname(os.path.abspath(__file__)); SPP = next((int(a[4:]) for a in ARGS if a.startswith("spp=")), 40); ONLY = next((a[5:].split(",") for a in ARGS if a.startswith("only=")), None)
SIDES = ((1, "R"), (-1, "L"))
rnd = random.Random(7)

def side(p, m): return p if m > 0 else p.flip()

def ribs(p, n, y0, dy, r, z=0):
    for i in range(n): p.rod("Rubber", (0, y0 + dy*i, z), (0, y0 + dy*(i + .82), z), r, r*1.06, seg=16); p.rod("Steel", (0, y0 + dy*(i + .82), z), (0, y0 + dy*(i + 1), z), r*.8, seg=12)

def stalker():
    """13 studs of thin limbs. Only moves when nobody looks at it."""
    h = Hunter("stalker"); H = h.bone("Hips"); H.joint(.42, .62); H.loft("Armor", [(0, .45, 0, .5, .34), (0, .15, -.03, .62, .46), (0, -.35, -.08, .36, .34), (0, -.75, -.1, .14, .16)], p=3)
    T = h.bone("Spine", "Hips", (0, .4, 0)); ribs(T, 6, 0, .3, .24); c = T.at(0, 1.8, 0)
    for q in c.both(): q.piston((.34, -1.7, -.1), (.5, .2, -.1), .08)
    c.loft("Frame", [(0, -.1, 0, .3, .3), (0, .5, 0, .55, .5), (0, 1.7, .08, .8, .55), (0, 2.1, .12, .5, .4)], p=3)
    for i in range(5):                                                                             # a rib cage, open
        y = .15 + .36*i; w = .52 + .1*i
        for q in c.both(): q.loft("Armor", [(.05, y - .12, -.62 - .05*i, .05, .12), (w*.75, y - .06, -.62 - .04*i, .06, .13), (w*1.12, y + .02, -.2, .07, .14), (w*1.02, y + .1, .4, .06, .12), (.15, y + .16, .66, .05, .1)], side=(0, 0, 1), n=8, p=3)
    c.ball("Glow", (0, .95, -.32), .24); c.loft("Armor", [(0, 2.3, .1, .5, .34), (0, 2.05, .08, 1.0, .52), (0, 1.8, .05, 1.0, .56), (0, 1.66, .05, .7, .4)], p=3)
    for i in range(6): T.blade("Steel", [(0, .9 + .5*i, .5 + .04*i, .06, .2), (0, 1.05 + .5*i, .95 + .06*i, .04, .13), (0, .95 + .5*i, 1.45 + .08*i, .005, .01)])
    N = h.bone("Neck", "Spine", (0, 3.95, -.05), (-40, 0, 0)); ribs(N, 4, 0, .27, .15); N.hose([(.2, -.1, .1), (.3, .5, .2), (.15, 1.1, .1)], .05); N.hose([(-.2, -.1, .1), (-.3, .5, .2), (-.15, 1.1, .1)], .05)
    D = h.bone("Head", "Neck", (0, 1.15, 0), (40, 0, 0)); D.loft("Armor", [(0, .30, .75, .1, .1), (0, .26, .45, .32, .30), (0, .18, -.05, .42, .40), (0, .02, -.6, .34, .32), (0, -.2, -1.15, .16, .15)], p=2.6, n=16)
    D.loft("Frame", [(0, -.12, .3, .26, .16), (0, -.24, -.3, .3, .16), (0, -.42, -1.0, .13, .08)], p=3); D.eye((0, -.02, -1.16), .10, way=(0, .1, -1)); [q.box("Glow", (.24, .055, .05), (.2, .17, -.93), (0, -38, 14), bev=0) for q in D.both()]
    for q in D.both(): q.box("Glow", (.05, .05, .52), (.36, .1, -.4), (0, 14, 0), bev=0); q.blade("Steel", [(.24, .2, .5, .03, .12), (.34, .5, .95, .025, .09), (.4, .62, 1.6, .005, .01)])
    for i in range(5):
        for q in D.both(): q.blade("Steel", [(.05 + .045*i, -.36 + .02*i, -1.02 + .15*i, .02, .035), (.05 + .045*i, -.62 + .03*i, -1.04 + .15*i, .004, .006)])
    for m, n in SIDES:
        a = side(h.bone(n+"Arm", "Spine", (1.05*m, 3.75, .05)), m); a.limb(2.9, .27, .2, spikes=0); a.loft("Armor", [(-.1, .34, 0, .16, .2), (.12, .32, 0, .36, .46), (.34, -.1, 0, .2, .5), (.36, -.55, 0, .08, .24)], side=(0, 0, 1), p=3)
        b = side(h.bone(n+"Fore", n+"Arm", (0, -2.9, 0)), m); b.limb(2.6, .23, .17, spikes=2)
        c = side(h.bone(n+"Blade", n+"Fore", (0, -2.6, 0)), m); c.joint(.2, .2); c.box("Frame", (.3, .5, .4), (0, -.3, 0)); c.blade("Steel", [(0, -.4, .12, .07, .3), (0, -1.6, .3, .06, .34), (0, -3.0, .12, .045, .27), (0, -4.2, -.5, .005, .02)]); c.rod("Frame", (0, -.5, .34), (0, -1.9, .56), .06)
        for z in (-.2, 0, .2): c.at(-.16, -.5, z, (0, 0, -12)).claw(.7, .07)
        t = side(h.bone(n+"Thigh", "Hips", (.62*m, -.05, 0)), m); t.limb(3.0, .33, .22)
        s = side(h.bone(n+"Shin", n+"Thigh", (0, -3.0, 0)), m); s.limb(2.7, .24, .16, spikes=1)
        k = side(h.bone(n+"Hock", n+"Shin", (0, -2.7, 0)), m); k.limb(1.7, .18, .13, hose=False)
        f = side(h.bone(n+"Foot", n+"Hock", (0, -1.7, 0)), m); f.joint(.17, .2)
        for r in (-26, 0, 26): f.at(0, -.05, 0, (0, r, 0)).blade("Steel", [(0, 0, 0, .09, .13), (0, -.06, -.55, .08, .12), (0, -.18, -1.15, .01, .02)])
        f.blade("Steel", [(0, 0, 0, .08, .12), (0, -.18, .6, .01, .02)])
    side(h.bone("Mark", "Spine", (0, 0, 0)), 1).at(.0, 3.88, -.5, (12, 0, 0)).word("WS-13", .22)
    p = dict(Hips=(-8, 0, 0), Spine=(-24, 8, 0), Neck=(-18, 0, 6), Head=(40, -20, 16), RArm=(46, 0, 18), RFore=(66, 0, 0), RBlade=(18, 0, 0), LArm=(30, 0, -14), LFore=(22, 0, 0), LBlade=(-6, 0, 0))
    for n, a in (("R", 44), ("L", 14)): p.update({n+"Thigh": (a, 0, 4 if n == "R" else -4), n+"Shin": (-68, 0, 0), n+"Hock": (52, 0, 0), n+"Foot": (-a + 22, 0, 0)})
    return h, p, dict(at=(7.5, 3.4, -19), to=(-.4, 5.7, -.6), lens=52, size=(1000, 1200), man=(-4.4, 0, 1.6), stand=6.6, feet=[("RShin", "RFoot", 0), ("LShin", "LFoot", 0)])

def husk():
    """Wears what is left of one of us. From behind it is a friend."""
    h = Hunter("husk"); H = h.bone("Hips"); H.box("Trouser", (2.0, .5, 1.02), (0, .05, 0), bev=.07); H.box("Leather", (2.08, .24, 1.1), (0, .28, 0), bev=.04); H.box("Steel", (.34, .22, .06), (0, .28, -.57), bev=.02)
    for x in (-.7, .55): H.box("Leather", (.42, .42, .26), (x, .16, .64), bev=.05)
    T = h.bone("Chest", "Hips", (0, .35, 0)); T.box("Frame", (1.5, 1.7, .7), (0, .95, .02), bev=.1, low=(.7, .9)); T.box("Cloth", (2.06, 1.95, .5), (0, .95, .34), bev=.09); ribs(T, 3, 0, .16, .3)
    for q in T.both():
        q.box("Cloth", (.5, 1.98, .92), (.8, .95, .0), bev=.09); q.loft("Cloth", [(.78, 1.9, -.46, .28, .07), (.62, 1.3, -.56, .20, .05), (.66, .8, -.53, .14, .04), (.76, .25, -.5, .22, .03)], n=8, p=4)     # what is left of the front
        for i in range(4): q.loft("Armor", [(.04, .55 + .3*i, -.46, .03, .1), (.36, .58 + .3*i, -.45, .04, .11), (.62, .62 + .3*i, -.3, .04, .1)], side=(0, 0, 1), n=8, p=3)
        for k in range(3): q.blade("Cloth", [(.4 + .2*k, .06, -.44, .10, .02), (.42 + .2*k, -.2 - .12*(k % 2), -.5, .06, .015), (.44 + .2*k, -.42 - .16*(k % 2), -.46, .005, .005)])
    T.ball("Glow", (0, 1.15, -.36), .2); T.ring("Steel", .27, .05, (0, 1.15, -.44), axis="z", seg=20); T.hose([(0, .9, -.42), (.18, .6, -.52), (-.1, .3, -.46), (.05, 0, -.3)], .05); T.hose([(-.12, 1.5, -.42), (-.26, 1.75, -.5), (-.2, 2.0, -.2)], .045)
    T.box("Leather", (1.1, 1.05, .4), (0, 1.1, .72), bev=.09); T.box("Mark", (.7, .2, .02), (0, 1.45, .93), bev=0); T.rod("Frame", (.42, 1.6, .75), (.42, 2.3, .8), .035, .02)
    D = h.bone("Head", "Chest", (0, 1.98, 0)); D.rod("Frame", (0, -.1, 0), (0, .2, 0), .28); D.hose([(.2, -.05, -.15), (.3, .2, -.3), (.2, .4, -.35)], .04)
    D.box("Frame", (1.0, .98, .96), (0, .62, .03), bev=.14); D.box("Leather", (1.24, .66, 1.2), (0, 1.0, .06), bev=.2, top=(.9, .9)); D.box("Leather", (1.18, .62, .6), (0, .5, .38), bev=.15)                         # his cap, and nothing under it
    D.box("Armor", (.92, .36, .16), (0, .26, -.46), (8, 0, 0), bev=.05, low=(.7, 1)); D.box("Armor", (.86, .3, .14), (0, .78, -.47), bev=.04)
    D.eye((.2, .54, -.47), .105); D.box("Frame", (.26, .2, .1), (-.22, .54, -.49), bev=.03); D.box("Glow", (.14, .03, .05), (-.22, .54, -.54), (0, 0, 24), bev=0)
    for i in range(7): D.box("Steel", (.075, .16, .05), (-.3 + .1*i, .3 + .015*((i*5) % 3), -.55), bev=.015, low=(.5, .8))
    D.rod("Frame", (.62, .55, .05), (.72, .55, .05), .24, bev=.04); D.hose([(.68, .45, 0), (.7, .15, -.35), (.38, .1, -.62)], .03)
    for m, n in SIDES:
        a = side(h.bone(n+"Arm", "Chest", (1.5*m, 1.75, 0)), m); a.box("Cloth", (.98, 1.15, .98), (0, -.4, 0), bev=.1); a.box("Cloth", (1.04, .3, 1.04), (0, .06, 0), bev=.1)
        for k, (x, z) in enumerate(((-.35, -.42), (.0, -.46), (.36, -.4), (.42, .1), (.3, .44), (-.2, .45), (-.42, .1))): a.blade("Cloth", [(x, -.9, z, .17, .035), (x*1.02, -1.15 - .1*(k % 3), z*1.02, .1, .025), (x, -1.4 - .16*(k % 3), z, .005, .005)])
        a.rod("Frame", (0, -.6, 0), (0, -1.6, 0), .2)
        b = side(h.bone(n+"Fore", n+"Arm", (0, -1.5, 0)), m); b.limb(1.5, .3, .22, piston=True)
        c = side(h.bone(n+"Hand", n+"Fore", (0, -1.5, 0)), m); c.box("Frame", (.34, .5, .56), (0, -.2, 0), bev=.06); c.box("Armor", (.12, .4, .5), (.2, -.2, 0), bev=.03)
        for z in (-.24, -.08, .08, .24): c.rod("Steel", (-.08, -.46, z), (.08, -.46, z), .07, seg=8); c.at(0, -.46, z, (0, -90, 0)).claw(.85, .075)
        c.at(-.2, -.2, -.3, (30, 0, -20)).claw(.6, .07)
        t = side(h.bone(n+"Leg", "Hips", (.52*m, -.1, 0)), m); t.box("Trouser", (.98, 1.4, 1.0), (0, -.6, 0), bev=.09); t.box("Leather", (.3, .5, .6), (.5, -.55, 0), bev=.05)
        s = side(h.bone(n+"Shin", n+"Leg", (0, -1.25, 0)), m)
        if m > 0: s.box("Trouser", (.96, .8, .98), (0, -.25, 0), bev=.09); s.box("Leather", (1.02, .75, 1.06), (0, -.95, 0), bev=.08); s.box("Leather", (1.02, .3, 1.35), (0, -1.2, -.18), bev=.08)
        else:
            for k in range(5): s.blade("Trouser", [(-.34 + .17*k, -.0, -.44, .12, .03), (-.34 + .17*k, -.42 - .14*(k % 2), -.42, .005, .005)])
            s.limb(1.2, .3, .22); s.box("Armor", (.7, .2, 1.2), (0, -1.26, -.2), bev=.05, top=(.7, .8))
    n = T.at(0, 1.45, .945, (0, 180, 0)); n.word("OKAFOR", .19, "Leather")
    p = dict(Chest=(-14, -12, 0), Head=(6, 20, 20), RArm=(38, 0, 12), RFore=(48, 0, 0), RHand=(10, 0, 0), LArm=(6, 0, -9), LFore=(18, 0, 0), RLeg=(26, 0, 2), RShin=(-26, 0, 0), LLeg=(-20, 0, -3), LShin=(-46, 0, 0))
    return h, p, dict(at=(4.6, 3.6, -10.5), to=(-.1, 2.9, 0), lens=52, size=(1000, 1200), man=(-3.4, 0, 2.4), more=dict(husk_back=dict(at=(-3.6, 4.4, 12), to=(1.4, 2.9, 0), lens=50, man=(3.3, 0, -.6))))

def jackal():
    """Runs in packs, faster than anybody. The jaw does not let go."""
    h = Hunter("jackal"); B = h.bone("Body"); B.loft("Frame", [(0, .1, 2.0, .35, .3), (0, .1, 1.2, .5, .45), (0, .0, 0, .5, .5), (0, .05, -1.4, .66, .7), (0, .15, -2.1, .4, .45)], p=3)
    B.loft("Armor", [(0, .55, -2.25, .3, .24), (0, .48, -1.9, .72, .5), (0, .38, -.9, .86, .66), (0, .28, -.3, .62, .48)], p=3, n=16); B.loft("Armor", [(0, .32, .7, .44, .36), (0, .36, 1.0, .66, .5), (0, .32, 1.8, .62, .48), (0, .25, 2.2, .3, .26)], p=3, n=16)
    for i in range(5): B.ring("Steel" if i % 2 else "Rubber", .47, .07, (0, .08, -.22 + .2*i), axis="z", seg=20)
    for i in range(7): z = -1.9 + .56*i; t = .52; B.blade("Steel", [(0, .75, z, .06, .19), (0, .75 + t*.55, z + .28, .04, .12), (0, .75 + t, z + .72, .005, .01)])
    for q in B.both(): q.hose([(.5, .1, -.9), (.78, -.15, -.3), (.7, -.1, .5), (.45, .2, 1.1)], .07); q.box("Frame", (.06, .3, .7), (.84, .42, -1.15), bev=.01); q.box("Glow", (.05, .05, .5), (.875, .42, -1.15), bev=0)
    N = h.bone("Neck", "Body", (0, .35, -2.0), (40, 0, 0)); n = N.at(0, 0, 0, (-90, 0, 0)); ribs(n, 4, 0, .26, .3)
    for q in N.both(): q.piston((.34, -.1, .1), (.3, .02, -1.0), .08)
    D = h.bone("Head", "Neck", (0, 0, -1.1), (-40, 0, 0)); D.loft("Armor", [(0, .22, .45, .28, .24), (0, .3, .1, .52, .40), (0, .24, -.6, .46, .32), (0, .12, -1.2, .34, .24), (0, .08, -1.5, .24, .17)], p=3, n=16); D.box("Frame", (.7, .22, 1.5), (0, -.02, -.6), bev=.04, top=(.9, .95))
    for q in D.both(): q.box("Glow", (.06, .085, .44), (.45, .3, -.62), (0, 11, -8), bev=0); q.box("Armor", (.1, .16, .7), (.47, .43, -.55), (4, 11, 0), bev=.03); q.loft("Armor", [(.40, .40, .05, .05, .2), (.50, .60, .5, .05, .17), (.56, .70, 1.0, .02, .05)], n=8, p=3); q.rod("Frame", (.3, -.05, .12), (.6, -.05, .12), .22, bev=.03)
    for i in range(7):
        for q in D.both(): q.blade("Steel", [(.33 - .018*i, -.08, -.42 - .155*i, .03, .07), (.33 - .018*i, -.5 - (.18 if i == 5 else 0), -.46 - .155*i, .004, .006)])
    J = h.bone("Jaw", "Head", (0, -.08, .12)); J.loft("Armor", [(0, -.12, .15, .36, .14), (0, -.24, -.6, .36, .16), (0, -.2, -1.25, .28, .13), (0, -.14, -1.52, .18, .1)], p=3); J.box("Blood", (.36, .06, 1.2), (0, -.06, -.8), bev=.01)
    for i in range(7):
        for q in J.both(): q.blade("Steel", [(.29 - .016*i, -.12, -.48 - .155*i, .03, .07), (.29 - .016*i, .24 + (.16 if i == 6 else 0), -.5 - .155*i, .004, .006)])
    for q in J.both(): q.piston((.38, -.1, -.1), (.36, -.2, -.75), .06)
    for m, n in SIDES:
        for z, w, k in ((-1.45, "Fore", 0), (1.5, "Hind", 1)):
            a = side(h.bone(n+w+"A", "Body", (.78*m, .1, z)), m); a.limb(1.55, .36, .25); b = side(h.bone(n+w+"B", n+w+"A", (0, -1.55, 0)), m); b.limb(1.5, .25, .17, spikes=1 if k == 0 else 0); c = side(h.bone(n+w+"C", n+w+"B", (0, -1.5, 0)), m); c.limb(.9, .17, .13, hose=False, piston=False)
            f = side(h.bone(n+w+"F", n+w+"C", (0, -.9, 0)), m); f.joint(.16, .2)
            for x in (-.2, 0, .2): f.at(x, -.02, 0, (0, -x*90, 0)).blade("Steel", [(0, 0, .1, .08, .13), (0, .0, -.4, .075, .13), (0, -.16, -.85, .01, .015)])
    q = "Body"
    for i in range(7): t = h.bone(f"Tail{i}", q, (0, .25 if i == 0 else 0, 2.1 if i == 0 else .5), (0, 0, 0)); r = .16 - .016*i; t.rod("Rubber", (0, 0, 0), (0, 0, .42), r, r*.9); t.rod("Steel", (0, 0, .4), (0, 0, .52), r*1.15); q = f"Tail{i}"
    t.blade("Steel", [(0, 0, .5, .05, .2), (0, 0, .9, .04, .16), (0, 0, 1.5, .005, .01)])
    p = dict(Body=(-7, 0, 0), Neck=(-28, 12, 0), Head=(24, 10, 8), Jaw=(-34, 0, 0), RForeA=(34, 0, 3), RForeB=(-20, 0, 0), RForeC=(-8, 0, 0), RForeF=(10, 0, 0), LForeA=(-14, 0, -3), LForeB=(-34, 0, 0), LForeC=(50, 0, 0), LForeF=(4, 0, 0), RHindA=(12, 0, 3), RHindB=(-60, 0, 0), RHindC=(56, 0, 0), RHindF=(0, 0, 0), LHindA=(44, 0, -3), LHindB=(-66, 0, 0), LHindC=(44, 0, 0), LHindF=(-14, 0, 0), Tail0=(-26, 0, 0), Tail1=(-12, 10, 0), Tail2=(-8, 12, 0), Tail3=(6, 14, 0), Tail4=(12, 12, 0), Tail5=(14, 10, 0))
    return h, p, dict(at=(8.2, 2.7, -11.4), to=(-.1, 2.2, -.7), lens=46, man=(-4.2, 0, 1.6), stand=3.3, feet=[("RForeB", "RForeF", 0), ("LHindB", "LHindF", 0), ("RHindB", "RHindF", 0)])

def leg(h, name, parent, at, yaw, a, b, r, foot="Steel"):
    """A leg of an insect: it goes out along its +X, up and then down to a point. Turn about Z to raise it."""
    c = h.bone(name+"Hip", parent, at, (0, yaw, 0)); c.ball("Frame", (0, 0, 0), r*1.2); c.rod("Steel", (0, 0, 0), (r*1.6, 0, 0), r*.7)
    f = h.bone(name+"Up", name+"Hip", (r*1.6, 0, 0)).at(rot=(0, 0, 90)).at(rot=(0, 90, 0)); f.limb(a, r, r*.72)
    t = h.bone(name+"Low", name+"Up", (a, 0, 0)).at(rot=(0, 0, 90)).at(rot=(0, 90, 0)); t.limb(b*.62, r*.75, r*.5, spikes=2); t.blade(foot, [(0, -b*.55, 0, r*.3, r*.6), (0, -b*.75, r*.25, r*.24, r*.5), (0, -b, 0, .005, .01)])
    return c

def weaver():
    """Walks on walls and ceilings and reels in whoever it hits with the cable."""
    h = Hunter("weaver"); B = h.bone("Body"); B.loft("Frame", [(0, -.1, 1.0, .5, .3), (0, -.1, 0, .85, .42), (0, -.1, -1.1, .55, .32)], p=2.6); B.loft("Armor", [(0, .32, .95, .4, .2), (0, .36, .4, .82, .42), (0, .36, -.5, .86, .44), (0, .2, -1.2, .56, .3), (0, .05, -1.55, .3, .16)], p=2.6, n=16)
    B.at(0, .80, -.2, (90, 0, 0)).word("WS-08", .3)
    for x, y, r in ((.2, .1, .15), (.48, .22, .1), (.16, .38, .085), (.36, .47, .06)):                 # eight eyes
        for q in B.both(): q.eye((x, y, -1.42 + abs(x)*.3 + (y - .1)*.45), r, way=(x*.8, .15, -1))
    for q in B.both():
        k = q.at(.22, -.25, -1.35, (18, 0, 6)); k.joint(.16, .14); k.loft("Armor", [(0, 0, 0, .15, .17), (0, -.4, -.06, .13, .15), (0, -.6, 0, .08, .1)], p=3); k.at(0, -.5, 0).claw(1.0, .12, bend=-.5)
        q.piston((.45, -.2, -.7), (.3, -.55, -1.35), .06)
    A = h.bone("Drum", "Body", (0, .25, 1.0)); A.joint(.3, .4); d = A.at(0, .55, 1.75)
    for x in (-1.12, 1.12): d.rod("Armor", (x - .1, 0, 0), (x + .1, 0, 0), 1.62, seg=28, bev=.06); d.rod("Frame", (x*1.0 - .16, 0, 0), (x + .16, 0, 0), .75, seg=20); d.rod("Steel", (x*1.0 - .2, 0, 0), (x + .2, 0, 0), .3, seg=8); [d.rod("Frame", (x - .13, 1.18*math.cos(i*math.pi/4), 1.18*math.sin(i*math.pi/4)), (x + .13, 1.18*math.cos(i*math.pi/4), 1.18*math.sin(i*math.pi/4)), .2, seg=10) for i in range(8)]
    for i in range(13): d.ring("Steel" if i % 4 else "Rubber", 1.22, .085, (-.93 + .155*i, 0, 0), seg=40, n=6, p=2)       # wound cable
    for x in (-.5, .5): A.box("Frame", (.2, .3, 1.9), (x*1.4, .2, .9), (-14, 0, 0), bev=.04)
    s = A.at(0, .5, 3.35, (0, 0, 0)); s.rod("Frame", (0, .1, -.3), (0, -.1, .5), .34, .2); s.rod("Steel", (0, -.1, .5), (0, -.15, .75), .16, .1); [s.at(0, -.1, .5, (0, 0, 120*i)).blade("Steel", [(0, .1, 0, .04, .1), (0, .3, .4, .03, .08), (0, .05, .85, .005, .01)]) for i in range(3)]
    p = dict(Body=(0, 0, 0), Drum=(-22, 0, 0))
    for m, n in SIDES:
        for i, (z, y) in enumerate(((-.95, 52), (-.35, 18), (.3, -16), (.85, -44))):
            leg(h, f"{n}{i}", "Body", (.72*m, 0, z), y if m > 0 else 180 - y, 2.7 - .2*(i in (1, 2)), 3.9, .27); up = 46 + (6 if (i + (m > 0)) % 2 else -4); p[f"{n}{i}Up"] = (0, 0, up); p[f"{n}{i}Low"] = (0, 0, -up - 72 + 4*i)
    p["R0Up"], p["R0Low"], p["R0Hip"] = (0, 0, 50), (0, 0, -52), (0, -24, 0)
    return h, p, dict(at=(8.0, 5.6, -13.5), to=(0, 1.9, 0), lens=47, man=(-6.0, 0, 3.2), stand=1.75, feet=[(f"{n}{i}Low", f"{n}{i}Low", 2) for n in "RL" for i in range(4) if (n, i) != ("R", 0)])

def centipede():
    """Comes out of a vent and winds round whoever is under it."""
    h = Hunter("centipede"); D = h.bone("Head", None); D.loft("Armor", [(0, .1, .45, .5, .3), (0, .16, .1, .72, .42), (0, .1, -.5, .62, .36), (0, 0, -.95, .36, .2)], p=2.8, n=16); D.loft("Frame", [(0, -.22, .3, .5, .2), (0, -.25, -.7, .38, .16)], p=3)
    for q in D.both():
        q.box("Glow", (.34, .07, .06), (.3, .16, -.86), (0, -28, 10), bev=0); q.eye((.5, .2, -.52), .09, way=(.7, .3, -.7)); k = q.at(.45, -.2, -.6, (90, 0, 0)).at(rot=(0, 90, 0)); k.joint(.17, .16); q.blade("Steel", [(.5, -.2, -.6, .09, .16), (.86, -.22, -1.15, .08, .16), (.72, -.24, -1.75, .06, .12), (.12, -.26, -2.15, .005, .01)], side=(0, 1, 0))
        q.hose([(.3, .4, -.6), (.6, .95, -1.2), (.95, 1.2, -2.0), (1.1, 1.0, -2.8)], .03); [q.blade("Steel", [(.1 + .12*i, -.35, -.75 + .12*i, .03, .05), (.08 + .1*i, -.7, -.85 + .12*i, .004, .006)]) for i in range(3)]
    p = {}; prev = "Head"; n = 17
    for i in range(n):
        s = 1.0 if i < 11 else 1 - .075*(i - 10); b = h.bone(f"S{i}", prev, (0, 0, .42 if i == 0 else .82*s)); prev = f"S{i}"
        b.ball("Rubber", (0, -.05, 0), .32*s); b.loft("Frame", [(0, -.08, .05, .4*s, .26*s), (0, -.08, .4*s, .55*s, .3*s), (0, -.08, .75*s, .4*s, .26*s)], p=3)
        b.loft("Armor", [(0, .2*s, -.06, .52*s, .16*s), (0, .22*s, .14*s, .80*s, .3*s), (0, .2*s, .6*s, .84*s, .3*s), (0, .24*s, .86*s, .66*s, .24*s)], p=2.8, n=16); b.blade("Steel", [(0, .46*s, .35*s, .05, .16*s), (0, .72*s, .62*s, .035, .1*s), (0, .82*s, 1.0*s, .005, .01)]); b.bolts([(x*s, .47*s, .3*s) for x in (-.45, .45)], (0, 1, 0), .05*s)
        if i % 4 == 1: b.at(.36*s, .53*s, .45*s, (90, 0, 0)).word("05", .3*s)
        for q in b.both(): q.box("Glow", (.04, .05, .22*s), (.83*s, .16*s, .38*s), bev=0)
        for m, w in SIDES:
            u = side(h.bone(f"{w}{i}A", f"S{i}", (.6*m*s, -.1, .38*s)), m); u.ball("Frame", (0, 0, 0), .14*s); u.loft("Armor", [(0, 0, 0, .08*s, .09*s), (.35*s, .02, 0, .12*s, .11*s), (.8*s, 0, 0, .07*s, .07*s)], side=(0, 0, 1), n=8, p=3)
            v = side(h.bone(f"{w}{i}B", f"{w}{i}A", (.8*m*s, 0, 0)), m); v.rod("Steel", (0, 0, -.1*s), (0, 0, .1*s), .1*s, seg=10); v.blade("Steel", [(0, .05, 0, .06*s, .09*s), (.25*s, -.45*s, 0, .05*s, .08*s), (.2*s, -1.15*s, 0, .005, .01)], side=(0, 0, 1))
            k = math.sin(i*1.05 + (0 if m > 0 else 1.6)); p[f"{w}{i}A"] = (0, 24*k*m*(1 if m > 0 else 1), (10 + 12*max(0, math.cos(i*1.05 + (0 if m > 0 else 1.6))))*m); p[f"{w}{i}B"] = (0, 0, -8*m)
    t = h.bone("End", prev, (0, 0, .5))
    for q in t.both(): q.blade("Steel", [(.12, 0, 0, .05, .1), (.4, .1, .7, .04, .09), (.3, .05, 1.5, .005, .01)])
    # reared up in front: the head looks ahead, the body goes down behind it and then away in a curve
    p["Head"] = (-6, 0, 0); p["S0"] = (22, 0, 0)
    for i, x in ((1, 20), (2, 18), (3, 8), (4, -6), (5, -20), (6, -24), (7, -12)): p[f"S{i}"] = (x, 0, 0)
    for i, y in ((8, 22), (9, 26), (10, 26), (11, 22), (12, 8), (13, -18), (14, -26), (15, -26), (16, -22)): p[f"S{i}"] = (0, y, 0)
    return h, p, dict(at=(6.4, 5.0, -10.5), to=(1.0, 2.0, 2.4), lens=43, man=(-3.4, 0, 1.6))

def scorpion():
    """Cuts doors open with what is on its tail. A locked room is no place to hide."""
    h = Hunter("scorpion"); B = h.bone("Body"); B.loft("Frame", [(0, -.1, 1.9, .5, .3), (0, -.1, 0, 1.0, .46), (0, -.1, -1.7, .7, .34)], p=3)
    for i in range(5): z = 1.7 - .74*i; w = .74 + .09*i; B.loft("Armor", [(0, .22, z + .45, w*.8, .26), (0, .3, z + .2, w, .4), (0, .32, z - .3, w*1.04, .4), (0, .28, z - .48, w*.86, .3)], p=3, n=16); B.bolts([(x*w, .71, z - .05) for x in (-.62, .62)], (0, 1, 0), .06)
    B.at(0, .725, -.52, (90, 0, 0)).word("WS-11", .34); B.box("Warn", (1.25, .04, .26), (0, .715, -1.18), bev=0)
    for q in B.both(): q.box("Glow", (.5, .09, .08), (.36, .16, -1.93), (0, -16, 12), bev=0); q.box("Armor", (.7, .18, .3), (.38, .32, -1.86), (0, -16, 12), bev=.04); q.at(.2, -.2, -1.8, (30, 0, 0)).claw(.75, .09); q.at(.45, -.2, -1.75, (30, 0, 0)).claw(.6, .08)
    p = {}
    for m, n in SIDES:
        for i, (z, y) in enumerate(((-.7, 22), (.2, -8), (1.1, -38))): leg(h, f"{n}{i}", "Body", (.95*m, -.05, z), y if m > 0 else 180 - y, 1.9, 2.7, .24); up = 34 + (7 if (i + (m > 0)) % 2 else -3); p[f"{n}{i}Up"] = (0, 0, up); p[f"{n}{i}Low"] = (0, 0, -up - 70)
        a = h.bone(n+"ArmA", "Body", (.75*m, .05, -1.5), (0, 40 if m > 0 else 140, 0)).at(rot=(0, 0, 90)).at(rot=(0, 90, 0)); a.limb(1.7, .34, .3); b = h.bone(n+"ArmB", n+"ArmA", (1.7, 0, 0)).at(rot=(0, 0, 90)).at(rot=(0, 90, 0)); b.limb(1.3, .32, .28)
        c = side(h.bone(n+"Claw", n+"ArmB", (1.3, 0, 0), (0, -90, 0)), m)                  # its -Z is the way the arm goes
        c.joint(.3, .3); c.loft("Armor", [(0, 0, 0, .3, .3), (.05, .02, -.5, .62, .44), (.05, .02, -1.1, .58, .4), (.1, 0, -1.5, .3, .28)], p=2.8, n=16); c.blade("Steel", [(.42, 0, -1.2, .24, .26), (.62, 0, -2.0, .16, .22), (.42, 0, -2.8, .08, .14), (.05, 0, -3.2, .005, .01)], side=(0, 1, 0)); c.piston((-.3, .36, -.3), (-.4, .3, -1.25), .08)
        for k in range(4): c.blade("Steel", [(.42 + .06*math.sin(k), 0, -1.6 - .3*k, .05, .1), (.12, 0, -1.68 - .3*k, .004, .006)], side=(0, 1, 0))
        d = side(h.bone(n+"Pinch", n+"Claw", (-.32*m, 0, -1.15)), m); d.rod("Frame", (0, -.3, 0), (0, .3, 0), .2, bev=.03); d.blade("Steel", [(0, 0, 0, .2, .2), (-.28, 0, -.7, .14, .18), (-.16, 0, -1.4, .07, .12), (.22, 0, -1.85, .005, .01)], side=(0, 1, 0)); p[n+"Pinch"] = (0, 16*m, 0); p[n+"Claw"] = (0, 0, 0)
    p.update(RArmA=(0, 0, 14), RArmB=(0, 62, -8), LArmA=(0, 0, 26), LArmB=(0, -58, -10))
    prev = "Body"
    for i in range(7):
        w = .42 - .025*i; L = 1.05 + .04*i; t = h.bone(f"T{i}", prev, (0, .15, 1.95) if i == 0 else (0, 0, L - .04)); prev = f"T{i}"; t.joint(w*.75, w*.9); t.loft("Armor", [(0, .05, .1, w*.75, w*.7), (0, .08, .3, w*1.12, w*1.05), (0, .08, L*.7, w*1.05, w*.98), (0, .05, L*.88, w*.7, w*.65)], p=3, n=14); t.rod("Rubber", (0, 0, 0), (0, 0, L), w*.6); t.hose([(0, -w*.6, 0), (0, -w*1.35, L*.5), (0, -w*.6, L)], .07); t.box("Frame", (w*.6, .08, L*.34), (0, .08 + w*1.02, L*.5), bev=.02)
        p[f"T{i}"] = ((-34, -30, -30, -28, -30, -30, -26)[i], 0, 0)
    s = h.bone("Torch", prev, (0, 0, 1.3)); s.joint(.3, .34); s.rod("Armor", (0, 0, .1), (0, 0, .8), .42, .34, seg=16, bev=.05); s.rod("Frame", (0, 0, .75), (0, 0, 1.3), .24, .2); s.rod("Steel", (0, 0, 1.25), (0, 0, 1.6), .19, .11); s.rod("Hot", (0, 0, 1.58), (0, 0, 2.2), .075, .01)
    for q in s.both(): q.rod("Warn", (.42, .2, .1), (.42, .2, .95), .17, bev=.04); q.hose([(.42, .2, .9), (.36, .2, 1.2), (.15, .05, 1.4)], .045)
    s.box("Glow", (.3, .06, .06), (0, .4, .5), bev=0); p["Torch"] = (-14, 0, 0)
    return h, p, dict(at=(6.6, 4.6, -13.8), to=(.7, 2.4, -.6), lens=44, man=(-5.6, 0, 2.4), stand=1.45, feet=[(f"{n}{i}Low", f"{n}{i}Low", 2) for n in "RL" for i in range(3)])

def maw():
    """Low and slow, and nothing stops it. The hooks pull you in."""
    h = Hunter("maw"); B = h.bone("Body"); B.box("Frame", (4.2, 1.2, 6.0), (0, 1.5, .5), bev=.1); B.box("Armor", (4.7, 1.9, 3.7), (0, 2.8, 1.7), bev=.16, top=(.8, .8), push=.2); B.box("Armor", (3.6, .8, 1.8), (0, 4.0, 1.9), bev=.12, top=(.8, .75))
    for q in B.both():
        q.loft("Armor", [(2.3, 2.1, -.2, .3, 1.5), (2.45, 2.2, -1.7, .34, 1.7), (2.4, 2.3, -3.0, .3, 1.75), (2.2, 2.4, -3.8, .16, 1.5)], p=4, n=12)                          # the cheeks
        for k in range(5): q.blade("Steel", [(2.3 - .04*k, .75 + .82*k, -3.65, .09, .22), (2.15 - .1*k, .75 + .82*k, -4.1, .07, .17), (1.75 - .1*k, .75 + .82*k, -4.55, .005, .01)], side=(0, 1, 0))
        q.eye((1.05, 4.75, -1.62), .2); q.box("Glow", (.8, .1, .06), (.55, 4.3, -2.62), (0, 0, -9), bev=0); q.piston((2.0, 4.0, 1.2), (2.1, 4.1, -1.6), .17); q.rod("Frame", (1.5, 4.0, 3.2), (1.5, 5.6, 3.5), .2, .24); q.rod("Rubber", (1.5, 5.55, 3.49), (1.5, 5.66, 3.51), .19)
        q.hose([(1.9, 3.4, 3.3), (2.7, 3.2, 2.5), (2.6, 3.2, 1.0), (2.3, 3.5, -.2)], .12); q.hose([(1.7, 3.6, 3.3), (2.5, 3.6, 2.7), (2.5, 3.6, 1.2), (2.2, 3.8, -.1)], .09)
    B.loft("Armor", [(0, 4.3, .4, 1.7, .5), (0, 4.45, -1.0, 2.05, .52), (0, 4.2, -2.5, 2.1, .42), (0, 3.95, -3.3, 1.9, .2)], p=4, n=16); [B.blade("Steel", [(x, 3.85, -3.15, .12, .2), (x*.98, 3.2 - .25*((i + 1) % 2), -3.5, .06, .11), (x*.97, 2.75 - .3*((i + 1) % 2), -3.45, .005, .01)]) for i, x in enumerate((-1.6, -1.07, -.53, 0, .53, 1.07, 1.6))]
    B.box("Warn", (2.6, .04, .4), (0, 4.90, -1.4), (-5, 0, 0), bev=0); B.at(0, 4.02, -3.42, (22, 0, 0)).word("WS-02", .3); B.box("Blood", (3.9, 2.9, .2), (0, 2.5, -.25), bev=0); [B.box("Glow", (.09, 2.5, .06), (x, 2.5, -.36), bev=0) for x in (-1.75, 1.75)]
    B.loft("Armor", [(0, .75, -1.2, 2.1, .3), (0, .65, -2.8, 2.15, .28), (0, .45, -4.2, 2.0, .1)], p=4, n=12); [B.blade("Steel", [(x, .55, -4.0, .16, .14), (x, .75, -4.7, .005, .01)]) for x in (-1.6, -.8, 0, .8, 1.6)]
    for i, (y, z) in enumerate(((1.6, -2.1), (2.95, -1.55))):                                         # the drums
        d = h.bone(f"Drum{i}", "Body", (0, y, z)); d.rod("Frame", (-2.05, 0, 0), (2.05, 0, 0), .5, seg=20)
        for k in range(9):
            x = -1.8 + .45*k; d.rod("Steel", (x - .07, 0, 0), (x + .07, 0, 0), .62, seg=20)
            for t in range(6): a = math.radians(60*t + 27*k + 30*i); c, s = math.cos(a), math.sin(a); d.blade("Steel", [(x, c*.55, s*.55, .09, .2), (x, c*.82 - s*.1, s*.82 + c*.1, .06, .13), (x, c*1.05 - s*.34, s*1.05 + c*.34, .005, .01)])
    p = dict(Drum0=(20, 0, 0), Drum1=(-14, 0, 0))
    for m, n in SIDES:
        t = side(h.bone(n+"Track", "Body", (2.75*m, 1.2, .8)), m); t.box("Frame", (.8, 1.0, 5.0), (0, 0, 0), bev=.1); L = 2.6; R = 1.0; N = 40; per = 4*L + 2*math.pi*R
        for i in range(N):
            d = per*i/N
            if d < 2*L: y, z, a = R, -L + d, 0
            elif d < 2*L + math.pi*R: q = (d - 2*L)/R; y, z, a = R*math.cos(q), L + R*math.sin(q), q
            elif d < 4*L + math.pi*R: y, z, a = -R, L - (d - 2*L - math.pi*R), math.pi
            else: q = (d - 4*L - math.pi*R)/R; y, z, a = -R*math.cos(q), -L - R*math.sin(q), math.pi + q
            t.box("Rubber", (1.15, .16, per/N*.86), (0, y, z), (math.degrees(a), 0, 0), bev=.03); t.at(0, y, z, (math.degrees(a), 0, 0)).box("Steel", (1.2, .16, .1), (0, .1, 0), bev=.02)
        for z in (-2.6, 2.6): t.rod("Frame", (-.45, 0, z), (.5, 0, z), .84, seg=24, bev=.05); t.rod("Steel", (.4, 0, z), (.58, 0, z), .34, seg=10)
        for z in (-1.3, 0, 1.3): t.rod("Frame", (-.45, -.42, z), (.48, -.42, z), .5, seg=20, bev=.05); t.rod("Steel", (.4, -.42, z), (.54, -.42, z), .2, seg=8)
        t.box("Armor", (1.3, .14, 5.2), (.05, 1.32, 0), bev=.04); t.box("Armor", (.12, .7, 4.4), (.62, .72, 0), bev=.04, low=(1, .9)); t.at(.69, .74, -.9, (0, -90, 0)).word("WS-02", .42)
        a = h.bone(n+"HookA", "Body", (2.1*m, 4.7, -.4), (0, 72 if m > 0 else 108, 0)).at(rot=(0, 0, 90)).at(rot=(0, 90, 0)); a.limb(2.6, .36, .28); b = h.bone(n+"HookB", n+"HookA", (2.6, 0, 0)).at(rot=(0, 0, 90)).at(rot=(0, 90, 0)); b.limb(2.4, .3, .22)
        c = h.bone(n+"Hook", n+"HookB", (2.4, 0, 0)).at(rot=(0, 0, 90)).at(rot=(0, 90, 0)); c.joint(.24, .24)
        for k in (0, 120, 240): c.at(0, -.1, 0, (0, k, 0)).blade("Steel", [(0, 0, -.12, .09, .13), (0, -.55, -.55, .08, .13), (0, -1.15, -.5, .06, .1), (0, -1.5, -.08, .005, .01)])
    p.update(RHookA=(0, 0, 30), RHookB=(0, 0, -62), RHook=(0, 0, -24), LHookA=(0, 0, 46), LHookB=(0, 0, -50), LHook=(0, 0, -30))
    return h, p, dict(at=(9.0, 5.0, -16.0), to=(0, 3.0, -.6), lens=46, man=(-5.6, 0, 2.0))

def ripsaw():
    """A wheel of teeth. It cannot turn quickly, and that is the only thing in your favour."""
    h = Hunter("ripsaw"); W = h.bone("Wheel"); R = 3.1; W.ring("Frame", R - .25, .28, b=.5, seg=64, p=4); W.ring("Steel", R + .02, .1, b=.3, seg=64, p=4); W.ring("Armor", R - .62, .2, b=.62, seg=64, p=4)
    for i in range(33):
        t = 2*math.pi*i/33; c, s = math.cos(t), math.sin(t); x = (-.26, .26, 0)[i % 3]; f = lambda r, d: (r*c - d*s, r*s + d*c)
        W.blade("Steel", [(x, *f(R - .1, 0), .13, .38), (x*1.25, *f(R + .36, .18), .09, .22), (x*1.4, *f(R + .74, .6), .005, .01)])
    for i in range(16):
        t = 2*math.pi*(i + .5)/16; c, s = math.cos(t), math.sin(t)
        for q in W.both(): q.rod("Steel", (.6, (R - .62)*c, (R - .62)*s), (.69, (R - .62)*c, (R - .62)*s), .09, seg=6)
    for i in range(5):
        t = 2*math.pi*i/5; c, s = math.cos(t), math.sin(t); u, v = math.cos(t + .5), math.sin(t + .5)
        for q in W.both(): q.loft("Frame", [(.36, .6*c, .6*s, .14, .3), (.4, 1.5*u, 1.5*v, .12, .24), (.36, 2.45*u, 2.45*v, .12, .34)], n=8, p=3)
    W.rod("Steel", (-1.6, 0, 0), (1.6, 0, 0), .3, seg=16)
    C = h.bone("Pods")
    for m, q in ((1, C), (-1, C.flip())):                                                                      # stay level while it rolls
        q.rod("Frame", (.55, 0, 0), (.95, 0, 0), .8, seg=24, bev=.05); q.loft("Armor", [(1.3, .05, 1.55, .2, .3), (1.35, .1, .9, .44, .72), (1.38, .1, -.4, .5, .86), (1.32, 0, -1.3, .4, .6), (1.25, -.08, -1.7, .22, .3)], p=2.8, n=16)
        q.eye((1.3, .0, -1.66), .2); q.box("Glow", (.06, .08, .8), (1.87, .2, -.5), bev=0); q.box("Armor", (.14, .3, 1.2), (1.86, .46, -.4), (0, 0, 12), bev=.04); q.hose([(1.35, .75, .7), (1.2, 1.2, .1), (.9, .8, -.4)], .07); q.hose([(1.35, -.55, .7), (1.2, -1.1, .1), (.9, -.7, -.4)], .07); [q.box("Frame", (.05, .08, .5), (1.86, -.18 - .15*k, -.1), bev=0) for k in range(3)]
        q.at(1.9, .2, .55, (0, -90 if True else 90, 0)).word("WS-06" if m > 0 else "", .3) if m > 0 else None
        q.joint(.1, .1); q.rod("Steel", (1.6, -.3, .5), (2.05, -.45, .5), .16)
        q.loft("Armor", [(2.0, -.4, .5, .18, .22), (2.7, -.7, .2, .16, .22), (3.4, -1.3, -.3, .1, .14)], side=(0, 0, 1), n=10, p=3); q.piston((1.7, .1, .6), (2.75, -.6, .3), .07); q.blade("Steel", [(3.35, -1.2, -.2, .06, .24), (3.75, -1.6, -1.0, .05, .22), (3.6, -1.9, -2.1, .035, .14), (3.0, -2.0, -2.9, .005, .01)], side=(0, 1, 0))
    p = dict(Wheel=(0, 0, 0)); return h, p, dict(at=(7.8, 3.0, -14.2), to=(-.3, 3.6, 0), lens=48, man=(-5.4, 0, 1.6), sink=.4, lean=(0, 0, -9))

def screamer():
    """Its horn takes your sight and your balance, and tells the rest of them where you are."""
    h = Hunter("screamer"); B = h.bone("Body"); B.rod("Frame", (0, -.5, 0), (0, .5, 0), .75, seg=20, bev=.08); B.rod("Armor", (0, -.32, 0), (0, .3, 0), .98, .9, seg=12, bev=.08); B.rod("Steel", (0, -.95, 0), (0, -.45, 0), .3, .5); B.eye((0, -.95, 0), .2, way=(0, -1, 0)); [B.hose([(.4*math.cos(a), -.5, .4*math.sin(a)), (.7*math.cos(a), -1.4 - .4*(i % 3), .7*math.sin(a)), (.45*math.cos(a + .4), -2.3 - .7*(i % 3), .45*math.sin(a + .4))], .055) for i, a in enumerate((.3, 1.4, 2.4, 3.5, 4.5, 5.5))]
    p = {}
    for i, y in enumerate((28, 152, 270)):
        leg(h, f"L{i}", "Body", (.8*math.cos(math.radians(y)), 0, -.8*math.sin(math.radians(y))), y, 3.3, 6.6, .3); p[f"L{i}Up"] = (0, 0, 40); p[f"L{i}Low"] = (0, 0, -44 - 72)
    
    N = h.bone("Neck", "Body", (0, .5, 0)); ribs(N, 4, 0, .27, .36)
    for q in N.both(): q.piston((.62, -.1, .1), (.62, 1.2, .2), .1)
    D = h.bone("Head", "Neck", (0, 1.35, 0)); D.joint(.45, .62); D.loft("Armor", [(0, .35, 1.5, .45, .45), (0, .42, 1.1, .85, .8), (0, .42, .2, .85, .8), (0, .35, -.3, .5, .5)], p=2.8, n=16)
    P = [(-.2, .42), (-.7, .46), (-1.2, .62), (-1.7, .95), (-2.15, 1.5), (-2.45, 2.15), (-2.5, 2.3), (-2.4, 2.24), (-2.05, 1.42), (-1.6, .86), (-1.1, .5), (-.6, .3)]                    # the horn: out along its skin, and back inside
    D.loft("Armor", [(0, .4, z, r, r) for z, r in P[:6]], n=28, p=2, caps=False); bm_in = [(0, .4, z, r, r) for z, r in P[7:]]; D.loft("Frame", bm_in, n=28, p=2, caps=False); D.ring("Steel", 2.2, .09, (0, .4, -2.46), axis="z", seg=28, p=2)
    for i in range(10): a = 2*math.pi*i/10; D.loft("Frame", [(math.cos(a)*(r + .04), .4 + math.sin(a)*(r + .04), z, .05, .05) for z, r in P[1:6]], side=(-math.sin(a), math.cos(a), 0), n=6, p=3)
    for i in range(18): a = 2*math.pi*i/18; c, s = math.cos(a), math.sin(a); D.blade("Steel", [(1.75*c, .4 + 1.75*s, -2.25, .06, .1), (1.45*c, .4 + 1.45*s, -2.6, .04, .07), (1.15*c, .4 + 1.15*s, -2.75, .004, .006)], side=(-s, c, 0))
    D.ball("Glow", (0, .4, -.85), .32); D.ring("Glow", .72, .035, (0, .4, -1.5), axis="z", seg=28, p=2); D.at(.88, .45, .65, (0, -90, 0)).word("WS-09", .36)
    for q in D.both():
        q.box("Frame", (.3, .3, .5), (1.0, .55, .6), bev=.04)
        for y in (.05, .85): q.loft("Armor", [(1.35, y, .9, .18, .18), (1.4, y, .4, .2, .2), (1.45, y, .0, .32, .32), (1.5, y, -.2, .46, .46)], n=14, p=2); q.rod("Rubber", (1.5, y, -.19), (1.5, y, -.215), .38, seg=14); q.eye((1.5, y, -.2), .1, .05)
    D.rod("Frame", (.3, 1.1, .8), (.3, 3.1, 1.2), .05, .02); D.rod("Frame", (-.35, 1.1, .8), (-.35, 2.5, 1.1), .05, .02); D.hose([(.3, .4, 1.45), (.6, -.5, 1.7), (.4, -1.6, .8)], .09); D.hose([(-.3, .4, 1.45), (-.6, -.4, 1.6), (-.4, -1.6, .7)], .09)
    p.update(Neck=(-10, 0, 0), Head=(-4, -14, 7)); return h, p, dict(at=(8.4, 4.0, -18), to=(-.2, 4.9, 0), lens=50, size=(1000, 1200), man=(-5.0, 0, 3.0), stand=4.6, feet=[(f"L{i}Low", f"L{i}Low", 2) for i in range(3)])

def mimic():
    """A supply crate, until somebody reaches for it."""
    h = Hunter("mimic"); B = h.bone("Box"); w, t, d = 4.2, 1.7, 2.7
    B.box("Frame", (w - .1, .2, d - .1), (0, .1, 0), bev=.03)
    for z in (-1, 1): B.box("Armor", (w, t, .16), (0, t/2, z*(d/2 - .08)), bev=.04)
    for x in (-1, 1): B.box("Armor", (.16, t, d), (x*(w/2 - .08), t/2, 0), bev=.04); B.box("Frame", (.12, .18, .9), (x*(w/2 + .12), t*.62, 0), bev=.04); [B.box("Frame", (.2, .22, .1), (x*(w/2 + .06), t*.62, z), bev=.02) for z in (-.42, .42)]
    for x in (-1, 1):
        for z in (-1, 1): B.box("Frame", (.34, t + .04, .34), (x*(w/2 - .12), t/2, z*(d/2 - .12)), bev=.05); B.bolts([(x*(w/2 - .12), y, z*(d/2 + .05)) for y in (.3, t - .3)], (0, 0, z), .06)
    for x in (-1.15, 1.15): B.box("Frame", (.2, t, .06), (x, t/2, -d/2 - .02), bev=.02); B.box("Steel", (.3, .3, .1), (x, t - .12, -d/2 - .07), bev=.03)
    B.at(0, 1.02, -d/2 - .012).word("SUPPLY", .52); B.at(0, .55, -d/2 - .012).word("MEDICAL  WS-04", .24); B.box("Blood", (w - .4, .1, d - .4), (0, .5, 0), bev=0)
    for i in range(11): x = -1.8 + .36*i; B.blade("Steel", [(x, t - .08, -d/2 + .22, .11, .09), (x*.99, t + .38 + .16*(i % 2), -d/2 + .16, .005, .008)])
    for q in B.both(): [q.blade("Steel", [(w/2 - .24, t - .08, -.8 + .4*k, .09, .11), (w/2 - .3, t + .34, -.8 + .4*k, .005, .008)]) for k in range(5)]
    B.box("Glow", (2.4, .06, 1.2), (0, .62, .2), bev=0); [B.hose([(x, .5, .4), (x*1.1, 1.3, .2 + .3*math.sin(x*5)), (x*.7, 1.7, .9)], .08) for x in (-1.3, -.7, .6, 1.25)]
    L = h.bone("Lid", "Box", (0, t, d/2)); L.box("Armor", (w, .2, d), (0, .5, -d/2), bev=.05); L.box("Frame", (w - .3, .12, d - .3), (0, .36, -d/2), bev=0)
    for z in (-.08, -d + .08): L.box("Armor", (w, .5, .16), (0, .25, z), bev=.04)
    for x in (-1, 1): L.box("Armor", (.16, .5, d), (x*(w/2 - .08), .25, -d/2), bev=.04); L.box("Frame", (.34, .56, .34), (x*(w/2 - .12), .28, -d + .12), bev=.05); L.box("Frame", (.3, .06, d), (x*1.15, .61, -d/2), bev=.02)
    L.at(0, .605, -d/2, (90, 0, 0)).word("+", 1.6, "Mark")
    for i in range(10): x = -1.62 + .36*i; L.blade("Steel", [(x, .1, -d + .22, .11, .09), (x*.99, -.42 - .16*(i % 2), -d + .16, .005, .008)])
    for q in L.both(): [q.blade("Steel", [(w/2 - .24, .1, -.6 - .4*k, .09, .11), (w/2 - .3, -.36, -.6 - .4*k, .005, .008)]) for k in range(5)]; q.piston((1.7, -.4, -.3), (1.7, .3, -1.2), .08); q.eye((.62, .2, -1.7), .2, way=(0, -.8, -.6)); q.eye((1.2, .22, -1.45), .12, way=(0, -.8, -.6)); q.eye((.3, .22, -1.15), .1, way=(0, -.8, -.6))
    prev = "Box"; p = dict(Lid=(52, 0, 0))
    for i in range(7): g = h.bone(f"Tongue{i}", prev, (0, .8, .2) if i == 0 else (0, 0, -.62)); r = .24 - .018*i; g.rod("Rubber", (0, 0, 0), (0, 0, -.52), r, r*.95); g.rod("Steel", (0, 0, -.5), (0, 0, -.64), r*1.15); prev = f"Tongue{i}"; p[prev] = ((38, 0, -6, -18, -14, -8, 6)[i], (6, 4, 6, 4, -4, -8, -8)[i], 0)
    c = h.bone("Grab", prev, (0, 0, -.65)); c.ball("Frame", (0, 0, 0), .2); [c.at(0, 0, 0, (0, 0, 90*k + 45)).blade("Steel", [(0, .08, 0, .06, .1), (0, .45, -.4, .055, .09), (0, .4, -.95, .04, .07), (0, .06, -1.25, .005, .008)]) for k in range(4)]
    for m, n in SIDES:
        for i, (z, y) in enumerate(((-1.0, 30), (0, 0), (1.0, -30))): leg(h, f"{n}{i}", "Box", (1.95*m, .1, z), y if m > 0 else 180 - y, 1.8, 3.1, .23); up = 40 + (8 if (i + (m > 0)) % 2 else -4); p[f"{n}{i}Up"] = (0, 0, up); p[f"{n}{i}Low"] = (0, 0, -up - 74)
    p["Box"] = (8, 0, 0)
    return h, p, dict(at=(7.6, 4.4, -12.4), to=(.1, 2.9, -.4), lens=46, man=(-5.4, 0, 2.0), stand=1.55, feet=[(f"{n}{i}Low", f"{n}{i}Low", 2) for n in "RL" for i in range(3)], more=dict(mimic_shut=dict(at=(5.2, 4.8, -11.0), to=(-.9, 1.5, 0), lens=48, shut=True, man=(-3.9, 0, 1.0))))

ALL = [stalker, husk, jackal, weaver, centipede, scorpion, maw, ripsaw, screamer, mimic]
if __name__ == "__main__":
    for make in ALL:
        if ONLY and make.__name__ not in ONLY: continue
        bpy.ops.wm.read_factory_settings(use_empty=True); M = mats(); h, p, v = make(); sc, co = stage(M, SPP); objs = build(h, M); lean = v.get("lean")
        if lean: root = next(iter(h.bones)); p = {n: (tuple(a + b for a, b in zip(p.get(n, (0, 0, 0)), lean)) if not h.bones[n][0] else p.get(n, (0, 0, 0))) for n in h.bones}
        p = ground(h, p, v["feet"], v["stand"]) if "feet" in v else p; pose(h, objs, p, sink=v.get("sink", 0)); man = Hunter("man"); b = man.bone("B"); b.box("Man", (2, 2, 1), (0, 3, 0), bev=.08); b.box("Man", (1.2, 1.2, 1.2), (0, 4.65, 0), bev=.25)
        for x in (-.52, .52): b.box("Man", (.98, 2, 1), (x, 1, 0), bev=.08)
        for x in (-1.52, 1.52): b.box("Man", (.98, 2, 1), (x, 3, 0), bev=.08)
        mo = build(man, M); pose(man, mo, {}, at=v["man"]); os.makedirs(os.path.join(OUT, "renders"), exist_ok=True)
        shot(sc, co, os.path.join(OUT, "renders", make.__name__ + ".png"), v["at"], v["to"], v["lens"], v.get("size", (1200, 1000)))
        for name, w in v.get("more", {}).items():
            if "man" in w: pose(man, mo, {}, at=w["man"])
            if w.get("shut"):
                for b_, o in objs: o.hide_render = b_ not in ("Box", "Lid")
                pose(h, [x for x in objs if x[0] in ("Box", "Lid")], {})
            shot(sc, co, os.path.join(OUT, "renders", name + ".png"), w["at"], w["to"], w["lens"])
