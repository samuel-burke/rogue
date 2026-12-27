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
    R = h.bone("RightLowerArm", "RightUpperArm", (0, -2.5, 0)); K = h.bone("Ram", "RightLowerArm"); cap(R, .46, .56); R.rod("Frame", (0, 0, 0), (0, -1.0, 0), .42, seg=20); slab(R, (1.35, 2.0, 1.45), (0, -1.55, 0), low=(.92, .92), panels=[("-z", .62, .5, 0, .2), ("+x", .62, .5, 0, .1, 0, "RAM"), ("+x", .5, .16, 0, -.68)])
    for x, z in ((-.42, -.86), (.42, -.86), (-.42, .86), (.42, .86)): R.rod("Frame", (x, -.7, z), (x, -2.5, z), .13, seg=12); K.rod("Steel", (x, -1.2, z), (x, -3.35, z), .075, seg=12)
    R.rod("Frame", (0, -2.5, 0), (0, -2.8, 0), .55, seg=24, bev=.05); K.rod("Steel", (0, -1.4, 0), (0, -3.5, 0), .36, seg=24); K.box("Frame", (1.5, .3, 2.0), (0, -3.45, 0), bev=.08); K.box("Steel", (1.4, .75, 1.75), (0, -3.95, 0), bev=.12); K.box("Warn", (1.54, .1, 2.04), (0, -3.38, 0), bev=.02); R.rod("Armor", (.98, -.75, .1), (.98, -2.2, .1), .3, seg=20, bev=.08); [R.rod("Steel", (.98, y, .1), (.98, y - .1, .1), .32, seg=20) for y in (-1.0, -1.85)]; R.hose([(.98, -.7, .1), (.9, -.2, .3), (.4, -.3, .7), (.3, -.8, .8)], .08)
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
    g = h.bone("Cannon", "House", (2.35, 1.0, -.6)); g.rod("Frame", (-1.1, 0, .6), (.1, 0, .6), .55, seg=24, bev=.05); slab(g, (1.3, 1.5, 3.2), (0, 0, .6), bev=.12, panels=[("+x", .5, .5, -.4, 0, 0, "RAIL"), ("+x", .2, .5, 1.0, 0, 4), ("+y", .5, .5)])       # the cannon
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
        t = side(h.bone(n+"Track", "Hull", (2.05*m, 1.05, 0)), m); track(t, 2.5, .95, 1.15, 4, tread=side(h.bone(n+"Tread", n+"Track"), m)); t.box("Frame", (.7, .9, 4.8), (-.1, 0, 0), bev=.06); slab(t, (1.35, .2, 5.7), (.06, 1.3, 0), bev=.06, panels=[("+y", .6, .24, 0, 1.6), ("+y", .6, .24, 0, -1.6)]); slab(t, (.2, .85, 4.7), (.68, .72, 0), low=(1, .92), bev=.06, panels=[("+x", .26, .56, -1.35, 0, 0, "45"), ("+x", .26, .56, 0, 0, 3), ("+x", .26, .56, 1.35)])
    T = h.bone("Turret", "Hull", (0, 2.35, .35)); T.rod("Frame", (0, 0, 0), (0, .4, 0), 1.25, seg=32, bev=.05); T.rod("Steel", (0, .2, 0), (0, .3, 0), 1.32, seg=32); slab(T, (2.3, 1.15, 2.6), (0, .98, .1), top=(.8, .8), bev=.13, panels=[("+x", .5, .5, 0, 0, 0, "45"), ("-x", .5, .5, 0, 0, 0, "45"), ("+y", .5, .4, 0, .2), ("+z", .6, .55, 0, 0, 4)])
    slab(T, (1.1, .95, .8), (0, .95, -1.4), top=(.86, .8), bev=.08); T.box("Frame", (.96, .3, .3), (0, .98, -1.75), bev=.03); T.box("Glow", (.8, .11, .06), (0, .98, -1.92), bev=0)
    for m, q in ((1, T), (-1, T.flip())):
        q.rod("Frame", (.9, .95, -.1), (1.35, .95, -.1), .42, seg=24, bev=.04); g = q.at(1.7, .95, -.2); slab(g, (.75, .85, 2.0), (0, 0, .1), bev=.09, panels=[("+x", .6, .5)]); g.rod("Frame", (0, 0, -.8), (0, 0, -1.25), .36, seg=24, bev=.03); g.rod("Steel", (0, 0, -1.2), (0, 0, -1.3), .4, seg=24)
        j = side(h.bone(("Right" if m > 0 else "Left")+"Barrels", "Turret", (1.7*m, .95, -.2)), m)
        for i in range(6): a = math.pi*i/3; j.rod("Steel", (.2*math.cos(a), .2*math.sin(a), -1.2), (.2*math.cos(a), .2*math.sin(a), -3.2), .07, seg=12); j.rod("Frame", (.2*math.cos(a), .2*math.sin(a), -3.15), (.2*math.cos(a), .2*math.sin(a), -3.3), .082, seg=12)
        for z in (-1.9, -2.95): j.rod("Frame", (0, 0, z), (0, 0, z - .16), .34, seg=24, bev=.02)
        slab(g, (.7, .75, 1.0), (.02, -.2, 1.45), bev=.07, panels=[("+z", .6, .6)]); [g.box("Brass", (.34, .05, .11), (-.36 - .05*math.sin(i*.5), .1 + .34*math.sin(i*math.pi/8), .95 - .2*i), (0, 0, 20*math.cos(i*.4)), bev=.015) for i in range(9)]
    M = h.bone("Mast", "Turret", (0, 1.55, .75)); M.rod("Frame", (0, 0, 0), (0, .35, 0), .32, seg=20, bev=.04); M.rod("Steel", (0, .3, 0), (0, 1.0, 0), .14, seg=16); slab(M, (1.2, .55, .7), (0, 1.25, 0), top=(.88, .85), bev=.06, panels=[("+y", .5, .5)]); M.box("Glow", (.9, .13, .06), (0, 1.25, -.36), bev=0); M.rod("Steel", (.45, 1.5, .15), (.45, 3.2, .3), .03, .012, seg=6); M.hose([(.2, 1.0, .3), (.4, .6, .5), (.3, .1, .4)], .05)
    p = dict(Turret=(0, -24, 0), Mast=(0, -14, 0)); return h, p, dict(at=(10.5, 6.4, -17.5), to=(2.6, 4.0, 0), lens=39, walker=(6.6, 0, 3.4))

