"""Paints every screen in a file from board.luau to a picture beside it, for
rooms.py to hang in the room.

    python3 tools/preview/board.py /tmp/b/today.json [scale=3]

Needs Pillow and Inter, which stands in for the big wall's font. ROGUE_FONT names a
folder with RobotoCondensed-Bold.ttf and -Medium.ttf, the font of every other screen:
npm pack @fontsource/roboto-condensed has them. Without it those are in Inter too.
"""
import json
import os
import sys
from functools import lru_cache

from PIL import Image, ImageDraw, ImageFont

FONTS = "/usr/share/fonts/opentype/inter/Inter-"
S = int(next((a[6:] for a in sys.argv if a.startswith("scale=")), 3))


OWN = os.environ.get("ROGUE_FONT")
IS_WALL = False


def font(size, medium):
    return face(size, medium, IS_WALL)


@lru_cache(None)
def face(size, medium, is_wall):
    if OWN and not is_wall:
        return ImageFont.truetype(f"{OWN}/RobotoCondensed-{'Medium' if medium else 'Bold'}.ttf", max(6, round(size * .84 * S)))
    return ImageFont.truetype(FONTS + ("Medium" if medium else "Bold") + ".otf", max(6, round(size * .8 * S)))


def wrap(text, size, width, medium):
    lines = []
    for part in text.split("\n"):
        line = ""
        for word in part.split(" "):
            longer = f"{line} {word}" if line else word
            if line and font(size, medium).getlength(longer) > width * S:
                lines.append(line)
                line = word
            else:
                line = longer
        lines.append(line)
    return lines


def ramp(keys, at):
    for (t0, v0), (t1, v1) in zip(keys, keys[1:]):
        if t0 <= at <= t1:
            k = (at - t0) / max(t1 - t0, 1e-6)
            return [a + (b - a) * k for a, b in zip(v0, v1)] if isinstance(v0, list) else v0 + (v1 - v0) * k
    return keys[-1][1]


def paint(canvas, i):
    global IS_WALL
    IS_WALL = i.get("isWall", False)
    if "path" in i:
        layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
        points = [(i["path"][k] * S, i["path"][k + 1] * S) for k in range(0, len(i["path"]), 2)]
        ImageDraw.Draw(layer).line(points, fill=(*i["ink"], round(255 * i["pa"])), width=max(1, round(i["wide"] * S)), joint="curve")
        canvas.alpha_composite(layer)
        return
    x, y, w, h = (i[k] * S for k in "xywh")
    if w < .5 or h < .5:
        return
    t = (i.get("stroke") or {}).get("w", 0) * S
    pad = int(t + 4)
    layer = Image.new("RGBA", (int(w + pad * 2) + 1, int(h + pad * 2) + 1), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    r = min(i["radius"] * S, w / 2, h / 2)
    if i["a"] > .004:
        d.rounded_rectangle((pad, pad, pad + w - 1, pad + h - 1), r, fill=(*i["color"], round(255 * i["a"])))
        if i.get("fade") or i.get("tint"):
            up = i.get("turn", 0) in (90, -90)
            n = layer.height if up else layer.width
            strip = Image.new("RGBA", (1, n) if up else (n, 1))
            for k in range(n):
                at = min(1, max(0, (k - pad) / (h if up else w)))
                c = ramp(i["tint"], at) if i.get("tint") else [255] * 3
                a = ramp(i["fade"], at) if i.get("fade") else 1
                strip.putpixel((0, k) if up else (k, 0), tuple(round(v) for v in c) + (round(255 * a),))
            strip = strip.resize(layer.size)
            from PIL import ImageChops
            layer = ImageChops.multiply(layer, strip)
            d = ImageDraw.Draw(layer)
    if i.get("stroke"):
        ring = Image.new("RGBA", layer.size, (0, 0, 0, 0))
        ImageDraw.Draw(ring).rounded_rectangle((pad - t, pad - t, pad + w - 1 + t, pad + h - 1 + t), r + t if r else 0, outline=(*i["stroke"]["color"], round(255 * i["stroke"]["a"])), width=max(1, round(t)))
        layer.alpha_composite(ring)
    if i.get("text") and i["ta"] > .004:
        size, medium = i["size"], i.get("isMedium")
        lines = wrap(i["text"], size, i["w"], medium) if i["wrap"] or i["fit"] else i["text"].split("\n")
        while i["fit"] and size > 8 and not (len(lines) * size <= i["h"] + 1 and all(font(size, medium).getlength(l) <= w for l in lines)):
            size -= 1
            lines = wrap(i["text"], size, i["w"], medium)
        ink = Image.new("RGBA", layer.size, (0, 0, 0, 0))
        di, tall = ImageDraw.Draw(ink), size * S
        top = pad + {"Top": 0, "Center": (h - tall * len(lines)) / 2, "Bottom": h - tall * len(lines)}[i["alignY"]]
        for n, line in enumerate(lines):
            long = font(size, medium).getlength(line)
            left = pad + {"Left": 0, "Center": (w - long) / 2, "Right": w - long}[i["alignX"]]
            di.text((left, top + tall * (n + .5)), line, font=font(size, medium), fill=(*i["ink"], round(255 * i["ta"])), anchor="lm")
        layer.alpha_composite(ink)
    at = (round(x - pad), round(y - pad))
    if i["rot"]:
        layer = layer.rotate(-i["rot"], resample=Image.BICUBIC, expand=True)
        at = (round(x + w / 2 - layer.width / 2), round(y + h / 2 - layer.height / 2))
    c = [round(v * S) for v in i["clip"]] if i.get("clip") else [0, 0, *canvas.size]
    cut = (max(c[0] - at[0], 0, -at[0]), max(c[1] - at[1], 0, -at[1]), min(c[2] - at[0], layer.width), min(c[3] - at[1], layer.height))
    if cut[2] > cut[0] and cut[3] > cut[1]:
        canvas.alpha_composite(layer.crop(cut), (at[0] + cut[0], at[1] + cut[1]))


def main():
    path = sys.argv[1]
    data = json.load(open(path))
    folder = os.path.splitext(path)[0] + "_screens"
    os.makedirs(folder, exist_ok=True)
    for n, gui in enumerate(data["guis"]):
        canvas = Image.new("RGBA", (round(gui["w"] * S), round(gui["h"] * S)), (0, 0, 0, 0))
        for item in gui.pop("items"):
            paint(canvas, item)
        gui["image"] = os.path.abspath(f"{folder}/{n}_{gui['name']}.png")
        canvas.save(gui["image"])
    json.dump(data, open(path, "w"))


main()
