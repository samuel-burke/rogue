"""Builds the gear set: EON's two outside drones, the sidearm, what goes in a hand, and small things on a wall.

Run: python build_gear.py -- [norender | quick] [only=BomberDrone,Sidearm] [views=front,back] [prof] [spp=16]
Writes gear.glb, parts.json and renders/. Sizes, budgets and axes: docs/MODELS.md. Tools: assets/kit/shapes.py.

What is at +X here is at -X in the game, and +Z here is the game's front, -Z.
"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "kit"))
import shapes
from shapes import *
here(__file__)

# Layers that only this set has. Rotor and Blades are those of the old Drone in assets/props.
LOOK.update(Rotor=("SmoothPlastic", [120, 124, 130]), Blades=("Metal", [60, 62, 66]), Bomb=("Metal", [150, 40, 28]), Copper=("Metal", [176, 104, 58]))
SHINE.update(Rotor=(.1, .5), Blades=(.5, .45), Bomb=(.25, .45), Copper=(.85, .35))
CLEAR.update(Rotor=.6)

def hull(layer, pts, b=.02):
    """A solid that is the same on both sides: points are given for +X only."""
    solid(layer, [(x * s, y, z) for s in (1, -1) for x, y, z in pts], b)
def fwd(x=0, y=0, z=0):
    """Local Y runs to the front, from this point."""
    return mv(x, y, z) @ rx(90)
def slab(layer, c, s, b=0):
    """A box with no base face: for what stands on or in something."""
    x, y, z = c; w, h, d = s
    pl(layer, "f", z - d / 2, (x - w/2, y - h/2, x + w/2, y + h/2), d, b)

# ================================================================ 1 bomber
start("BomberDrone", float=1, views=["front", "back", "low", "side"], look=dict(Body=("Metal", [62, 65, 56]), Metal=("Metal", [104, 106, 106]), Glow=("Neon", [255, 40, 25])),
      game="src/server/Hazards.luau makeDrone and dropDrone, src/server/Drones.luau makeBomber", replaces=["Belly", "Arm", "Rotor", "Bomb"], place="Props.fit(name, body, CFrame.new(0, -0.82, 0)), then ScaleTo(1.7)", body_centre=[0, .82, 0], bomb_centre=[0, .3, 0],
      note="As the old Drone: Rotor is the four spinning blurs (0.6 clear), Blades the same rotors standing still, shown only when it is down. Bomb is one mesh of its own, so it can be hidden once it is dropped: the clamps stay on the drone. Glow is the sensor slit in front and a small tail lamp.")
BC, BR = [(.995, .975), (.995, -.975)], .53            # rotor centres, and half the width of a rotor's housing
def housing(r, h, t0, t1):
    """Eight sided armour round a rotor: widest at the belt, open in the middle."""
    P = ngon(r / math.cos(PI / 8), 8, PI / 8)[:]; k = 1 / math.cos(PI / 8)
    with at(rx(-90)): prism("Body", list(P), h, .022, t0, cap=False)
    with at(rx(90)): prism("Body", list(P), h, .022, t1, cap=False)
    for q in PROPS[ORDER[-1]]["prims"][-2:]: q.planes = None      # hollow: it hides nothing
    for up, t in ((1, t0), (-1, t1)):                  # the rim, from eight corners to the round duct
        o, i = (r - t - .022) * k, .43; pt = lambda q, a: (q * math.cos(a), h * up, q * math.sin(a)); f, P2 = [], []
        for n in range(8):
            a0 = PI / 8 + PI / 4 * n; j = len(P2); P2 += [pt(o, a0), pt(o, a0 + PI / 4), pt(i, a0 + PI / 4), pt(i, a0 + PI / 8), pt(i, a0)]; f.append([j, j+1, j+2, j+3, j+4])
        emit("Body", P2, [(0, up, 0)] * len(P2), f)
with at(mv(0, .82, 0)):
    # chassis, then armour over it in steps
    hull("Dark", [(.48, .2, -.66), (.48, -.14, -.66), (.48, .2, .5), (.48, -.14, .5), (.27, .16, 1.0), (.27, -.12, .98), (.28, .2, -1.0), (.28, -.1, -1.0), (.36, -.24, -.55), (.36, -.24, .5)], .02)
    hull("Body", [(.29, .49, -.44), (.29, .49, .06), (.53, .29, -.6), (.53, .29, .30), (.53, .1, -.56), (.53, .1, .40), (.42, .1, .54), (.38, .34, .36)], .03)     # cabin slab
    hull("Body", [(.28, .43, .14), (.385, .30, .50), (.395, .17, .60), (.24, .15, 1.20), (.23, .085, 1.18), (.365, .10, .64), (.36, .2, .2)], .025)             # glacis: a brow over the slit
    pl("Dark", "t", .49, [(-.21, -.38), (.21, -.38), (.21, -.02), (.14, .05), (-.14, .05), (-.21, -.02)], .05, .016)
    ring("Metal", "t", .54, (-.15, -.32, .15, -.06), (-.115, -.285, .115, -.095), .02, .008); louvre("Dark", "t", .542, (-.115, -.285, .115, -.095), 3, .014)
    with at(mv(0, .314, .66), rx(18.5), face("t", 0)): prism("Body", cutc([(-.21, .32), (.21, .32), (.13, -.42), (-.13, -.42)], .035), .055, .016)                # plate on the glacis
    hull("Body", [(.28, -.05, 1.00), (.25, -.10, 1.10), (.39, -.05, .66), (.39, -.11, .68), (.20, -.27, .80), (.32, -.29, .45)], .025)                         # jaw under it
    hull("Body", [(.25, .47, -.5), (.42, .30, -.66), (.41, .14, -.72), (.26, .30, -1.08), (.28, .14, -1.10)], .025)                                           # rear deck
    pl("Glow", "f", .96, (-.235, -.005, .235, .042), .07, .008)
    for s in both():
        # ram: a steel tusk each side of the slit, on an armoured root
        solid("Body", [(.25, .13, .74), (.41, .13, .60), (.25, -.07, .74), (.41, -.07, .60), (.262, .10, 1.14), (.375, .08, 1.08), (.262, -.05, 1.14), (.375, -.04, 1.08)], .02)
        solid("Metal", [(.272, .07, 1.08), (.36, .06, 1.08), (.272, -.03, 1.08), (.36, -.025, 1.08), (.262, .02, 1.45), (.29, .017, 1.45), (.262, -.02, 1.45), (.29, -.018, 1.45)], .008)
        for x, y in ((.155, .24), (.10, -.35)):          # bolts of the glacis plate
            with at(mv(0, .314, .66), rx(18.5), face("t", 0), mv(x, y, .055)): cone("Metal", .028, .02)
        # side boom that joins the two housings, plated
        solid("Dark", [(.46, .13, -.42), (.46, -.18, -.42), (.46, .13, .42), (.46, -.18, .42), (1.2, .1, -.42), (1.2, -.15, -.42), (1.2, .1, .42), (1.2, -.15, .42)], .02)
        solid("Body", [(.50, .22, -.36), (.50, .22, .36), (1.10, .17, -.34), (1.10, .17, .34), (.50, .1, -.42), (.50, .1, .42), (1.24, .08, -.38), (1.24, .08, .38)], .022)
        solid("Body", [(1.12, .1, -.36), (1.12, .1, .36), (1.30, .06, -.32), (1.30, .06, .32), (1.30, -.11, -.32), (1.30, -.11, .32), (1.12, -.22, -.36), (1.12, -.22, .36)], .022)
        bolts("r", 1.30, [(-.24, -.02), (.24, -.02)], .036, h=.02); pl("Metal", "r", 1.30, (-.12, -.07, .12, .03), .025, 0)
        with at(mv(.81, .194, 0), rz(-4.8)): ring("Metal", "t", 0, (-.15, -.17, .15, .17), (-.115, -.135, .115, .135), .035, .01); louvre("Dark", "t", .003, (-.115, -.135, .115, .135), 3, .025)
        # louvres in the shoulder, exhaust stacks
        with at(mv(.412, .392, -.19), rz(-39.8), face("t", 0)):
            for i in range(4): prism("Dark", rect(-.1, -.2 + i * .1, .1, -.14 + i * .1), .035, 0)
        solid("Dark", [(.14, .3, -.76), (.31, .28, -.76), (.14, .60, -.84), (.31, .56, -.84), (.14, .24, -1.0), (.31, .22, -1.0), (.14, .52, -1.1), (.31, .48, -1.1)], .018)
        with at(mv(.225, .527, -.97), rx(-17.5), rz(-13)): ring("Metal", "t", 0, (-.09, -.14, .09, .14), (-.055, -.105, .055, .105), .06, .01, 0, .01)
        # fins: thick, cut off short
        solid("Body", [(.40, .2, -.56), (.47, .18, -.56), (.40, .2, -1.0), (.47, .18, -1.0), (.53, .775, -.92), (.57, .76, -.92), (.53, .775, -1.16), (.57, .76, -1.16)], .012)
        solid("Dark", [(.38, .1, -.60), (.51, .1, -.60), (.39, .28, -.62), (.50, .28, -.62), (.38, .1, -.92), (.47, .1, -.92), (.39, .24, -.92), (.47, .24, -.92)], .015)
        # rotors
        for x, z in BC:
            q = 1 if z > 0 else -1
            with at(mv(x, .02, z)):
                housing(BR, .19, .056, .045)
                lathe("Dark", [(.436, .185), (.436, .215), (.41, .215), (.41, -.185), (.436, -.185)], 16, 0)
                for a in ((0, 90) if q > 0 else (90, 180)):      # a steel plate on each outer side
                    with at(ry(a), mv(0, 0, .53), rx(-16.4)): pl("Metal", "f", -.002, [(-.13, .045), (.13, .045), (.10, .125), (-.10, .125)], .022, 0)
                with at(ry(45 if q > 0 else 135), mv(0, 0, .53), rx(-16.4)): bolts("f", 0, [(-.13, .09), (.13, .09)], .034, h=.022)
                lathe("Dark", [(0, -.17), (.09, -.17), (.115, -.1), (.115, .02)], 6, 0)
                for i in range(3):
                    with at(ry(120 * i + 30 * q)): xp("Dark", [(.08, -.13), (.42, -.13), (.42, -.03), (.08, -.05)], -.025, .025, 0)
                lathe("Dark", [(.07, .015), (.07, .1), (.045, .135), (0, .135)], 6, 0)
                for i in range(4):
                    with at(ry(90 * i + 22 * z), mv(0, .07, .23), rz(18)): solid("Blades", [(-.05, .008, -.17), (.05, .008, -.17), (-.05, -.008, -.17), (.05, -.008, -.17), (-.04, .006, .172), (.045, .006, .172), (-.04, -.006, .172), (.045, -.006, .172)], 0)
                lathe("Rotor", [(.406, .105), (.075, .105)], 16, 0); lathe("Rotor", [(.075, .1), (.406, .1)], 16, 0)
        # legs
        for z in (.46, -.46):
            k = .09 if z > 0 else -.09
            solid("Dark", [(.56 + a * .09, -.12, z + c * .11) for a in (-1, 1) for c in (-1, 1)] + [(.64 + a * .045, -.74, z + k + c * .055) for a in (-1, 1) for c in (-1, 1)], .015)
            solid("Metal", [(.64 + a * .10, -.82, z + k + c * .14) for a in (-1, 1) for c in (-1, 1)] + [(.64 + a * .065, -.70, z + k + c * .08) for a in (-1, 1) for c in (-1, 1)], 0)
        # clamps that hold the bomb
        for z in (-.22, .16):
            solid("Dark", [(.2, -.18, z - .06), (.2, -.18, z + .06), (.29, -.18, z - .06), (.29, -.18, z + .06), (.31, -.38, z - .045), (.31, -.38, z + .045), (.33, -.54, z - .03), (.33, -.54, z + .03), (.296, -.54, z - .03), (.296, -.54, z + .03), (.27, -.38, z - .045), (.27, -.38, z + .045)], .008)
    box("Dark", (0, -.24, -.02), (.2, .1, .8), .02)
    louvre("Dark", "b", -1.085, (-.12, .15, .12, .27), 2, .03)
    pl("Glow", "b", -1.0, (-.05, .345, .05, .38), .07, 0)
# the bomb: a long nose with a fuse, two hoops, four fins and a ring round them
with at(fwd(0, .3, 0)):
    lathe("Bomb", [(0, -.58), (.13, -.58), (.27, -.2), (.27, .18), (.245, .32), (.125, .65), (.095, .665), (.095, .70), (.06, .71), (.06, .77), (0, .775)], 16, 0)
    for y in (-.265, .115): lathe("Bomb", [(.24, y), (.292, y), (.292, y + .09), (.24, y + .09)], 16, 0)
    for i in range(4):
        with at(ry(45 + 90 * i)): solid("Bomb", [(x, y, z) for x in (-.015, .015) for y, z in ((-.30, .2), (-.56, .10), (-.56, .28), (-.768, .28), (-.768, .1))], 0)
    lathe("Bomb", [(.268, -.775), (.298, -.775), (.298, -.63), (.268, -.61)], 16, 0); lathe("Bomb", [(.268, -.61), (.268, -.775)], 16, 0)

# ================================================================ 2 spy
start("SpyDrone", float=1, views=["front", "back", "low", "side"], look=dict(Body=("SmoothPlastic", [84, 88, 90]), Dark=("Metal", [30, 32, 35]), Metal=("Metal", [128, 132, 134]), Glow=("Neon", [190, 225, 255])),
      game="src/server/Hazards.luau makeDrone and dropDrone, src/server/Drones.luau makeSpy", replaces=["Belly", "Arm", "Rotor"], place="Props.fit(name, body, CFrame.new(0, -0.82, 0))", body_centre=[0, .82, 0],
      note="Rotor and Blades as in BomberDrone. Glow is the ringed lens (the colour of its beam): the code may turn it red while it has found somebody.")
SC = [(.96, .95), (.96, -.95)]
with at(mv(0, .82, 0)):
    # a thin spine, pointed at both ends
    hull("Body", [(.02, .10, .78), (.03, .02, .80), (.115, .13, .36), (.14, .03, .36), (.105, .16, -.2), (.135, .03, -.24), (.03, .10, -.78), (.035, .03, -.8)], .015)
    hull("Dark", [(.03, .02, .76), (.03, -.02, .72), (.12, .035, .34), (.10, -.07, .34), (.12, .035, -.24), (.10, -.07, -.3), (.03, .035, -.76), (.03, -.01, -.74)], .012)
    hull("Dark", [(.03, .15, .2), (.05, .13, .26), (.03, .2, -.05), (.05, .17, -.1), (.02, .165, -.5), (.035, .13, -.5)], .01)
    for i in range(3): slab("Metal", (0, .04 - i * 0, -.40 - i * .11), (.215 - i * .05, .13 - i * .02, .03), .008)
    for s in both():
        louvre("Dark", "r", .118, (-.14, .045, .16, .085), 1, .022)
        for x, z in SC:
            q = 1 if z > 0 else -1
            # long arms: up to an elbow, then out and down to the motor
            tube("Dark", [(.08, .06, .2 * q), (.36, .29, .44 * q), (x, .10, z)], .026, 6, .1, 2)
            bar("Metal", (.1, -.03, .12 * q), (.62, .175, .64 * q), .012, 4)
            with at(mv(.36, .275, .44 * q)): solid("Metal", [(a * .045, b, c * .045) for a in (-1, 1) for c in (-1, 1) for b in (-.035, .035)], .015)
            solid("Body", [(.06, .11, .2 * q - .05), (.06, .11, .2 * q + .05), (.06, .0, .2 * q - .05), (.06, .0, .2 * q + .05), (.18, .165, .27 * q - .03), (.18, .165, .27 * q + .03), (.18, .1, .27 * q - .03), (.18, .1, .27 * q + .03)], .01)
            with at(mv(x, .08, z)):
                lathe("Dark", [(0, -.13), (.028, -.13), (.062, -.05), (.062, .06), (.05, .085), (0, .085)], 10, 0)
                lathe("Metal", [(.061, -.02), (.069, -.015), (.069, .02), (.061, .025)], 10, 0)
                lathe("Dark", [(.022, .08), (.022, .13), (.012, .165), (0, .165)], 6, 0)
                for i in range(2):
                    with at(ry(180 * i + 40 * q * s), mv(0, .12, .205), rz(14)): solid("Blades", [(-.022, .008, -.19), (.022, .008, -.19), (-.022, -.008, -.19), (.022, -.008, -.19), (-.036, .006, .0), (.036, .006, .0), (-.036, -.006, 0), (.036, -.006, 0), (-.012, .004, .185), (.02, .004, .185), (-.012, -.004, .185), (.02, -.004, .185)], 0)
                lathe("Rotor", [(.39, .125), (.03, .125)], 20, 0); lathe("Rotor", [(.03, .12), (.39, .12)], 20, 0)
                # needle legs
                solid("Dark", [(-.02 + a * .02, -.1, c * .02) for a in (-1, 1) for c in (-1, 1)] + [(-.14 + a * .011, -.9, -.12 * q + c * .011) for a in (-1, 1) for c in (-1, 1)], .003)
        # whips at the tail
        tube("Dark", [(.055, .11, -.55), (.075, .2, -.6), (.17, .48, -.98)], .0155, 5, .04, 1)
        with at(mv(.055, .1, -.55), rx(-25)): cyl("Metal", "t", (0, 0, 0), .032, .07, 8, .008)
        # listening rods beside the nose
        with at(mv(.105, -.01, .4)):
            cyl("Dark", "f", (0, 0, -.1), .03, .3, 8, .006); cyl("Metal", "f", (0, 0, .2), .017, .27, 6, .004)
    # battery slab under the tail
    hull("Body", [(.075, -.05, -.05), (.075, -.05, -.42), (.06, -.13, -.08), (.06, -.13, -.38)], .012)
    pl("Dark", "d", -.13, (-.04, -.34, .04, -.12), .02, .006)
    # stabilised ball: ring mount, fork, ball, lens
    with at(mv(0, -.06, .45)): lathe("Metal", [(0, -.06), (.12, -.06), (.135, -.045), (.135, .0), (0, .0)], 16, 0)
    with at(mv(0, -.08, .45)): lathe("Dark", [(0, -.07), (.1, -.07), (.1, .03), (0, .03)], 14, 0)
    for s in both():
        xp("Dark", [(.36, -.14), (.54, -.14), (.50, -.40), (.45, -.44), (.40, -.40)], .265, .30, .01)
        solid("Dark", [(.04, -.115, .37), (.04, -.115, .53), (.3, -.13, .37), (.3, -.13, .53), (.04, -.15, .37), (.04, -.15, .53), (.3, -.165, .37), (.3, -.165, .53)], .01)
        cyl("Metal", "r", (.30, -.36, .45), .045, .022, 8, .006)
    with at(fwd(0, -.36, .45)):
        R = .255
        lathe("Dark", [(R * math.cos(t), R * math.sin(t)) if abs(t) < 1.5 else (0, -R) for t in (-PI/2, -1.15, -.75, -.36, 0, .36, .72)], 20, 0)
        lathe("Body", [(.236, .1), (.258, .055), (.258, -.055), (.236, -.1)], 20, 0)
        lathe("Metal", [(.19, .165), (.20, .19), (.185, .265), (.155, .265), (.145, .2)], 20, 0)
        lathe("Glow", [(.146, .222), (.118, .232)], 20, 0)
        lathe("Dark", [(.12, .2), (.12, .258), (.082, .268), (.074, .215)], 18, 0)
        lathe("Glow", [(.076, .222), (.055, .247), (0, .258)], 12, 0)
        for i in range(3):
            with at(ry(120 * i)): slab("Dark", (0, .225, .19), (.05, .05, .035))
        lathe("Metal", [(0, -.262), (.05, -.262), (.06, -.25), (.06, -.23)], 10, 0)

# ================================================================ 3 sidearm
start("Sidearm", float=1, views=["side", "front", "back", "low"], look=dict(Dark=("SmoothPlastic", [38, 40, 44]), Metal=("Metal", [80, 84, 90]), Rubber=("SmoothPlastic", [24, 25, 27]), Glow=("Neon", [110, 255, 150])),
      game="src/server/Sidearm.luau build", replaces=["Slide", "Frame", "Guard", "GuardFront", "Magazine", "Light", "Sight", "Muzzle"], place="grip CFrame", tip=[0, .47, -1.14],
      moving=dict(Slide=dict(pivot=(0, .45, .38), axis=(0, 0, -1), motion="slides back 0.24 along the axis (local +Z in the game) and home again")),
      note="Origin in the middle of the grip, muzzle to the front. SlideGlow is the dot of the front sight. The barrel stays when the slide goes back.")
SL, SH = .118, .585                                     # half width and top of the slide
def slide(z0, z1, w=SL, b=.012, layer="Metal"):
    with at(mv(0, 0, z0)): prism(layer, [(-w, .325), (w, .325), (w, SH - .055), (w - .04, SH), (-w + .04, SH), (-w, SH - .055)], z1 - z0, b, 0, True)
with group("Slide"):
    slide(-.27, 1.04)
    for s in both():
        for z, y in [(-.225 + i * .048, .525) for i in range(6)] + [(.80 + i * .05, .505) for i in range(3)]:      # cuts at the back and the front
            pl("Dark", "r", SL - .002, [(z, .36), (z + .022, .36), (z + .046, y), (z + .024, y)], .01, 0)
        solid("Metal", [(SL - .01, .335, .28), (SL - .01, .335, .74), (SL - .01, .40, .28), (SL - .01, .40, .72), (SL + .012, .34, .30), (SL + .012, .34, .72), (SL + .012, .39, .30), (SL + .012, .39, .70)], 0)
    # ejection port on the right hand side, with the barrel's block in it
    solid("Dark", [(-SL - .006, .43, .16), (-SL - .006, .43, .42), (-SL - .006, SH - .05, .16), (-SL - .006, SH - .05, .42), (-SL + .035, SH + .007, .16), (-SL + .035, SH + .007, .42), (.03, SH + .007, .16), (.03, SH + .007, .42), (0, .43, .16), (0, .43, .42)], 0)
    solid("Metal", [(-SL - .014, .455, .19), (-SL - .014, .455, .39), (-SL - .014, SH - .05, .19), (-SL - .014, SH - .05, .39), (-SL + .03, SH + .015, .19), (-SL + .03, SH + .015, .39), (.0, SH + .015, .19), (.0, SH + .015, .39), (0, .455, .19), (0, .455, .39)], .004)
    # sights
    xp("Dark", [(-.24, SH - .01), (-.11, SH - .01), (-.14, SH + .05), (-.24, SH + .065)], -.075, .075, .008)
    for s in both(): xp("Dark", [(-.24, SH + .05), (-.15, SH + .04), (-.17, SH + .075), (-.24, SH + .075)], .022, .07, 0)
    xp("Dark", [(.86, SH - .01), (1.0, SH - .01), (.97, SH + .055), (.93, SH + .07), (.91, SH + .07)], -.022, .022, .006)
    pl("Glow", "b", .905, (-.015, SH + .028, .015, SH + .058), .012, 0)
    ring("Dark", "f", 1.038, (-.075, .395, .075, .545), (-.055, .415, .055, .525), .012, .004)
# barrel: does not move
with at(fwd(0, .47, 0)): lathe("Dark", [(.056, .8), (.056, 1.125), (.05, 1.14), (.036, 1.14), (.036, 1.06), (0, 1.06)], 14, 0)
# frame
xp("Dark", [(-.24, .325), (-.24, .27), (-.16, .22), (.2, .19), (.52, .19), (.55, .215), (.96, .215), (.98, .25), (.98, .325)], -.108, .108, .016)
xp("Dark", [(-.335, .315), (-.33, .285), (-.22, .20), (-.17, .24), (-.17, .33), (-.25, .335)], -.07, .07, .014)                     # tang over the hand
xp("Dark", [(.19, .24), (-.19, .24), (-.165, .10), (-.225, -.08), (-.28, -.31), (.045, -.31), (.07, -.22), (.12, .0), (.155, .10)], -.095, .095, .024)   # grip
xp("Metal", [(-.315, -.36), (.075, -.35), (.085, -.32), (.045, -.300), (-.285, -.300)], -.1, .1, .014)                            # magazine foot
# guard: a loop in one outline
xp("Dark", [(.13, .10), (.17, .055), (.20, .0), (.46, .0), (.535, .045), (.545, .20), (.495, .20), (.487, .075), (.44, .045), (.235, .045), (.19, .11), (.17, .2), (.13, .2)], -.04, .04, .01)
xp("Metal", [(.245, .20), (.31, .20), (.305, .13), (.33, .068), (.30, .065), (.265, .12)], -.024, .024, .006)                       # trigger
for s in both():
    # rubber side panels with ribs
    pl("Rubber", "r", .092, [(.10, .13), (-.125, .13), (-.175, -.06), (-.235, -.265), (.025, -.265), (.05, -.16), (.09, .02)], .014, .006)
    for i in range(6): pl("Rubber", "r", .104, [(.072 - i * .013, .095 - i * .06), (-.118 - i * .019, .075 - i * .06), (-.124 - i * .019, .045 - i * .06), (.068 - i * .013, .065 - i * .06)], .012, 0)
    cyl("Metal", "r", (.106, .245, .345), .022, .012, 6, 0); cyl("Metal", "r", (.106, .27, -.16), .018, .012, 6, 0)
xp("Metal", [(-.02, .30), (.24, .285), (.24, .255), (.20, .25), (.16, .27), (-.02, .275)], .104, .125, .006)                     # slide stop
cyl("Metal", "r", (.09, .135, .155), .03, .03, 8, .006)                                                                      # magazine catch
# rail and the small light under it
for i in range(4): slab("Dark", (0, .205, .60 + i * .10), (.17, .03, .055), 0)
xp("Dark", [(.57, .20), (.86, .20), (.88, .17), (.88, .055), (.86, .03), (.62, .03), (.57, .08)], -.068, .068, .018)
with at(fwd(0, .115, 0)): lathe("Metal", [(.076, .80), (.076, .90), (.066, .915), (.056, .915), (.05, .885), (0, .885)], 12, 0)
for s in both(): pl("Metal", "r", .066, [(.60, .09), (.68, .075), (.68, .14), (.60, .14)], .018, .005)

# ================================================================ 4 crowbar
start("Crowbar", float=1, views=["front", "top", "back"], look=dict(Accent=("Metal", [112, 46, 40]), Metal=("Metal", [128, 134, 142]), Rubber=("SmoothPlastic", [26, 27, 29])),
      game="src/shared/ItemKinds.luau Crowbar", replaces=["pieces"], place="where the thing rests", note="The hook is at the game's +X and bends to its +Z.")
R = .095
def hexbar(layer, pts, r=R, k=3, fil=.16):
    """A six sided bar with flat sides, along points in the XZ plane."""
    tube(layer, pts, r, 6, fil, k, True); q = PROPS[ORDER[-1]]["prims"].pop()
    P, N, F = [], [], []
    for f in q.f:                                       # each side gets its own flat normal
        m = sum((q.n[i] for i in f), V()); j = len(P); P += [q.p[i] for i in f]; F.append(list(range(j, j + len(f))))
        N += [m.normalized()] * len(f)
    with inverse(): emit(layer, P, N, F)
@contextmanager
def inverse():
    """The points are in the prop's own axes already."""
    CUR.append(M.Identity(4))
    try: yield
    finally: CUR.pop()
