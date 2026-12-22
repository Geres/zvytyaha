extends Node
## Хмарне збереження в одному приватному GitHub Gist (токен з правом gist вводить гравець).
## Усі пристрої (Steam Deck, ПК, браузер) з тим самим токеном знаходять той самий Gist і бачать три слоти.

const API := "https://api.github.com/gists"
const FNAME := "zvytyaha_save.json"            # старий формат (один файл)
const DESC := "Звитяга — збереження"

func dev_name() -> String:
	if OS.get_environment("SteamDeck") == "1" or OS.get_environment("SteamOS") != "": return "Steam Deck"
	if OS.has_feature("web"): return "Браузер"
	match OS.get_name():
		"Windows": return "ПК (Windows)"
		"macOS": return "Mac"
		"Android": return "Android"
		"iOS": return "iPad/iPhone"
	return "ПК (Linux)"

func slot_file(si: int) -> String: return "zvytyaha_slot%d.json" % (si + 1)
func meta_file(si: int) -> String: return "zvytyaha_slot%d_meta.json" % (si + 1)

func _req(owner: Node, url: String, method: int, body := "", auth := true) -> Array:
	var h := HTTPRequest.new(); owner.add_child(h)
	var hdr := PackedStringArray(["Accept: application/vnd.github+json", "User-Agent: Zvytyaha", "Content-Type: application/json"])
	if auth: hdr.append("Authorization: Bearer " + str(Snd.cfg.gh_token))
	var err := h.request(url, hdr, method, body)
	if err != OK:
		h.queue_free(); return [0, ""]
	var r: Array = await h.request_completed
	h.queue_free()
	return [int(r[1]), (r[3] as PackedByteArray).get_string_from_utf8()]

func has_token() -> bool: return str(Snd.cfg.get("gh_token", "")) != ""

## Знаходить спільний Gist збережень (або порожній рядок).
func _find_gist(owner: Node) -> String:
	var gid := str(Snd.cfg.get("gist", ""))
	if gid != "": return gid
	var r0: Array = await _req(owner, API + "?per_page=100", HTTPClient.METHOD_GET)
	if r0[0] != 200: return ""
	var lst = JSON.parse_string(r0[1])
	if typeof(lst) == TYPE_ARRAY:
		for g in lst:
			if typeof(g) != TYPE_DICTIONARY: continue
			var fs: Dictionary = g.get("files", {})
			if fs.has(FNAME) or fs.has(meta_file(0)) or fs.has(meta_file(1)) or fs.has(meta_file(2)) or str(g.get("description", "")) == DESC:
				gid = str(g.id); break
	if gid != "": Snd.cfg.gist = gid; Snd.save_cfg()
	return gid

func _meta_of(content: String) -> Dictionary:
	var j = JSON.parse_string(content)
	if typeof(j) != TYPE_DICTIONARY: return {}
	return {"t": int(j.get("saved_at", 0)), "lvl": int(j.get("lvl", 1)), "land": int(j.get("land", 0)), "hero": str(j.get("hero_id", "")), "play_t": float(j.get("play_t", 0.0))}

## Вивантажує слот (за замовчуванням — поточний) у спільний Gist.
func upload(owner: Node, si := -1) -> String:
	if not has_token(): return "Вкажіть токен GitHub."
	if si < 0: si = clampi(G.slot, 0, 2)
	if not FileAccess.file_exists(G.SLOTS[si]): return "Слот %d порожній." % (si + 1)
	var data := FileAccess.get_file_as_string(G.SLOTS[si])
	var meta := _meta_of(data); meta.dev = dev_name()
	if int(meta.get("t", 0)) == 0: meta.t = int(Time.get_unix_time_from_system())
	var files := {slot_file(si): {"content": data}, meta_file(si): {"content": JSON.stringify(meta)}}
	var gid: String = await _find_gist(owner)
	var body := JSON.stringify({"description": DESC, "public": false, "files": files})
	var r: Array = await _req(owner, API + ("/" + gid if gid != "" else ""), HTTPClient.METHOD_PATCH if gid != "" else HTTPClient.METHOD_POST, body)
	if r[0] == 404 and gid != "":
		Snd.cfg.gist = ""; Snd.save_cfg()   # Gist видалили — створимо новий
		r = await _req(owner, API, HTTPClient.METHOD_POST, body)
	if r[0] == 200 or r[0] == 201:
		var j = JSON.parse_string(r[1])
		if typeof(j) == TYPE_DICTIONARY: Snd.cfg.gist = str(j.get("id", gid)); Snd.save_cfg()
		return "Вивантажено слот %d о %s." % [si + 1, Time.get_time_string_from_system().substr(0, 5)]
	return "Помилка %d: перевірте токен і підключення." % r[0]

