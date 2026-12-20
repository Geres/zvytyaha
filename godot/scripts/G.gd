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
	hero = Vector2i(-1, -1); done = {}; play_t = 0.0; quest_spawns = {}; started = true; pos = {}; visited = {0: true}; from_land = -1; ux = {}; gar = {}; bag = []; eq = {}; alv = {}; found = {}; sk = {}; sp = SPL; hsp = 1; quests = {}; qn = 0; bld_t = {}; shops = {}; blessing = 0; well_mana = 0
	save()

func exp_next() -> int:
	return 300 * lvl * lvl

const LVL_LEAD := 120   # нагорода за рівень (утричі більша)

func add_exp(v: int) -> String:
	exp += v
	var msg := ""
	while exp >= exp_next():
		exp -= exp_next(); lvl += 1; lead += LVL_LEAD; sp += SPL; hsp += 1
		msg += " Новий рівень %d! Лідерство +%d, +%d очки навичок, +1 очко героя." % [lvl, LVL_LEAD, SPL]
	return msg

func has_save() -> bool:
	return FileAccess.file_exists(SAVE)

func save() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"land": land, "gold": gold, "lvl": lvl, "exp": exp, "lead": lead, "army": army,
		"hero": [hero.x, hero.y], "done": done, "play_t": play_t, "quests": quest_spawns, "pos": pos, "visited": visited.keys(), "ux": ux, "gar": gar, "bag": bag, "eq": eq, "alv": alv, "found": found.keys(), "sk": sk, "sp": sp, "hsp": hsp, "qlist": quests, "qn": qn, "bld_t": bld_t, "shops": shops, "blessing": blessing, "well_mana": well_mana, "v": 2}))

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
	sk = {}
	var skd: Dictionary = j.get("sk", {})
	for k in skd: sk[str(k)] = int(skd[k])
	sp = int(j.get("sp", SPL * lvl)); hsp = int(j.get("hsp", lvl))
	quests = j.get("qlist", {}); qn = int(j.get("qn", 0)); bld_t = j.get("bld_t", {})
	for qk in quests:
		var q: Dictionary = quests[qk]
		q.land = int(q.land); q.need = int(q.need); q.prog = int(q.prog)
		for rk in ["gold", "exp", "lead"]:
			if q.reward.has(rk): q.reward[rk] = int(q.reward[rk])
	shops = {}
	var shd: Dictionary = j.get("shops", {})
	for k in shd:
		var sh: Dictionary = shd[k]
		var un := []
		for a in sh.get("units", []): un.append([str(a[0]), int(a[1])])
		shops[int(k)] = {"t": float(sh.get("t", 0)), "arts": sh.get("arts", []), "units": un}
	blessing = int(j.get("blessing", 0)); well_mana = int(j.get("well_mana", 0))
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
	return lead + int(bonus().lead) + 30 * skr("lead")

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
	var m := 1.0 + float(b.hdmg) + 0.12 * skr("hblade")
	var hp := roundi((3 * (150 + 40 * lvl) + int(b.hhp)) * (1.0 + 0.15 * skr("hvit")))
	return {"hp": hp, "a": 3 * (8 + lvl) + int(b.hatk) + 4 * skr("hstr"), "d": 3 * (8 + lvl) + int(b.hdef) + 4 * skr("harm"),
		"dmg": [roundi(3 * (12 + 3 * lvl) * m), roundi(3 * (18 + 4 * lvl) * m)], "sp": 4 + int(b.hspd) + skr("hswift")}

# ---------- навички героя (дерево) ----------
var sk := {}        # id -> ранг
var sp := 3         # очки навичок (3 гілки армії), +3 за рівень
var hsp := 1        # окремі очки гілки «Герой», +1 за рівень
const SPL := 3
const BR := [["Сила", "#c2283a", "Військова справа: атака, захист і бій"], ["Дух", "#2f8f4a", "Командування: лідерство, золото й бойовий дух"],
	["Магія", "#2f5fd0", "Чарівництво: мана, сила й нові заклинання"], ["Герой", "#d8a030", "Особисто герой: здоров’я, сила й бойові прийоми. Має власні очки."]]