with at(mv(0, .12, 0)):
    hexbar("Accent", [(1.30, 0, 0), (-1.30, 0, 0)]); hexbar("Metal", [(1.29, 0, 0), (1.44, 0, 0)], R * .95)
    hexbar("Metal", [(-1.29, 0, 0), (-1.40, 0, 0)], R * .95)
    hexbar("Accent", [(-1.39, 0, 0), (-1.60, 0, 0), (-1.655, 0, -.20), (-1.60, 0, -.36)], R, 3, .16)
    # chisel at the other end
    solid("Metal", [(1.41, a, b) for a in (-.078, .078) for b in (-.085, .085)] + [(1.58, a, b) for a in (-.05, .05) for b in (-.125, .125)] + [(1.765, a - .03, b) for a in (-.012, .012) for b in (-.13, .13)], .01)
    for x in (.20, .90): hexbar("Rubber", [(x - .025, 0, 0), (x + .025, 0, 0)], R * 1.16)
    hexbar("Rubber", [(.22, 0, 0), (.88, 0, 0)], R * 1.08)
    with at(mv(-1.60, 0, -.36), ry(-20)):                # the split claw: local -Z runs along it
        for q in (-1, 1): solid("Metal", [(x, q * y, z) for x, z, y0, y1 in ((-.085, .06, .0, .085), (.085, .06, .0, .085), (-.05, -.10, .015, .115), (.06, -.10, .015, .115), (.015, -.30, .05, .115), (.045, -.30, .05, .115)) for y in (y0, y1)], .008)

