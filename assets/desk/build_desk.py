"""What lies on a watch desk (src/server/Keyboard.luau): a full keyboard with real rows.

python assets/desk/build_desk.py -- [norender | quick] [only=Keyboard]
Tools, axes and layers: assets/kit/shapes.py. X to the viewer's right, Y up, front +Z; the game has it turned half round.

ROWS is the same table as in Keyboard.luau, which prints the letters on the caps
(tests_pure/keyboard.spec.luau compares the two through keys.json). Width in key
units; None is a gap. One key unit is U studs.
"""
import os, sys, json
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "kit"))
from shapes import *
here(__file__)

U = .138
WIDE, DEEP = 22.5, 6.25                    # the whole field, in units
MIDDLE, TOP, TILT = .845, 3.222, 7.5       # its middle on the desk: z and height of the plate, and how it slopes
S = "S"                                    # a dull cap: shift, tab and so on
ROWS = [
    (0, [("ESC", 1, "A"), None, ("F1",), ("F2",), ("F3",), ("F4",), .5, ("F5",), ("F6",), ("F7",), ("F8",), .5, ("F9",), ("F10",), ("F11",), ("F12",), .25, ("PRT", 1, S), ("SCR", 1, S), ("BRK", 1, S)]),
    (1.25, [("`",), ("1",), ("2",), ("3",), ("4",), ("5",), ("6",), ("7",), ("8",), ("9",), ("0",), ("-",), ("=",), ("BKSP", 2, S), .25, ("INS", 1, S), ("HOM", 1, S), ("PGU", 1, S), .25, ("NUM", 1, S), ("/", 1, S), ("*", 1, S), ("-", 1, S)]),
    (2.25, [("TAB", 1.5, S), ("Q",), ("W",), ("E",), ("R",), ("T",), ("Y",), ("U",), ("I",), ("O",), ("P",), ("[",), ("]",), ("\\", 1.5), .25, ("DEL", 1, S), ("END", 1, S), ("PGD", 1, S), .25, ("7",), ("8",), ("9",), ("+", 1, S, 2)]),
    (3.25, [("CAPS", 1.75, S), ("A",), ("S",), ("D",), ("F",), ("G",), ("H",), ("J",), ("K",), ("L",), (";",), ("'",), ("ENTER", 2.25, "A"), 3.5, ("4",), ("5",), ("6",)]),
    (4.25, [("SHIFT", 2.25, S), ("Z",), ("X",), ("C",), ("V",), ("B",), ("N",), ("M",), (",",), (".",), ("/",), ("SHIFT", 2.75, S), 1.25, ("UP", 1, S), 1.25, ("1",), ("2",), ("3",), ("ENT", 1, S, 2)]),
    (5.25, [("CTRL", 1.25, S), ("FN", 1.25, S), ("ALT", 1.25, S), ("", 6.25), ("ALT", 1.25, S), ("FN", 1.25, S), ("MENU", 1.25, S), ("CTRL", 1.25, S), .25, ("LT", 1, S), ("DN", 1, S), ("RT", 1, S), .25, ("0", 2), (".",)]),
]
KEYS = []                                  # word, x, y, wide, tall, kind: from the back left corner, in units
for y, row in ROWS:
    x = 0
    for k in row:
        if k is None: x += 1; continue
        if isinstance(k, (int, float)): x += k; continue
        w = k[1] if len(k) > 1 else 1; h = k[3] if len(k) > 3 else 1
        KEYS.append((k[0], x, y, w, h, k[2] if len(k) > 2 else "")); x += w
json.dump(KEYS, open(os.path.join(OUT if OUT else ".", "keys.json"), "w")) if (OUT := os.path.dirname(os.path.abspath(__file__))) else None

