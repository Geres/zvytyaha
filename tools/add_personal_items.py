"""Додає слоти й артефакти, що посилюють особисто героя як бойового юніта (здоров'я, атака, захист, шкода, швидкість)."""
import json
P = "godot/data/items.json"
d = json.load(open(P))
NEW_SLOTS = [["bracers", "Наручі"], ["charm", "Талісман"], ["medal", "Орден"]]
for s in NEW_SLOTS:
    if s not in d["slots"]: d["slots"].append(s)
NOUN = {"bracers": ["Пов’язки", "Наручі", "Сталеві наручі"], "charm": ["Оберіг", "Талісман", "Скарабей"], "medal": ["Відзнака", "Медаль", "Орден"]}
SUF = {"vit": ("Життя", "hhp", [60, 150, 300]), "might": ("Сили", "hatk", [3, 7, 12]), "guard": ("Захисника", "hdef", [3, 7, 12]),
       "rage": ("Люті", "hdmg", [0.1, 0.2, 0.3]), "swift": ("Спритності", "hspd", [1, 1, 2])}
for sl, nouns in NOUN.items():
    for t in (1, 2, 3):
        for sf, (gen, key, vals) in SUF.items():
            fx = {key: vals[t - 1]}
            if t == 3 and key != "hhp": fx["hhp"] = 80           # епічні ще й трохи здоров'я
            d["items"][f"{sl}.{t}.{sf}"] = {"n": f"{nouns[t - 1]} {gen}", "slot": sl, "tier": t, "fx": fx}
LEG = {
    "titanbr": {"n": "Наручі Безсмертного Воїна", "slot": "bracers", "tier": 4, "fx": {"hhp": 450, "hatk": 15, "hdef": 10}},
    "dragonheart": {"n": "Серце Дракона", "slot": "charm", "tier": 4, "fx": {"hhp": 600, "hdmg": 0.35}},
    "zvorder": {"n": "Орден Звитяги", "slot": "medal", "tier": 4, "fx": {"hatk": 18, "hdef": 18, "hspd": 1, "lead": 60}},
}
d["items"].update(LEG)
d["leg_at3"] = {"5": "titanbr", "12": "dragonheart", "20": "zvorder"}
json.dump(d, open(P, "w"), ensure_ascii=False, separators=(",", ":"))
print(len(d["items"]), "предметів,", len(d["slots"]), "слотів")