# b — гілка, p — [рядок, стовпець], ic — іконка game-icons, req — що треба вивчити раніше
const SK := [
	{"id": "atk", "b": 0, "p": [0, 0], "ic": "broadsword", "n": "Напад", "max": 3},
	{"id": "tact", "b": 0, "p": [0, 1], "ic": "hourglass", "n": "Тактика", "max": 2},
	{"id": "def", "b": 0, "p": [0, 2], "ic": "edged-shield", "n": "Стійкість", "max": 3},
	{"id": "archery", "b": 0, "p": [1, 0], "ic": "bullseye", "n": "Лучництво", "max": 3, "req": [["atk", 1]]},
	{"id": "fist", "b": 0, "p": [1, 1], "ic": "mailed-fist", "n": "Залізний кулак", "max": 3, "req": [["atk", 2]]},
	{"id": "ctr", "b": 0, "p": [1, 2], "ic": "crossed-axes", "n": "Контрудар", "max": 2, "req": [["def", 2]]},
	{"id": "sniper", "b": 0, "p": [2, 0], "ic": "arrow-cluster", "n": "Снайпер", "max": 2, "req": [["archery", 2]]},
	{"id": "gen", "b": 0, "p": [2, 1], "ic": "crown", "n": "Полководець", "max": 1, "req": [["fist", 2], ["ctr", 1]]},
	{"id": "wall", "b": 0, "p": [2, 2], "ic": "castle", "n": "Залізна стіна", "max": 3, "req": [["def", 3]]},
	{"id": "lead", "b": 1, "p": [0, 0], "ic": "rally-the-troops", "n": "Лідерство", "max": 3},
	{"id": "legion", "b": 1, "p": [0, 1], "ic": "knight-banner", "n": "Розширена армія", "max": 2},
	{"id": "trade", "b": 1, "p": [0, 2], "ic": "coins", "n": "Торгівля", "max": 3},
	{"id": "aid", "b": 1, "p": [1, 0], "ic": "health-increase", "n": "Перша допомога", "max": 3, "req": [["lead", 1]]},
	{"id": "insp", "b": 1, "p": [1, 1], "ic": "sun", "n": "Натхнення", "max": 2, "req": [["lead", 2]]},
	{"id": "loot", "b": 1, "p": [1, 2], "ic": "coins-pile", "n": "Шукач скарбів", "max": 2, "req": [["trade", 1]]},
	{"id": "necro", "b": 1, "p": [2, 0], "ic": "crowned-skull", "n": "Некромантія", "max": 3, "req": [["aid", 2]]},
	{"id": "fame", "b": 1, "p": [2, 1], "ic": "laurels", "n": "Слава", "max": 1, "req": [["insp", 1], ["loot", 1]]},
	{"id": "tax", "b": 1, "p": [2, 2], "ic": "crown-coin", "n": "Податки", "max": 3, "req": [["loot", 1]]},
	{"id": "wis", "b": 2, "p": [0, 0], "ic": "spell-book", "n": "Мудрість", "max": 3},
	{"id": "source", "b": 2, "p": [0, 1], "ic": "crystal-ball", "n": "Джерело сили", "max": 3},
	{"id": "pow", "b": 2, "p": [0, 2], "ic": "heavy-lightning", "n": "Сила чар", "max": 3},
	{"id": "med", "b": 2, "p": [1, 0], "ic": "all-seeing-eye", "n": "Медитація", "max": 3, "req": [["wis", 1]]},
	{"id": "time", "b": 2, "p": [1, 1], "ic": "empty-hourglass", "n": "Магія часу", "max": 1, "req": [["pow", 2]]},
	{"id": "fire", "b": 2, "p": [1, 2], "ic": "fire", "n": "Вогняна магія", "max": 1, "req": [["pow", 1]]},
	{"id": "bloodmag", "b": 2, "p": [2, 0], "ic": "heart-drop", "n": "Магія крові", "max": 1, "req": [["med", 2]]},
	{"id": "arch", "b": 2, "p": [2, 1], "ic": "wizard-staff", "n": "Архімаг", "max": 1, "req": [["med", 2], ["fire", 1]]},
	{"id": "armag", "b": 2, "p": [2, 2], "ic": "crowned-explosion", "n": "Армагеддон", "max": 1, "req": [["pow", 3], ["fire", 1]]},
	{"id": "mind", "b": 2, "p": [3, 0], "ic": "brain", "n": "Ясний розум", "max": 3, "req": [["wis", 2]]},
	{"id": "genius", "b": 2, "p": [3, 1], "ic": "philosopher-bust", "n": "Геній", "max": 1, "req": [["mind", 2], ["arch", 1]]},
	{"id": "focus", "b": 2, "p": [3, 2], "ic": "concentration-orb", "n": "Зосередження", "max": 2, "req": [["pow", 2]]},
	{"id": "hvit", "b": 3, "p": [0, 0], "ic": "heart-plus", "n": "Міцність", "max": 3},
	{"id": "hstr", "b": 3, "p": [0, 1], "ic": "biceps", "n": "Могуть", "max": 3},
	{"id": "harm", "b": 3, "p": [0, 2], "ic": "breastplate", "n": "Загартованість", "max": 3},
	{"id": "hregen", "b": 3, "p": [1, 0], "ic": "health-potion", "n": "Відновлення", "max": 2, "req": [["hvit", 2]]},
	{"id": "hblade", "b": 3, "p": [1, 1], "ic": "rune-sword", "n": "Майстер клинка", "max": 3, "req": [["hstr", 1]]},
	{"id": "hswift", "b": 3, "p": [1, 2], "ic": "sprint", "n": "Прудкість", "max": 2, "req": [["harm", 1]]},
	{"id": "hlife", "b": 3, "p": [2, 0], "ic": "ankh", "n": "Друге дихання", "max": 1, "req": [["hregen", 1]]},
	{"id": "hcrit", "b": 3, "p": [2, 1], "ic": "decapitation", "n": "Смертельний удар", "max": 3, "req": [["hblade", 2]]},
	{"id": "hduel", "b": 3, "p": [2, 2], "ic": "crossed-swords", "n": "Дуелянт", "max": 1, "req": [["hcrit", 1], ["hswift", 1]]},
]