def legs(h, W, k, x=.98, plate=True, words=None):
    """The walker's own legs, k times as big, with a plate on each shin."""
    for m, n in SIDES:
        give(side(h.bone(n+"UpperLeg", "LowerTorso", (x*m, -.26, 0)), m), W, "RightUpperLeg", k); s = side(h.bone(n+"LowerLeg", n+"UpperLeg", (0, -2.2*k, 0)), m); give(s, W, "RightLowerLeg", k)
        if plate: slab(s, (1.05*k, 1.4*k, .32), (0, -1.1*k, -.54*k), (2, 0, 0), low=(.88, 1), panels=[("-z", .62, .62, 0, 0, 0, words)])
        give(side(h.bone(n+"Foot", n+"LowerLeg", (0, -2.2*k, 0)), m), W, "RightFoot", k*1.04)
def waist(T, r=.7, n=4):
    for i in range(n): T.rod("Rubber", (0, .02 + .2*i, 0), (0, .19 + .2*i, 0), r - .02*i, r + .04 - .02*i, seg=20)
def aerial(p, x, y, z, tall, lean=.2): p.rod("Frame", (x, y, z), (x, y + .25, z), .1); p.rod("Steel", (x, y + .25, z), (x, y + tall, z + lean), .03, .013, seg=6)
STRIDE = dict(RightUpperLeg=(-16, 0, 4), RightLowerLeg=(-16, 0, 0), RightFoot=(32, 0, 0), LeftUpperLeg=(30, 0, -4), LeftLowerLeg=(-26, 0, 0), LeftFoot=(-4, 0, 0))

def scorcher(W):
    """Burns out whoever hides. It walks into a room and there is no room any more. The tanks on its back are the way to stop it."""
    h = Hunter("scorcher"); k = 1.12; H = h.bone("LowerTorso"); give(H, W, "LowerTorso", 1.2); T = h.bone("UpperTorso", "LowerTorso", (0, .5, 0)); waist(T)
    T.box("Frame", (2.9, 2.1, 1.8), (0, 1.85, 0), bev=.12, low=(.7, .8)); slab(T, (3.1, 1.35, .45), (0, 2.25, -.9), (-9, 0, 0), low=(.84, 1), panels=[("-z", .34, .56, -.75, 0, 5), ("-z", .34, .56, .75, 0, 0, "FL")]); slab(T, (2.0, .7, .36), (0, 1.2, -.78), (15, 0, 0), low=(.7, 1), panels=[("-z", .6, .5, 0, 0, 3)]); slab(T, (3.3, .36, 2.2), (0, 3.0, .1), top=(.86, .82), panels=[("+y", .5, .4, 0, .2)])
    for q in T.both():
        q.rod("Frame", (1.4, 2.5, 0), (2.0, 2.5, 0), .55, seg=24, bev=.05); q.rod("Steel", (1.62, 2.5, 0), (1.76, 2.5, 0), .6, seg=24); slab(q, (.34, 1.4, 1.5), (1.45, 1.8, .1), (0, 0, -9), panels=[("+x", .6, .55, 0, 0, 3)])
        t = q.at(.92, 2.3, 1.85); t.rod("Armor", (0, -1.75, 0), (0, 1.75, 0), .78, seg=32, bev=.24); t.rod("Frame", (0, 1.7, 0), (0, 2.0, 0), .3, seg=20, bev=.03); t.rod("Steel", (0, 1.95, 0), (0, 2.12, 0), .2, seg=6); t.rod("Frame", (-.34, 2.06, 0), (.34, 2.06, 0), .07, seg=8)           # a tank
        for y in (-1.15, 1.05): t.rod("Steel", (0, y, 0), (0, y + .16, 0), .82, seg=32)
        t.rod("Warn", (0, -.1, 0), (0, .16, 0), .795, seg=32); t.at(0, .6, .79, (0, 180, 0)).word("FUEL", .42); q.hose([(.92, 4.3, 1.85), (1.5, 4.4, 1.4), (1.9, 3.7, .8), (1.7, 2.7, .5)], .1)
    slab(T, (.42, 3.9, .7), (0, 2.3, 1.9), panels=[("+z", .5, .3, 0, .9), ("+z", .5, .3, 0, -.7)]); slab(T, (2.9, .4, 1.4), (0, .75, 1.6), panels=[("+z", .5, .5)])
    D = h.bone("Head", "UpperTorso", (0, 3.25, -.35)); D.rod("Frame", (0, -.1, .1), (0, .2, .1), .5, seg=20); slab(D, (1.45, 1.2, 1.3), (0, .7, 0), top=(.78, .8), low=(.86, .9), bev=.12, panels=[("+x", .5, .5, 0, 0, 3), ("-x", .5, .5, 0, 0, 3), ("+y", .5, .5)]); slab(D, (1.3, .95, .3), (0, .68, -.66), (6, 0, 0), top=(.86, 1), low=(.74, 1)); D.box("Frame", (1.02, .26, .2), (0, .86, -.76), bev=.03); D.box("Glow", (.86, .1, .05), (0, .86, -.87), bev=0)
    for q in D.both(): q.rod("Frame", (.36, .36, -.7), (.42, .28, -1.0), .23, seg=20, bev=.03); q.rod("Steel", (.42, .28, -.98), (.425, .27, -1.03), .16, seg=16)
    legs(h, W, k, .92, words="29")
    for m, n in SIDES: a = side(h.bone(n+"UpperArm", "UpperTorso", (2.3*m, 2.5, 0)), m); give(a, W, "RightUpperArm", 1.15); slab(a, (1.35, .5, 1.7), (.1, .64, 0), (0, 0, -6), top=(.86, .84), panels=[("+y", .6, .6)]); slab(a, (.28, 1.15, 1.5), (.76, .1, 0), (0, 0, 4), panels=[("+x", .7, .6, 0, 0, 0, "29")])
    R = h.bone("RightLowerArm", "RightUpperArm", (0, -2.3, 0)); cap(R, .4, .5); R.rod("Frame", (0, 0, 0), (0, -.9, 0), .38, seg=20); slab(R, (1.1, 1.7, 1.15), (0, -1.35, 0), low=(.9, .9), panels=[("+x", .6, .5, 0, .1, 4), ("-z", .6, .5)])
    R.rod("Frame", (0, -2.1, 0), (0, -4.6, 0), .3, seg=24)                                                          # the burner, in a jacket with holes
    for i in range(6): R.rod("Steel", (0, -2.3 - .36*i, 0), (0, -2.45 - .36*i, 0), .44, seg=24, bev=.02)
    for i in range(6): c = math.radians(60*i); R.box("Frame", (.09, 2.2, .09), (.42*math.cos(c), -3.3, .42*math.sin(c)), (0, -60*i, 0), bev=.01)
    R.rod("Frame", (0, -4.45, 0), (0, -5.15, 0), .34, .56, seg=28); R.rod("Hot", (0, -5.1, 0), (0, -5.17, 0), .36, seg=24); R.ring("Steel", .52, .06, (0, -5.17, 0), axis="y"); R.ring("Frame", .4, .05, (0, -5.17, 0), axis="y"); R.rod("Frame", (0, -3.9, -.55), (0, -5.3, -.55), .08, seg=10); R.rod("Hot", (0, -5.28, -.55), (0, -5.5, -.5), .07, .01, seg=10); R.box("Frame", (.2, .3, .5), (0, -4.0, -.42), bev=.02); R.hose([(.35, -2.1, .4), (.75, -1.5, .85), (.7, -.5, .8), (.3, -.1, .35)], .12)
    L = side(h.bone("LeftLowerArm", "LeftUpperArm", (0, -2.3, 0)), -1); give(L, W, "RightLowerArm", 1.12); slab(L, (.3, 2.9, 2.1), (.95, -1.2, 0), low=(1, .8), bev=.1, panels=[("+x", .7, .3, 0, .6, 0, "HOT"), ("+x", .7, .3, 0, -.6)])
    return h, dict(STRIDE, LowerTorso=(-3, 0, 0), UpperTorso=(-8, -14, 0), Head=(8, 10, 0), RightUpperArm=(12, 0, 8), RightLowerArm=(64, 0, 0), LeftUpperArm=(14, 0, -10), LeftLowerArm=(46, 0, 0)), dict(at=(17, 7.4, -15.5), to=(-1.6, 4.8, 0), lens=41, walker=(-6.8, 0, 1.0), level=["Right", "Left"])