# ================================================================ 5 screwdriver
start("Screwdriver", float=1, views=["front", "top"], look=dict(Accent=("SmoothPlastic", [128, 88, 30]), Metal=("Metal", [128, 134, 142]), Rubber=("SmoothPlastic", [30, 32, 36])),
      game="src/shared/ItemKinds.luau Screwdriver", replaces=["pieces"], place="where the thing rests", note="The tip is at the game's +X.")
with at(mv(0, .16, 0), AX):                              # local Y runs along +X: tip at -, handle at +
    flute = [(r * math.cos(a), r * math.sin(a)) for i in range(6) for r, a in ((.151, PI / 3 * i - .33), (.151, PI / 3 * i + .33), (.122, PI / 3 * i + PI / 6))]
    with at(mv(0, .17, 0), rx(-90)): prism("Accent", flute, .57, .018)
    lathe("Rubber", [(.08, .73), (.13, .74), (.156, .77), (.156, .84), (.11, .90), (0, .90)], 9, 0)
    lathe("Rubber", [(.06, -.03), (.12, -.03), (.16, .02), (.16, .07), (.125, .11), (.16, .17), (.16, .20), (.10, .20)], 9, 0)
    lathe("Metal", [(.04, -.12), (.07, -.12), (.07, -.02)], 8, 0)
    lathe("Metal", [(.046, -.70), (.046, -.10)], 8, 0)
    solid("Metal", [(a * .04, -.68, b * .04) for a in (-1, 1) for b in (-1, 1)] + [(a * .032, -.75, b * .078) for a in (-1, 1) for b in (-1, 1)] + [(a * .013, -.90, b * .062) for a in (-1, 1) for b in (-1, 1)], 0)