func skr(id: String) -> int:
	return int(sk.get(id, 0))

func sk_def(id: String) -> Dictionary:
	for x in SK:
		if x.id == id: return x
	return {}

func sk_ds(id: String, r: int) -> String:
	match id:
		"atk": return "+%d до атаки всіх військ" % r
		"tact": return "+%d до ініціативи всіх військ" % r
		"def": return "+%d до захисту всіх військ" % r
		"archery": return "стрільці завдають +%d%% шкоди" % (10 * r)
		"fist": return "ближній бій +%d%% шкоди" % (10 * r)
		"ctr": return "відповіді на удари +%d%% шкоди" % (25 * r)
		"sniper": return "стрільці: +%d постр., без штрафу за відстань" % r
		"gen": return "+1 до швидкості й ініціативи всіх військ"
		"wall": return "війська отримують на %d%% менше шкоди" % (5 * r)
		"lead": return "+%d лідерства" % (30 * r)
		"legion": return "+%d загін в армії (%d замість 5)" % [r, 5 + r]
		"trade": return "найм військ дешевший на %d%%" % (10 * r)
		"aid": return "після перемоги повертається %d%% полеглих" % (15 * r)
		"insp": return "низький дух більше не знижує шкоду" if r < 2 else "низький дух не шкодить, +1 до духу всіх загонів"
		"loot": return "+%d%% золота, трофеї частіше на %d%%" % [15 * r, 10 * r]
		"necro": return "після перемоги %d%% убитих ворогів встають кістяними снайперами — особливим загоном лише героя: б’ють з лука без штрафу за відстань і не впливають на бойовий дух" % (4 * r)
		"fame": return "+50% досвіду за перемоги"
		"tax": return "при переході в іншу землю +%d×(рівень землі) золота" % (40 * r)
		"wis": return "+%d до запасу мани, +%d інтелекту" % [5 * r, r]
		"source": return "+%d мани на початку кожного бою" % (3 * r)
		"pow": return "заклинання сильніші на %d%%" % (15 * r)
		"med": return "+%d до запасу мани" % (5 * r)
		"time": return "нове заклинання «Уповільнення»: −2 до швидкості ворога"
		"fire": return "нове заклинання «Вогняна куля»: шкода цілі та всім ворогам поруч"
		"bloodmag": return "нове заклинання «Кривава жага»: загін п’є кров до кінця бою"
		"arch": return "два заклинання за раунд замість одного"
		"armag": return "нове заклинання «Армагеддон»: шкода всім ворогам на полі"
		"mind": return "+%d інтелекту" % (2 * r)
		"genius": return "+5 інтелекту, усі заклинання на 1 ману дешевші"
		"focus": return "+%d мани на початку кожного раунду бою" % r
		"hvit": return "здоров’я героя +%d%%" % (15 * r)
		"hstr": return "атака героя +%d" % (4 * r)
		"harm": return "захист героя +%d" % (4 * r)
		"hregen": return "на початку свого ходу герой відновлює %d%% здоров’я" % (10 * r)
		"hblade": return "шкода героя +%d%%" % (12 * r)
		"hswift": return "швидкість героя +%d" % r
		"hlife": return "раз за бій герой не гине від смертельного удару, а лишається з 30% здоров’я"
		"hcrit": return "%d%% шанс, що удар героя буде критичним (×2)" % (10 * r)
		"hduel": return "вороги не відповідають на удари героя"
	return ""

