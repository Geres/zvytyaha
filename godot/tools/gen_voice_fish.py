#!/usr/bin/env python3
"""Озвучка «Звитяги» через Fish Speech (https://github.com/fishaudio/fish-speech) на вашому ПК з відеокартою.

Що робить: бере всі репліки гри (tools/voice_lines.json + тексти з коду), для кожної просить локальний
сервер Fish Speech озвучити її голосом-зразком і кладе результат у godot/assets/audio/voice/fish/.
Гра сама вмикає озвучку, щойно в цій теці з'являються файли (див. Snd.gd).

Підготовка (один раз):
  1. Встановіть Fish Speech за офіційною інструкцією: https://speech.fish.audio/install/
     і завантажте ваги моделі (S2-Pro; на Hugging Face треба прийняти ліцензію — лише некомерційне використання).
  2. Запустіть сервер у теці fish-speech:
       python tools/api_server.py --listen 127.0.0.1:8080 --llama-checkpoint-path checkpoints/s2-pro ^
         --decoder-checkpoint-path checkpoints/s2-pro/codec.pth --decoder-config-name modded_dac_vq --half
  3. Покладіть голоси-зразки в godot/tools/fish_refs/: <голос>.wav (10–30 секунд чистої української мови)
     і <голос>.txt (точний текст, що звучить у зразку). Голоси: narr (оповідач — обов'язковий),
     hero_m, hero_f, vill, foe, boss, comp_lina, comp_marta, comp_ostap, comp_bohdan, comp_taras.
     Яких зразків немає — ті репліки читає оповідач. Використовуйте лише свій голос або голос людини,
     яка на це погодилася.
  4. Потрібен ffmpeg у PATH (https://ffmpeg.org).

Запуск (з кореня репозиторію zvytyaha, у тому ж Python-середовищі, де стоїть Fish Speech):
  python godot/tools/gen_voice_fish.py --fish C:\\fish-speech --test     # 6 пробних реплік — послухати якість
  python godot/tools/gen_voice_fish.py --fish C:\\fish-speech            # усі репліки (вже готові пропускає)
Потім:  git add godot/assets/audio/voice/fish && git commit -m "Озвучка Fish Speech" && git push
"""
import argparse, os, shutil, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)          # тека godot
sys.path.insert(0, HERE)
import voice_jobs

VOICES = ["narr", "hero_m", "hero_f", "vill", "foe", "boss", "comp_lina", "comp_marta", "comp_ostap", "comp_bohdan", "comp_taras"]
PROBE = "Звитяга: Шлях Героя."        # контрольна репліка: за її файлом гра вмикає озвучку