def volley(W):
    """Forty rockets on four legs. It stays far away, and the yard stops being a place to stand in."""
    h = Hunter("volley"); B = h.bone("Hull"); B.box("Frame", (2.9, 1.1, 5.6), (0, 0, 0), bev=.12); slab(B, (3.3, .8, 5.3), (0, .7, 0), top=(.84, .9), bev=.13, panels=[("+x", .3, .5, -1.2, 0, 0, "50"), ("-x", .3, .5, 1.2, 0, 0, "50"), ("+z", .5, .6, 0, 0, 4), ("+x", .24, .5, 1.1, 0, 4), ("-x", .24, .5, -1.1, 0, 4)]); slab(B, (2.3, .5, 4.2), (0, -.72, 0), low=(.8, .9), bev=.08)
    slab(B, (2.5, 1.25, .9), (0, .3, -3.0), top=(.84, .7), low=(.8, .8), bev=.12); B.box("Frame", (1.9, .34, .4), (0, .5, -3.35), bev=.04); B.box("Glow", (1.6, .12, .06), (0, .5, -3.57), bev=0); [B.rod("Lamp", (x, -.02, -3.38), (x, -.02, -3.46), .17, seg=20) for x in (-.7, .7)]; [B.rod("Frame", (x, -.02, -3.2), (x, -.02, -3.42), .23, seg=20, bev=.02) for x in (-.7, .7)]
    for m, n in SIDES:
        for f, z in (("Front", -1.95), ("Back", 1.95)):
            t = side(h.bone(n+f+"Thigh", "Hull", (1.75*m, .1, z)), m); cap(t, .62, .55); t.rod("Frame", (.1, 0, 0), (.1, -2.3, 0), .34, seg=18); slab(t, (1.15, 1.75, 1.3), (.16, -1.1, 0), low=(.86, .8), panels=[("+x", .62, .55, 0, 0, 0, "50")]); t.piston((.1, -.4, .8 if f == "Front" else -.8), (.1, -2.2, .5 if f == "Front" else -.5), .14)
            s = side(h.bone(n+f+"Shin", n+f+"Thigh", (.1*m, -2.4, 0)), m); cap(s, .5, .55); s.rod("Frame", (0, 0, 0), (0, -2.3, 0), .3, .25, seg=18); slab(s, (1.05, 1.55, 1.05), (0, -1.15, 0), low=(.8, .8), panels=[("+x", .6, .55, 0, 0, 4), ("-z", .6, .55)]); s.hose([(.45, .2, .2), (.7, -.7, .4), (.5, -1.9, .4), (.3, -2.2, .2)], .07)
            g = side(h.bone(n+f+"Foot", n+f+"Shin", (0, -2.35, 0)), m); cap(g, .3, .4); g.rod("Frame", (0, -.1, 0), (0, -.45, 0), .62, .82, seg=24, bev=.04); slab(g, (1.75, .3, 1.9), (0, -.5, 0), top=(.8, .8)); g.box("Rubber", (1.8, .2, 1.95), (0, -.72, 0), bev=.05)
    R = h.bone("Ring", "Hull", (0, 1.1, .3)); R.rod("Frame", (0, 0, 0), (0, .5, 0), 1.35, seg=36, bev=.05); R.rod("Steel", (0, .18, 0), (0, .3, 0), 1.43, seg=36); slab(R, (1.5, 1.7, 1.9), (0, 1.2, .2), top=(.8, .8), bev=.12, panels=[("+z", .6, .6, 0, 0, 5), ("+y", .5, .5)]); slab(R, (1.0, .46, .7), (0, 2.35, -.3), top=(.86, .84), bev=.05); R.box("Glow", (.76, .11, .05), (0, 2.35, -.66), bev=0); aerial(R, -.4, 2.1, .6, 2.4)
    P = h.bone("Pods", "Ring", (0, 1.35, .3)); P.rod("Frame", (-1.6, 0, 0), (1.6, 0, 0), .42, seg=24, bev=.04)
    for q in P.both():
        g = q.at(2.35, .15, -.2); slab(g, (2.4, 2.6, 3.9), bev=.13, panels=[("+x", .42, .3, -.7, .55, 0, "WS-50"), ("+x", .42, .3, .9, .55), ("+x", .86, .22, 0, -.65, 4), ("+y", .6, .3, 0, .9), ("+y", .6, .3, 0, -.9), ("+z", .74, .74, 0, 0, 6)]); g.box("Frame", (2.2, 2.4, .3), (0, 0, -1.95), bev=.05); g.box("Warn", (2.44, .12, .5), (0, 1.27, -1.62), bev=.02)
        for i in range(4):
            for j in range(5): x, y = -.78 + .52*i, -.92 + .46*j; g.rod("Steel", (x, y, -2.06), (x, y, -2.15), .215, seg=16); g.rod("Rubber", (x, y, -2.1), (x, y, -2.16), .175, seg=16); g.rod("Warn", (x, y, -2.05), (x, y, -2.26), .12, .1, seg=12); g.rod("Frame", (x, y, -2.26), (x, y, -2.44), .1, .015, seg=12)
    for x in (-.5, .5): P.piston((x, -1.2, 1.0), (x, .1, -.9), .13)
    p = dict(Ring=(0, -16, 0), Pods=(27, 0, 0))
    for m, n in SIDES: a = 0; p.update({n+"FrontThigh": (26 + a, 0, 0), n+"FrontShin": (-46 - a, 0, 0), n+"FrontFoot": (20, 0, 0), n+"BackThigh": (-26 + a, 0, 0), n+"BackShin": (46 - a, 0, 0), n+"BackFoot": (-20, 0, 0)})
    return h, p, dict(at=(12.5, 7.2, -21), to=(2.2, 4.7, 0), lens=39, walker=(8.2, 0, 3.0))

