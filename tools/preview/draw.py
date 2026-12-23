"""Turns the JSON from shots.luau into pictures: a GIF of both screens side by
side, and a PNG of each screen at given moments.

    python3 tools/preview/draw.py <folder> [scene] [--at 4.0] [--gif]

Needs Pillow, and a bold sans font (FONT below).
"""
import json
import sys
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

FONT = "/usr/share/fonts/opentype/inter/Inter-Bold.otf"
SCALE = 2
SUPER = 2  # drawn this much bigger again, then shrunk, for smooth edges
K = SCALE * SUPER
EM = 0.8  # Roblox text sizes are line heights


@lru_cache(None)
def font(size):
    return ImageFont.truetype(FONT, max(6, round(size * EM * K)))


def wrap(text, size, width):
    lines = []
    for part in text.split("\n"):
        line = ""
        for word in part.split(" "):
            longer = f"{line} {word}" if line else word
            if line and font(size).getlength(longer) > width * K:
                lines.append(line)
                line = word
            else:
                line = longer
        lines.append(line)
    return lines


def text_layer(item):
    size = item["size"]
    lines = wrap(item["text"], size, item["w"]) if item["wrap"] else [item["text"]]
    while item["fit"] and size > 8:
        lines = wrap(item["text"], size, item["w"])
        if len(lines) * size <= item["h"] and all(font(size).getlength(l) <= item["w"] * K for l in lines):
            break
        size -= 1
    return size, lines


def paint(canvas, item):
    x, y, w, h = (item[k] * K for k in "xywh")
    if w < 0.5 or h < 0.5:
        return
    pad = 6 * K
    if item["rot"] or item.get("fade"):
        tile = Image.new("RGBA", (int(w + pad * 2), int(h + pad * 2)), (0, 0, 0, 0))
        ox, oy = pad, pad
    else:
        tile = None
        ox, oy = x, y
    layer = tile
    if layer is None:
        box = (int(x - pad), int(y - pad), int(x + w + pad), int(y + h + pad))
        layer = Image.new("RGBA", (box[2] - box[0], box[3] - box[1]), (0, 0, 0, 0))
        ox, oy = x - box[0], y - box[1]
    d = ImageDraw.Draw(layer)
    r = min(item["radius"] * K, w / 2, h / 2)
    if item["a"] > 0.004:
        d.rounded_rectangle((ox, oy, ox + w - 1, oy + h - 1), r, fill=(*item["color"], round(255 * item["a"])))
    stroke = item.get("stroke")
    if stroke:
        t = stroke["w"] * K
        ring = Image.new("RGBA", layer.size, (0, 0, 0, 0))
        ImageDraw.Draw(ring).rounded_rectangle(
            (ox - t, oy - t, ox + w - 1 + t, oy + h - 1 + t), r + t, outline=(*stroke["color"], round(255 * stroke["a"])), width=max(1, round(t))
        )
        layer.alpha_composite(ring)
    if item.get("fade"):
        keys = item["fade"]
        ramp = Image.new("L", (layer.width, 1))
        for px in range(layer.width):
            at = min(1, max(0, (px - ox) / w))
            value = keys[-1][1]
            for (t0, v0), (t1, v1) in zip(keys, keys[1:]):
                if t0 <= at <= t1:
                    value = v0 + (v1 - v0) * (at - t0) / max(t1 - t0, 1e-6)
                    break
            ramp.putpixel((px, 0), round(255 * value))
        ramp = ramp.resize(layer.size)
        alpha = layer.getchannel("A")
        layer.putalpha(Image.composite(alpha, Image.new("L", layer.size, 0), ramp))
    if item.get("text") and item["ta"] > 0.004:
        size, lines = text_layer(item)
        ink = Image.new("RGBA", layer.size, (0, 0, 0, 0))
        di = ImageDraw.Draw(ink)
        tall = size * K
        top = oy + {"Top": 0, "Center": (h - tall * len(lines)) / 2, "Bottom": h - tall * len(lines)}[item["alignY"]]
        for n, line in enumerate(lines):
            long = font(size).getlength(line)
            left = ox + {"Left": 0, "Center": (w - long) / 2, "Right": w - long}[item["alignX"]]
            di.text((left, top + tall * (n + 0.5)), line, font=font(size), fill=(*item["ink"], round(255 * item["ta"])), anchor="lm",
                    stroke_width=K // 2 if item["outline"] else 0, stroke_fill=(0, 0, 0, round(200 * item["ta"])))
        layer.alpha_composite(ink)
    if item["rot"]:
        layer = layer.rotate(-item["rot"], resample=Image.BICUBIC, expand=True)
        at = (round(x + w / 2 - layer.width / 2), round(y + h / 2 - layer.height / 2))
    else:
        at = (int(x - pad), int(y - pad)) if tile is None else (round(x - pad), round(y - pad))
    clip = item.get("clip")
    if clip:
        c = [round(v * K) for v in clip]
        cut = (max(c[0] - at[0], 0), max(c[1] - at[1], 0), min(c[2] - at[0], layer.width), min(c[3] - at[1], layer.height))
        if cut[2] <= cut[0] or cut[3] <= cut[1]:
            return
        layer, at = layer.crop(cut), (at[0] + cut[0], at[1] + cut[1])
    sx, sy = max(0, -at[0]), max(0, -at[1])
    canvas.alpha_composite(layer, (max(at[0], 0), max(at[1], 0)), (sx, sy))


def picture(items, w, h):
    canvas = Image.new("RGBA", (w * K, h * K), (3, 8, 12, 255))
    for item in items:
        paint(canvas, item)
    return canvas.convert("RGB").resize((w * SCALE, h * SCALE), Image.LANCZOS)


def beside(two, gap=16):
    a, b = two
    both = Image.new("RGB", (a.width + b.width + gap, a.height), (120, 124, 130))
    both.paste(a, (0, 0))
    both.paste(b, (a.width + gap, 0))
    return both


def one(args):
    frame, w, h, width = args
    both = beside([picture(items, w, h) for items in frame])
    return both.resize((width, round(both.height * width / both.width)), Image.LANCZOS)


def main():
    folder = Path(sys.argv[1])
    only = sys.argv[2] if len(sys.argv) > 2 and not sys.argv[2].startswith("--") else None
    at = [float(sys.argv[i + 1]) for i, a in enumerate(sys.argv) if a == "--at"]
    for path in sorted(folder.glob(f"{only or '*'}.json")):
        data = json.loads(path.read_text())
        w, h, fps, frames = data["w"], data["h"], data["fps"], data["frames"]
        for moment in at:
            frame = frames[min(len(frames) - 1, round(moment * fps))]
            beside([picture(items, w, h) for items in frame]).save(folder / f"{path.stem}_{moment:g}.png")
        if "--gif" in sys.argv:
            from multiprocessing import Pool

            step = 2
            with Pool(4) as pool:
                shots = pool.map(one, [(f, w, h, 900) for f in frames[::step]])
            shots = [s.quantize(64, dither=Image.Dither.NONE) for s in shots]
            shots[0].save(folder / f"{path.stem}.gif", save_all=True, append_images=shots[1:], duration=1000 * step // fps, loop=0, optimize=True)
        print(path.stem)


main()
