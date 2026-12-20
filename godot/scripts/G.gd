extends Node
## Стан пригоди: герой, армія, золото, що вже зроблено на карті. Зберігається у user://save.json.

const SAVE := "user://zvytyaha_save.json"
var land := 0
var gold := 400
var lvl := 1
var exp := 0
var lead := 150
var army: Array = []          # [[тип, кількість], ...]
var hero := Vector2i(-1, -1)
var done := {}                # ключі знищених ворогів і підібраних предметів
var started := false
var pos := {}                 # земля -> [x, y] останнє місце героя
var visited := {0: true}
var from_land := -1

func new_game() -> void:
	land = 0; gold = 400; lvl = 1; exp = 0; lead = 150
	army = []
	for t in Db.START_ARMY:
		army.append([t, int(Db.START_ARMY[t])])
	hero = Vector2i(-1, -1); done = {}; started = true; pos = {}; visited = {0: true}; from_land = -1
	save()

func exp_next() -> int:
	return 300 * lvl * lvl

func add_exp(v: int) -> String:
	exp += v
	var msg := ""
	while exp >= exp_next():
		exp -= exp_next(); lvl += 1; lead += 40
		msg += " Новий рівень %d! Лідерство +40." % lvl
	return msg

func has_save() -> bool:
	return FileAccess.file_exists(SAVE)

func save() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"land": land, "gold": gold, "lvl": lvl, "exp": exp, "lead": lead, "army": army,
		"hero": [hero.x, hero.y], "done": done.keys(), "pos": pos, "visited": visited.keys(), "v": 2}))

func load_game() -> bool:
	if not has_save():
		return false
	var j = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if typeof(j) != TYPE_DICTIONARY:
		return false
	land = int(j.get("land", 0)); gold = int(j.get("gold", 400)); lvl = int(j.get("lvl", 1)); exp = int(j.get("exp", 0))
	lead = int(j.get("lead", 150))
	army = []
	for a in j.get("army", []):
		army.append([str(a[0]), int(a[1])])
	var h: Array = j.get("hero", [-1, -1]); hero = Vector2i(int(h[0]), int(h[1]))
	done = {}
	for k in j.get("done", []):
		done[str(k)] = true
	if int(j.get("v", 1)) < 2:
		done = {}; hero = Vector2i(-1, -1)   # старий формат ключів
	pos = {}
	var pd: Dictionary = j.get("pos", {})
	for k in pd: pos[int(k)] = [int(pd[k][0]), int(pd[k][1])]
	visited = {0: true}
	for k in j.get("visited", []): visited[int(k)] = true
	from_land = -1
	started = true
	return true

func reg() -> Dictionary:
	return Db.REGS[land]