# ================================================================ 6 key card
start("KeyCard", float=1, views=["front", "top"], look=dict(Accent=("SmoothPlastic", [196, 200, 204]), Dark=("SmoothPlastic", [30, 33, 40]), Metal=("Metal", [176, 150, 92]), Glass=("SmoothPlastic", [70, 98, 124])),
      game="src/shared/ItemKinds.luau KeyCard", replaces=["pieces"], place="where the thing rests", note="Its strip is at the game's -Z side, as before.")
ring("Accent", "t", .0, (-.45, -.30, .45, .30), (-.41, -.09, -.368, .09), .04, .005, .045, 0, 0); ring("Accent", "d", .002, (-.45, -.30, .45, .30), (-.41, -.09, -.368, .09), .002, 0, .045)
pl("Dark", "t", .04, (-.32, .13, .446, .245), .005, 0)
pl("Glass", "t", .04, (.13, -.24, .38, .06), .005, 0)
pl("Metal", "t", .04, (-.27, -.14, -.12, -.02), .01, 0)
pl("Dark", "t", .04, (-.27, .03, .08, .065), .005, 0); pl("Dark", "t", .04, (-.27, -.23, .02, -.195), .005, 0)

# ================================================================ 7 repair kit
start("RepairKit", float=1, views=["front", "back", "top"], look=dict(Body=("Metal", [78, 88, 66]), Dark=("Metal", [36, 40, 48]), Metal=("Metal", [128, 134, 142]), Glow=("Neon", [96, 214, 130])),
      game="src/shared/ItemKinds.luau RepairKit", replaces=["pieces"], place="where the thing rests", note="The cross is on both long sides, the latches are on the front (-Z in the game; the blocks had them at +Z).")
