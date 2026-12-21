"""Гліфи іконок навичок з game-icons.net (CC BY 3.0) -> godot/data/skill_icons.json."""
import json, os, re, sys, glob
GI = sys.argv[1]
names = set(re.findall(r'"ic": "([a-z0-9-]+)"', open("godot/scripts/G.gd").read()))
for f in glob.glob("godot/scripts/*.gd"):
    names |= set(re.findall(r'skill_icon\("([a-z0-9-]+)"', open(f).read()))
names |= {"high-shot", "boot-stomp", "crowned-heart", "sailboat", "anvil-impact", "scroll-unfurled", "open-book", "medal", "trophy", "wolf-head", "imperial-crown",
	"hood", "beard", "castle", "siege-tower", "stone-tower", "dragon-head", "fairy", "queen-crown", "round-shield", "broadsword", "wizard-staff", "crystal-ball", "chest", "angry-eyes", "lightning-storm", "sunbeams", "ankh", "death-skull", "vine-whip", "oak", "wolf-head", "eagle-head", "bear-head", "sun", "wooden-fence"}
# іконки інтерфейсу (кнопки бою, заклинання, верхня панель)
names |= {"edged-shield", "sands-of-time", "clockwork", "run", "heavy-lightning", "health-increase", "sprint", "stone-block", "fire", "snail", "heart-drop",
	"crowned-explosion", "two-coins", "rally-the-troops", "stars-stack", "stopwatch", "padlock", "crossed-swords", "backpack", "treasure-map", "upgrade", "magic-swirl", "stairs", "campfire", "dwarf-face", "black-knight-helm", "sailboat", "castle", "thorny-vine", "wasp-sting", "sprout", "claw-slashes", "fire-wave", "meteor-impact", "fire-shield", "fire-ring", "frozen-block", "snowing", "ice-shield", "ice-spell-cast"}
idx = {}
for p in glob.glob(os.path.join(GI, "**", "*.svg"), recursive=True):
    a = os.path.relpath(p, GI).split(os.sep)[0]
    if a == "badges": continue
    idx.setdefault(os.path.basename(p)[:-4], (p, a))
out = {}; cred = []
for n in sorted(names):
    p, a = idx[n]
    ds = [d for d in re.findall(r'<path[^>]*\sd="([^"]+)"', open(p).read()) if not d.startswith("M0 0h512v512H0z")]
    out[n] = "".join(f'<path d="{d}"/>' for d in ds); cred.append(f"{n} — {a}")
json.dump(out, open("godot/data/skill_icons.json", "w"))
old = open("godot/data/ICON_CREDITS.txt").read().split("\nІконки навичок")[0]
open("godot/data/ICON_CREDITS.txt", "w").write(old + "\nІконки навичок та інтерфейсу (game-icons.net, CC BY 3.0):\n" + "\n".join(cred) + "\n")
print(len(out), "іконок навичок та інтерфейсу")