def sapper(W):
    """Drives ahead of the others and leaves mines in the doorways you came through. You hear it before you know where not to step."""
    h = Hunter("sapper"); B = h.bone("Hull"); B.box("Frame", (2.3, .8, 6.0), (0, 1.25, 0), bev=.1); slab(B, (2.7, .7, 5.7), (0, 1.85, 0), top=(.88, .93), bev=.11, panels=[("+z", .5, .6, 0, 0, 4), ("+y", .4, .16, 0, -2.0)]); slab(B, (2.5, 1.0, .4), (0, 1.5, -3.0), (-26, 0, 0), bev=.09, panels=[("-z", .4, .5, 0, .05, 0, "WS-61")]); B.box("Steel", (2.7, .22, .3), (0, .95, -3.2), bev=.05)
    for q in B.both(): q.rod("Frame", (.95, 1.75, -2.9), (.95, 1.78, -3.25), .22, seg=20, bev=.02); q.rod("Lamp", (.95, 1.78, -3.24), (.95, 1.78, -3.29), .16, seg=20)
    for m, n in SIDES:
        for i, z in enumerate((-2.15, 0, 2.15)):
            w = side(h.bone(f"{n}Wheel{i+1}", "Hull", (1.75*m, .95, z)), m); w.rod("Rubber", (-.32, 0, 0), (.36, 0, 0), .95, seg=36, bev=.1); w.rod("Frame", (-.6, 0, 0), (.38, 0, 0), .56, seg=24, bev=.03); w.rod("Steel", (.36, 0, 0), (.46, 0, 0), .3, seg=20, bev=.02); w.bolts([(.4, .43*math.cos(a), .43*math.sin(a)) for a in (math.pi*j/4 for j in range(8))], way=(1, 0, 0), r=.055)
            for j in range(22): a = 360*j/22; w.at(0, 0, 0, (a, 0, 0)).box("Rubber", (.7, .13, .13), (.02, .97, 0), (0, 14 if j % 2 else -14, 0), bev=.02)
        b = side(h.bone(n+"Rack", "Hull", (1.4*m, 2.2, .7)), m); slab(b, (.95, .2, 4.3), (.05, .1, 0), bev=.04); slab(b, (.16, 1.25, 4.4), (.55, .5, 0), bev=.05, panels=[("+x", .28, .5, -1.4, 0, 0, "MINE"), ("+x", .28, .5, 0, 0), ("+x", .28, .5, 1.4)]); b.box("Warn", (.2, .12, 4.42), (.55, 1.12, 0), bev=.02)
        for i in range(7): mine(b.at(-.05, .95, -1.8 + .56*i, (64, 0, 0)), .62)
    T = h.bone("Turn", "Hull", (0, 2.2, -1.5)); T.rod("Frame", (0, 0, 0), (0, .4, 0), .72, seg=28, bev=.04); T.rod("Steel", (0, .14, 0), (0, .24, 0), .78, seg=28); [slab(T, (.26, 1.1, 1.0), (x, .85, 0), top=(1, .7), bev=.05) for x in (-.5, .5)]
    A = h.bone("Boom", "Turn", (0, 1.1, 0)); cap(A, .34, .66); slab(A, (.62, 2.6, .7), (0, 1.35, 0), top=(.85, .8), bev=.08, panels=[("-z", .5, .5, 0, 0, 0, "61"), ("+z", .5, .5, 0, 0, 5)]); A.piston((0, .3, .62), (0, 2.3, .5), .13)
    F = h.bone("Arm", "Boom", (0, 2.75, 0)); cap(F, .32, .5); slab(F, (.5, 2.1, .56), (0, 1.1, 0), top=(.8, .8), bev=.07, panels=[("-z", .5, .5)]); F.hose([(.3, -.2, .3), (.5, .6, .5), (.36, 1.6, .4), (.2, 2.1, .2)], .06)
    G = h.bone("Grip", "Arm", (0, 2.2, 0)); cap(G, .26, .4); G.rod("Frame", (0, 0, 0), (0, .55, 0), .26, seg=20); G.box("Frame", (1.7, .22, .5), (0, .6, 0), bev=.04); [G.box("Steel", (.14, .55, .42), (x, .9, 0), bev=.03) for x in (-.78, .78)]; mine(G.at(0, .95, 0, (180, 0, 0)), .74)
    M = h.bone("Mast", "Hull", (0, 2.2, 2.0)); M.rod("Frame", (0, 0, 0), (0, .3, 0), .36, seg=20, bev=.03); M.rod("Steel", (0, .3, 0), (0, 1.9, 0), .13, seg=14); slab(M, (1.5, .62, .8), (0, 2.15, 0), top=(.88, .85), bev=.07, panels=[("+y", .5, .5)]); M.box("Glow", (1.16, .13, .06), (0, 2.15, -.41), bev=0); aerial(M, .5, 2.4, .1, 2.0); M.hose([(.12, 1.9, .3), (.5, 1.2, .4), (.3, .2, .4)], .05)
    return h, dict(Turn=(0, -26, 0), Boom=(-22, 0, 0), Arm=(-92, 0, 0), Grip=(-66, 0, 0), Mast=(0, -14, 0)), dict(at=(10.5, 6.8, -17), to=(2.5, 3.8, 0), lens=40, walker=(6.4, 0, 3.4))
def mine(q, r):
    """Lies flat, its lamp up."""
    q.rod("Armor", (0, -.13, 0), (0, .1, 0), r, seg=28, bev=.05); q.rod("Frame", (0, .08, 0), (0, .18, 0), r*.62, seg=24, bev=.03); q.rod("Steel", (0, .16, 0), (0, .22, 0), r*.3, seg=16); q.rod("Glow", (0, .2, 0), (0, .26, 0), r*.17, seg=14); [q.box("Steel", (r*.2, .1, r*.16), (r*.8*math.cos(a), .11, r*.8*math.sin(a)), (0, -math.degrees(a), 0), bev=.015) for a in (math.pi*j/3 for j in range(6))]

