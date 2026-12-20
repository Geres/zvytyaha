"""Власний вигляд кожного людського загону: перефарбована текстура KayKit (одяг, метал, шкіра),
видимі частини спорядження, зброя за назвою та скакуни для вершників -> godot/data/looks.json і data/tex/units/*.png"""
import json, struct, io, os, colorsys
from PIL import Image
G = "godot/"
d = json.load(open(G + "data/game.json"))
U = d["units"]
SKIP = set("goblin goblinarch grunt orcbow orc orcchamp warlord orcshaman troll ogre cyclops demon pitlord archdevil lemure fiend shadowdemon succubus hellcaster lizard lizthrow hatchling naga lizmage swampwitch yeti giant frostgiant imp dragonkin ghost banshee wraith captain".split())
BASES = ["Knight", "Barbarian", "Mage", "Rogue", "Rogue_Hooded"]

def tex_of(base):
    b = open(G + f"assets/kaykit/chars/{base}.glb", "rb").read(); n = struct.unpack("<I", b[12:16])[0]; j = json.loads(b[20:20 + n])
    off = 20 + n + 8; bv = j["bufferViews"][j["images"][0]["bufferView"]]
    return Image.open(io.BytesIO(b[off + bv.get("byteOffset", 0): off + bv.get("byteOffset", 0) + bv["byteLength"]])).convert("RGB").resize((256, 256), Image.BILINEAR)
TEX = {b: tex_of(b) for b in BASES}

def hexc(h): h = h.lstrip("#"); return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
def role(mean):
    r, g, b = mean; h, s, v = colorsys.rgb_to_hsv(r, g, b)
    if abs(r - 0.97) < 0.07 and abs(g - 0.77) < 0.09 and abs(b - 0.65) < 0.1: return "skin"
    if s < 0.13: return "metal"
    if 0.1 < h < 0.18 and s > 0.45 and v > 0.7: return "gold"
    if 0.0 <= h <= 0.11 and v < 0.8 and s < 0.7: return "leather"
    if s > 0.35: return "cloth"
    return "other"
METAL = {"steel": (1.0, 1.0, 1.0), "gold": (1.25, 1.0, 0.45), "dark": (0.42, 0.38, 0.48), "bronze": (1.05, 0.78, 0.5), "silver": (1.08, 1.1, 1.18)}
def recolor(base, cloth, metal, skin, trim):
    im = TEX[base].copy(); px = im.load(); cs = 32; ch = 64   # 8 стовпців × 4 рядки клітинок 32×64
    for cy in range(0, 4):
        for cx in range(8):
            cells = [px[x, y] for y in range(cy * ch, cy * ch + ch) for x in range(cx * cs, cx * cs + cs)]
            mean = tuple(sum(c[i] for c in cells) / len(cells) / 255 for i in range(3))
            rl = role(mean)
            if rl == "other" or rl == "leather": continue
            mv = max(0.05, colorsys.rgb_to_hsv(*mean)[2])
            for y in range(cy * ch, cy * ch + ch):
                for x in range(cx * cs, cx * cs + cs):
                    p = [c / 255 for c in px[x, y]]; v = colorsys.rgb_to_hsv(*p)[2]; k = v / mv
                    if rl == "cloth": t = [c * k for c in cloth]
                    elif rl == "skin": t = [c * k for c in skin]
                    elif rl == "gold": t = [c * k for c in trim]
                    else: t = [p[i] * METAL[metal][i] for i in range(3)]
                    px[x, y] = tuple(max(0, min(255, int(c * 255))) for c in t)
    return im