def cap(layer, x, y, w, h, tall=.092):
    """One key cap: a foot, four sides that lean in, a rounded edge and a top a little hollow from side to side."""
    g = .008; x0, x1, y0, y1 = x - w / 2 + g, x + w / 2 - g, y - h / 2 + g, y + h / 2 - g
    lx, lb, lf = .021, .011, .026          # how far the top is in from the foot: sides, back, front
    e = .009                               # the rounded edge
    P, N, F = [], [], []
    a = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    b = [(x0 + lx, y0 + lf), (x1 - lx, y0 + lf), (x1 - lx, y1 - lb), (x0 + lx, y1 - lb)]
    c = [(b[0][0] + e, b[0][1] + e), (b[1][0] - e, b[1][1] + e), (b[2][0] - e, b[2][1] - e), (b[3][0] + e, b[3][1] - e)]
    side = [V((0, -1, .3)), V((1, 0, .24)), V((0, 1, .13)), V((-1, 0, .24))]
    for i in range(4):                     # sides
        j = (i + 1) % 4; n = side[i].normalized(); k = len(P)
        P += [V((*a[i], 0)), V((*a[j], 0)), V((*b[j], tall - e)), V((*b[i], tall - e))]; N += [n] * 4; F.append([k, k + 1, k + 2, k + 3])
        k = len(P); up = V((0, 0, 1))
        P += [V((*b[i], tall - e)), V((*b[j], tall - e)), V((*c[j], tall)), V((*c[i], tall))]; N += [n, n, up, up]; F.append([k, k + 1, k + 2, k + 3])
    k = len(P); P += [V((*q, tall)) for q in c]; N += [V((-.1, 0, 1)), V((.1, 0, 1)), V((.1, 0, 1)), V((-.1, 0, 1))]; F.append([k, k + 1, k + 2, k + 3])
    emit(layer, P, N, F)

start("Keyboard", look=dict(Body=("Metal", [74, 78, 66]), Dark=("Metal", [44, 46, 47]), Rubber=("SmoothPlastic", [66, 69, 68]), Plate=("SmoothPlastic", [24, 25, 26]), Shift=("SmoothPlastic", [48, 51, 51]), Accent=("SmoothPlastic", [122, 92, 56]), Metal=("Metal", [118, 120, 120])),
      views=["front", "top", "close"], game="src/server/Keyboard.luau", replaces=["KeyPlate"], place="desk base * CFrame.Angles(0, pi, 0)",
      note="Origin is the desk's own, on the floor: it lies over the keyboard that is part of StationConsole. The letters are printed by the game, on an unseen sheet over the caps.")
W, H = WIDE * U, DEEP * U                  # 3.105 by .8625
SLOPE = lambda z: TOP - (z - MIDDLE) * math.tan(D(TILT))
# a steel tray, high at the back, that ends in a rounded wrist rest
xp("Body", [(.27, 2.96), (1.9, 2.96), (1.9, 3.03), (1.8, 3.085), (1.36, SLOPE(1.36) + .012), (.33, SLOPE(.33) + .03), (.27, SLOPE(.33) - .01)], -W / 2 - .13, W / 2 + .13, .022)
with at(mv(0, TOP, MIDDLE), rx(-90 + TILT)):
    # local X is right, local Y is to the back, Z is off the plate
    hx, hy = W / 2, H / 2
    pl("Plate", "f", .006, (-hx - .035, -hy - .035, hx + .035, hy + .035), .012, .004)
    # a raised rim round the keys
    ring("Dark", "f", .008, (-hx - .085, -hy - .08, hx + .085, hy + .08), (-hx - .035, -hy - .035, hx + .035, hy + .035), .05, .012, .03)
    for word, x, y, w, h, kind in KEYS:
        cap({"": "Rubber", "S": "Shift", "A": "Accent"}[kind], -hx + (x + w / 2) * U, hy - (y + h / 2) * U, w * U, h * U)
    # lock lamps over the numbers, a type plate and four screws
    for i in range(3):
        with at(mv(-hx + (18.75 + i * .62) * U, hy - .5 * U, .012)): prism("Metal", ngon(.026, 10), .012, .004)
    for sx in (-1, 1):
        for sy in (-1, 1):
            with at(mv(sx * (hx + .108), sy * (hy + .055), .012)): prism("Metal", ngon(.017, 6), .012, .003)
# the rest for the wrists: a strip of rubber let into the tray, and its cable at the back
with at(mv(0, 3.098, 1.585), rx(-90 + 5)):
    pl("Dark", "f", 0, (-W / 2 - .02, -.17, W / 2 + .02, .17), .03, .014, .05)
tube("Dark", [(-1.1, 3.1, .3), (-1.1, 3.06, .12), (-1.1, 3.0, -.1), (-.9, 3.0, -.5)], .032, 6, .08)

if __name__ == "__main__": build("desk")