def blackout(W):
    """Where it walks there is no light, no radio and no radar. The others come in behind it."""
    h = Hunter("blackout"); k = 1.08; H = h.bone("LowerTorso"); give(H, W, "LowerTorso", 1.15); T = h.bone("UpperTorso", "LowerTorso", (0, .5, 0)); waist(T, .66); T.box("Frame", (2.6, 2.2, 1.7), (0, 1.9, .1), bev=.12, low=(.7, .8))
    A = T.at(0, 2.25, -1.05, (-8, 0, 0)); a = 1.95; A.box("Frame", (2*a, 2*a*.88, .5), (0, 0, .05), bev=.5); A.box("Armor", (2*a*.94, 2*a*.82, .5), (0, 0, -.05), bev=.46)                                                             # the array: it is all that is seen of it from in front
    for i in range(9):
        for j in range(8):
            x, y = (i - 4)*.36, (j - 3.5)*.36
            if abs(x) + abs(y) < 2.15: A.box("Steel" if (i*3 + j*5) % 7 else "Glow", (.26, .26, .1), (x, y, -.33), bev=.03)
    for q in A.both(): q.box("Frame", (.14, 2.3, .3), (a + .02, 0, -.12), bev=.03); q.rod("Steel", (a*.86, 1.35, -.3), (a*.86, 1.35, -.42), .1, seg=6); q.rod("Steel", (a*.86, -1.35, -.3), (a*.86, -1.35, -.42), .1, seg=6)
    G = T.at(0, 2.1, 1.55); slab(G, (2.7, 2.7, 1.3), bev=.13, top=(.86, .8), panels=[("+z", .7, .24, 0, .8, 0, "EW-77"), ("+x", .6, .6, 0, 0, 6), ("-x", .6, .6, 0, 0, 6)])                               # its generator
    for i in range(4): x = -.93 + .62*i; G.rod("Frame", (x, -.95, .72), (x, .3, .72), .24, seg=20, bev=.04); [G.rod("Brass", (x, -.8 + .16*j, .72), (x, -.72 + .16*j, .72), .27, seg=20) for j in range(7)]
    for x, l, t in ((-1.15, -.9, 3.6), (-.4, -.3, 4.6), (.4, .3, 4.6), (1.15, .9, 3.6)):
        T.rod("Frame", (x, 3.3, 1.5), (x + l*.1, 3.75, 1.55), .13, seg=12, bev=.02); T.rod("Steel", (x + l*.1, 3.7, 1.55), (x + l*.8, 3.4 + t*.62, 1.9), .045, seg=8)
        for j in range(5): y = j/5; T.at(x + l*(.3 + .45*y), 3.6 + (t*.62 - .4)*(.35 + .6*y), 1.7 + .18*y).box("Steel", (.62 - .28*y, .05, .05), bev=0)
    D = h.bone("Head", "UpperTorso", (0, 3.75, -.1)); D.rod("Frame", (0, -.4, .1), (0, .1, .1), .34, seg=16); slab(D, (1.35, .72, 1.1), (0, .4, 0), top=(.86, .84), bev=.08, panels=[("+y", .5, .5), ("+x", .5, .5)]); D.box("Frame", (1.1, .26, .1), (0, .42, -.55), bev=.02); D.box("Glow", (.96, .12, .05), (0, .42, -.61), bev=0)
    legs(h, W, k, .9, words="77")
    for m, n in SIDES: u = side(h.bone(n+"UpperArm", "UpperTorso", (2.35*m, 2.6, .25)), m); T.rod("Frame", (1.2*m, 2.6, .25), (2.1*m, 2.6, .25), .5, seg=24, bev=.05); give(u, W, "RightUpperArm", 1.1); slab(u, (1.3, .5, 1.6), (.1, .6, 0), (0, 0, -6), top=(.86, .84), panels=[("+y", .6, .6)])
    R = h.bone("RightLowerArm", "RightUpperArm", (0, -2.2, 0)); cap(R, .38, .48); slab(R, (1.0, 1.7, 1.05), (0, -1.1, 0), panels=[("+x", .6, .5, 0, 0, 4), ("-z", .6, .5)]); R.rod("Frame", (0, -1.9, 0), (0, -2.5, 0), .3, seg=20)   # a horn that burns out whatever has a chip in it
    q = R.at(0, -2.5, 0); prev = (.25, 0)
    for r, y in ((.55, -.28), (.9, -.5), (1.2, -.66), (1.38, -.72)): q.rod("Armor", (0, prev[1], 0), (0, y, 0), prev[0], r, seg=36); prev = (r, y)
    q.ring("Steel", 1.36, .06, (0, -.74, 0), axis="y"); q.rod("Rubber", (0, -.7, 0), (0, -.735, 0), 1.3, seg=36); [q.ring("Frame", r, .03, (0, -.75, 0), axis="y", seg=36, n=6) for r in (.45, .8, 1.08)]; q.rod("Steel", (0, -.7, 0), (0, -1.5, 0), .09, seg=12); q.rod("Glow", (0, -1.45, 0), (0, -1.65, 0), .15, seg=16); [q.rod("Steel", (1.1*math.cos(c), -.74, 1.1*math.sin(c)), (0, -1.42, 0), .035, seg=6) for c in (.5, 2.6, 4.7)]
    L = side(h.bone("LeftLowerArm", "LeftUpperArm", (0, -2.2, 0)), -1); give(L, W, "RightLowerArm", 1.1)
    return h, dict(STRIDE, LowerTorso=(-2, 0, 0), UpperTorso=(-4, 12, 0), Head=(4, -6, 0), RightUpperArm=(10, 0, 14), RightLowerArm=(74, 0, 0), LeftUpperArm=(-8, 0, -8), LeftLowerArm=(20, 0, 0)), dict(at=(8.5, 5.4, -25), to=(1.7, 4.9, 0), lens=44, walker=(6.8, 0, 2.6), level=["Right", "Left"])