for y0, y1 in ((.05, .535), (.585, .81)):                 # tub and lid
    pl("Body", "t", y0, (-.72, -.40, .72, .40), y1 - y0, .035, .05)
pl("Body", "d", .06, (-.70, -.38, .70, .38), .012, 0)
box("Metal", (0, .56, 0), (1.53, .10, .84), .014); box("Dark", (0, .56, 0), (1.56, .034, .865), 0)
for s in both():
    # ribs that go round
    for k in "fb":
        for y0, y1 in ((.0, .51), (.61, .825)): pl("Dark", k, .39 if k == "f" else -.39, (.51, y0, .61, y1), .045, 0)
    pl("Dark", "t", .80, (.512, -.43, .608, .43), .03, .012)
    for z in (-.33, .33): box("Dark", (.65, .035, z), (.158, .07, .20), 0)
    ring("Dark", "r", .715, (-.17, .20, .17, .44), (-.13, .24, .13, .40), .035, 0); box("Metal", (.738, .345, 0), (.03, .05, .26), 0)
    pl("Dark", "f", .40, (.28, .37, .44, .70), .035, 0); pl("Metal", "f", .435, (.305, .41, .415, .60), .035, .014)     # latch
    box("Dark", (.36, .56, -.425), (.18, .12, .05), 0)                                                                       # hinge
    solid("Metal", [(.30 + a * .07, .80, b * .10) for a in (-1, 1) for b in (-1, 1)] + [(.30 + a * .045, .92, b * .06) for a in (-1, 1) for b in (-1, 1)], 0)
