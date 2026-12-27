"""Writes src/shared/WarFrames.luau: how the war machines hang together and how they stand, out of
assets/warmachines/<name>.json (export_war.py). Run from the project folder."""
import json, math
NAMES = ["breacher", "longshot", "tracker", "scorcher", "volley", "crusher", "sapper", "blackout", "dropgun", "overseer"]
def mul(a, b): return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]
def turn(r):  # Blender's XYZ: X first
    x, y, z = (math.radians(v) for v in r); c, s = math.cos, math.sin
    X = [[1, 0, 0], [0, c(x), -s(x)], [0, s(x), c(x)]]; Y = [[c(y), 0, s(y)], [0, 1, 0], [-s(y), 0, c(y)]]; Z = [[c(z), -s(z), 0], [s(z), c(z), 0], [0, 0, 1]]
    return mul(Z, mul(Y, X))
def cf(at, r):
    n = [*at, *(v for row in turn(r) for v in row)]
    return "CFrame.new(" + ", ".join(f"{round(v, 4) + 0:g}" for v in (n if any(r) else n[:3])) + ")"
out = ["--!strict", "-- Written by tools/war_frames.py from assets/warmachines. FRAME: name, what it hangs on, where.", "-- STANCE: how it stands (from a flat pose, in turns of each joint).", "", "local WarFrames: { [string]: { FRAME: { { any } }, STANCE: { [string]: CFrame } } } = {}", ""]
for n in NAMES:
    d = json.load(open(f"assets/warmachines/{n}.json"))
    out += [f"WarFrames.{n.capitalize()} = {{", "\tFRAME = {"] + [f'\t\t{{ "{f["name"]}", "{f["parent"]}", {cf(f["at"], f["rot"])} }},' for f in d["frame"]] + ["\t},", "\tSTANCE = {"]
    out += [f"\t\t{b} = {cf((0, 0, 0), r)}," for b, r in d["pose"].items() if any(r)] + ["\t},", "}", ""]
open("src/shared/WarFrames.luau", "w").write("\n".join(out + ["return WarFrames", ""]))
# Before an upload, always: python3 tools/one_mesh.py assets/warmachines/<name>.glb <folder>/<name>.glb
# Straight from Blender every bone comes in four or five pieces, which is four times the parts.