func sk_req_ok(x: Dictionary) -> bool:
	for rq in x.get("req", []):
		if skr(rq[0]) < int(rq[1]): return false
	return true

func sk_learn(id: String) -> bool:
	var x := sk_def(id)
	if x.is_empty() or skr(id) >= int(x.max) or not sk_req_ok(x): return false
	var hero_b := int(x.b) == 3
	if hero_b:
		if hsp < 1: return false
		hsp -= 1
	else:
		if sp < 1: return false
		sp -= 1
	sk[id] = skr(id) + 1
	return true

func max_stacks() -> int:
	return mini(5 + skr("legion"), Db.SLOT.size())

func hero_int() -> int:
	return 2 + lvl + int(bonus().int) + skr("wis") + 2 * skr("mind") + 5 * skr("genius")

func mana_max() -> int:
	return 20 + 4 * (lvl - 1) + 2 * hero_int() + int(bonus().mana) + 5 * skr("wis") + 5 * skr("med")

# усі бойові бонуси пригоди: спорядження + навички
func battle_bonus() -> Dictionary:
	var b := bonus()
	b.atk += skr("atk"); b.def += skr("def"); b.spd += skr("gen"); b.init = skr("tact") + skr("gen")
	b.rng += 0.1 * skr("archery"); b.melee = 0.1 * skr("fist"); b.ctr = 0.25 * skr("ctr")
	b.shots += skr("sniper"); b.nodist = skr("sniper") > 0; b.wall = 0.05 * skr("wall")
	b.insp = skr("insp"); b.spell += 0.15 * skr("pow"); b.focus = skr("focus"); b.two = skr("arch") > 0; b.disc = skr("genius")
	b.start_mana = 3 * skr("source")
	var locked := []
	for pair in [["slow", "time"], ["fire", "fire"], ["vamp", "bloodmag"], ["armag", "armag"]]:
		if skr(pair[1]) == 0: locked.append(pair[0])
	b.locked = locked
	if blessing > 0: b.atk += 2; b.def += 2
	b.start_mana = float(b.get("start_mana", 0)) + well_mana
	b.hregen = 0.1 * skr("hregen"); b.hlife = skr("hlife") > 0; b.hcrit = 0.1 * skr("hcrit"); b.hduel = skr("hduel") > 0
	return b

# ---------- квести, крамниці, будівлі ----------
var quests := {}        # id -> {land, giver: [x,y], gname, type, title, desc, need, prog, target, reward, state: active|ready|done}
var qn := 0             # лічильник квестів
var bld_t := {}         # ключ будівлі -> час гри останнього використання (дохід, колодязь, нові квести)
var shops := {}         # земля -> {t, arts: [id], units: [[тип, запас]]}
var blessing := 0       # благословення на наступний бій
var well_mana := 0      # мана від колодязя на наступний бій

func quest_for_giver(land_i: int, cell: Vector2i) -> Dictionary:
	for id in quests:
		var q: Dictionary = quests[id]
		if int(q.land) == land_i and Vector2i(int(q.giver[0]), int(q.giver[1])) == cell and q.state != "done": return q
	return {}

func active_quests() -> Array:
	var out := []
	for id in quests:
		if quests[id].state in ["active", "ready"]: out.append(quests[id])
	return out

func quest_progress(type: String, land_i: int, key := "") -> Array:
	# повертає квести, що стали виконаними
	var done_now := []
	for id in quests:
		var q: Dictionary = quests[id]
		if q.state != "active" or int(q.land) != land_i: continue
		var hit := false
		match q.type:
			"kills": hit = type == "kill"
			"chests": hit = type == "chest"
			"flags": hit = type == "flag"
			"guard": hit = type == "guard"
			"hunt", "treasure": hit = key != "" and key == str(q.get("target", ""))
		if hit:
			q.prog = int(q.prog) + 1
			if int(q.prog) >= int(q.need):
				q.state = "ready"; done_now.append(q)
	return done_now