tube("Dark", [(-.30, .88, 0), (-.30, .995, 0), (.30, .995, 0), (.30, .88, 0)], .036, 6, .08, 1); xp("Dark", [(-.065, .955), (.065, .955), (.065, 1.03), (.045, 1.05), (-.045, 1.05), (-.065, 1.03)], -.20, .20, .012)
for k in "fb":
    with at(M.Identity(4) if k == "f" else ry(180)):
        pl("Dark", "f", .398, cutc(rect(-.19, .10, .19, .48), .03), .016, 0)
        pl("Glow", "f", .414, [(-.045, .13), (.045, .13), (.045, .245), (.16, .245), (.16, .335), (.045, .335), (.045, .45), (-.045, .45), (-.045, .335), (-.16, .335), (-.16, .245), (-.045, .245)], .014, 0)

# ================================================================ 8 trap drive
start("TrapDrive", float=1, views=["front", "top", "close"], look=dict(Rubber=("SmoothPlastic", [34, 38, 46]), Metal=("Metal", [128, 134, 142]), Accent=("SmoothPlastic", [196, 200, 204]), Dark=("Metal", [24, 26, 29])),
      game="src/shared/ItemKinds.luau BlankDrive", replaces=["pieces"], place="where the thing rests", note="The plug is at the game's +X.")
with at(mv(0, .1, 0)):
    box("Rubber", (.175, 0, 0), (.62, .184, .32), .022)
    for x in (.468, -.118): box("Rubber", (x, 0, 0), (.064, .2, .36), .02)
    for s in (1, -1):
        for i in range(4): box("Rubber", (.06 + i * .09, 0, s * .16), (.045, .12, .034), 0)
    box("Metal", (-.175, 0, 0), (.06, .15, .28), 0)
    ring("Metal", "l", -.20, (-.115, -.055, .115, .055), (-.095, -.037, .095, .037), .30, .005, 0, .06)
    pl("Dark", "l", -.44, (-.095, -.04, .095, -.004), .02, 0)
    for z in (-.05, .05): pl("Dark", "t", .055, (-.42, z - .025, -.36, z + .025), .006, 0)
    pl("Accent", "t", .092, (0, -.09, .36, .09), .008, 0); pl("Dark", "t", .10, (.03, .03, .20, .06), .005, 0); pl("Dark", "t", .10, (.03, -.03, .30, .0), .005, 0)
    with at(mv(.415, .098, 0)): cyl("Metal", "t", (0, 0, 0), .024, .008, 6, 0)

# ================================================================ 9 cutters
start("Cutters", float=1, views=["top", "front", "low"], look=dict(Accent=("SmoothPlastic", [126, 30, 24]), Metal=("Metal", [120, 124, 130]), Dark=("Metal", [52, 54, 58])),
      game="src/client/MoveProps.luau hold", replaces=["Piece"], place="hand.CFrame * CFrame.new(0, -0.15, -0.1)", note="Origin in the fist. Flat, the jaws open sideways.")
for s in both():
    y = .012 * s
    # insulated grip, bowed, with a guard for the thumb
    tube("Accent", [(.05, 0, .30), (.125, 0, .13), (.125, 0, -.22), (.085, 0, -.50)], .05, 6, .16, 2, True)
    solid("Accent", [(.055, -.055, .20), (.055, .055, .20), (.172, -.05, .185), (.172, .05, .185), (.055, -.055, .255), (.055, .055, .255), (.16, -.045, .245), (.16, .045, .245)], 0)
    solid("Dark", [(.0, -.045 + y, .24), (.085, -.045 + y, .25), (.0, .045 + y, .24), (.085, .045 + y, .25), (0, -.045 + y, .36), (.095, -.045 + y, .36), (0, .045 + y, .36), (.095, .043 + y, .36)], 0)
    # jaw: broad cheek, ground edge, point
    solid("Metal", [(.010, -.059, .35), (.095, -.059, .33), (.010, .059, .35), (.095, .059, .33), (.135, -.045, .46), (.135, .045, .46), (.045, -.055, .52), (.045, .055, .52), (.006, -.012, .50), (.006, .012, .50), (.10, -.036, .63), (.10, .036, .63), (.006, -.012, .79), (.006, .012, .79), (.034, -.02, .80), (.034, .02, .80)], .008)
