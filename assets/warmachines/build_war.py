"""EON's war machines, built the way the walker is: slabs, panels, screws, capped joints, one red visor.
Nothing on them that an army would not order: no teeth, no claws, no animals.

Run: tools/blender.sh -b -P build_war.py -- <outdir> [only=breacher] [spp=40]      pictures only, beside the game's walker
"""
import bpy, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from war_kit import *
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(ARGS[0]) if ARGS else os.path.dirname(os.path.abspath(__file__)); SPP = next((int(a[4:]) for a in ARGS if a.startswith("spp=")), 40); ONLY = next((a[5:].split(",") for a in ARGS if a.startswith("only=")), None)
SIDES = ((1, "Right"), (-1, "Left"))
def side(p, m): return p if m > 0 else p.flip()

def breacher(W):
    """Comes through a door behind a wall of steel. Rounds do nothing to it from in front: somebody has to get behind it."""
    h = Hunter("breacher"); k = 1.22; H = h.bone("LowerTorso"); give(H, W, "LowerTorso", 1.3)
    T = h.bone("UpperTorso", "LowerTorso", (0, .55, 0))
    for i in range(4): T.rod("Rubber", (0, .02 + .2*i, 0), (0, .19 + .2*i, 0), .78 - .02*i, .82 - .02*i, seg=20)
    for q in T.both(): q.piston((.85, 0, -.45), (1.15, 1.1, -.6), .14); q.piston((.85, 0, .5), (1.15, 1.1, .7), .14)
    T.box("Frame", (3.5, 2.2, 2.1), (0, 1.95, .1), bev=.12, low=(.66, .75))
    slab(T, (3.7, 1.5, .5), (0, 2.35, -1.0), (-10, 0, 0), low=(.86, 1), panels=[("-z", .3, .5, -.95, .1, 0, "07"), ("-z", .3, .5, .95, .1, 4), ("-z", .22, .72, 0, 0)]); slab(T, (2.5, .75, .4), (0, 1.25, -.88), (16, 0, 0), low=(.7, 1), panels=[("-z", .6, .5, 0, 0, 3)])
    slab(T, (3.9, .42, 2.5), (0, 3.2, .15), (-4, 0, 0), top=(.84, .8), panels=[("+y", .5, .4, 0, .3)])
    for q in T.both():
        slab(q, (.4, 1.5, 1.7), (1.75, 1.95, .15), (0, 0, -9), panels=[("+x", .6, .55, 0, 0, 3)]); q.rod("Frame", (1.7, 2.75, 0), (2.35, 2.75, 0), .62, seg=24, bev=.06); q.rod("Steel", (1.95, 2.75, 0), (2.1, 2.75, 0), .66, seg=24)
        slab(q, (.62, .95, 1.0), (1.05, 3.75, -.15), (0, 0, 8), top=(.7, .8), panels=[("+x", .6, .55)])                                       # the collar, as high as the head
        q.hose([(.6, 3.35, 1.2), (1.3, 3.65, 1.5), (1.75, 2.8, 1.5), (1.4, 1.6, 1.3)], .1); q.rod("Frame", (.85, 2.9, 1.55), (.85, 4.35, 1.75), .2, .22, seg=16); q.rod("Rubber", (.85, 4.3, 1.745), (.85, 4.4, 1.76), .17, seg=16)
    slab(T, (2.7, 2.1, .95), (0, 2.1, 1.5), top=(.88, .85), panels=[("+z", .7, .3, 0, .5, 0, "WS-21"), ("+z", .7, .36, 0, -.35, 5)])
    D = h.bone("Head", "UpperTorso", (0, 3.55, -.45)); slab(D, (1.7, .42, 1.35), (0, .62, -.1), (3, 0, 0), top=(.86, .84), panels=[("+y", .55, .5)]); slab(D, (1.6, .34, 1.2), (0, .08, -.06), (-4, 0, 0), low=(.84, .86)); D.box("Frame", (1.56, .4, 1.1), (0, .34, -.08), bev=.03); D.box("Glow", (1.36, .13, .06), (0, .34, -.64), bev=0)
    for q in D.both(): slab(q, (.22, .72, .95), (.86, .36, -.02), bev=.05, panels=[("+x", .55, .45)])
    D.rod("Frame", (-.5, .8, .3), (-.5, 1.0, .3), .1); D.rod("Steel", (-.5, 1.0, .3), (-.5, 2.3, .42), .03, .015, seg=6)
    for m, n in SIDES:
        a = side(h.bone(n+"UpperArm", "UpperTorso", (2.75*m, 2.75, 0)), m); give(a, W, "RightUpperArm", 1.25); slab(a, (1.55, .6, 2.0), (.1, .72, 0), (0, 0, -6), top=(.86, .84), panels=[("+y", .6, .6)]); slab(a, (.34, 1.35, 1.8), (.86, .1, 0), (0, 0, 4), panels=[("+x", .7, .6, 0, 0, 0, "21")])
        for s_, z, x in (("Upper", 0, .98),):
            give(side(h.bone(n+"UpperLeg", "LowerTorso", (x*m, -.26, 0)), m), W, "RightUpperLeg", k); s = side(h.bone(n+"LowerLeg", n+"UpperLeg", (0, -2.2*k, 0)), m); give(s, W, "RightLowerLeg", k); slab(s, (1.35, 1.75, .42), (0, -1.35, -.66), (2, 0, 0), low=(.88, 1), panels=[("-z", .62, .62)]); give(side(h.bone(n+"Foot", n+"LowerLeg", (0, -2.2*k, 0)), m), W, "RightFoot", k*1.06)
    # the ram: a square steel head on a pneumatic barrel
    R = h.bone("RightLowerArm", "RightUpperArm", (0, -2.5, 0)); cap(R, .46, .56); R.rod("Frame", (0, 0, 0), (0, -1.0, 0), .42, seg=20); slab(R, (1.35, 2.0, 1.45), (0, -1.55, 0), low=(.92, .92), panels=[("-z", .62, .5, 0, .2), ("+x", .62, .5, 0, .1, 0, "RAM"), ("+x", .5, .16, 0, -.68)])
    for x, z in ((-.42, -.86), (.42, -.86), (-.42, .86), (.42, .86)): R.rod("Frame", (x, -.7, z), (x, -2.5, z), .13, seg=12); R.rod("Steel", (x, -2.4, z), (x, -3.35, z), .075, seg=12)
    R.rod("Frame", (0, -2.5, 0), (0, -2.8, 0), .55, seg=24, bev=.05); R.rod("Steel", (0, -2.7, 0), (0, -3.5, 0), .36, seg=24); R.box("Frame", (1.5, .3, 2.0), (0, -3.45, 0), bev=.08); R.box("Steel", (1.4, .75, 1.75), (0, -3.95, 0), bev=.12); R.box("Warn", (1.54, .1, 2.04), (0, -3.38, 0), bev=.02); R.rod("Armor", (.98, -.75, .1), (.98, -2.2, .1), .3, seg=20, bev=.08); [R.rod("Steel", (.98, y, .1), (.98, y - .1, .1), .32, seg=20) for y in (-1.0, -1.85)]; R.hose([(.98, -.7, .1), (.9, -.2, .3), (.4, -.3, .7), (.3, -.8, .8)], .08)
    # the shield
    L = h.bone("LeftLowerArm", "LeftUpperArm", (0, -2.5, 0)); give(L.flip(), W, "RightLowerArm", 1.2)
    G = h.bone("Shield", "LeftLowerArm", (0, -1.6, -.5)); G.box("Frame", (1.0, 1.6, .5), (0, 0, -1.1), bev=.08); [G.rod("Frame", (x, y, -.6), (x, y, -1.36), .14) for x in (-.3, .3) for y in (-.5, .5)]
    s = G.at(0, 0, -1.55); slab(s, (3.3, 6.6, .36), bev=.13, panels=[("-z", .74, .17, 0, -2.35), ("-z", .74, .26, 0, -.75, 0), ("-z", .34, .13, -.0, .72, 0, "WS-21")])
    for q in s.both():
        w = q.at(1.62, 0, 0, (0, -24, 0)).at(.62, 0, 0); slab(w, (1.35, 6.3, .32), bev=.12, panels=[("-z", .66, .3, 0, 1.5), ("-z", .66, .3, 0, -1.2)]); w.box("Frame", (.12, 6.4, .5), (.68, 0, 0), bev=.03); q.box("Frame", (.2, 6.4, .5), (1.62, 0, -.02), bev=.05); [q.rod("Steel", (1.62, y, -.24), (1.62, y, -.32), .11, seg=12) for y in (-2.7, -1.6, -.5, .6, 1.7, 2.8)]
        q.at(1.05, 3.05, -.3).rod("Frame", (0, 0, .2), (0, 0, -.12), .3, seg=20, bev=.03); q.rod("Lamp", (1.05, 3.05, -.4), (1.05, 3.05, -.45), .23, seg=20)
    s.box("Frame", (2.5, .62, .5), (0, 1.75, 0), bev=.05); s.box("Glow", (2.2, .1, .1), (0, 1.75, -.24), bev=0); s.box("Warn", (3.1, .3, .4), (0, -3.05, 0), bev=.02); s.box("Rubber", (3.2, .22, .5), (0, -3.32, 0), bev=.04)
    p = dict(LowerTorso=(-4, 0, 0), UpperTorso=(-12, 10, 0), Head=(10, -4, 0), RightUpperArm=(-34, 0, 12), RightLowerArm=(92, 0, 0), LeftUpperArm=(30, 0, -6), LeftLowerArm=(48, 0, 4), Shield=(-62, -8, 0), RightUpperLeg=(-14, 0, 5), RightLowerLeg=(-14, 0, 0), RightFoot=(32, 0, 0), LeftUpperLeg=(34, 0, -5), LeftLowerLeg=(-28, 0, 0), LeftFoot=(-2, 0, 0))
    return h, p, dict(at=(8.5, 4.6, -26), to=(1.9, 5.4, 0), lens=46, walker=(6.4, 0, 2.6), level=["Right", "Left"])

