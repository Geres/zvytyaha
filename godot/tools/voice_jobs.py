"""Спільний список реплік для озвучки «Звитяги» (Piper і Fish Speech).
collect(root, lines_json) -> [(голос, текст, відносний шлях .ogg)]"""
import hashlib, json, os, re

def clean(t):
    return re.sub(r"\[[^\]]*\]", "", t).replace("«", "").replace("»", "").strip()

def md5(t):
    return hashlib.md5(t.encode("utf-8")).hexdigest()

def collect(root, lines_json):
    jobs = []
    for e in json.load(open(lines_json, encoding="utf-8")):
        jobs.append((e["v"], e["t"], e["f"] + ".ogg"))
    src = open(os.path.join(root, "scripts/Map3D.gd"), encoding="utf-8").read()
    src_all = src + "".join(open(os.path.join(root, "scripts", f), encoding="utf-8").read() for f in ["Menus.gd", "Main.gd"])
    for m in re.finditer(r'_tip\("\w+", "((?:[^"\\]|\\.)*)"\)', src):
        t = m.group(1).replace("\\n", "\n").replace('\\"', '"')
        if "%" in t: continue
        t = clean(t); jobs.append(("narr", t, md5(t) + ".ogg"))
    for m in re.finditer(r'"((?:[^"\\]|\\.)*)"', src_all):
        lit = m.group(1)
        if not re.search("[а-яіїєґ]", lit, re.I): continue
        t = clean(lit.replace("\\n", "\n").replace('\\"', '"'))
        for sn in re.findall(r"[^.!?…\n]+[.!?…]*", t):
            sn = sn.strip()
            if "%" in sn or len(sn.split()) < 3: continue
            jobs.append(("narr", sn, md5(sn) + ".ogg"))
    for g in ["m", "f"]:
        for key, arr in json.load(open(os.path.join(root, "data/voice.json"), encoding="utf-8")).items():
            for i, t in enumerate(arr, 1):
                jobs.append(("hero_" + g, t, "hero_%s/%s_%d.ogg" % (g, key, i)))
    out, seen = [], set()
    for v, t, rel in jobs:
        if rel in seen or not t: continue
        seen.add(rel); out.append((v, t, rel))
    return out