for d in "td":
    with at(mv(0, .055 if d == "t" else -.055, .36)): cyl("Dark", d, (0, 0, 0), .075, .026, 8, .008); cyl("Metal", d, (0, .026 if d == "t" else -.026, 0), .036, .012, 6, 0)

# ================================================================ 10 power plug
start("PowerPlug", float=1, views=["front", "low", "side"], look=dict(Dark=("SmoothPlastic", [26, 27, 29]), Metal=("Metal", [96, 100, 104]), Rubber=("SmoothPlastic", [18, 19, 20]), Accent=("SmoothPlastic", [196, 96, 34])),
      game="src/server/MoreHazards.luau buildCable", replaces=["Head", "Collar", "Band", "Prong"], place="head.CFrame", note="The prongs point along the game's +X, the cable leaves at its -X, 0.95 from the middle. The Beam and the sparks stay on Head.")
with at(AX):                                             # local Y along +X: prongs at -, cable at +
    lathe("Dark", [(.475, -.60), (.475, -.18), (.43, -.14), (.43, .12), (.475, .16), (.475, .60), (.36, .66), (.20, .66)], 14, 0)
    for i in range(8):
        with at(ry(45 * i + 22.5)): slab("Dark", (0, -.01, .43), (.12, .30, .08))
    # collar: a castellated steel locking ring, open in front
    lathe("Metal", [(.46, -1.04), (.575, -1.04), (.60, -1.01), (.60, -.57), (.46, -.55)], 14, 0)
    lathe("Metal", [(.46, -.80), (.46, -1.04)], 14, 0)
    for i in range(6):
        with at(ry(60 * i + 30)): slab("Metal", (0, -.795, .60), (.17, .36, .055), .014)
    lathe("Rubber", [(0, -.84), (.465, -.84)], 14, 0)                                              # insulating face
    lathe("Accent", [(.474, .225), (.525, .235), (.525, .565), (.474, .575)], 14, 0)                 # the band
    for i in range(3):
        with at(ry(120 * i)):                            # prongs, 0.32 out from the middle
            solid("Copper", [(a * .08, -1.80, .32 + b * .05) for a in (-1, 1) for b in (-1, 1)] + [(a * .055, -1.85, .32 + b * .025) for a in (-1, 1) for b in (-1, 1)] + [(a * .08, -.86, .32 + b * .05) for a in (-1, 1) for b in (-1, 1)], 0)
            solid("Rubber", [(a * .12, -.83, .32 + b * .085) for a in (-1, 1) for b in (-1, 1)] + [(a * .10, -.92, .32 + b * .07) for a in (-1, 1) for b in (-1, 1)], 0)
    # strain relief
    lathe("Metal", [(.30, .655), (.30, .72), (.20, .74)], 6, 0)
    lathe("Rubber", [(.25, .73), (.25, .785), (.20, .795), (.20, .83), (.235, .84), (.235, .885), (.19, .895), (.19, .95), (0, .95)], 12, 0)

# ================================================================ 11 nozzle
start("ExtinguisherNozzle", float=1, views=["front", "back", "side"], look=dict(Rubber=("SmoothPlastic", [24, 25, 28]), Metal=("Metal", [128, 130, 130]), Accent=("SmoothPlastic", [150, 34, 28])),
      game="src/server/Hazards.luau wearCan", replaces=["Nozzle"], place="nozzle.CFrame", note="The foam leaves at the front end.")
with at(fwd()):
    lathe("Rubber", [(.052, -.01), (.075, .17), (.12, .355), (.12, .375), (.098, .375), (.06, .17), (0, .12)], 10, 0)
    lathe("Metal", [(.04, -.19), (.058, -.185), (.058, -.03), (.07, -.02), (.07, .02), (.05, .03)], 8, 0)
    lathe("Rubber", [(0, -.375), (.044, -.375), (.044, -.18)], 8, 0)
xp("Metal", [(-.15, .045), (-.05, .045), (-.07, .09), (-.14, .09)], -.022, .022, 0)
xp("Accent", [(-.18, .082), (-.06, .078), (.08, .105), (.08, .12), (-.09, .11), (-.18, .108)], -.028, .028, 0)

# ================================================================ 12 tablet
start("LoreTablet", float=1, views=["front", "top", "back"], look=dict(Dark=("SmoothPlastic", [34, 42, 50]), Rubber=("SmoothPlastic", [20, 22, 25]), Metal=("Metal", [110, 114, 118]), Glow=("Neon", [90, 190, 225])),
      game="src/server/Story.luau buildPiece, Log", replaces=["LoreTablet", "LoreGlow"], place="spot", note="Glow is the screen.")
box("Dark", (0, .045, 0), (.95, .078, .67), .014)
for s in both():
    for q in (1, -1): pl("Rubber", "t", 0, [(.36, -q * .22), (.50, -q * .22), (.50, -q * .32), (.46, -q * .36), (.36, -q * .36)], .10, .014)
    pl("Rubber", "r", .474, (-.10, .02, .10, .075), .022, 0)
pl("Rubber", "t", .084, (-.44, -.30, .44, .30), .005, 0); pl("Glow", "t", .089, (-.355, -.235, .355, .235), .005, 0)
for x in (-.06, .06): pl("Metal", "t", .089, (x - .035, .25, x + .035, .285), .006, 0)

# ================================================================ 13 recorder
start("LoreRecorder", float=1, views=["front", "top"], look=dict(Dark=("SmoothPlastic", [46, 45, 49]), Rubber=("SmoothPlastic", [22, 22, 24]), Metal=("Metal", [118, 120, 122]), Glow=("Neon", [255, 60, 45])),
      game="src/server/Story.luau buildPiece, Voice", replaces=["LoreRecorder", "LoreLight"], place="spot", note="Glow is the lamp, where the game had it.")