def longshot(W):
    """A rail cannon on two legs. The red line finds you first. Then you have two seconds to get behind something."""
    h = Hunter("longshot"); H = h.bone("Hips"); cap(H, .75, 1.35); slab(H, (1.7, 1.0, 1.7), (0, .1, 0), panels=[("-z", .5, .5)], low=(.8, .8)); H.rod("Frame", (0, .5, 0), (0, 1.15, 0), .95, .85, seg=28, bev=.05); H.rod("Steel", (0, .85, 0), (0, 1.0, 0), 1.02, seg=28)
    B = h.bone("House", "Hips", (0, 1.15, 0)); B.box("Frame", (2.6, .5, 4.6), (0, .2, .1), bev=.1)
    slab(B, (2.9, 1.5, 4.4), (0, 1.15, .3), top=(.78, .84), bev=.14, panels=[("+x", .34, .5, -.9, 0, 0, "33"), ("+x", .3, .5, .75, 0, 5), ("-x", .34, .5, .9, 0, 0, "33"), ("-x", .3, .5, -.75, 0, 5), ("+z", .6, .5, 0, 0, 4), ("+y", .46, .34, 0, .45), ("+y", .46, .3, 0, -1.0, 4)])
    slab(B, (2.5, 1.0, 1.3), (0, 1.0, -2.35), top=(.8, .62), push=.2, bev=.12); B.box("Frame", (1.9, .62, .5), (0, 1.02, -2.95), bev=.06); B.box("Glow", (1.0, .12, .06), (-.32, 1.14, -3.22), bev=0); B.rod("Frame", (.62, 1.05, -3.0), (.62, 1.05, -3.4), .3, seg=24, bev=.03); B.rod("Glow", (.62, 1.05, -3.38), (.62, 1.05, -3.43), .19, seg=20); slab(B, (2.1, .16, .9), (0, 1.5, -2.95), (-6, 0, 0), bev=.04)
    B.rod("Laser", (.62, 1.05, -3.4), (.62, -.3, -30), .022, seg=6)
    g = B.at(2.35, 1.0, -.6); g.rod("Frame", (-1.1, 0, .6), (.1, 0, .6), .55, seg=24, bev=.05); slab(g, (1.3, 1.5, 3.2), (0, 0, .6), bev=.12, panels=[("+x", .5, .5, -.4, 0, 0, "RAIL"), ("+x", .2, .5, 1.0, 0, 4), ("+y", .5, .5)])       # the cannon
    for y in (-.3, .3): g.box("Frame", (.62, .3, 6.6), (0, y, -4.2), bev=.05); g.box("Steel", (.2, .1, 6.7), (0, y*.52, -4.2), bev=.01)
    for i in range(7): z = -1.5 - .82*i; g.box("Armor", (.92, 1.12, .34), (0, 0, z), bev=.06); g.box("Frame", (1.0, .5, .16), (0, 0, z), bev=.02)
    g.box("Glow", (.1, .13, 5.6), (0, 0, -3.9), bev=0); g.box("Frame", (.86, 1.02, .6), (0, 0, -7.35), bev=.08); [g.box("Frame", (.9, .1, .3), (0, y, -7.35), bev=.02) for y in (-.56, .56)]; g.hose([(0, .7, 1.6), (-.3, 1.3, 1.9), (-1.0, 1.4, 1.4), (-1.6, .9, .9)], .12); g.hose([(.3, .7, 1.8), (-.1, 1.55, 2.1), (-1.0, 1.65, 1.8), (-1.6, .95, 1.4)], .1)
    c = B.at(-2.15, .95, .3); c.rod("Frame", (.2, 0, 0), (1.0, 0, 0), .4, seg=20); slab(c, (1.15, 1.35, 2.7), bev=.12, panels=[("-x", .7, .5, 0, .15, 0, "CELL"), ("-x", .7, .16, 0, -.4), ("-z", .6, .6, 0, 0, 4)]); [c.rod("Steel", (x, .7, z), (x, .82, z), .18, seg=16) for x in (-.22, .22) for z in (-.8, 0, .8)]
    slab(B, (2.0, .9, 1.0), (0, 1.3, 2.85), top=(.8, .8), panels=[("+z", .7, .6, 0, 0, 4)]); B.rod("Frame", (-.7, 1.85, 1.2), (-.7, 2.1, 1.2), .12); B.rod("Steel", (-.7, 2.1, 1.2), (-.7, 4.6, 1.5), .035, .015, seg=6); B.rod("Frame", (.4, 1.9, .2), (.4, 2.35, .2), .22, seg=20); B.box("Frame", (.8, .42, .5), (.4, 2.5, .2), bev=.05); B.box("Glow", (.5, .1, .05), (.4, 2.52, -.07), bev=0)
    for m, n in SIDES:
        t = side(h.bone(n+"Thigh", "Hips", (1.55*m, 0, 0)), m); cap(t, .72, .5); t.rod("Frame", (0, 0, 0), (0, -3.0, 0), .36, .3, seg=18); slab(t, (1.25, 2.3, 1.45), (.05, -1.5, -.05), top=(.96, .95), low=(.86, .76), panels=[("+x", .6, .55, 0, .1, 0, "33"), ("-z", .6, .5, 0, .1)]); t.piston((0, -.5, .95), (0, -2.9, .62), .17)
        s = side(h.bone(n+"Shin", n+"Thigh", (0, -3.1, 0)), m); cap(s, .54, .54); s.rod("Frame", (0, 0, 0), (0, -3.1, 0), .32, .26, seg=18); slab(s, (1.05, 2.1, 1.0), (.03, -1.6, .02), low=(.84, .84), panels=[("+z", .6, .6), ("+x", .6, .5, 0, 0, 5)]); s.piston((0, -.4, -.72), (0, -2.9, -.5), .14); s.hose([(.5, .1, .3), (.72, -.8, .55), (.6, -2.2, .5), (.3, -3.0, .3)], .07)
        k = side(h.bone(n+"Hock", n+"Shin", (0, -3.1, 0)), m); cap(k, .42, .5); k.rod("Frame", (0, 0, 0), (0, -1.9, 0), .27, seg=16); slab(k, (.92, 1.25, .8), (0, -1.0, -.05), low=(.9, .9), panels=[("-z", .6, .6)]); k.piston((0, -.2, .6), (0, -1.8, .5), .1)
        f = side(h.bone(n+"Foot", n+"Hock", (0, -1.95, 0)), m); cap(f, .34, .44); slab(f, (1.5, .42, 2.0), (0, -.28, -.35), top=(.72, .74), panels=[("+y", .4, .3, 0, .3)]); f.box("Rubber", (1.6, .2, 2.1), (0, -.56, -.35), bev=.05); [f.box("Frame", (.5, .34, .9), (x, -.46, -1.6), bev=.06, top=(.8, .6)) for x in (-.45, .45)]; f.box("Frame", (.9, .34, .8), (0, -.46, .95), bev=.06, top=(.8, .6))
    p = dict(House=(-1, 0, 0))
    for n, a in (("Right", -30), ("Left", 4)): p.update({n+"Thigh": (a + 46, 0, 3 if n == "Right" else -3), n+"Shin": (-78, 0, 0), n+"Hock": (62, 0, 0), n+"Foot": (-a - 30, 0, 0)})
    return h, p, dict(at=(-13.5, 5.6, -24), to=(1.4, 5.6, -1.4), lens=43, walker=(7.2, 0, 1.5), level=["Right", "Left"])

