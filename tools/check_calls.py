"""Finds uses of module members that no longer exist, e.g. PhaseHud.isHunt after a merge.
Run from the project folder: python3 tools/check_calls.py"""
import pathlib, re, sys

mods = {}
for p in list(pathlib.Path("src").rglob("*.luau")):
    name = p.parent.name if p.name.startswith("init") else p.name[:-5]
    mods.setdefault(name, []).append(p)

def members(path):
    text = path.read_text()
    back = re.search(r"^return\s+(?:table\.freeze\()?(\w+)\)?\s*$", text, re.M)
    if not back:
        return None
    name = back.group(1)
    found = set(re.findall(rf"\b{name}[.:](\w+)", "\n".join(
        l for l in text.splitlines() if re.search(rf"function {name}[.:]|^\s*{name}\.\w+(\s*:[^=]+)?\s*=|{name}\.\w+\s*(,\s*[\w.]+)*\s*=[^=]", l))))
    body = re.search(rf"^local {name}[^=\n]*= (?:table\.freeze\()?\{{(.*?)^\}}", text, re.M | re.S)
    if body:
        found |= set(re.findall(r"^\t(\w+)\s*=", body.group(1), re.M))
        found |= set(re.findall(r"[{,]\s*(\w+)\s*=", body.group(1)))
    if re.search(rf"setmetatable\({name}|{name}\[", text):
        return None
    return found

cache, bad = {}, 0
for p in sorted(pathlib.Path("src").rglob("*.luau")):
    text = p.read_text()
    own = p.name[:-5]
    uses = [(m.group(1), m.group(2)) for m in re.finditer(r"^local (\w+) = require\(.*?(\w+)\)", text, re.M)]
    uses.append((own, own))
    for var, target in uses:
        if len(mods.get(target, [])) != 1:
            continue
        path = mods[target][0]
        if path not in cache:
            cache[path] = members(path)
        known = cache[path]
        if known is None:
            continue
        for n, line in enumerate(text.splitlines(), 1):
            code = re.sub(r'--.*|"[^"]*"', "", line)
            for m in re.finditer(rf"(?<![\w.:]){var}\.(\w+)", code):
                if m.group(1) not in known and not re.search(rf"type\b.*{var}\.|::\s*{var}\.|:\s*\(?\{{?\s*{var}\.{m.group(1)}", code) and not re.search(rf"^export type {m.group(1)}\b", path.read_text(), re.M):
                    bad += 1
                    print(f"{p}:{n}: {var}.{m.group(1)} is not in {path.name}")
sys.exit(1 if bad else 0)