def overseer(W):
    """The one that gives the orders. Twice your height, and while it stands every other machine shoots straighter."""
    h = Hunter("overseer"); k = 1.5; H = h.bone("LowerTorso"); give(H, W, "LowerTorso", 1.35); T = h.bone("UpperTorso", "LowerTorso", (0, .6, 0)); waist(T, .72, 6)
    T.box("Frame", (2.9, 2.7, 1.7), (0, 2.55, 0), bev=.12, low=(.58, .75)); slab(T, (3.1, 1.6, .5), (0, 3.15, -.85), (-10, 0, 0), low=(.8, 1), top=(.94, 1), panels=[("-z", .34, .3, -.72, .3, 0, "01"), ("-z", .34, .3, .72, .3), ("-z", .8, .2, 0, -.4, 3)]); slab(T, (2.1, 1.2, .4), (0, 1.75, -.72), (10, 0, 0), low=(.66, 1), panels=[("-z", .5, .5, 0, 0, 4)])
    for q in T.both(): slab(q, (.34, 2.0, 1.4), (1.32, 2.5, .05), (0, 0, -12), panels=[("+x", .6, .55, 0, 0, 4)]); q.rod("Frame", (1.4, 3.6, 0), (2.1, 3.6, 0), .56, seg=24, bev=.05); q.rod("Steel", (1.66, 3.6, 0), (1.8, 3.6, 0), .61, seg=24); slab(q, (.5, 1.25, 1.2), (.95, 4.35, .15), (0, 0, 10), top=(.7, .8), panels=[("+x", .6, .55)])
    slab(T, (2.3, 3.1, .9), (0, 2.9, 1.2), top=(.9, .8), panels=[("+z", .7, .22, 0, .85, 0, "COMMAND"), ("+z", .7, .42, 0, -.4, 6)]); aerial(T, -.9, 4.4, 1.2, 4.4, .5); aerial(T, .9, 4.4, 1.2, 3.4, .4); aerial(T, .55, 4.4, 1.3, 2.4, .3); T.rod("Frame", (-.35, 4.4, 1.3), (-.35, 5.1, 1.3), .1); T.rod("Armor", (-.35, 5.0, 1.3), (-.35, 5.35, 1.3), .5, seg=28, bev=.08)
    D = h.bone("Head", "UpperTorso", (0, 4.05, -.2)); D.rod("Frame", (0, -.2, .1), (0, .45, .1), .36, seg=18); slab(D, (1.15, 1.35, 1.35), (0, 1.0, .05), top=(.76, .8), low=(.9, .9), bev=.13, panels=[("+x", .56, .4, 0, -.1, 4), ("-x", .56, .4, 0, -.1, 4), ("+z", .6, .5)]); slab(D, (1.0, .5, .26), (0, .6, -.68), (12, 0, 0), low=(.8, 1), bev=.06); D.box("Frame", (1.06, .32, .24), (0, 1.05, -.62), bev=.04); D.box("Glow", (.92, .15, .06), (0, 1.05, -.75), bev=0); slab(D, (1.2, .22, 1.0), (0, 1.38, -.3), (-5, 0, 0), top=(.9, .9), bev=.05)
    legs(h, W, k, 1.0, words="01")
    for m, n in SIDES:                                                                     # plates that hang from the hips, as long as a coat
        for z, r, w, y in ((-.95, -9, 1.25, 1.9), (.95, 9, 1.25, 2.3)): q = side(h.bone(n+("Front" if z < 0 else "Back")+"Skirt", "LowerTorso", (.8*m, .1, z)), m); q.rod("Frame", (-.5, 0, 0), (.5, 0, 0), .12, seg=12); slab(q, (w, y, .24), (0, -y/2, 0), low=(.8, 1), panels=[("-z" if z < 0 else "+z", .66, .3, 0, y*.18, 0, "01" if z < 0 else None), ("-z" if z < 0 else "+z", .66, .3, 0, -y*.2)])
        q = side(h.bone(n+"SideSkirt", "LowerTorso", (1.55*m, .2, 0)), m); q.rod("Frame", (0, 0, -.5), (0, 0, .5), .12, seg=12); slab(q, (.26, 2.2, 1.3), (.05, -1.1, 0), low=(1, .8), panels=[("+x", .66, .3, 0, .45), ("+x", .66, .3, 0, -.45, 4)])
        a = side(h.bone(n+"UpperArm", "UpperTorso", (2.4*m, 3.6, 0)), m); give(a, W, "RightUpperArm", 1.35); slab(a, (1.5, .5, 1.9), (.15, .8, 0), (0, 0, -10), top=(.84, .84), panels=[("+y", .6, .6)]); slab(a, (.3, 1.7, 1.7), (.95, .0, 0), (0, 0, 3), low=(1, .84), panels=[("+x", .7, .3, 0, .4, 0, "WS-01"), ("+x", .7, .3, 0, -.4)]); give(side(h.bone(n+"LowerArm", n+"UpperArm", (0, -2.7, 0)), m), W, "RightLowerArm", 1.32)
    g = h.bone("Cannon", "RightLowerArm", (0, -2.9, -.1)).at(rot=(-90, 0, 0))                                   # in its hand: what a vehicle would carry
    slab(g, (.8, 1.1, 3.4), (0, .1, .2), bev=.1, panels=[("+x", .4, .5, -.6, 0, 0, "30 MM"), ("-x", .4, .5, .6, 0, 0, "30 MM"), ("+x", .3, .5, .9, 0, 4), ("-x", .3, .5, -.9, 0, 4)]); g.rod("Frame", (0, .2, -1.4), (0, .2, -2.2), .34, seg=24, bev=.04); g.rod("Steel", (0, .2, -2.1), (0, .2, -5.2), .16, seg=20); [g.rod("Frame", (0, .2, -2.4 - .3*i), (0, .2, -2.52 - .3*i), .25, seg=20) for i in range(5)]; g.box("Frame", (.5, .46, .8), (0, .2, -5.4), bev=.07); [g.box("Rubber", (.54, .2, .12), (0, .2, -5.2 - .22*i), bev=.01) for i in range(3)]
    slab(g, (.7, 1.5, .9), (0, -1.0, -.7), low=(.9, .9), bev=.08, panels=[("+x", .6, .5)]); g.box("Frame", (.4, .34, 1.5), (0, .95, -.1), bev=.05); g.rod("Glow", (0, .95, -.84), (0, .95, -.88), .12, seg=16); g.box("Frame", (.5, .7, 1.2), (0, -.05, 2.3), bev=.08)
    return h, dict(STRIDE, LowerTorso=(0, 0, 0), UpperTorso=(-3, 14, 0), Head=(10, 2, 0), RightUpperArm=(8, 0, 10), RightLowerArm=(48, 0, 0), Cannon=(26, 0, 0), LeftUpperArm=(-12, 0, -8), LeftLowerArm=(22, 0, 0), RightFrontSkirt=(8, 0, 0), LeftFrontSkirt=(26, 0, 0), RightBackSkirt=(-18, 0, 0), LeftBackSkirt=(-6, 0, 0), RightSideSkirt=(0, 0, 8), LeftSideSkirt=(0, 0, -8)), dict(at=(9, 3.2, -28), to=(1.9, 6.6, 0), lens=43, walker=(6.4, 0, 2.6), level=["Right", "Left"])