def tracker(W):
    """Room to room on tracks, as low as a table, with a gun that never stops turning towards you."""
    h = Hunter("tracker"); B = h.bone("Hull"); B.box("Frame", (2.7, 1.0, 6.2), (0, 1.25, 0), bev=.1); slab(B, (3.0, .8, 5.4), (0, 1.95, .3), top=(.9, .92), bev=.12, panels=[("+z", .5, .6, 0, 0, 4)])
    slab(B, (2.9, 1.15, .4), (0, 1.62, -2.95), (-38, 0, 0), bev=.1, panels=[("-z", .34, .5, 0, .05, 0, "WS-45")]); slab(B, (2.8, .9, .4), (0, .98, -3.0), (34, 0, 0), bev=.1)
    for q in B.both():
        q.rod("Frame", (1.05, 1.86, -2.85), (1.05, 1.95, -3.25), .27, seg=20, bev=.03); q.rod("Lamp", (1.05, 1.95, -3.24), (1.05, 1.957, -3.29), .2, seg=20); q.box("Steel", (.2, .3, .34), (.7, .95, -3.3), bev=.05); q.box("Frame", (.5, .14, .3), (1.05, 2.38, 2.6), bev=.03)
        for i in range(4): q.at(1.35, 2.35, -1.9 + .42*i, (28, -38, 0)).rod("Frame", (0, 0, .2), (0, 0, -.5), .15, seg=16); q.at(1.35, 2.35, -1.9 + .42*i, (28, -38, 0)).rod("Rubber", (0, 0, -.49), (0, 0, -.52), .11, seg=16)                         # smoke
    for m, n in SIDES:
        t = side(h.bone(n+"Track", "Hull", (2.05*m, 1.05, 0)), m); track(t, 2.5, .95, 1.15, 4); t.box("Frame", (.7, .9, 4.8), (-.1, 0, 0), bev=.06); slab(t, (1.35, .2, 5.7), (.06, 1.3, 0), bev=.06, panels=[("+y", .6, .24, 0, 1.6), ("+y", .6, .24, 0, -1.6)]); slab(t, (.2, .85, 4.7), (.68, .72, 0), low=(1, .92), bev=.06, panels=[("+x", .26, .56, -1.35, 0, 0, "45"), ("+x", .26, .56, 0, 0, 3), ("+x", .26, .56, 1.35)])
    T = h.bone("Turret", "Hull", (0, 2.35, .35)); T.rod("Frame", (0, 0, 0), (0, .4, 0), 1.25, seg=32, bev=.05); T.rod("Steel", (0, .2, 0), (0, .3, 0), 1.32, seg=32); slab(T, (2.3, 1.15, 2.6), (0, .98, .1), top=(.8, .8), bev=.13, panels=[("+x", .5, .5, 0, 0, 0, "45"), ("-x", .5, .5, 0, 0, 0, "45"), ("+y", .5, .4, 0, .2), ("+z", .6, .55, 0, 0, 4)])
    slab(T, (1.1, .95, .8), (0, .95, -1.4), top=(.86, .8), bev=.08); T.box("Frame", (.96, .3, .3), (0, .98, -1.75), bev=.03); T.box("Glow", (.8, .11, .06), (0, .98, -1.92), bev=0)
    for m, q in ((1, T), (-1, T.flip())):
        q.rod("Frame", (.9, .95, -.1), (1.35, .95, -.1), .42, seg=24, bev=.04); g = q.at(1.7, .95, -.2); slab(g, (.75, .85, 2.0), (0, 0, .1), bev=.09, panels=[("+x", .6, .5)]); g.rod("Frame", (0, 0, -.8), (0, 0, -1.25), .36, seg=24, bev=.03); g.rod("Steel", (0, 0, -1.2), (0, 0, -1.3), .4, seg=24)
        for i in range(6): a = math.pi*i/3; g.rod("Steel", (.2*math.cos(a), .2*math.sin(a), -1.2), (.2*math.cos(a), .2*math.sin(a), -3.2), .07, seg=12); g.rod("Frame", (.2*math.cos(a), .2*math.sin(a), -3.15), (.2*math.cos(a), .2*math.sin(a), -3.3), .082, seg=12)
        for z in (-1.9, -2.95): g.rod("Frame", (0, 0, z), (0, 0, z - .16), .34, seg=24, bev=.02)
        slab(g, (.7, .75, 1.0), (.02, -.2, 1.45), bev=.07, panels=[("+z", .6, .6)]); [g.box("Brass", (.34, .05, .11), (-.36 - .05*math.sin(i*.5), .1 + .34*math.sin(i*math.pi/8), .95 - .2*i), (0, 0, 20*math.cos(i*.4)), bev=.015) for i in range(9)]
    M = h.bone("Mast", "Turret", (0, 1.55, .75)); M.rod("Frame", (0, 0, 0), (0, .35, 0), .32, seg=20, bev=.04); M.rod("Steel", (0, .3, 0), (0, 1.0, 0), .14, seg=16); slab(M, (1.2, .55, .7), (0, 1.25, 0), top=(.88, .85), bev=.06, panels=[("+y", .5, .5)]); M.box("Glow", (.9, .13, .06), (0, 1.25, -.36), bev=0); M.rod("Steel", (.45, 1.5, .15), (.45, 3.2, .3), .03, .012, seg=6); M.hose([(.2, 1.0, .3), (.4, .6, .5), (.3, .1, .4)], .05)
    p = dict(Turret=(0, -24, 0), Mast=(0, -14, 0)); return h, p, dict(at=(10.5, 6.4, -17.5), to=(2.6, 4.0, 0), lens=39, walker=(6.6, 0, 3.4))

