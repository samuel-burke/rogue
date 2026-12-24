"""The country's own models (docs/MAP.md): so far one tree.

python assets/country/build_country.py -- [norender | quick]
Tools, axes and layers: assets/kit/shapes.py. X to the viewer's right, Y up, front +Z; the game has it turned half round.
"""
import os, sys, random
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "kit"))
from shapes import *
here(__file__)

# 26 high. The game stretches it from 17 to 34, turns each one, and keeps its own unseen trunk to bump into.
start("PineTree", look=dict(Body=("Fabric", [44, 68, 54]), Dark=("Wood", [66, 52, 42])), views=["front"], game="src/server/Country.luau buildWoods", replaces=["Trunk", "Pine"],
      place="CFrame.new(x, TOP + foot, z)", note="A mountain pine for the woods, many times on the map, so it is light: boughs in seven rings that hang a little, and a bare trunk underneath.")
rnd = random.Random(5)
bar("Dark", (0, -.6, 0), (0, 9, 0), .72, 7)
bar("Dark", (0, 8.6, 0), (0, 24.5, 0), .34, 5)
RINGS = [(5.2, 6.1, 8), (8.6, 5.5, 8), (11.8, 4.7, 7), (14.8, 3.9, 7), (17.6, 3.0, 6), (20.2, 2.1, 5), (22.6, 1.2, 4)]
for k, (y, reach, n) in enumerate(RINGS):
    for i in range(n):
        r = reach * rnd.uniform(.84, 1.1); up = 3.9 - k * .22; w = r * .44
        with at(ry(360 * (i + .5 * (k % 2)) / n + rnd.uniform(-9, 9))):
            # a bough: wide in the middle, a drooping tip, lying against the trunk above
            solid("Body", [(0, y + up, 0), (0, y + .5, 0), (-w, y - .1, r * .6), (w, y - .1, r * .6), (0, y - .9, r), (0, y + 1.0, r * .55)], 0)
solid("Body", [(0, 26, 0), (.5, 22.6, .3), (-.5, 22.6, .3), (0, 22.6, -.55)], 0)

build("country")
