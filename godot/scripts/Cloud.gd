extends Node
## Хмарне збереження в приватному GitHub Gist (токен з правом gist вводить гравець).

const API := "https://api.github.com/gists"
const FNAME := "zvytyaha_save.json"

func _req(owner: Node, url: String, method: int, body := "") -> Array:
	var h := HTTPRequest.new(); owner.add_child(h)
	var hdr := PackedStringArray(["Accept: application/vnd.github+json", "Authorization: Bearer " + str(Snd.cfg.gh_token), "User-Agent: Zvytyaha", "Content-Type: application/json"])
	var err := h.request(url, hdr, method, body)
	if err != OK:
		h.queue_free(); return [0, ""]
	var r: Array = await h.request_completed
	h.queue_free()
	return [int(r[1]), (r[3] as PackedByteArray).get_string_from_utf8()]

func upload(owner: Node) -> String:
	if str(Snd.cfg.gh_token) == "": return "Вкажіть токен GitHub."
	var data := FileAccess.get_file_as_string(G.SLOTS[G.slot])
	var body := JSON.stringify({"description": "Звитяга — збереження", "public": false, "files": {FNAME: {"content": data}}})
	var gid := str(Snd.cfg.get("gist", ""))
	var r: Array = await _req(owner, API + ("/" + gid if gid != "" else ""), HTTPClient.METHOD_PATCH if gid != "" else HTTPClient.METHOD_POST, body)
	if r[0] == 200 or r[0] == 201:
		var j = JSON.parse_string(r[1])
		if typeof(j) == TYPE_DICTIONARY: Snd.cfg.gist = str(j.get("id", gid)); Snd.save_cfg()
		return "Вивантажено (слот %d) о %s." % [G.slot + 1, Time.get_time_string_from_system().substr(0, 5)]
	return "Помилка %d: перевірте токен і підключення." % r[0]

func download(owner: Node) -> String:
	if str(Snd.cfg.gh_token) == "": return "Вкажіть токен GitHub."
	var gid := str(Snd.cfg.get("gist", ""))
	if gid == "":
		var r0: Array = await _req(owner, API + "?per_page=100", HTTPClient.METHOD_GET)
		if r0[0] != 200: return "Помилка %d: перевірте токен." % r0[0]
		var lst = JSON.parse_string(r0[1])
		if typeof(lst) == TYPE_ARRAY:
			for g in lst:
				if typeof(g) == TYPE_DICTIONARY and g.get("files", {}).has(FNAME): gid = str(g.id); break
		if gid == "": return "У хмарі ще немає збереження."
		Snd.cfg.gist = gid; Snd.save_cfg()
	var r: Array = await _req(owner, API + "/" + gid, HTTPClient.METHOD_GET)
	if r[0] != 200: return "Помилка %d." % r[0]
	var j = JSON.parse_string(r[1])
	if typeof(j) != TYPE_DICTIONARY or not j.get("files", {}).has(FNAME): return "У хмарі ще немає збереження."
	var content := str(j.files[FNAME].get("content", ""))
	if typeof(JSON.parse_string(content)) != TYPE_DICTIONARY: return "Збереження в хмарі пошкоджене."
	var f := FileAccess.open(G.SLOTS[2], FileAccess.WRITE)
	f.store_string(content); f.close()
	return "Завантажено в слот 3. Відкрийте його через «Завантажити» в головному меню."