ALL = [breacher, longshot, tracker]
if __name__ == "__main__":
    for make in ALL:
        if ONLY and make.__name__ not in ONLY: continue
        bpy.ops.wm.read_factory_settings(use_empty=True); M = mats(); M["Lamp"] = paint("Lamp", (1, .86, .62), .3, 0, glow=14); M["Laser"] = paint("Laser", (1, .02, .01), .3, 0, glow=14); M["Brass"] = paint("Brass", (.55, .34, .10), .3, 1, 0, .4)
        M["Armor"] = paint("Armor2", (.052, .060, .047), .45, .25, 1., .75); parts, frame = walker_parts(); h, p, v = make(parts); sc, co = stage(M, SPP); objs = build(h, M)
        if "level" in v:                                                                # both feet on the floor
            def low(q, n): X = frames(h, q)[n+"Foot"]; return min((X @ x.co).y for (b, _), bm in h.geo.items() if b == n+"Foot" for x in bm.verts)
            K = lambda n: n + ("Shin" if n+"Shin" in h.bones else "LowerLeg"); a, b = v["level"]; want = min(low(p, a), low(p, b))
            for n in (a, b):
                best = min(range(-60, 61), key=lambda d: abs(low({**p, K(n): (p[K(n)][0] + d, 0, 0), n+"Foot": (p[n+"Foot"][0] - d, 0, 0)}, n) - want)*30 + abs(d)*.05); p[K(n)] = (p[K(n)][0] + best, 0, 0); p[n+"Foot"] = (p[n+"Foot"][0] - best, 0, 0)
        body = [x for x in objs if not x[1].name.endswith("_Laser")]; pose(h, body, p); lift = body[0][1].matrix_world @ (S @ frames(h, p)[body[0][0]]).inverted()
        for b, o in objs:
            if o.name.endswith("_Laser"): o.matrix_world = lift @ S @ frames(h, p)[b]
        w = whole_walker(parts, frame); wo = build(w, M); pose(w, wo, dict(RightUpperArm=(8, 0, 5), LeftUpperArm=(-6, 0, -5), RightLowerArm=(16, 0, 0), LeftLowerArm=(14, 0, 0), Head=(0, 0, 0)), at=v["walker"])
        man = Hunter("man"); b = man.bone("B"); b.box("Man", (2, 2, 1), (0, 3, 0), bev=.08); b.box("Man", (1.2, 1.2, 1.2), (0, 4.65, 0), bev=.25); [b.box("Man", (.98, 2, 1), (x, y, 0), bev=.08) for x, y in ((-.52, 1), (.52, 1), (-1.52, 3), (1.52, 3))]; mo = build(man, M); x, _, z = v["walker"]; pose(man, mo, {}, at=(x + (4.0 if x > 0 else -4.0), 0, z + 1.0))
        os.makedirs(os.path.join(OUT, "renders"), exist_ok=True); shot(sc, co, os.path.join(OUT, "renders", make.__name__ + ".png"), v["at"], v["to"], v["lens"], (1400, 1000))
