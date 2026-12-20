"""Іконки предметів з game-icons.net (CC BY 3.0): фон кольору рідкості, гліф предмета і значок властивості."""
import json, os, re, sys, glob
GI = sys.argv[1]            # тека з клоном github.com/game-icons/icons
ITEMS = "godot/data/items.json"
idx = {}
for p in glob.glob(os.path.join(GI, "**", "*.svg"), recursive=True):
    n = os.path.basename(p)[:-4]
    author = os.path.relpath(p, GI).split(os.sep)[0]
    if author == "badges": continue      # службові значки, не іконки
    idx.setdefault(n, (p, author))
BASE = {
 "weapon": ["plain-dagger", "broadsword", "rune-sword"], "helm": ["light-helm", "heavy-helm", "crown"],
 "armor": ["leather-armor", "chain-mail", "breastplate"], "shield": ["round-shield", "bordered-shield", "edged-shield"],
 "gloves": ["gloves", "gauntlet", "mailed-fist"], "belt": ["belt", "belt-buckles", "belt-armor"],
 "boots": ["leather-boot", "boots", "metal-boot"], "cloak": ["hood", "cape", "cloak"],
 "amulet": ["primitive-necklace", "necklace", "gem-pendant"], "ring": ["ring", "diamond-ring", "big-diamond-ring"],
 "shoulder": ["shoulder-armor", "pauldrons", "spiked-shoulder-armor"], "mount": ["horse-head", "horseshoe", "mounted-knight"],
 "banner": ["flying-flag", "tattered-banner", "knight-banner"], "relic": ["rune-stone", "crystal-cluster", "crystal-ball"],
 "bracers": ["hand-bandage", "bracer", "bracers"], "charm": ["clover", "charm", "gold-scarab"], "medal": ["ribbon-medal", "medal", "star-medal"],
}
SUF = {"fire": "fire", "ice": "snowflake-1", "storm": "heavy-lightning", "shade": "moon", "kings": "crown", "light": "sun",
 "drake": "dragon-head", "wind": "whirlwind", "xp": "compass", "crit": "decapitation", "str": "biceps", "fort": "castle",
 "lead": "rally-the-troops", "wise": "barn-owl", "rich": "coins", "mind": "brain", "sage": "scroll-unfurled", "hero": "laurels", "shot": "bullseye",
 "vit": "heart-plus", "might": "fist", "guard": "heart-shield", "rage": "enrage", "swift": "sprint"}
LEG = {"dawn": "shining-sword", "berserk": "battle-axe", "general": "black-knight-helm", "sage": "laurel-crown", "dragonc": "spiked-dragon-head",
 "dwarf": "mail-shirt", "mage": "robe", "shadow": "cloak-dagger", "warden": "griffin-shield", "titan": "armor-punch", "giantbelt": "black-belt",
 "swift": "walking-boot", "blood": "heart-necklace", "steed": "tribal-pendant", "archer": "arrow-cluster", "gold": "crown-coin",
 "excal": "sword-in-stone", "thunderh": "thor-hammer", "abysscrown": "crowned-skull", "phoenix": "chest-armor", "aegis2": "magic-shield",
 "wizgloves": "glowing-hands", "mightbelt": "belt-armor", "hermes": "sandal", "invis": "invisible", "timeamu": "hourglass", "immortal": "ankh",
 "drakesh": "shoulder-scales", "wargriff": "griffin-symbol", "zvbanner": "vertical-banner", "philstone": "stone-sphere", "aegis": "spiked-shoulder-armor",
 "pegasus": "pegasus", "warbanner": "tower-flag", "grail": "holy-grail", "spear": "barbed-spear", "licheye": "all-seeing-eye", "kingring": "engagement-ring",
 "titanbr": "swords-emblem", "dragonheart": "heart-organ", "zvorder": "medallist", "ironboots": "steeltoe-boots", "staffmind": "wizard-staff", "seercirc": "crystal-eye", "tome": "spell-book", "clearring": "frozen-ring", "owlcloak": "barn-owl"}
used = {}
def glyph(name):
    if name not in idx: raise SystemExit("нема іконки: " + name)
    p, a = idx[name]; used[name] = a
    s = open(p).read()
    ds = re.findall(r'<path[^>]*\sd="([^"]+)"', s)
    ds = [d for d in ds if not d.startswith("M0 0h512v512H0z")]
    return "".join(f'<path d="{d}"/>' for d in ds)
d = json.load(open(ITEMS))
for iid, it in d["items"].items():
    col = d["rar"][it["tier"]]["c"]
    if "." in iid:
        sl, t, sf = iid.split("."); g = glyph(BASE[sl][int(t) - 1]); b = glyph(SUF[sf])
        badge = f'<circle cx="9.5" cy="9.5" r="6" fill="#fff8e6" stroke="#2a1c00" stroke-width="1"/><g fill="#2a1c00" transform="translate(5.3 5.3) scale(0.0164)">{b}</g>'
    else:
        g = glyph(LEG[iid]); badge = ""
    it["svg"] = ('<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="-16 -16 32 32">'
        f'<circle r="15" fill="{col}" stroke="#2a1c00" stroke-width="1.2"/><circle r="12.6" fill="none" stroke="#ffffff" stroke-opacity="0.35" stroke-width="0.8"/>'
        f'<g fill="#2a1c00" transform="translate(-11 -11) scale(0.043)">{g}</g>{badge}</svg>')
json.dump(d, open(ITEMS, "w"), ensure_ascii=False, separators=(",", ":"))
authors = sorted(set(used.values()))
with open("godot/data/ICON_CREDITS.txt", "w") as f:
    f.write("Іконки предметів: game-icons.net (https://game-icons.net, https://github.com/game-icons/icons)\n")
    f.write("Ліцензія: CC BY 3.0 (https://creativecommons.org/licenses/by/3.0/), іконки Viscious Speed — CC0.\n")
    f.write("Автори використаних іконок: " + ", ".join(authors) + "\nЗмінено: перефарбовано, додано круглий фон кольору рідкості і значок властивості.\n\n")
    for n in sorted(used): f.write(f"{n} — {used[n]}\n")
print(len(d["items"]), "іконок,", len(used), "гліфів, автори:", authors)