pl("Dark", "t", .0, cutc(rect(-.21, -.39, .21, .39), .04), .18, .02, closed=True)
pl("Rubber", "t", .06, cutc(rect(-.23, -.40, .23, .40), .04), .04, 0); pl("Rubber", "d", .06, cutc(rect(-.23, -.40, .23, .40), .04), .01, 0)
ring("Metal", "t", .18, (-.16, -.05, .16, .13), (-.13, -.02, .13, .10), .012, 0); pl("Rubber", "t", .18, (-.13, -.02, .13, .10), .004, 0)
for x in (-.065, .065):
    with at(mv(x, .184, .04)): cyl("Metal", "t", (0, 0, 0), .035, .008, 6, 0)
pl("Rubber", "t", .18, (-.05, -.335, .165, -.095), .004, 0)
for i in range(3): pl("Metal", "t", .182, (-.03, -.315 + i * .075, .145, -.28 + i * .075), .010, 0)
for i, x in enumerate((-.12, -.04, .04, .12)): pl("Metal" if i else "Rubber", "t", .18, (x - .032, .19, x + .032, .30), .028, 0)
pl("Glow", "t", .18, (-.155, -.325, -.085, -.235), .025, 0)
for x in (-.09, .09): cyl("Metal", "f", (x, .13, .37), .035, .03, 6, 0)

# ================================================================ 14 card reader
start("CardReader", float=1, views=["front", "side", "close"], look=dict(Dark=("Metal", [38, 42, 50]), Metal=("Metal", [104, 108, 114]), Rubber=("SmoothPlastic", [16, 18, 22])),
      game="src/server/Doors.luau install, CardReader", replaces=["CardReader"], place="reader.CFrame", note="The flat face is at z -0.12 (0.96 x 1.2 free for the game's writing). The slot for the card runs down the game's -X side.")
pl("Dark", "f", -.135, (-.55, -.70, .55, .70), .10, .012, .04)                                      # back half
pl("Dark", "f", -.04, [(-.535, -.66), (.42, -.66), (.42, .66), (-.535, .66)], .09, 0)                 # what is between: leaves the slot open at the right
pl("Metal", "f", .045, (-.55, -.70, .55, .70), .06, .012, .04)                                       # front half
pl("Rubber", "f", .10, (-.50, -.62, .50, .62), .02, 0)                                              # the flat face
for y0, y1 in ((.615, .695), (-.695, -.615)): pl("Metal", "f", .10, (-.53, y0, .53, y1), .035, .012)
for x0, x1 in ((-.545, -.495), (.495, .545)): pl("Metal", "f", .10, (x0, -.62, x1, .62), .035, .012)
for y in (-.655, .655): [pl("Rubber", "f", .135, [(x + a, y + b) for a, b in ngon(.026, 6)], .004, 0) for x in (-.44, .44)]
for y in (-.64, .64): pl("Dark", "r", .50, (-.045, y - .05, .05, y + .05), .046, .008)                  # ends of the slot
pl("Rubber", "r", .42, (-.035, -.60, .045, .60), .012, 0)

# ================================================================ 15 fuse box
start("FuseBox", float=1, views=["front", "side", "low"], look=dict(Dark=("Metal", [58, 64, 72]), Metal=("Metal", [130, 134, 138]), Rubber=("SmoothPlastic", [24, 26, 29]), Copper=("Metal", [142, 84, 48])),
      game="src/server/Doors.luau install, FuseBox", replaces=["FuseBox"], place="fuseBox.CFrame", note="Its two doors stand open, folded back against its sides. The clips hold the Fuse model at z -0.33 and reach a little past the box's front.")
ring("Dark", "f", -.25, (-.52, -.80, .52, .80), (-.46, -.74, .46, .74), .50, .012, 0, .02); pl("Dark", "f", -.25, (-.50, -.78, .50, .78), .03, 0)
for s in both():
    pl("Dark", "r", .545, (-.24, -.76, .24, .76), .032, .01); pl("Dark", "l", .545, (-.23, -.75, .23, .75), .003, 0); pl("Metal", "r", .577, (-.17, -.62, .17, .62), .018, 0)
    for y in (-.5, .5): box("Metal", (.535, y, .232), (.045, .18, .045), 0)
    slab("Metal", (.550, 0, -.21), (.045, .16, .05))
    bolts("f", -.22, [(.38, -.66), (.38, .66)], .035)
    # terminals and a bus bar each side of the fuse
    slab("Rubber", (.33, 0, -.15), (.13, 1.1, .14))
    for i in range(5): slab("Copper", (.33, -.42 + i * .21, -.065), (.08, .10, .04))
slab("Rubber", (0, 0, -.12), (.30, 1.06, .22))
for y in (-.35, .35):
    q = 1 if y > 0 else -1
    slab("Rubber", (0, y, .05), (.24, .20, .16), .015)
    slab("Copper", (0, y, .14), (.16, .13, .04))
    for s in both(): solid("Copper", [(.035, y - .05, .14), (.075, y - .05, .14), (.035, y + .05, .14), (.075, y + .05, .14), (.032, y - .05, .36), (.055, y - .05, .36), (.032, y + .05, .36), (.055, y + .05, .36), (.06, y - .05, .40), (.075, y - .05, .40), (.06, y + .05, .40), (.075, y + .05, .40)], 0)
for x in (-.18, .18): tube("Rubber", [(x, .745, -.12), (x, .62, -.12), (x * .45, .43, .05)], .032, 4, .08, 1)

# ================================================================ 16 fuse
start("Fuse", float=1, views=["front", "side"], look=dict(Accent=("SmoothPlastic", [206, 196, 172]), Metal=("Metal", [150, 152, 150]), Dark=("SmoothPlastic", [60, 56, 50])),
      game="src/server/Doors.luau install, FuseInBox", replaces=["FuseInBox"], place="fuse.CFrame", note="Its two blades sit in the clips of the FuseBox model.")
box("Accent", (0, 0, 0), (.30, .40, .18), .018)
for q in (1, -1):
    box("Metal", (0, q * .225, 0), (.34, .075, .20), .014)
    box("Metal", (0, q * .33, 0), (.055, .14, .16), 0)
for k in "fb":
    with at(M.Identity(4) if k == "f" else ry(180)): pl("Dark", "f", .09, (-.10, -.10, .10, .06), .006, 0)

build("gear")
