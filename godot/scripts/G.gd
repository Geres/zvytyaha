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
var done := {}                # ключ -> час гри (секунди), коли ворога знищено чи предмет підібрано
var play_t := 0.0             # загальний час гри в секундах (іде, лише поки гра запущена)
# через скільки секунд часу гри об'єкт з'являється знову (0 — ніколи)
const RESPAWN := {"foe": 15 * 60, "chest": 30 * 60, "flag": 30 * 60, "guard": 0, "art": 0}
# квестові загони: земля -> [{key, g або st, cell, resp, active, name}], заповнюватиме система квестів
var quest_spawns := {}

func clear(key: String) -> void:
	done[key] = play_t

func time_left(key: String, resp: int) -> int:
	if not done.has(key) or resp <= 0: return -1
	return maxi(0, int(resp - (play_t - float(done[key]))))

func clock_str(t: float) -> String:
	var s := int(t)
	return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60] if s >= 3600 else "%d:%02d" % [s / 60, s % 60]

# зареєструвати квестовий загін (для майбутніх квестів): з'являється на карті, поки active, і відроджується через resp секунд
func add_quest_spawn(land_i: int, data: Dictionary) -> void:
	if not quest_spawns.has(land_i): quest_spawns[land_i] = []
	for q in quest_spawns[land_i]:
		if q.key == data.key: return
	var d := {"active": true, "resp": 0, "name": "Квестовий загін"}
	d.merge(data, true)
	quest_spawns[land_i].append(d)

func set_quest_active(key: String, on: bool) -> void:
	for l in quest_spawns:
		for q in quest_spawns[l]:
			if q.key == key: q.active = on
var started := false
var pos := {}                 # земля -> [x, y] останнє місце героя
var visited := {0: true}
var from_land := -1
var ux := {}                  # тип -> досвід загону (ранг зберігається назавжди)
var gar := {}                 # земля -> [[тип, кількість], ...] гарнізон замку, до 5 загонів
const RANKS := [["Новобранці", 0], ["Бійці", 150], ["Ветерани", 400], ["Еліта", 900], ["Чемпіони", 1800], ["Герої", 3200],
	["Майстри", 5200], ["Лорди війни", 8000], ["Безсмертні", 12000], ["Легенди", 18000]]
const ROM := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

func rank_of(t: String) -> int:
	var x: int = ux.get(t, 0); var r := 0
	for i in RANKS.size():
		if x >= RANKS[i][1]: r = i
	return r

func rank_bonus(r: int) -> String:
	return "без бонусів" if r == 0 else "атака +%d, захист +%d, шкода +%d%%" % [r, r, 5 * r]

func train_cost(t: String, n: int) -> int:
	return maxi(60, int(round(n * int(Db.U[t].price) * 0.25)))

func ranks() -> Dictionary:
	var d := {}
	for t in ux: d[t] = rank_of(t)
	return d

# досвід загонам за перемогу; повертає назви тих, хто отримав новий ранг
func give_ux(types: Array, v: int) -> Array:
	var up := []
	for t in types:
		var r0 := rank_of(t)
		ux[t] = int(ux.get(t, 0)) + v
		if rank_of(t) > r0: up.append("%s — ранг %s «%s»" % [Db.U[t].n, ROM[rank_of(t)], RANKS[rank_of(t)][0]])
	return up

func new_game() -> void:
	land = 0; gold = 400; lvl = 1; exp = 0; lead = 150
	army = []
	for t in Db.START_ARMY:
		army.append([t, int(Db.START_ARMY[t])])
	hero = Vector2i(-1, -1); done = {}; play_t = 0.0; quest_spawns = {}; started = true; pos = {}; visited = {0: true}; from_land = -1; ux = {}; gar = {}; bag = []; eq = {}; alv = {}; found = {}
	save()

func exp_next() -> int:
	return 300 * lvl * lvl

const LVL_LEAD := 120   # нагорода за рівень (утричі більша)

func add_exp(v: int) -> String:
	exp += v
	var msg := ""
	while exp >= exp_next():
		exp -= exp_next(); lvl += 1; lead += LVL_LEAD
		msg += " Новий рівень %d! Лідерство +%d." % [lvl, LVL_LEAD]
	return msg

func has_save() -> bool:
	return FileAccess.file_exists(SAVE)

func save() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"land": land, "gold": gold, "lvl": lvl, "exp": exp, "lead": lead, "army": army,
		"hero": [hero.x, hero.y], "done": done, "play_t": play_t, "quests": quest_spawns, "pos": pos, "visited": visited.keys(), "ux": ux, "gar": gar, "bag": bag, "eq": eq, "alv": alv, "found": found.keys(), "v": 2}))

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
	play_t = float(j.get("play_t", 0.0))
	done = {}
	var dd = j.get("done", [])
	if dd is Array:
		for k in dd: done[str(k)] = play_t      # старе збереження: відлік починається зараз
	else:
		for k in dd: done[str(k)] = float(dd[k])
	quest_spawns = {}
	var qd: Dictionary = j.get("quests", {})
	for k in qd:
		var arr: Array = qd[k]
		for q in arr:
			q.resp = int(q.get("resp", 0))
			if q.has("st"):
				var st2 := []
				for a in q.st: st2.append([str(a[0]), int(a[1])])
				q.st = st2
		quest_spawns[int(k)] = arr
	if int(j.get("v", 1)) < 2:
		done = {}; hero = Vector2i(-1, -1)   # старий формат ключів
	pos = {}
	var pd: Dictionary = j.get("pos", {})
	for k in pd: pos[int(k)] = [int(pd[k][0]), int(pd[k][1])]
	visited = {0: true}
	for k in j.get("visited", []): visited[int(k)] = true
	from_land = -1
	ux = {}
	var ud: Dictionary = j.get("ux", {})
	for k in ud: ux[str(k)] = int(ud[k])
	gar = {}
	var gd: Dictionary = j.get("gar", {})
	for k in gd:
		var arr := []
		for a in gd[k]: arr.append([str(a[0]), int(a[1])])
		gar[int(k)] = arr
	bag = []
	for x in j.get("bag", []):
		if Db.ITEMS.items.has(str(x)): bag.append(str(x))
	eq = {}
	var ed: Dictionary = j.get("eq", {})
	for k in ed:
		if Db.ITEMS.items.has(str(ed[k])): eq[str(k)] = str(ed[k])
	alv = {}
	var ad: Dictionary = j.get("alv", {})
	for k in ad: alv[str(k)] = int(ad[k])
	found = {}
	for x in j.get("found", []): found[str(x)] = true
	started = true
	return true