## Список слотів у хмарі: [{slot, t, lvl, land, hero, dev, play_t}], або рядок з помилкою.
func list(owner: Node) -> Variant:
	if not has_token(): return "Вкажіть токен GitHub."
	var gid: String = await _find_gist(owner)
	if gid == "": return "У хмарі ще немає збереження."
	var r: Array = await _req(owner, API + "/" + gid, HTTPClient.METHOD_GET)
	if r[0] == 404:
		Snd.cfg.gist = ""; Snd.save_cfg(); return "У хмарі ще немає збереження."
	if r[0] != 200: return "Помилка %d: перевірте токен і підключення." % r[0]
	var j = JSON.parse_string(r[1])
	if typeof(j) != TYPE_DICTIONARY: return "Хмара відповіла незрозуміло."
	var fs: Dictionary = j.get("files", {})
	var out := []
	for si in 3:
		if fs.has(meta_file(si)) and fs.has(slot_file(si)):
			var m = JSON.parse_string(str(fs[meta_file(si)].get("content", "")))
			if typeof(m) == TYPE_DICTIONARY:
				m.slot = si; out.append(m)
	if out.is_empty() and fs.has(FNAME):   # старе збереження з одним файлом
		var m2 := _meta_of(str(fs[FNAME].get("content", "")))
		if not m2.is_empty(): m2.slot = -1; m2.dev = "старе збереження"; out.append(m2)
	return out

## Завантажує слот із хмари у той самий локальний слот. Повертає "" при успіху або текст помилки.
func download(owner: Node, si: int) -> String:
	if not has_token(): return "Вкажіть токен GitHub."
	var gid: String = await _find_gist(owner)
	if gid == "": return "У хмарі ще немає збереження."
	var r: Array = await _req(owner, API + "/" + gid, HTTPClient.METHOD_GET)
	if r[0] != 200: return "Помилка %d." % r[0]
	var j = JSON.parse_string(r[1])
	if typeof(j) != TYPE_DICTIONARY: return "Хмара відповіла незрозуміло."
	var fname := slot_file(si) if si >= 0 else FNAME
	var fs: Dictionary = j.get("files", {})
	if not fs.has(fname): return "У хмарі немає цього слота."
	var fd: Dictionary = fs[fname]
	var content := str(fd.get("content", ""))
	if bool(fd.get("truncated", false)) and str(fd.get("raw_url", "")) != "":
		var rr: Array = await _req(owner, str(fd.raw_url), HTTPClient.METHOD_GET, "", false)
		if rr[0] != 200: return "Помилка %d при завантаженні великого збереження." % rr[0]
		content = rr[1]
	if typeof(JSON.parse_string(content)) != TYPE_DICTIONARY: return "Збереження в хмарі пошкоджене."
	var dst := clampi(si, 0, 2)
	var f := FileAccess.open(G.SLOTS[dst], FileAccess.WRITE)
	if f == null: return "Не вдалося записати збереження."
	f.store_string(content); f.close()
	return ""

## Час збереження локального слота (з самого файлу), 0 — немає.
func local_t(si: int) -> int:
	if not FileAccess.file_exists(G.SLOTS[si]): return 0
	var j = JSON.parse_string(FileAccess.get_file_as_string(G.SLOTS[si]))
	if typeof(j) != TYPE_DICTIONARY: return 0
	var t := int(j.get("saved_at", 0))
	return t if t > 0 else FileAccess.get_modified_time(G.SLOTS[si])

func when(t: int) -> String:
	if t <= 0: return "—"
	var d := Time.get_datetime_dict_from_unix_time(t + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
	return "%02d.%02d о %02d:%02d" % [d.day, d.month, d.hour, d.minute]