looks = {}
os.makedirs(G + "data/tex/units", exist_ok=True)
SKIN = {"human": "#f2c9a8", "elf": "#f6dccb", "dwarf": "#e8b48a", "north": "#e8c4a4", "undead": "#c8c4b8", "dragon": "#c06a3a"}
for t, u in U.items():
    if t in SKIP or u.get("arch", "man") not in ("man", "rider"): continue
    if u["race"] == "undead" and (u.get("opt", {}).get("bone") or t in ("skeleton", "skelbow", "lich", "graveknight")): continue  # скелети KayKit
    o = u.get("opt", {}) or {}; ab = u["ab"]; w = u.get("wpn", ""); shots = u["shots"] > 0
    magic = "magic" in ab or "healer" in ab or w == "staff"
    if magic: base = "Mage"
    elif shots and w in ("bow", "xbow"): base = "Rogue_Hooded" if o.get("hood") else "Rogue"
    elif w == "dagger" or ("evade" in ab and w != "bow"): base = "Rogue_Hooded" if o.get("hood") else "Rogue"
    elif w in ("axe", "club") or o.get("beard") or o.get("fur") or u["race"] == "north" and not o.get("helm"): base = "Barbarian"
    elif o.get("hood") and not o.get("helm"): base = "Rogue_Hooded"
    else: base = "Knight"
    if u["race"] == "dwarf" and base == "Knight": base = "Barbarian"
    metal = "gold" if (o.get("gold") or o.get("crown")) else ("dark" if u["race"] == "undead" or t in ("deathknight",) else ("bronze" if u["race"] == "dwarf" else ("silver" if u["race"] == "elf" else "steel")))
    cloth = hexc(u.get("col", "#888888"))
    if max(cloth) < 0.25: cloth = tuple(min(1, c * 2.2 + 0.08) for c in cloth)        # дуже темні кольори трохи світлішаємо
    skin = hexc(o.get("skin", SKIN.get(u["race"], "#f2c9a8")) if not o.get("pale") else "#e8dcd8")
    trim = hexc(o.get("cape")) if isinstance(o.get("cape"), str) else (hexc("#e8c040") if metal == "gold" else hexc("#c8a040"))
    img = recolor(base, cloth, metal, skin, trim)
    img.save(G + f"data/tex/units/{t}.png")
    # частини спорядження
    show = []
    if base == "Knight":
        if o.get("helm"): show.append("Knight_Helmet")
        if o.get("cape") or o.get("crown") or o.get("gold"): show.append("Knight_Cape")
    if base == "Barbarian":
        if o.get("helm") or o.get("horns"): show.append("Barbarian_Hat")
        if o.get("fur") or o.get("cape") or o.get("big") or u["race"] == "north": show.append("Barbarian_Cape")
    if base == "Mage":
        if o.get("hat") or o.get("crown") or (not o.get("hood")): show.append("Mage_Hat")
        show.append("Mage_Cape")
    if base.startswith("Rogue") and (o.get("hood") or o.get("cape")): show.append("Rogue_Cape")
    # зброя: KayKit (keep) і Quaternius medieval weapons (attach)
    keep = []; attach = []; idle = "Idle"; atk = "1H_Melee_Attack_Slice_Diagonal"
    big = o.get("big") or o.get("huge")
    if magic:
        if w == "staff" or "healer" in ab: keep = ["2H_Staff"]
        else: keep = ["1H_Wand", "Spellbook"]
        atk = "Spellcast_Shoot"
        if w == "hammer": keep = []; attach = [["Hammer_Small", "r"]]; atk = "1H_Melee_Attack_Chop"
    elif w == "bow":
        attach = [["Bow_Golden" if u["race"] == "elf" and "double" in ab else ("Bow_Wooden2" if u["race"] == "elf" else "Bow_Wooden"), "l"]]; idle = "1H_Ranged_Aiming"; atk = "1H_Ranged_Shoot"
    elif w == "xbow": keep = ["2H_Crossbow"]; idle = "2H_Ranged_Aiming"; atk = "2H_Ranged_Shoot"
    elif w in ("spear", "lance"):
        attach = [["Spear", "r"]]; atk = "1H_Melee_Attack_Stab"
        if o.get("sh"): keep = ["Round_Shield"] if base == "Knight" else ["Barbarian_Round_Shield"] if base == "Barbarian" else []
        if shots: atk = "Throw"
    elif w == "hammer":
        attach = [["Hammer_Double", "r"]] if big else [["Hammer_Small", "r"]]; atk = "2H_Melee_Attack_Chop" if big else "1H_Melee_Attack_Chop"
        if big: idle = "2H_Melee_Idle"
    elif w == "club": attach = [["Hammer_Small", "r"]]; atk = "1H_Melee_Attack_Chop"
    elif w == "axe":
        if shots: keep = ["1H_Axe"]; atk = "Throw"
        elif "twice" in ab and base == "Barbarian": keep = ["1H_Axe", "1H_Axe_Offhand"]; atk = "Dualwield_Melee_Attack_Chop"
        elif "cleave" in ab or big: keep = ["2H_Axe"]; idle = "2H_Melee_Idle"; atk = "2H_Melee_Attack_Chop"
        else: keep = ["1H_Axe"]; atk = "1H_Melee_Attack_Chop"
    elif w == "dagger": keep = ["Knife", "Knife_Offhand"]; atk = "Dualwield_Melee_Attack_Stab"
    elif w == "sword":
        if "twice" in ab: keep = ["1H_Sword", "1H_Sword_Offhand"] if base == "Knight" else []; atk = "Dualwield_Melee_Attack_Slice"
        if base != "Knight": attach = [["Sword_Golden" if metal == "gold" else "Sword", "r"]] + ([["Sword", "l"]] if "twice" in ab else [])
        elif metal == "gold": attach = [["Sword_Golden", "r"]]
        elif not keep: keep = ["1H_Sword"]
    else:
        idle = "Unarmed_Idle"; atk = "Unarmed_Melee_Attack_Punch_A"
    if o.get("sh") and base == "Knight" and not any("Shield" in k for k in keep) and w not in ("bow", "xbow"):
        keep.append("Rectangle_Shield" if "shieldwall" in ab else ("Badge_Shield" if metal == "gold" else ("Spike_Shield" if metal == "dark" else "Round_Shield")))
    if o.get("sh") and base == "Barbarian" and w in ("axe", "hammer", "club") and not big: keep.append("Barbarian_Round_Shield")
    sc = 0.52
    if o.get("short") or o.get("small"): sc = 0.42
    if o.get("big"): sc = 0.6
    if o.get("huge"): sc = 0.8
    lk = {"base": base, "tex": t, "show": show, "keep": keep, "attach": attach, "idle": idle, "atk": atk, "scale": sc}
    if u.get("arch") == "rider":
        m = {"knight": ["Horse", "#e8e4dc"], "cav": ["Horse", "#8a8c94"], "royalguard": ["Horse_White", "#9ab0f0"], "deathknight": ["Horse", "#3a3440"],
             "wolfrider": ["Wolf", "#9a9ca4"], "boarrider": ["Bull", "#8a6448"], "crocrider": ["Velociraptor", "#5a8a5a"]}.get(t, ["Horse", ""])
        lk["mount"] = m; lk["idle"] = "Sit_Chair_Idle"
    looks[t] = lk
json.dump(looks, open(G + "data/looks.json", "w"), ensure_ascii=False, indent=0)
print(len(looks), "загонів:", " ".join(sorted(looks)))