def crusher(W):
    """Goes for what you are behind: walls, doors, cars. The blade pushes and the hammer does the rest."""
    h = Hunter("crusher"); B = h.bone("Hull"); B.box("Frame", (3.6, 1.6, 6.6), (0, 1.8, .3), bev=.12); slab(B, (4.0, 1.2, 4.0), (0, 2.9, 1.4), top=(.86, .88), bev=.15, panels=[("+z", .6, .6, 0, 0, 5), ("+x", .4, .5, 0, 0, 0, "88"), ("-x", .4, .5, 0, 0, 0, "88"), ("+y", .5, .4, 0, .3, 5)]); slab(B, (3.6, 1.0, .5), (0, 2.5, -2.9), (-30, 0, 0), panels=[("-z", .4, .5, 0, 0, 0, "WS-88")])
    for q in B.both(): q.rod("Frame", (1.3, 3.4, 2.6), (1.3, 4.7, 2.75), .22, seg=16); q.rod("Steel", (1.3, 3.7, 2.63), (1.3, 4.2, 2.69), .29, seg=16); q.rod("Rubber", (1.3, 4.66, 2.74), (1.3, 4.74, 2.75), .18, seg=16)
    for m, n in SIDES: t = side(h.bone(n+"Track", "Hull", (2.75*m, 1.35, .2)), m); track(t, 2.9, 1.22, 1.5, 5, tread=side(h.bone(n+"Tread", n+"Track"), m)); t.box("Frame", (1.0, 1.2, 5.6), (-.15, 0, 0), bev=.06); slab(t, (1.75, .24, 6.6), (.05, 1.65, 0), bev=.07, panels=[("+y", .6, .2, 0, 2.0), ("+y", .6, .2, 0, 0, 3), ("+y", .6, .2, 0, -2.0)]); slab(t, (.24, 1.0, 5.4), (.88, .92, 0), low=(1, .92), bev=.07, panels=[("+x", .26, .56, -1.6, 0, 0, "88"), ("+x", .26, .56, 0, 0, 3), ("+x", .26, .56, 1.6)])
    C = h.bone("Cab", "Hull", (-.95, 3.3, -.75)); slab(C, (1.9, 1.7, 2.3), (0, .8, 0), top=(.84, .82), bev=.14, panels=[("-x", .5, .5, 0, 0, 0, "88"), ("+y", .5, .5, 0, 0, 4), ("+x", .5, .5, 0, 0, 4)]); C.box("Frame", (1.6, .5, .3), (0, 1.0, -1.02), bev=.04); C.box("Glow", (1.36, .15, .06), (0, 1.0, -1.2), bev=0); slab(C, (1.8, .2, .7), (0, 1.42, -1.1), (-6, 0, 0), bev=.05); aerial(C, -.6, 1.6, .7, 2.8); [C.rod("Lamp", (x, 1.86, -.72), (x, 1.86, -.8), .16, seg=18) for x in (-.5, .5)]; [C.rod("Frame", (x, 1.86, -.45), (x, 1.86, -.76), .21, seg=18, bev=.02) for x in (-.5, .5)]
    b = h.bone("Blade", "Hull", (0, 1.5, -2.6)); [b.box("Frame", (.5, .5, 2.4), (x, -.2, -.9), bev=.06) for x in (-1.5, 1.5)]
    for q in b.both(): q.piston((1.2, 1.0, .0), (1.2, .7, -1.8), .2); w = q.at(3.0, 0, -2.1, (0, -20, 0)); slab(w, (1.9, 2.9, .4), (.25, .2, 0), bev=.12, panels=[("-z", .6, .28, 0, .7), ("-z", .6, .28, 0, -.4)]); w.box("Steel", (1.9, .5, .3), (.25, -1.4, -.12), (18, 0, 0), bev=.04); w.box("Warn", (1.94, .2, .46), (.25, 1.58, 0), bev=.02)
    s = b.at(0, .2, -2.2); slab(s, (4.7, 2.9, .4), bev=.12, panels=[("-z", .24, .3, -1.45, .5), ("-z", .3, .3, 0, .5, 0, "WS-88"), ("-z", .24, .3, 1.45, .5), ("-z", .86, .2, 0, -.5)]); s.box("Steel", (4.7, .5, .3), (0, -1.6, -.12), (18, 0, 0), bev=.04); s.box("Warn", (4.74, .2, .46), (0, 1.38, 0), bev=.02); [s.box("Frame", (.24, 2.6, .5), (x, 0, .3), bev=.04) for x in (-1.5, 0, 1.5)]
    A = h.bone("Boom", "Hull", (1.15, 3.6, -.2)); [slab(A, (.3, 1.3, 1.5), (x, .1, 0), top=(1, .7), bev=.06) for x in (-.62, .62)]; cap(A, .44, .8); slab(A, (.9, 4.2, 1.0), (0, 2.1, 0), top=(.82, .8), bev=.1, panels=[("-z", .5, .3, 0, .9, 0, "88"), ("+x", .5, .5, 0, 0, 6), ("-x", .5, .5, 0, 0, 6)]); A.piston((0, .3, .95), (0, 3.6, .75), .2)
    F = h.bone("Arm", "Boom", (0, 4.3, 0)); cap(F, .42, .7); slab(F, (.78, 2.9, .85), (0, 1.5, 0), top=(.86, .86), bev=.09, panels=[("+x", .5, .5), ("-x", .5, .5)]); F.piston((0, .3, .8), (0, 2.7, .7), .17); F.hose([(.45, -.3, .3), (.8, .8, .6), (.6, 2.3, .5), (.4, 3.2, .2)], .09)
    K = h.bone("Hammer", "Arm", (0, 3.1, 0)); cap(K, .36, .6); slab(K, (1.2, 2.3, 1.2), (0, 1.3, 0), bev=.12, panels=[("+x", .6, .3, 0, .4, 0, "88"), ("-x", .6, .3, 0, .4, 0, "88"), ("-z", .6, .6, 0, 0, 5)]); K.box("Warn", (1.24, .2, 1.24), (0, 2.2, 0), bev=.02); K.rod("Frame", (0, 2.4, 0), (0, 2.8, 0), .46, seg=24, bev=.05); K.rod("Steel", (0, 2.7, 0), (0, 4.5, 0), .3, seg=24, bev=.04); K.rod("Steel", (0, 4.45, 0), (0, 4.8, 0), .3, .2, seg=24)
    return h, dict(Boom=(-6, 0, 0), Arm=(-76, 0, 0), Hammer=(-58, 0, 0), Blade=(3, 0, 0), Cab=(0, -10, 0)), dict(at=(14.5, 7.6, -25), to=(2.6, 5.0, -.6), lens=38, walker=(9.4, 0, 2.6))

