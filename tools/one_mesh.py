"""Makes one piece of every mesh in a GLB, before it is uploaded.

    python3 tools/one_mesh.py assets/silo/silo.glb OUT.glb

Roblox makes a MeshPart of every primitive, not of every mesh. A bake (assets/kit/bake.py)
leaves one primitive for each material the mesh had before, all with the same surface now, so
21 meshes came in as 74 (Dec 25). This joins those with the same material. A mesh that still
has two materials is named, and nothing is written.
"""
import json, struct, sys

KINDS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
SIZES = {5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4}
CODES = {5121: "B", 5123: "H", 5125: "I"}


def main(source, out):
    data = open(source, "rb").read()
    length = struct.unpack("<I", data[12:16])[0]
    doc = json.loads(data[20:20 + length])
    blob = data[20 + length + 8:]
    views, accessors = doc["bufferViews"], doc["accessors"]

    def read(index):
        a = accessors[index]
        v = views[a["bufferView"]]
        item = KINDS[a["type"]] * SIZES[a["componentType"]]
        step = v.get("byteStride", item)
        start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        if step == item:
            return blob[start:start + item * a["count"]]
        return b"".join(blob[start + i * step:start + i * step + item] for i in range(a["count"]))

    chunks, new_views, new_accessors, at = [], [], [], 0

    def put(raw, **view):
        nonlocal at
        raw += b"\0" * (-len(raw) % 4)
        new_views.append({"buffer": 0, "byteOffset": at, "byteLength": len(raw), **view})
        chunks.append(raw)
        at += len(raw)
        return len(new_views) - 1

    def accessor(like, raw, count, target, **more):
        a = {k: v for k, v in like.items() if k not in ("bufferView", "byteOffset", "count", "min", "max")}
        a.update(bufferView=put(raw, target=target), count=count, **more)
        new_accessors.append(a)
        return len(new_accessors) - 1

    for mesh in doc["meshes"]:
        parts = mesh["primitives"]
        if len({p.get("material") for p in parts}) > 1:
            sys.exit(f"{mesh['name']} has more than one material")
        names = [n for n in parts[0]["attributes"] if all(n in p["attributes"] for p in parts)]
        joined, first = [], 0
        for p in parts:
            a = accessors[p["indices"]]
            joined += [first + i for i in struct.unpack(f"<{a['count']}{CODES[a['componentType']]}", read(p["indices"]))]
            first += accessors[p["attributes"]["POSITION"]]["count"]
        attributes = {}
        for n in names:
            own = [accessors[p["attributes"][n]] for p in parts]
            more = {}
            if n == "POSITION":
                more = {"min": [min(a["min"][i] for a in own) for i in range(3)], "max": [max(a["max"][i] for a in own) for i in range(3)]}
            attributes[n] = accessor(own[0], b"".join(read(p["attributes"][n]) for p in parts), first, 34962, **more)
        indices = accessor({"type": "SCALAR", "componentType": 5125}, struct.pack(f"<{len(joined)}I", *joined), len(joined), 34963)
        one = {"attributes": attributes, "indices": indices}
        if "material" in parts[0]:
            one["material"] = parts[0]["material"]
        mesh["primitives"] = [one]
    for image in doc.get("images", []):
        if "bufferView" in image:
            v = views[image["bufferView"]]
            image["bufferView"] = put(blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]])
    doc["bufferViews"], doc["accessors"] = new_views, new_accessors
    doc["buffers"] = [{"byteLength": at}]
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    body = b"".join(chunks)
    with open(out, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(body)))
        f.write(struct.pack("<I4s", len(text), b"JSON") + text)
        f.write(struct.pack("<I4s", len(body), b"BIN\0") + body)
    print(len(doc["meshes"]), "meshes,", 28 + len(text) + len(body), "bytes")


main(*sys.argv[1:3])
