#!/usr/bin/env python3
"""Генерує озвучку діалогів «Звитяги» вільними голосами Piper (uk_UA ukrainian_tts, MIT; датасет CC0).
Вхід: voice_lines.json від гри (--dumpvoice) + підказки _tip(...) з коду + фрази героя з data/voice.json.
Вихід: assets/audio/voice/tts/<md5>.ogg і tts/hero_m|hero_f/<ключ>_<n>.ogg
Запуск: python3 gen_voice.py <model.onnx> <voice_lines.json> <тека godot>"""
import hashlib, json, os, re, subprocess, sys, tempfile

model, lines_json, root = sys.argv[1], sys.argv[2], sys.argv[3]
out = os.path.join(root, "assets/audio/voice/tts")
os.makedirs(out, exist_ok=True)

# голос: (мовець, швидкість length_scale, висота тону)
VOICES = {
    "narr": (1, 1.12, 0.90), "hero_m": (1, 1.0, 1.0), "hero_f": (2, 1.0, 1.0), "vill": (0, 1.0, 1.0),
    "comp_lina": (2, 0.95, 1.06), "comp_marta": (0, 1.08, 0.95), "comp_ostap": (1, 1.05, 1.08),
    "comp_bohdan": (1, 1.0, 0.86), "comp_taras": (1, 0.93, 1.0),
    "foe": (1, 1.1, 0.80), "boss": (1, 1.25, 0.70),
}

def clean(t):
    return re.sub(r"\[[^\]]*\]", "", t).replace("«", "").replace("»", "").strip()

def md5(t):
    return hashlib.md5(t.encode("utf-8")).hexdigest()

jobs = []  # (voice, text, relpath)
for e in json.load(open(lines_json, encoding="utf-8")):
    jobs.append((e["v"], e["t"], e["f"] + ".ogg"))
src = open(os.path.join(root, "scripts/Map3D.gd"), encoding="utf-8").read()
src_all = src + "".join(open(os.path.join(root, "scripts", f), encoding="utf-8").read() for f in ["Menus.gd", "Main.gd"])
for m in re.finditer(r'_tip\("\w+", "((?:[^"\\]|\\.)*)"\)', src):
    t = m.group(1).replace("\\n", "\n").replace('\\"', '"')
    if "%" in t: continue
    t = clean(t); jobs.append(("narr", t, md5(t) + ".ogg"))
# сталі речення з усіх вікон карти (будівлі, квести, радник…): у грі озвучуються по реченнях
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

seen = set(); todo = {}; cached = 0
for v, t, rel in jobs:
    if rel in seen or not t: continue
    seen.add(rel)
    if os.path.exists(os.path.join(out, rel)): cached += 1; continue   # уже є з кешу попередньої збірки
    todo.setdefault(v, []).append((t, rel))
print("З кешу:", cached, "нових:", sum(len(x) for x in todo.values()))
# прибрати репліки, яких у грі вже немає
for dp, dn, fn in os.walk(out):
    for f in fn:
        rel = os.path.relpath(os.path.join(dp, f), out)
        if f.endswith(".ogg") and rel not in seen: os.remove(os.path.join(dp, f))

tmp = tempfile.mkdtemp()
try:
    import wave
    from piper import PiperVoice  # piper-tts 1.2.x
    _pv = PiperVoice.load(model)
    def synth(text, spk, ls, path):
        with wave.open(path, "wb") as wf:
            _pv.synthesize(text, wf, speaker_id=spk, length_scale=ls, sentence_silence=0.25)
except ImportError:
    def synth(text, spk, ls, path):
        subprocess.run(["piper", "-m", model, "-s", str(spk), "--length-scale", str(ls), "--sentence-silence", "0.25", "-f", path],
                       input=text.encode("utf-8"), check=True, stdout=subprocess.DEVNULL)
n = 0
for v, items in todo.items():
    spk, ls, pitch = VOICES[v]
    for i, (t, rel) in enumerate(items):
        synth(t.replace("\n", " ").replace("—", ","), spk, ls, os.path.join(tmp, "%s_%d.wav" % (v, i)))
    for i, (t, rel) in enumerate(items):
        dst = os.path.join(out, rel); os.makedirs(os.path.dirname(dst), exist_ok=True)
        af = "asetrate=22050*%.3f,aresample=22050,atempo=%.3f,loudnorm=I=-16" % (pitch, 1 / pitch) if pitch != 1.0 else "loudnorm=I=-16"
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", os.path.join(tmp, "%s_%d.wav" % (v, i)),
                        "-af", af, "-ac", "1", "-ar", "22050", "-c:a", "libvorbis", "-q:a", "4", dst], check=True)
        n += 1
print("Озвучено реплік:", n)