func reg() -> Dictionary:
	return Db.REGS[land]

# ---------- спорядження героя ----------
var bag: Array = []           # id предметів у сумці
var eq := {}                  # слот -> id
var alv := {}                 # id -> рівень покращення 1..5
var found := {}               # id -> true, уже знайдені
const AMAX := 5

func item(id: String) -> Dictionary:
	return Db.ITEMS.items[id]

func lv_of(id: String) -> int:
	return clampi(int(alv.get(id, 1)), 1, AMAX)

func fx_of(id: String) -> Dictionary:
	var m := 1.0 + 0.25 * (lv_of(id) - 1)
	var out := {}
	var fx: Dictionary = item(id).fx
	for k in fx:
		var v: float = float(fx[k])
		if k == "drain" or v < 0: out[k] = v
		elif absf(v) >= 1.0: out[k] = roundf(v * m)
		else: out[k] = roundf(v * m * 100.0) / 100.0
	return out

const FXN := {"int": "інтелект +%s", "atk": "атака %s", "def": "захист %s", "lead": "лідерство +%s", "mana": "мана +%s", "spell": "сила заклинань +%s%%",
	"gold": "золото +%s%%", "shots": "стрільцям +%s пострілів", "rng": "шкода стрільців +%s%%", "spd": "швидкість військ +%s", "drain": "вампіризм лікує на всю шкоду",
	"xp": "досвід героя +%s%%", "crit": "шанс критичного удару +%s%%",
	"hhp": "здоров’я героя +%s", "hatk": "атака героя +%s", "hdef": "захист героя +%s", "hdmg": "шкода героя +%s%%", "hspd": "швидкість героя +%s"}

func ds_of(id: String) -> String:
	var parts := []
	var fx := fx_of(id)
	for k in fx:
		var v: float = fx[k]
		var t: String = FXN.get(k, k + " %s")
		if k == "drain": parts.append(t)
		elif k in ["spell", "gold", "rng", "xp", "crit", "hdmg"]: parts.append(t % str(roundi(v * 100)))
		elif k in ["atk", "def"]: parts.append(t % (("+" if v > 0 else "") + str(int(v))))
		else: parts.append(t % str(int(v)))
	return ", ".join(parts)

func bonus() -> Dictionary:
	var b := {"int": 0.0, "atk": 0.0, "def": 0.0, "lead": 0.0, "mana": 0.0, "spell": 0.0, "drain": 0.0, "spd": 0.0, "shots": 0.0, "rng": 0.0, "gold": 0.0, "xp": 0.0, "crit": 0.0, "hhp": 0.0, "hatk": 0.0, "hdef": 0.0, "hdmg": 0.0, "hspd": 0.0}
	for sl in eq:
		var id: String = eq[sl]
		if id == "": continue
		var fx := fx_of(id)
		for k in fx: b[k] = float(b.get(k, 0.0)) + float(fx[k])
	return b

func lead_total() -> int:
	return lead + int(bonus().lead)

func price_of(id: String) -> int:
	return int(Db.ITEMS.rar[int(item(id).tier)].p) * lv_of(id)

func give_item(id: String) -> void:
	bag.append(id); found[id] = true

# випадковий предмет для землі рівня t (0..10): чим далі, тим рідкісніший
func roll_item(t: int, rng: RandomNumberGenerator) -> String:
	var r := rng.randf()
	var p3 := minf(0.6, 0.05 + 0.1 * t); var p1 := maxf(0.0, 0.8 - 0.15 * t)
	var tier := 3 if r < p3 else (1 if r < p3 + p1 else 2)
	var pool: Array = Db.GEN[tier].filter(func(x): return not found.has(x))
	if pool.is_empty(): pool = Db.GEN[tier]
	return pool[rng.randi() % pool.size()]

# особисті характеристики героя як бойового юніта (рівень ×3 + спорядження)
func hero_unit_stats() -> Dictionary:
	var b := bonus()
	var m := 1.0 + float(b.hdmg)
	return {"hp": 3 * (150 + 40 * lvl) + int(b.hhp), "a": 3 * (8 + lvl) + int(b.hatk), "d": 3 * (8 + lvl) + int(b.hdef),
		"dmg": [roundi(3 * (12 + 3 * lvl) * m), roundi(3 * (18 + 4 * lvl) * m)], "sp": 4 + int(b.hspd)}