def dropgun(W):
    """Falls out of the sky in the middle of you, opens, and starts to fire. Nobody chooses where it lands but EON."""
    h = Hunter("dropgun"); B = h.bone("Pod"); B.rod("Frame", (0, .15, 0), (0, .8, 0), 1.5, 1.75, seg=36, bev=.06); B.rod("Rubber", (0, 0, 0), (0, .25, 0), 1.2, 1.55, seg=36); B.rod("Steel", (0, .75, 0), (0, .9, 0), 1.82, seg=36); B.rod("Frame", (0, .85, 0), (0, 1.5, 0), 1.35, 1.2, seg=32, bev=.05); [B.at(0, 0, 0, (0, 45 + 90*i, 0)).rod("Frame", (0, .5, -1.5), (0, .05, -2.0), .3, .42, seg=20) for i in range(4)]; [B.at(0, 0, 0, (0, 45 + 90*i, 0)).rod("Hot", (0, .06, -1.98), (0, .04, -2.02), .26, seg=16) for i in range(4)]
    for i in range(4):
        q = h.bone(f"Door{i+1}", "Pod", (1.75*math.sin(math.radians(90*i)), .95, -1.75*math.cos(math.radians(90*i))), (0, -90*i, 0)); cap(q, .24, .9); slab(q, (2.5, 3.9, .4), (0, 2.05, -.12), top=(.62, 1), low=(1, 1), bev=.13, panels=[("+z", .62, .22, 0, .85), ("+z", .62, .3, 0, -.5, 6), ("-z", .6, .24, 0, .5, 0, "WS-90"), ("-z", .7, .2, 0, -.9)]); q.box("Warn", (1.66, .2, .46), (0, 3.7, -.12), bev=.02); [q.box("Frame", (.18, 3.2, .26), (x, 1.8, .16), bev=.03) for x in (-.72, .72)]; q.at(0, 0, 0).piston((0, -.1, 1.0), (0, 1.5, .25), .13)
    C = h.bone("Column", "Pod", (0, 1.4, 0)); C.rod("Steel", (0, 0, 0), (0, 2.2, 0), .5, seg=28); C.rod("Frame", (0, 0, 0), (0, .9, 0), .75, seg=28, bev=.05); [C.at(0, 0, 0, (0, 45 + 90*i, 0)).piston((0, .1, -.95), (0, 1.9, -.7), .11) for i in range(4)]; C.hose([(.5, .2, .9), (.95, .9, .8), (.6, 1.8, .7), (.4, 2.4, .6)], .09)
    T = h.bone("Turret", "Column", (0, 2.2, 0)); T.rod("Frame", (0, -.1, 0), (0, .35, 0), 1.1, seg=32, bev=.05); T.rod("Steel", (0, .1, 0), (0, .2, 0), 1.16, seg=32); slab(T, (2.1, 1.7, 2.5), (0, 1.15, .1), top=(.78, .76), bev=.15, panels=[("+x", .5, .5, 0, 0, 0, "90"), ("-x", .5, .5, 0, 0, 0, "90"), ("+z", .6, .55, 0, 0, 5), ("+y", .5, .4, 0, .2)]); slab(T, (1.5, 1.2, .5), (0, 1.15, -1.25), top=(.8, 1), bev=.08); T.box("Frame", (1.2, .36, .24), (0, 1.4, -1.45), bev=.03); T.box("Glow", (1.02, .14, .06), (0, 1.4, -1.59), bev=0); aerial(T, .5, 1.95, .7, 2.3)
    for m, q in ((1, T), (-1, T.flip())):
        q.rod("Frame", (.9, 1.05, 0), (1.5, 1.05, 0), .46, seg=24, bev=.04); g = side(h.bone(("Right" if m > 0 else "Left")+"Gun", "Turret", (1.8*m, 1.05, -.1)), m); slab(g, (.95, 1.15, 2.6), (0, 0, .2), bev=.11, panels=[("+x", .5, .5, -.4, 0, 0, "20"), ("+x", .26, .5, .75, 0, 4), ("+y", .5, .4)])
        for y in (-.24, .24): g.rod("Frame", (0, y, -1.0), (0, y, -1.9), .22, seg=20, bev=.02); g.rod("Steel", (0, y, -1.8), (0, y, -4.0), .11, seg=16); g.rod("Frame", (0, y, -3.9), (0, y, -4.35), .17, seg=16, bev=.02)
        g.box("Frame", (.3, .8, .24), (0, 0, -2.5), bev=.03); g.box("Frame", (.7, 1.3, 1.5), (.1, -1.1, .4), bev=.08); slab(g, (.2, 1.1, 1.3), (.5, -1.1, .4), bev=.04, panels=[("+x", .6, .5, 0, 0, 0, "20 MM")])
    p = dict(Turret=(0, -22, 0)); p.update({f"Door{i+1}": (-97, 0, 0) for i in range(4)}); return h, p, dict(at=(11.5, 7.4, -21), to=(2.4, 4.2, 0), lens=41, walker=(8.4, 0, 3.2))

def rocket(parts=None):
    """What the Volley fires: 2.7 studs, the nose it shows in its tubes, a motor with a nozzle, and four fins that have sprung open."""
    h = Hunter("rocket"); B = h.bone("Hull")
    # The nose is the one that looks out of its tubes (see volley): black point, yellow band. Behind it, what the tube hides.
    B.loft("Frame", [(0, 0, z, r, r) for z, r in ((-1.40, .012), (-1.30, .04), (-1.12, .095), (-.96, .135))], n=20, p=2)
    B.loft("Warn", [(0, 0, z, r, r) for z, r in ((-.96, .14), (-.80, .175), (-.66, .197), (-.54, .204))], n=20, p=2); B.rod("Steel", (0, 0, -.54), (0, 0, -.44), .222, seg=24)
    B.rod("Armor", (0, 0, -.44), (0, 0, .62), .20, seg=24); B.rod("Frame", (0, 0, -.06), (0, 0, .02), .214, seg=24)
    B.rod("Steel", (0, 0, .62), (0, 0, .69), .222, seg=24); B.rod("Frame", (0, 0, .69), (0, 0, 1.12), .20, .175, seg=24)
    B.rod("Steel", (0, 0, 1.10), (0, 0, 1.24), .11, .165, seg=24); B.rod("Hot", (0, 0, 1.235), (0, 0, 1.25), .125, seg=20)
    for i in range(4):
        q = B.at(rot=(0, 0, 45 + 90*i)); q.box("Frame", (.05, .10, .5), (0, .21, .86), bev=.01)
        q.box("Steel", (.026, .34, .44), (0, .40, .92), bev=.008, top=(1, .55), push=.12)
    return h, {}, dict(at=(3.4, 1.5, -4), to=(0, 0, 0), lens=60, walker=(9, 0, 6))

def ordnance(parts=None):
    """One of the Sapper's mines by itself, as it lies: its middle over the ground."""
    h = Hunter("mine"); mine(h.bone("Hull").at(0, .13, 0), .95); return h, {}, dict(at=(3, 2.4, -4), to=(0, 0, 0), lens=60, walker=(9, 0, 6))
ordnance.__name__ = "mine"

ALL = [breacher, longshot, tracker, scorcher, volley, sapper, blackout, overseer, crusher, dropgun, rocket, ordnance]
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