def main():
    ap = argparse.ArgumentParser(description="Озвучка «Звитяги» через Fish Speech")
    ap.add_argument("--fish", required=True, help="тека fish-speech (там tools/api_client.py)")
    ap.add_argument("--url", default="http://127.0.0.1:8080", help="адреса сервера Fish Speech")
    ap.add_argument("--api-key", default="", help="ключ, якщо сервер запущено з --api-key")
    ap.add_argument("--test", action="store_true", help="лише 6 пробних реплік у теку fish_test")
    ap.add_argument("--redo", action="store_true", help="переозвучити й готові репліки")
    ap.add_argument("--temperature", default="0.7")
    a = ap.parse_args()

    client = os.path.join(a.fish, "tools", "api_client.py")
    if not os.path.exists(client): sys.exit("Не знайдено %s — вкажіть правильну теку --fish" % client)
    if not shutil.which("ffmpeg"): sys.exit("Потрібен ffmpeg у PATH")
    try:
        import requests
    except ImportError:
        sys.exit("Потрібен пакет requests: pip install requests")
    try:
        if requests.get(a.url + "/v1/health", timeout=5).status_code != 200: raise RuntimeError
    except Exception:
        sys.exit("Сервер Fish Speech не відповідає на %s/v1/health — запустіть tools/api_server.py" % a.url)

    # зразки голосів -> збережені голоси на сервері
    refs = {}
    hdr = {"Authorization": "Bearer " + a.api_key} if a.api_key else {}
    for v in VOICES:
        wav = os.path.join(HERE, "fish_refs", v + ".wav"); txt = os.path.join(HERE, "fish_refs", v + ".txt")
        if not (os.path.exists(wav) and os.path.exists(txt)): continue
        rid = "zv_" + v
        with open(wav, "rb") as fa:
            r = requests.post(a.url + "/v1/references/add", headers=hdr,
                              data={"id": rid, "text": open(txt, encoding="utf-8").read().strip()},
                              files={"audio": (v + ".wav", fa, "audio/wav")}, timeout=120)
        if r.status_code >= 400 and "exist" not in r.text.lower():
            print("Не вдалося додати зразок %s: %s %s" % (v, r.status_code, r.text[:200]))
            continue
        refs[v] = rid
    if "narr" not in refs: sys.exit("Потрібен хоча б голос оповідача: fish_refs/narr.wav і fish_refs/narr.txt")
    print("Голоси-зразки:", ", ".join(sorted(refs)))

    jobs = voice_jobs.collect(ROOT, os.path.join(HERE, "voice_lines.json"))
    jobs.append(("narr", PROBE, "_probe.ogg"))
    out = os.path.join(ROOT, "assets", "audio", "voice", "fish_test" if a.test else "fish")
    os.makedirs(out, exist_ok=True)
    if a.test:
        pick = []
        for want_v in ["narr", "hero_m", "hero_f", "vill", "foe", "boss"]:
            for j in jobs:
                if j[0] == want_v: pick.append(j); break
        jobs = pick
    else:
        # прибрати файли реплік, яких у грі вже немає
        want = {rel for _, _, rel in jobs}
        for dp, _, fn in os.walk(out):
            for f in fn:
                rel = os.path.relpath(os.path.join(dp, f), out).replace("\\", "/")
                if f.endswith(".ogg") and rel not in want: os.remove(os.path.join(dp, f))
    todo = [j for j in jobs if a.redo or a.test or not os.path.exists(os.path.join(out, j[2]))]
    print("Реплік усього: %d, озвучити зараз: %d → %s" % (len(jobs), len(todo), out))

    tmp = tempfile.mkdtemp(); t0 = time.time(); fails = 0
    for i, (v, text, rel) in enumerate(todo, 1):
        rid = refs.get(v, refs["narr"])
        base = os.path.join(tmp, "line")
        for f in os.listdir(tmp): os.remove(os.path.join(tmp, f))
        cmd = [sys.executable, client, "--url", a.url + "/v1/tts", "--text", text.replace("\n", " "),
               "--reference_id", rid, "--format", "wav", "--no-play", "--output", base, "--temperature", a.temperature]
        if a.api_key: cmd += ["--api_key", a.api_key]
        r = subprocess.run(cmd, cwd=a.fish, capture_output=True, text=True)
        wavs = [f for f in os.listdir(tmp) if f.endswith(".wav")]
        if r.returncode != 0 or not wavs:
            fails += 1; print("  ✗ %s: %s" % (rel, (r.stderr or r.stdout)[-300:])); continue
        dst = os.path.join(out, rel); os.makedirs(os.path.dirname(dst), exist_ok=True)
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", os.path.join(tmp, wavs[0]),
                        "-af", "silenceremove=start_periods=1:start_threshold=-50dB", "-ac", "1", "-ar", "32000",
                        "-c:a", "libvorbis", "-q:a", "4", dst], check=True)
        el = time.time() - t0
        print("  [%d/%d, %d%%] %s · %s… · ще ≈%d хв" % (i, len(todo), i * 100 // len(todo), v, text[:50], el / i * (len(todo) - i) / 60))
    shutil.rmtree(tmp, ignore_errors=True)
    print("Готово. Помилок: %d." % fails)
    if a.test: print("Послухайте файли в %s. Якщо якість влаштовує — запускайте без --test." % out)
    else: print("Тепер: git add godot/assets/audio/voice/fish && git commit -m \"Озвучка Fish Speech\" && git push")

if __name__ == "__main__":
    main()
