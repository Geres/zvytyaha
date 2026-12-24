extends Node
## Стан пригоди: герой, армія, золото, що вже зроблено на карті. Зберігається у user://save.json.

const SAVE := "user://zvytyaha_save.json"
const SLOTS := ["user://zvytyaha_save.json", "user://zvytyaha_save2.json", "user://zvytyaha_save3.json", "user://zvytyaha_auto.json", "user://zvytyaha_rogue.json"]
const ROGUE_SLOT := 4   # окрема кампанія «Рогалик» (не показується серед слотів пригоди)
var mode := ""          # "" — пригода, "rogue" — кампанія-рогалик
var rg := {}            # кампанія-рогалик: Іскри, вивчені бонуси стели, рекорди
var slot := 0                 # 0..2 — ручні слоти, 3 — автозбереження
var diff := 1                 # складність 0 легка, 1 звичайна, 2 важка
var hclass := "warrior"       # клас героя
var hero_id := "ratybor"      # обраний герой
var arena := 0                # найкращий пройдений рівень арени
var trials := {}              # пройдені випробування
var cargo := {}               # товари: id -> кількість
var pet := {}                 # тварина-компаньйон {t, lvl, xp}
var gift_day := ""            # день останнього святкового подарунка
var relics := {}              # зібрані реліквії: id -> true; уламки: "frag:id" -> к-сть
var fatigue := 0.0            # втома армії
var towns := {}               # рівень розвитку сіл: земля -> 0..5
var wagon: Array = []         # обоз: запасні загони
var presets := {}             # збережені склади армії
var camp := 1                 # кампанія (1 — Королівство, 2 — Північ)
var cmd := {}                 # командири: супутник -> тип загону
var horse := 0                # рівень скакуна героя
var lore := {}                # знайдені легенди
var prestige := ""            # престижний клас (з 20 рівня)
var marks := {}               # маркери на карті: земля -> масив [x, y]
var tourney_t := 0.0          # коли відкриється наступний турнір
var res := {}                 # ремесло: ore — руда, herb — трави, hide — шкури
var formation := {}           # збережена розстановка загонів: тип -> [стовпець, рядок]
var path := ""                # обраний шлях: light / dark
var ftemplates := []          # 3 шаблони розстановки
var cards := {}               # колекційні карти загонів: тип -> true
var tbuild := {}              # споруди поселень: земля -> [tavern, market, watch]
var tb_t := 0.0
var engines := {}             # куплені облогові машини
var diary := []              # щоденник героя: [час гри, земля, запис]
var raid_t := 0.0             # коли вороги наступного разу підуть на ваш замок
var titles := []              # здобуті титули
var cquests := {}             # квести супутників: супутник -> стан
var wboss_t := 0.0            # коли з'явиться мандрівний бос
var tut := {}                 # показані підказки навчання
var captured := {}            # ключ будівлі -> true, захоплено суперником
var book := {}                # заклинання, вивчені із сувоїв
var story := 0                # етап сюжету
var won := false
var stats := {"wins": 0, "kills": 0}
var comps: Array = []         # супутники
var wife := ""                # дружина
var kids := 0
var kid_t := 0.0
var spirit := 0               # рівень Шкатулки ярості (0 — немає)
var spirit_xp := 0
var ship := false
var ngp := 0                  # Нова гра+
var medals := {}              # досягнення
var seen := {}                # бестіарій
var event := {}               # поточна подія {id, until}
var forts := {}               # захоплені фортеці
var build := {}               # будівлі власного замку: id -> рівень
var build_t := 0.0
var karma := 0                # добрі (+) і жорстокі (−) вчинки
var fogs := {}                # туман війни: земля -> рядок 0/1
var ending := ""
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
## рівні загону 1–10 (досвід на тип загону); на 10-му — еволюція
const RANKS := [["Новобранці", 0], ["Бійці", 80], ["Ветерани", 200], ["Еліта", 400], ["Чемпіони", 700], ["Герої", 1100],
	["Майстри", 1600], ["Лорди війни", 2300], ["Безсмертні", 3200], ["Легенди", 4400]]
const ROM := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

## досвід, потрібний для рангу i (у кампанії-рогалику — учетверо менше)
func rank_need(i: int) -> int:
	return int(RANKS[i][1]) / (4 if mode == "rogue" else 1)

func rank_of(t: String) -> int:
	var x: int = ux.get(t, 0); var r := 0
	for i in RANKS.size():
		if x >= rank_need(i): r = i
	return r

func rank_bonus(r: int) -> String:
	return "без бонусів" if r == 0 else "атака +%d, захист +%d, шкода +%d%%" % [r, r, 5 * r]

func train_cost(t: String, n: int) -> int:
	return maxi(60, int(round(n * int(Db.U[t].price) * 0.25)))

# ---------- еволюція загонів: Базовий → Просунутий ★ → Елітний ★★ → Легендарний ★★★ (безкоштовно) ----------
const EVO_N := ["Базові", "Просунуті", "Елітні", "Легендарні"]
func can_evolve(t: String) -> bool:
	return Db.U.has(t) and Db.U[t].has("evo") and rank_of(t) >= RANKS.size() - 1

## еволюційні стадії, до яких гравець уже дійшов: їх можна наймати на Ринку й у замку
func evo_unlocked() -> Array:
	var out := []
	var add := func(t: String):
		if Db.U.has(t) and int(Db.U[t].get("stage", 0)) > 0 and int(Db.U[t].get("price", 0)) > 0 and not out.has(t): out.append(t)
	for t in ux: add.call(str(t))
	for a in army: add.call(str(a[0]))
	for l in gar: for a in gar[l]: add.call(str(a[0]))
	return out

func evo_cost(t: String, n: int) -> int:
	var root: String = str(Db.U[t].get("root", t))
	var st := int(Db.U[t].get("stage", 0))
	return maxi(100, int(Db.U[root].price) * n * (1 if st == 0 else 2))

## перетворити загон армії на наступну стадію; повертає повідомлення або "" якщо не можна
func evolve(i: int) -> String:
	if i < 0 or i >= army.size(): return ""
	var t: String = army[i][0]; var n: int = army[i][1]
	if not can_evolve(t): return ""
	var nt: String = Db.U[t].evo
	if not ux.has(nt): ux[nt] = 0   # стадію відкрито — її можна наймати
	# якщо такий загін уже є — об'єднуємо
	for j in army.size():
		if j != i and army[j][0] == nt:
			army[j][1] = int(army[j][1]) + n; army.remove_at(i)
			return "Еволюція! %s стали «%s» і приєдналися до свого загону." % [Db.U[t].n, Db.U[nt].n]
	army[i] = [nt, n]
	var ul := str(Db.U[nt].get("ult2" if int(Db.U[nt].get("stage", 0)) == 3 else "ult", ""))
	return "Еволюція! %s стали «%s»%s" % [Db.U[t].n, Db.U[nt].n, (". Нова ультимативна навичка: %s!" % Db.ABL[ul][0]) if ul != "" and Db.ABL.has(ul) else "!"]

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
	land = 0; gold = 400; lvl = 1; exp = 0; lead = 150; mode = ""; rg = {}
	army = []
	for t in Db.START_ARMY:
		army.append([t, int(Db.START_ARMY[t])])
	hero = Vector2i(-1, -1); done = {}; play_t = 0.0; quest_spawns = {}; started = true; pos = {}; visited = {0: true}; from_land = -1; ux = {}; gar = {}; bag = []; eq = {}; alv = {}; found = {}; sk = {}; sp = SPL; hsp = 1; quests = {}; qn = 0; bld_t = {}; shops = {}; blessing = 0; well_mana = 0
	tut = {}; captured = {}; book = {}; story = 0; won = false; stats = {"wins": 0, "kills": 0}
	comps = []; pet = {}; wife = ""; kids = 0; relics = {}; fatigue = 0.0; towns = {}; wagon = []; presets = {}; camp = 1; cmd = {}; horse = 0; lore = {}; prestige = ""; marks = {}; tourney_t = 0.0; raid_t = 0.0; diary = []; engines = {}; tbuild = {}; tb_t = 0.0; cards = {}; ftemplates = []; path = ""; formation = {}; res = {}; titles = []; cquests = {}; kid_t = 0.0; spirit = 0; spirit_xp = 0; ship = false; ngp = 0; medals = {}; title_on = ""; ench = {}; prod = {}; prod_t = 0.0; vet = {}; vet_n = {}; seen = {}; event = {}; forts = {}; build = {}; build_t = 0.0; karma = 0; ending = ""; fogs = {}
	apply_class()
	save()

func exp_next() -> int:
	# у кампанії-рогалику рівні даються вчетверо швидше
	return (75 if mode == "rogue" else 300) * lvl * lvl

const LVL_LEAD := 120   # нагорода за рівень (утричі більша)

func add_exp(v: int) -> String:
	exp += v
	var msg := ""
	while exp >= exp_next():
		exp -= exp_next(); lvl += 1; lead += LVL_LEAD; sp += SPL; hsp += 1
		msg += " Новий рівень %d! Лідерство +%d, +%d очки навичок, +1 очко героя." % [lvl, LVL_LEAD, SPL]
	return msg

func has_save() -> bool:
	for i in 4:
		if FileAccess.file_exists(SLOTS[i]): return true
	return false

## найсвіжіший слот збереження
func latest_slot() -> int:
	var best := -1; var bt := -1
	for i in 4:
		if FileAccess.file_exists(SLOTS[i]):
			var t := FileAccess.get_modified_time(SLOTS[i])
			if t > bt: bt = t; best = i
	return best

func slot_info(i: int) -> String:
	if not FileAccess.file_exists(SLOTS[i]): return ""
	var j = JSON.parse_string(FileAccess.get_file_as_string(SLOTS[i]))
	if typeof(j) != TYPE_DICTIONARY: return ""
	var rn := ""
	var li := int(j.get("land", 0))
	if li >= 0 and li < Db.REGS.size(): rn = str(Db.REGS[li].name)
	var dt := Time.get_datetime_dict_from_unix_time(FileAccess.get_modified_time(SLOTS[i]) + int(Time.get_time_zone_from_system().bias) * 60)
	return "%s, рівень %d · %s · %s · %02d.%02d %02d:%02d" % [CLASSES.get(str(j.get("hclass", "warrior")), CLASSES.warrior).n, int(j.get("lvl", 1)), rn, clock_str(float(j.get("play_t", 0))), dt.day, dt.month, dt.hour, dt.minute]

func autosave() -> void:
	if mode == "rogue": save(); return
	var s0 := slot; slot = 3; save(); slot = s0

func save() -> void:
	var f := FileAccess.open(SLOTS[slot], FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"land": land, "gold": gold, "lvl": lvl, "exp": exp, "lead": lead, "army": army,
		"hero": [hero.x, hero.y], "done": done, "play_t": play_t, "quests": quest_spawns, "pos": pos, "visited": visited.keys(), "ux": ux, "gar": gar, "bag": bag, "eq": eq, "alv": alv, "found": found.keys(), "sk": sk, "sp": sp, "hsp": hsp, "qlist": quests, "qn": qn, "bld_t": bld_t, "shops": shops, "blessing": blessing, "well_mana": well_mana, "diff": diff, "hclass": hclass, "hero_id": hero_id, "saved_at": int(Time.get_unix_time_from_system()), "arena": arena, "trials": trials, "cargo": cargo, "wboss_t": wboss_t, "pet": pet, "gift_day": gift_day, "relics": relics, "fatigue": fatigue, "towns": towns, "wagon": wagon, "presets": presets, "camp": camp, "cmd": cmd, "horse": horse, "lore": lore, "prestige": prestige, "marks": marks, "tourney_t": tourney_t, "raid_t": raid_t, "diary": diary, "engines": engines, "tbuild": tbuild, "tb_t": tb_t, "cards": cards, "ftemplates": ftemplates, "path": path, "formation": formation, "res": res, "titles": titles, "cquests": cquests, "tut": tut, "captured": captured, "book": book, "story": story, "won": won, "stats": stats, "comps": comps, "wife": wife, "kids": kids, "kid_t": kid_t, "spirit": spirit, "spirit_xp": spirit_xp, "ship": ship, "ngp": ngp, "medals": medals, "seen": seen, "event": event, "forts": forts, "build": build, "build_t": build_t, "karma": karma, "ending": ending, "fogs": fogs, "title_on": title_on, "ench": ench, "prod": prod, "prod_t": prod_t, "vet": vet, "vet_n": vet_n, "banner": banner, "mode": mode, "rg": rg, "v": 2}))

func load_game(si := -1) -> bool:
	if si < 0: si = latest_slot()
	if si < 0 or not FileAccess.file_exists(SLOTS[si]):
		return false
	slot = si if (si < 3 or si == ROGUE_SLOT) else 0
	var j = JSON.parse_string(FileAccess.get_file_as_string(SLOTS[si]))
	if typeof(j) != TYPE_DICTIONARY:
		return false
	land = int(j.get("land", 0)); gold = int(j.get("gold", 400)); lvl = int(j.get("lvl", 1)); exp = int(j.get("exp", 0))
	mode = str(j.get("mode", "")); rg = j.get("rg", {})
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
		var mx := migrate_id(str(x))
		if mx != "": bag.append(mx)
	eq = {}
	var ed: Dictionary = j.get("eq", {})
	for k in ed:
		var me := migrate_id(str(ed[k]))
		if me != "": eq[str(k)] = me
	alv = {}
	var ad: Dictionary = j.get("alv", {})
	for k in ad:
		var ma := migrate_id(str(k))
		if ma != "": alv[ma] = maxi(int(alv.get(ma, 1)), int(ad[k]))
	found = {}
	for x in j.get("found", []):
		var mf := migrate_id(str(x))
		if mf != "": found[mf] = true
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
		var arts := []
		for a in sh.get("arts", []):
			var ma2 := migrate_id(str(a))
			if ma2 != "": arts.append(ma2)
		shops[int(k)] = {"t": float(sh.get("t", 0)), "arts": arts, "units": un}
	blessing = int(j.get("blessing", 0)); well_mana = int(j.get("well_mana", 0))
	diff = int(j.get("diff", 1)); hclass = str(j.get("hclass", "warrior")); hero_id = str(j.get("hero_id", "ratybor")); arena = int(j.get("arena", 0)); trials = j.get("trials", {}); cargo = j.get("cargo", {}); wboss_t = float(j.get("wboss_t", 0)); pet = j.get("pet", {}); gift_day = str(j.get("gift_day", "")); relics = j.get("relics", {}); fatigue = float(j.get("fatigue", 0)); towns = j.get("towns", {}); wagon = j.get("wagon", []); presets = j.get("presets", {}); camp = int(j.get("camp", 1)); cmd = j.get("cmd", {}); horse = int(j.get("horse", 0)); lore = j.get("lore", {}); prestige = str(j.get("prestige", "")); marks = j.get("marks", {}); tourney_t = float(j.get("tourney_t", 0)); raid_t = float(j.get("raid_t", 0)); diary = j.get("diary", []); engines = j.get("engines", {}); tbuild = j.get("tbuild", {}); tb_t = float(j.get("tb_t", 0)); cards = j.get("cards", {}); ftemplates = j.get("ftemplates", []); path = str(j.get("path", "")); formation = j.get("formation", {}); res = j.get("res", {}); titles = j.get("titles", []); cquests = j.get("cquests", {}); tut = j.get("tut", {}); captured = j.get("captured", {}); book = j.get("book", {})
	story = int(j.get("story", 0)); won = bool(j.get("won", false)); stats = j.get("stats", {"wins": 0, "kills": 0})
	comps = j.get("comps", []); wife = str(j.get("wife", "")); kids = int(j.get("kids", 0)); kid_t = float(j.get("kid_t", 0))
	spirit = int(j.get("spirit", 0)); spirit_xp = int(j.get("spirit_xp", 0)); ship = bool(j.get("ship", false)); ngp = int(j.get("ngp", 0))
	medals = j.get("medals", {}); _medals_migrate(); title_on = str(j.get("title_on", "")); vet = j.get("vet", {}); vet_n = j.get("vet_n", {}); banner = j.get("banner", {"c": 0, "e": "knight-banner"}); seen = j.get("seen", {}); event = j.get("event", {}); forts = j.get("forts", {})
	prod = j.get("prod", {}); prod_t = float(j.get("prod_t", 0.0))
	for pk in prod: prod[pk].lvl = int(prod[pk].lvl); prod[pk].land = int(prod[pk].land)
	ench = {}
	var ejd: Dictionary = j.get("ench", {})
	for ek in ejd:
		var emi := migrate_id(str(ek))
		if emi != "": ench[emi] = str(ejd[ek])
	build = j.get("build", {}); build_t = float(j.get("build_t", 0)); karma = int(j.get("karma", 0)); ending = str(j.get("ending", "")); fogs = j.get("fogs", {})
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
	# руна, вкарбована в кузні
	var ru := str(ench.get(id, ""))
	if RUNES.has(ru):
		for k in RUNES[ru].fx:
			var rv: float = float(RUNES[ru].fx[k])
			out[k] = (rv if k == "drain" else float(out.get(k, 0.0)) + rv)
	return out

# ---------- руни: зачарування речей у кузні ----------
const RUNES := {
	"fire": {"n": "Вогню", "c": "#ff6a3a", "ic": "fire", "fx": {"atk": 2, "hdmg": 0.1}, "need": {"ore": 2, "herb": 1}},
	"ice": {"n": "Криги", "c": "#9ad8ff", "ic": "frozen-block", "fx": {"def": 2, "hdef": 8}, "need": {"ore": 2, "herb": 1}},
	"storm": {"n": "Бурі", "c": "#a08aff", "ic": "heavy-lightning", "fx": {"spell": 0.12, "mana": 8}, "need": {"ore": 1, "herb": 2}},
	"luck": {"n": "Удачі", "c": "#ffe07a", "ic": "stars-stack", "fx": {"crit": 0.06}, "need": {"ore": 1, "herb": 2}},
	"gold": {"n": "Багатства", "c": "#e8c050", "ic": "coins", "fx": {"gold": 0.1}, "need": {"ore": 2, "herb": 2}},
	"life": {"n": "Життя", "c": "#8fe08a", "ic": "health-increase", "fx": {"hhp": 200}, "need": {"herb": 2, "hide": 2}},
	"wind": {"n": "Вітру", "c": "#7affd0", "ic": "sprint", "fx": {"hspd": 1, "shots": 1}, "need": {"ore": 1, "hide": 2}},
	"vamp": {"n": "Вампіра", "c": "#d02040", "ic": "heart-drop", "fx": {"drain": 1}, "need": {"ore": 3, "herb": 3, "hide": 3}}}
var ench := {}   # річ -> руна
# ---------- промисли: будівлі на карті, що самі дають ресурси для рун кожні 5 хвилин гри ----------
const PROD := {"ore": {"n": "Копальня", "ds": "добуває руду", "base": 600, "ic": "anvil-impact"},
	"herb": {"n": "Травниця", "ds": "збирає цілющі трави", "base": 500, "ic": "sprout"},
	"hide": {"n": "Мисливський стан", "ds": "постачає шкури", "base": 550, "ic": "wolf-head"},
	"gold": {"n": "Золота шахта", "ds": "добуває золото", "base": 450, "ic": "two-coins"}}
func prod_max(r: String) -> int: return 5 if r == "gold" else 3
const PROD_T := 300.0
var prod := {}    # ключ ділянки -> {"r": ресурс, "land": земля, "lvl": рівень}
var prod_t := 0.0
func prod_cost(r: String, land: int, lvl: int) -> int:
	return int(PROD[r].base) * (1 + int(Db.REGS[land].get("t", 0)) / 2) * (lvl + 1)
func prod_amount(lvl: int, r := "") -> int:
	if r == "gold": return [0, 250, 550, 900, 1350, 1900][clampi(lvl, 0, 5)]
	return [0, 2, 4, 7][clampi(lvl, 0, 3)]
## нарахувати те, що промисли напрацювали (раз на 5 хвилин гри, де б не був герой)
func prod_tick() -> Dictionary:
	var got := {}
	if prod.is_empty(): prod_t = play_t; return got
	if prod_t <= 0.0: prod_t = play_t
	while play_t - prod_t >= PROD_T:
		prod_t += PROD_T
		for k in prod:
			var p: Dictionary = prod[k]
			var a := prod_amount(int(p.lvl), str(p.r))
			if p.r == "gold" and mode == "rogue" and (rg.get("unl", []) as Array).has("u_mine"): a = roundi(a * 1.3)
			if p.r == "gold": gold += a
			else: res[p.r] = int(res.get(p.r, 0)) + a
			got[p.r] = int(got.get(p.r, 0)) + a
	return got

## ціна руни для речі: ресурси × рідкість і золото
func rune_cost(id: String, ru: String) -> Dictionary:
	var t := int(item(id).tier)
	var c := {}
	for k in RUNES[ru].need: c[k] = int(RUNES[ru].need[k]) * t
	c["gold"] = 250 * t * (2 if ru == "vamp" else 1)
	return c

func can_rune(id: String, ru: String) -> bool:
	var c := rune_cost(id, ru)
	for k in c:
		if k == "gold":
			if gold < int(c[k]): return false
		elif int(res.get(k, 0)) < int(c[k]): return false
	return true

func apply_rune(id: String, ru: String) -> void:
	var c := rune_cost(id, ru)
	for k in c:
		if k == "gold": gold -= int(c[k])
		else: res[k] = int(res.get(k, 0)) - int(c[k])
	ench[id] = ru

const FXN := {"int": "інтелект +%s", "atk": "атака %s", "def": "захист %s", "lead": "лідерство +%s", "mana": "мана +%s", "spell": "сила заклинань +%s%%",
	"gold": "золото +%s%%", "shots": "стрільцям +%s пострілів", "rng": "шкода стрільців +%s%%", "spd": "швидкість військ +%s", "drain": "вампіризм лікує на всю шкоду",
	"xp": "досвід героя +%s%%", "crit": "шанс критичного удару +%s%%",
	"hhp": "здоров’я героя +%s", "hatk": "атака героя +%s", "hdef": "захист героя +%s", "hdmg": "шкода героя +%s%%", "hspd": "швидкість героя +%s"}

## порівняння: що зміниться, якщо вдягнути id замість поточної речі в слоті
func cmp_txt(id: String) -> String:
	var cur: String = eq.get(item(id).slot, "")
	var a := fx_of(id); var b := fx_of(cur) if cur != "" else {}
	var keys := a.keys()
	for k in b: if not k in keys: keys.append(k)
	var parts := []
	for k in keys:
		if k == "drain": continue
		var d := float(a.get(k, 0.0)) - float(b.get(k, 0.0))
		if absf(d) < 0.001: continue
		var pct: bool = absf(float(a.get(k, b.get(k, 0)))) < 1.0 and not k in ["atk", "def", "spd", "shots", "int", "lead", "mana", "hhp", "hatk", "hdef", "hspd"]
		var vs := ("%+d%%" % roundi(d * 100)) if pct else ("%+d" % roundi(d))
		var nm: String = str(FXN.get(k, k)).split(" %")[0].replace(" +", "")
		parts.append("[color=%s]%s %s %s[/color]" % ["#8fe08a" if d > 0 else "#ff8a7a", "▲" if d > 0 else "▼", nm, vs])
	return ", ".join(parts) if parts.size() > 0 else "[color=#9c917c]без змін[/color]"

## наскільки річ краща за ту, що в слоті: >0 — краща, <0 — гірша (зважена сума)
const CMP_W := {"atk": 1.0, "def": 1.0, "spd": 2.5, "shots": 0.8, "int": 0.8, "lead": 0.03, "mana": 0.15, "hhp": 0.01, "hatk": 0.25, "hdef": 0.25, "hspd": 2.0,
	"gold": 12.0, "xp": 10.0, "crit": 15.0, "spell": 12.0, "rng": 10.0, "hdmg": 10.0, "drain": 10.0}
func cmp_score(id: String) -> float:
	var cur: String = eq.get(item(id).slot, "")
	var a := fx_of(id); var b := fx_of(cur) if cur != "" else {}
	var sc := 0.0
	for k in a: sc += float(a[k]) * float(CMP_W.get(k, 1.0))
	for k in b: sc -= float(b[k]) * float(CMP_W.get(k, 1.0))
	return sc

func ds_of(id: String) -> String:
	var parts := []
	var fx := fx_of(id)
	var ru0 := str(ench.get(id, ""))
	if RUNES.has(ru0): parts.append("[color=%s]руна %s[/color]" % [RUNES[ru0].c, RUNES[ru0].n])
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
	var sb := set_bonuses()
	for k in sb: b[k] = float(b.get(k, 0.0)) + float(sb[k])
	var cl: Dictionary = CLASSES.get(hclass, CLASSES.warrior)
	b.gold += float(cl.get("gold", 0.0))
	var hh: Dictionary = HEROES.get(hero_id, HEROES.ratybor)
	for k in hh.fx: b[k] = float(b.get(k, 0.0)) + float(hh.fx[k])
	for c in comps:
		if COMPS.has(c):
			for k in COMPS[c].fx: b[k] = float(b.get(k, 0.0)) + float(COMPS[c].fx[k])
	if wife != "" and WIVES.has(wife):
		for k in WIVES[wife].fx: b[k] = float(b.get(k, 0.0)) + float(WIVES[wife].fx[k])
	b.lead += 25 * kids; b.gold += 0.03 * kids
	b.lead += 40 * bl("barracks"); b.mana += 10 * bl("magetower"); b.int += bl("magetower"); b.def += bl("walls"); b.atk += bl("forge")
	b.xp += 0.1 * bl("stables"); b.spd += 1 if bl("stables") >= 3 else 0
	match season():
		"winter": b.gold += 0.2
		"kupala": b.xp += 0.2
		"spring": b.lead += 50
	if PRESTIGE.has(prestige):
		for k in PRESTIGE[prestige].fx: b[k] = float(b.get(k, 0.0)) + float(PRESTIGE[prestige].fx[k])
	b.hhp += 120 * horse; b.hspd += 1 if horse >= 2 else 0
	b.gold += 0.05 * titles.size()
	for c in cquests:
		if str(cquests[c]) == "done" and COMPS.has(c) and c in comps:
			for k in COMPS[c].fx: b[k] = float(b.get(k, 0.0)) + float(COMPS[c].fx[k])   # присяга: бонус подвоюється
	for rid in relics:
		if RELICS.has(rid): for k in RELICS[rid].fx: b[k] = float(b.get(k, 0.0)) + float(RELICS[rid].fx[k])
	for x in SK:
		if int(x.b) == 5 and skr(x.id) > 0:
			for kk in x.fx: b[kk] = float(b.get(kk, 0.0)) + float(x.fx[kk]) * skr(x.id)
	if mode == "rogue" and (rg.get("unl", []) as Array).has("u_lead"): b.lead += 100
	var mc := medal_points()
	b.gold += 0.005 * mc; b.lead += MEDAL_LEAD * mc
	for a in ACH:
		var at := ach_tier(a[0])
		if at > 0: b[a[6]] = float(b.get(a[6], 0.0)) + float(a[7]) * at
	if event.get("id", "") == "bounty" and float(event.get("until", 0)) > play_t: b.gold += 0.3
	if path == "light": b.xp = float(b.xp) + 0.1
	elif path == "dark": b.gold = float(b.gold) + 0.15
	b.lead = float(b.lead) + 3.0 * cards.size() + 40.0 * card_sets().size()
	for l in tbuild: if "tavern" in tbuild[l]: b.lead = float(b.lead) + 25.0
	return b

# ---------- супутники, родина, Шкатулка ярості ----------
const COMPS := {
	"lina": {"n": "Лучниця Ліна", "ds": "Стрільці завдають на 15% більше шкоди.", "price": 2500, "ic": "high-shot", "fx": {"rng": 0.15}},
	"ostap": {"n": "Чародій Остап", "ds": "+15 мани, заклинання сильніші на 10%.", "price": 3000, "ic": "wizard-staff", "fx": {"mana": 15, "spell": 0.1}},
	"bohdan": {"n": "Лицар Богдан", "ds": "+2 до захисту всіх військ, герой міцніший.", "price": 3000, "ic": "round-shield", "fx": {"def": 2, "hhp": 200}},
	"marta": {"n": "Знахарка Марта", "ds": "Герой у бою щоходу відновлює 10% здоров’я.", "price": 2800, "ic": "heart-plus", "fx": {}},
	"taras": {"n": "Розвідник Тарас", "ds": "+1 швидкість військам, +20% досвіду.", "price": 3500, "ic": "boot-stomp", "fx": {"spd": 1, "xp": 0.2}}}
const CQ_STORY := {"lina": "Ліна шукає розбійників, що спалили її хутір", "ostap": "Остап хоче повернути вкрадену книгу заклять", "bohdan": "Богдан мусить змити ганьбу — перемогти колишнього сюзерена",
	"marta": "Марта просить знищити відьом, що труять криниці", "taras": "Тарас знає, де ховається ватажок, що вбив його брата"}
const CQ_SAY := {"lina": "Мій хутір спалили розбійники. Допоможіть мені знайти їх — я не забуду цього.", "ostap": "У мене вкрали книгу заклять. Без неї я лише половина чародія. Повернімо її!",
	"bohdan": "Колись я служив зрадникові. Дозвольте мені змити цю ганьбу в чесному бою.", "marta": "Відьми труять криниці, люди хворіють. Ходімо, поки не пізно.",
	"taras": "Я вистежив ватажка, що вбив мого брата. Цього разу він не втече."}
const QUEST_SAY := ["Слава богам, ви тут!", "Пане, ви наша остання надія.", "Кажуть, ви не боїтеся труднощів…", "Допоможіть, і не пошкодуєте!",
	"Ви впорались! Ось обіцяна нагорода.", "Дякуємо за допомогу! Зайдіть пізніше, можливо, знову знадобитеся.", "Поки що все спокійно, допомога не потрібна."]
const INTRO1 := ["Королівство Звитяги жило в мирі сто літ…", "Аж поки в Мертвих землях не прокинувся Повелитель безодні.", "Орди сунуть з півночі, села горять, лицарі полягли.", "Король Ратибор кличе останню надію —"]
const INTRO3 := ["Минув рік спокою.", "Та з півдня війнув гарячий вітер, і пісок засипав перші села.", "Султан-чорнокнижник пробудив мертвих пустелі.", "Герою, твій меч знову потрібен."]
const OUTRO3 := ["Султан-чорнокнижник упав, і мертві пустелі знову заснули.", "Дощ пролився на спраглі землі вперше за довгі місяці.", "Три великі звитяги — і королівство вічно пам'ятатиме свого героя."]
const INTRO2 := ["Минуло пів року після перемоги над безоднею.", "Та з півночі прийшла вічна зима.", "Крижаний король веде свої клани на південь.", "Королівство знову кличе свого героя."]
const ENDINGS := {
	"ask": "Поранений Повелитель безодні лежить біля ваших ніг і благає про пощаду. Він обіцяє назавжди піти зі світу людей.",
	"mercy_good": "[b]Кінцівка «Світле милосердя».[/b] Ви відпустили переможеного, і сама безодня закрилася — народ складає пісні про героя, що переміг без жорстокості.",
	"mercy_bad": "[b]Кінцівка «Темний союз».[/b] Повелитель безодні став вашим таємним радником. Королівство вклоняється вам, але шепочуть, що влада ця — з темряви.",
	"mercy_mid": "[b]Кінцівка «Хиткий мир».[/b] Повелитель пішов, але ніхто не знає, чи надовго. Королівство живе мирно — поки що.",
	"destroy_good": "[b]Кінцівка «Праведний меч».[/b] Зло знищено назавжди, а ваше ім'я вписане в літописи поруч із найславетнішими лицарями.",
	"destroy_bad": "[b]Кінцівка «Залізний тиран».[/b] Ви знищили ворога — і забрали його трон. Королівство вільне від безодні, але не від вас.",
	"destroy_mid": "[b]Кінцівка «Ціна перемоги».[/b] Повелителя знищено, та війна залишила глибокі рани. Король дякує вам — і тихо відправляє на заслуження."}

const OUTRO1 := ["Повелитель безодні впав, і темрява над королівством розвіялася.", "Над руїнами його фортеці вперше за сто літ зійшло сонце.", "Дзвони Звитяги б'ють на честь героя, що пройшов усі землі.", "А літописці вже записують нову легенду."]
const OUTRO2 := ["Крижаний король переможений, і вічна зима відступає на північ.", "Ріки знову течуть, а в долинах зацвітають сади.", "Королівство вдруге врятоване рукою свого героя."]
const TAUNTS := ["Ти не пройдеш далі, мандрівнику!", "Твоє військо стане моїм трофеєм.", "Я чекав на тебе. Сьогодні твій похід закінчиться.", "Здавайся, поки ще можеш стояти на ногах!", "Ці землі належать мені. Іди геть!", "Ще ніхто не втік від мого меча."]
const BOSS_TAUNT := {1: "Жалюгідний смертний… Безодня поглине тебе разом з усім твоїм королівством!", 2: "Ти прийшов у моє царство вічного холоду. Тут твоє серце замерзне назавжди!", 3: "Пісок пам'ятає всіх, хто кидав мені виклик. Ти станеш ще однією мумією в моїй гробниці!"}

# ---------- ремесло ----------
const RES_N := {"ore": "руда", "herb": "трави", "hide": "шкури", "gold": "золота"}
const RECIPES := [
	{"id": "weapon", "n": "Викувати зброю", "need": {"ore": 6, "hide": 2}, "ds": "Нова зброя для героя, рідкісніша за звичайні знахідки."},
	{"id": "armor", "n": "Зробити обладунки", "need": {"ore": 4, "hide": 4}, "ds": "Обладунки, шолом чи щит для героя."},
	{"id": "might", "n": "Зілля сили", "need": {"herb": 3}, "ds": "+2 атаки й захисту всім загонам у наступному бою."},
	{"id": "mana", "n": "Зілля мани", "need": {"herb": 3}, "ds": "+50% мани героя в наступному бою."},
	{"id": "rest", "n": "Еліксир бадьорості", "need": {"herb": 2, "hide": 1}, "ds": "Повністю знімає втому армії."},
	{"id": "relic", "n": "Рунний амулет", "need": {"ore": 8, "herb": 6, "hide": 6}, "ds": "Прикраса найвищої рідкості, яку зараз можна знайти."}]

## Колекційні карти: кожна карта +3 лідерства, повний набір раси — ще +40.
func card_add(types: Array) -> Array:
	var got := []
	for t in types:
		if Db.U.has(t) and not cards.has(t) and str(Db.U[t].race) != "hero" and not Db.has_ab(t, "struct") and not Db.player_only(t):
			cards[t] = true; got.append(str(Db.U[t].n))
	return got

func card_sets() -> Array:
	var by := {}
	for t in Db.U:
		var r := str(Db.U[t].race)
		if r in ["hero"] or Db.has_ab(t, "struct") or Db.player_only(t): continue
		if not by.has(r): by[r] = [0, 0]
		by[r][1] += 1
		if cards.has(t): by[r][0] += 1
	var full := []
	for r in by: if by[r][0] >= by[r][1]: full.append(r)
	return full

func diary_add(t: String) -> void:
	diary.append([play_t, land, t])
	while diary.size() > 200: diary.pop_front()

func path_units() -> Array:
	var l: Array = {"light": ["paladin", "templar", "unicorn"], "dark": ["vampire", "deathknight", "succubus"]}.get(path, [])
	return l.filter(func(x): return Db.U.has(x))

func res_add(k: String, n: int) -> void:
	res[k] = int(res.get(k, 0)) + n

func can_craft(r: Dictionary) -> bool:
	for k in r.need:
		if int(res.get(k, 0)) < int(r.need[k]): return false
	return true

func intro_hero_line(hid: String) -> String:
	return "%s. Ваша звитяга почнеться тут." % HEROES.get(hid, HEROES.ratybor).n

## Список реплік для генерації озвучки в CI: [{v: голос, t: текст, f: файл}].
func voice_lines() -> Array:
	var out := []
	var add := func(v: String, t: String): out.append({"v": v, "t": Snd.vclean(t), "f": Snd.vclean(t).md5_text()})
	for t in INTRO1 + INTRO2 + INTRO3: add.call("narr", t)
	for h in HEROES: add.call("narr", intro_hero_line(h))
	for s in STORY + STORY2 + STORY3: add.call("narr", str(s[1]))
	for l in LORE: add.call("narr", str(l[1]))
	for k in ENDINGS: add.call("narr", str(ENDINGS[k]))
	for t in QUEST_SAY: add.call("vill", t)
	for c in CQ_SAY: add.call("comp_" + c, str(CQ_SAY[c]))
	for k in PRESTIGE: add.call("narr", "Відтепер ви — %s!" % PRESTIGE[k].n)
	for t in OUTRO1 + OUTRO2 + OUTRO3: add.call("narr", t)
	for t in TAUNTS: add.call("foe", t)
	for k in BOSS_TAUNT: add.call("boss", str(BOSS_TAUNT[k]))
	for t in ["Ви думали, що це кінець? Слуги мої, до мене!", "Досить! Тепер ви побачите мою справжню силу!"]: add.call("boss", t)
	return out

const MAX_COMPS := 2
const PETS := {"wolf": {"n": "Вовк Сірко", "ds": "Швидкий звір, що кусає слабких.", "base": 4, "per": 3, "price": 1500, "ic": "wolf-head"},
	"eagle": {"n": "Сокіл Вітрило", "ds": "Літає над полем і атакує стрільців.", "base": 2, "per": 2, "price": 2000, "ic": "eagle-head"},
	"bear": {"n": "Ведмідь Бурмило", "ds": "Могутній звір, що тримає удар.", "base": 1, "per": 1, "price": 2500, "ic": "bear-head"},
	"porcupine": {"n": "Дикобраз Шпичак", "ds": "Стрілець: метає голки здалеку й ходить одним із перших (ініціатива 10).", "base": 3, "per": 2, "price": 2200, "ic": "arrow-cluster"}}
## звір, якого герой уже має. У рогалику куплені звірі лишаються у звіринці (rg.pets) разом зі своїм рівнем
func pet_owned(k: String) -> bool:
	return (not pet.is_empty() and pet.t == k) or (mode == "rogue" and (rg.get("pets", {}) as Dictionary).has(k))

## взяти звіра з собою: нового — з 1 рівня, у рогалику вже купленого — з його рівнем
func pet_take(k: String) -> void:
	var fresh := {"t": k, "lvl": 1, "xp": 0}
	if mode != "rogue": pet = fresh; return
	var ps: Dictionary = rg.get("pets", {})
	if not pet.is_empty(): ps[pet.t] = pet.duplicate()
	pet = (ps.get(k, fresh) as Dictionary).duplicate()
	ps[k] = pet.duplicate(); rg["pets"] = ps

func pet_count() -> int:
	if pet.is_empty(): return 0
	var d: Dictionary = PETS[pet.t]
	return int(d.base) + int(d.per) * (int(pet.get("lvl", 1)) - 1)
## уміння улюбленця, що відкриваються з рівнем
const PET_SK := {3: "Гострі ікла (+2 атаки)", 5: "Прудкість (+1 швидкості)", 7: "Товста шкура (+3 захисту)", 10: "Ватажок зграї (+3 атаки і бойовий дух)"}
func pet_skills() -> Array:
	var l := []
	if pet.is_empty(): return l
	for k in PET_SK: if int(pet.get("lvl", 1)) >= k: l.append(PET_SK[k])
	return l

## еволюція звіра на 10 рівні: [нова назва, бойовий загін]
const PET_EVO := {"wolf": ["Сірко, вожак зграї", "wolf_alpha"], "eagle": ["Вітрило, громовий птах", "eagle_storm"],
	"bear": ["Бурмило-велетень", "bear_great"], "porcupine": ["Шпичак, король голок", "porcupine_king"]}
func pet_name() -> String:
	if pet.is_empty(): return ""
	if int(pet.get("lvl", 1)) >= 10 and PET_EVO.has(pet.t): return str(PET_EVO[pet.t][0])
	return str(PETS[pet.t].n)
## загін, яким звір стає в бою (після еволюції — сильніший)
func pet_unit() -> String:
	if pet.is_empty(): return ""
	if int(pet.get("lvl", 1)) >= 10 and PET_EVO.has(pet.t): return str(PET_EVO[pet.t][1])
	return str(pet.t)

func pet_win(amount := 1) -> String:
	if pet.is_empty(): return ""
	var old := pet_name()
	pet.xp = int(pet.get("xp", 0)) + amount
	if int(pet.lvl) < 10 and int(pet.xp) >= 4 * int(pet.lvl):
		pet.xp = 0; pet.lvl = int(pet.lvl) + 1
		if int(pet.lvl) == 10 and PET_EVO.has(pet.t):
			return " Еволюція! %s тепер — %s: сильніший, швидший і безстрашний!" % [old, pet_name()]
		var nsk: String = PET_SK.get(int(pet.lvl), "")
		return " %s досяг %d рівня!%s" % [old, int(pet.lvl), (" Нове вміння: " + nsk + ".") if nsk != "" else ""]
	return ""
const WIVES := {
	"olena": {"n": "Княжна Олена", "ds": "+10% золота, +60 лідерства.", "fx": {"gold": 0.1, "lead": 60}},
	"zlata": {"n": "Чарівниця Злата", "ds": "+3 інтелекту, +15% сили заклинань.", "fx": {"int": 3, "spell": 0.15}},
	"yaryna": {"n": "Воїтелька Ярина", "ds": "+2 атаки всім військам, +15% шкоди героя.", "fx": {"atk": 2, "hdmg": 0.15}}}
const KID_T := 1800.0         # дитина народжується кожні 30 хвилин гри (до 4)

func family_tick() -> String:
	if wife == "" or kids >= 4: return ""
	if play_t - kid_t >= KID_T:
		kid_t = play_t; kids += 1
		return "У вашій родині поповнення! Народилася дитина (%d/4): +25 лідерства, +3%% золота." % kids
	return ""

func spirit_need() -> int:
	return 300 * spirit * spirit

func spirit_add(x: int) -> String:
	if spirit <= 0: return ""
	spirit_xp += x
	if spirit < 5 and spirit_xp >= spirit_need():
		spirit_xp -= spirit_need(); spirit += 1
		return " Шкатулка ярості досягла рівня %d!" % spirit
	return ""

# ---------- власний замок ----------
const BUILD := {
	"barracks": {"n": "Казарми", "ic": "crossed-swords", "cost": 2500, "ds": "+40 лідерства за рівень, найм дешевший на 8% за рівень, загони в гарнізоні тренуються швидше. 2 рівень — кочовики-вершники, 3 рівень — гноми-ковалі."},
	"magetower": {"n": "Вежа магів", "ic": "wizard-staff", "cost": 3000, "ds": "+10 мани і +1 інтелекту за рівень."},
	"treasury": {"n": "Скарбниця", "ic": "two-coins", "cost": 3500, "ds": "Щодесять хвилин гри приносить 200 золота за рівень."},
	"walls": {"n": "Мури", "ic": "castle", "cost": 3000, "ds": "+1 захисту всім військам за рівень."},
	"forge": {"n": "Збройня", "ic": "anvil-impact", "cost": 3000, "ds": "+1 атаки всім військам за рівень."},
	"stables": {"n": "Стайні", "ic": "boot-stomp", "cost": 2500, "ds": "+10% досвіду за рівень; на 3 рівні +1 швидкості військам."},
	"dtowers": {"n": "Оборонні вежі", "ic": "stone-tower", "cost": 2000, "ds": "Під час облоги замку — ще одна вежа-стрілець за рівень (до 5 веж)."},
	"garrison": {"n": "Гарнізон", "ic": "rally-the-troops", "cost": 2500, "ds": "Під час облоги замку вас підтримує власна залога: арбалетники, списоносці й алебардисти. Мури роблять браму міцнішою."}}
const BUILD_MAX := 3
func bl(id: String) -> int:
	return int(build.get(id, 0))
func build_cost(id: String) -> int:
	return int(BUILD[id].cost) * (bl(id) + 1)

# ---------- випадкові події ----------
const EVENTS := {
	"merchant": ["Мандрівний купець", "На дорозі стоїть віз купця — він продає рідкісну річ зі знижкою."],
	"eclipse": ["Затемнення", "Сонце сховалося. Вороги сильніші на 15%, але й нагороди за бої більші на 30%."],
	"fair": ["Ярмарок", "У замку ярмарок: найм військ дешевший на 30%."],
	"bounty": ["Королівська винагорода", "Король платить за кожного розбитого ворога: +30% золота з боїв."],
	"healer": ["Мандрівна знахарка", "Знахарка вилікувала ваших поранених і дала кілька новобранців."],
	"flood": ["Повінь", "Ріки вийшли з берегів: броди непрохідні 5 хвилин (корабель пливе)."],
	"blizzard": ["Хуртовина", "Сніг замітає дороги: герой іде повільніше 5 хвилин."]}

func event_on(id: String) -> bool:
	return event.get("id", "") == id and float(event.get("until", 0)) > play_t

# ---------- досягнення: медалі бронза/срібло/золото і титули ----------
## [id, назва, що рахуємо, пороги [бронза, срібло, золото], значок, титул за золото, бонус героя, бонус за кожен рівень]
const ACH := [
	["wins", "Звитяжець", "Перемог у боях", [10, 50, 150], "crossed-swords", "Непереможний", "hatk", 4],
	["kills", "Гроза орд", "Знищено ворогів", [500, 3000, 10000], "death-skull", "Гроза орд", "hdmg", 0.04],
	["flawless", "Без втрат", "Перемог, де не загинув жоден воїн", [3, 15, 40], "edged-shield", "Бережливий полководець", "hdef", 4],
	["lvl", "Досвід", "Рівень героя", [10, 25, 40], "upgrade", "Великий воєвода", "hhp", 100],
	["lands", "Мандрівник", "Відвідано земель", [10, 24, 36], "treasure-map", "Мандрівник королівства", "int", 1],
	["steps", "Невтомний", "Кроків по карті", [1000, 5000, 20000], "boot-stomp", "Невтомний", "hhp", 60],
	["gold", "Скарбник", "Золота в скарбниці", [5000, 20000, 60000], "coins-pile", "Золотий князь", "crit", 0.02],
	["loot", "Здобичник", "Золота здобуто в боях", [5000, 40000, 150000], "chest", "Щасливий здобичник", "xp", 0.03],
	["items", "Збирач", "Знайдено речей", [20, 50, 100], "backpack", "Хранитель скарбів", "hdef", 3],
	["rivals", "Мисливець на лицарів", "Розбито суперників", [1, 5, 15], "black-knight-helm", "Гроза лицарів", "hatk", 4],
	["forts", "Завойовник", "Захоплено фортець", [1, 3, 6], "siege-tower", "Завойовник", "hhp", 120],
	["dun", "Підземний шукач", "Найглибший поверх підземелля", [3, 7, 12], "stairs", "Володар глибин", "hdmg", 0.04],
	["arena", "Гладіатор", "Рекорд арени", [2, 5, 9], "laurels", "Гладіатор", "hatk", 5],
	["tourney", "Турнірний боєць", "Виграно турнірів", [1, 3, 6], "trophy", "Лицар турнірів", "crit", 0.02],
	["cards", "Колекціонер", "Колекційних карт", [10, 30, 60], "stars-stack", "Колекціонер", "int", 1],
	["lore", "Літописець", "Знайдено сувоїв", [3, 8, 15], "scroll-unfurled", "Літописець", "mana", 6],
	["pet", "Друг звірів", "Рівень звіра-компаньйона", [3, 7, 10], "wolf-head", "Друг звірів", "hdef", 3],
	["boss", "Рятівник королівства", "Перемог над Повелителем безодні", [1, 2, 3], "crowned-skull", "Рятівник королівства", "hdmg", 0.1]]
const TIER_N := ["", "бронза", "срібло", "золото"]
const TIER_C := ["#5a5040", "#c08850", "#c8d0d8", "#ffd24a"]
var title_on := ""            # обраний титул героя
var vet := {}                 # тип загону -> скільки боїв пережив
var vet_n := {}               # тип загону -> почесне ім'я (після 20 боїв)
var banner := {"c": 0, "e": "knight-banner"}   # прапор героя: колір і герб
const VET_NEED := 20
const VET_NAMES := ["Сірі Вовки", "Залізна Стіна", "Соколи", "Чорні Круки", "Вогняні Серця", "Нескорені", "Козацька Сотня", "Громовиці",
	"Срібні Списи", "Буревії", "Кам'яні Кулаки", "Нічні Тіні", "Золоті Леви", "Вітрогони", "Дубові Щити", "Ясні Зорі"]
const BANNER_C := ["#2f6fd0", "#c0302a", "#2f9a4a", "#e0b030", "#7a3ac0", "#e8e8e8", "#1a1a1a", "#e07a20"]
const BANNER_CN := ["Синій", "Червоний", "Зелений", "Золотий", "Пурпуровий", "Білий", "Чорний", "Помаранчевий"]
const BANNER_E := ["knight-banner", "crown", "eagle-head", "wolf-head", "bear-head", "dragon-head", "sun", "oak", "crossed-swords", "edged-shield"]
func banner_col() -> Color: return Color(BANNER_C[int(banner.get("c", 0)) % BANNER_C.size()])

## загони, що вижили в бою: +1 бій; після 20 — почесне ім'я і бонус
func vet_add(types: Array) -> Array:
	var got := []
	for t in types:
		if Db.U.has(t) and bool(Db.U[t].get("pet", false)): continue
		vet[t] = int(vet.get(t, 0)) + 1
		if int(vet[t]) >= VET_NEED and not vet_n.has(t):
			var used := vet_n.values()
			var free := VET_NAMES.filter(func(n): return not n in used)
			vet_n[t] = free[randi() % free.size()] if free.size() > 0 else "Ветерани %d" % (vet_n.size() + 1)
			got.append("%s «%s»" % [Db.U[t].n, vet_n[t]])
	return got
const MEDAL_LEAD := 100       # лідерства за кожен рівень медалі: бронза 100, срібло 200, золото 300
const HB_N := {"hatk": "атака героя +%s", "hdef": "захист героя +%s", "hhp": "здоров'я героя +%s", "hdmg": "шкода героя +%s%%", "int": "інтелект +%s", "mana": "мана +%s", "crit": "критичний удар військ +%s%%", "xp": "досвід +%s%%"}
static func hb_text(key: String, v: float) -> String:
	var pct := key in ["hdmg", "crit", "xp"]
	var n := v * 100.0 if pct else v
	var t := str(int(round(n))) if absf(n - round(n)) < 0.01 else str(snappedf(n, 0.1)).replace(".", ",")
	return str(HB_N.get(key, key + " +%s")) % t

func ach_value(id: String) -> int:
	match id:
		"wins": return int(stats.get("wins", 0))
		"kills": return int(stats.get("kills", 0))
		"flawless": return int(stats.get("flawless", 0))
		"lvl": return lvl
		"lands": return visited.size()
		"steps": return int(stats.get("steps", 0))
		"gold": return maxi(gold, int(stats.get("gold_max", 0)))
		"loot": return int(stats.get("gold_total", 0))
		"items": return found.size()
		"rivals": return int(stats.get("rivals", 0))
		"forts": return forts.size()
		"dun": return int(stats.get("dun_best", 0))
		"arena": return int(stats.get("arank", 0))
		"tourney": return titles.size()
		"cards": return cards.size()
		"lore": return lore.size()
		"pet": return 0 if pet.is_empty() else int(pet.get("lvl", 1))
		"boss": return int(stats.get("boss", 0)) if int(stats.get("boss", 0)) > 0 else (1 if won else 0)
	return 0

func ach_tier(id: String) -> int:
	var v = medals.get(id, 0)
	return int(v) if (v is int or v is float) else 0

func medal_points() -> int:
	var p := 0
	for a in ACH: p += ach_tier(a[0])
	return p

## титули, які герой може носити: золоті медалі + перемоги на турнірах
func titles_open() -> Array:
	var l := []
	for a in ACH: if ach_tier(a[0]) >= 3: l.append(str(a[5]))
	for t in titles: if not t in l: l.append(t)
	return l

## переводимо старі медалі (так/ні) у нові рівні
func _medals_migrate() -> void:
	var old := {"win10": ["wins", 1], "win50": ["wins", 2], "win150": ["wins", 3], "kill1k": ["kills", 1], "kill10k": ["kills", 3], "lvl10": ["lvl", 1], "lvl25": ["lvl", 2],
		"land10": ["lands", 1], "land36": ["lands", 3], "gold20k": ["gold", 2], "items50": ["items", 2], "rival5": ["rivals", 2], "fort3": ["forts", 2], "boss": ["boss", 1]}
	var nm := {}
	for k in medals:
		var v = medals[k]
		if old.has(k) and typeof(v) == TYPE_BOOL:
			var m: Array = old[k]; nm[m[0]] = maxi(int(nm.get(m[0], 0)), int(m[1]))
		elif typeof(v) != TYPE_BOOL: nm[k] = maxi(int(nm.get(k, 0)), int(v))
	medals = nm

## повертає нові медалі: [[назва, рівень, значок, титул чи ""], ...]
func check_medals() -> Array:
	var got := []
	stats.gold_max = maxi(int(stats.get("gold_max", 0)), gold)
	for a in ACH:
		var v := ach_value(a[0]); var th: Array = a[3]
		var t := 0
		for i in 3: if v >= int(th[i]): t = i + 1
		if t > ach_tier(a[0]):
			medals[a[0]] = t
			got.append([str(a[1]), t, str(a[4]), str(a[5]) if t >= 3 else "", hb_text(str(a[6]), float(a[7]) * t)])
	return got

# ---------- Нова гра+ ----------
func start_campaign3() -> void:
	camp = 3; ngp = 0
	new_game_plus(); ngp = 0; save()

func start_campaign2() -> void:
	camp = 2; ngp = 0
	new_game_plus(); ngp = 0; save()

func new_game_plus() -> void:
	ngp += 1
	land = 0; from_land = -1; done = {}; quest_spawns = {}; quests = {}; captured = {}; won = false; ending = ""; visited = {0: true}; pos = {}; forts = {}; event = {}
	gar = {}; bld_t = {}; shops = {}; fogs = {}
	for k in tut.keys(): if str(k).begins_with("story"): tut.erase(k)
	save()

# ---------- комплекти: 12 наборів по 5 речей; бонуси за 2, 3 і 5 вдягнутих ----------
func set_of(id: String) -> String:
	return str(item(id).get("set", "")) if Db.ITEMS.items.has(id) else ""

func set_counts() -> Dictionary:
	var c := {}
	for sl in eq:
		var su := set_of(eq[sl])
		if su != "": c[su] = int(c.get(su, 0)) + 1
	return c

func set_bonuses() -> Dictionary:
	var b := {}
	var c := set_counts()
	for su in c:
		var d: Dictionary = Db.ITEMS.sets.get(su, {})
		var n: int = c[su]
		for tier in [[2, "b2"], [3, "b3"], [5, "b5"]]:
			if n >= int(tier[0]):
				var fx: Dictionary = d.get(tier[1], {})
				for k in fx: b[k] = float(b.get(k, 0.0)) + float(fx[k])
	return b

func _fx_line(fx: Dictionary) -> String:
	var parts := []
	for k in fx:
		var v := float(fx[k])
		if k == "drain": parts.append(str(FXN.drain)); continue
		var pct: bool = absf(v) < 1.0 and not k in ["atk", "def", "spd", "shots", "int", "lead", "mana", "hhp", "hatk", "hdef", "hspd"]
		parts.append(str(FXN.get(k, k + " %s")) % (str(roundi(v * 100)) if pct else str(int(v))))
	return ", ".join(parts)

func set_ds(su: String) -> String:
	var d: Dictionary = Db.ITEMS.sets.get(su, {})
	if d.is_empty(): return ""
	var n := int(set_counts().get(su, 0))
	var row := func(k: int, key: String) -> String: return "[color=%s]%d речі: %s[/color]" % ["#8fe08a" if n >= k else "#9c917c", k, _fx_line(d.get(key, {}))]
	var sl := []
	for x in d.get("slots", []):
		for pair in Db.ITEMS.slots: if pair[0] == x: sl.append(str(pair[1]).to_lower())
	return "Комплект «%s» (%d/5) — %s\n%s · %s · %s" % [d.n, n, ", ".join(sl), row.call(2, "b2"), row.call(3, "b3"), row.call(5, "b5")]

## речі старих версій гри: замінити новою річчю того ж слота й рідкості
func migrate_id(id: String) -> String:
	if Db.ITEMS.items.has(id): return id
	var parts := id.split(".")
	if parts.size() < 2: return ""
	var slot := parts[0]; var tier := clampi(int(parts[1]), 1, 3)
	var cand := []
	for k in Db.ITEMS.items:
		var it: Dictionary = Db.ITEMS.items[k]
		if it.slot == slot and int(it.tier) == tier and not it.get("boss", false): cand.append(k)
	if cand.is_empty(): return ""
	cand.sort()
	return cand[absi(hash(id)) % cand.size()]

# ---------- герої на вибір ----------
const HEROES := {
	"ratybor": {"n": "Ратибор", "file": "Knight", "bio": "Королівський лицар із прикордонної фортеці. Ніколи не відступає.", "ab": "Залізна воля: +2 захисту всім військам.", "fx": {"def": 2}},
	"zoryana": {"n": "Зоряна", "file": "Rogue_Hooded", "female": true, "bio": "Мисливиця з лісових хуторів, що влучає в око білці за сто кроків.", "ab": "Око мисливиці: стрільці завдають +15% шкоди, крит +5%.", "fx": {"rng": 0.15, "crit": 0.05}},
	"vseslav": {"n": "Всеслав", "file": "Mage", "bio": "Учень волхвів, що пізнав таємниці старих рун.", "ab": "Рунна мудрість: +2 інтелекту, +10 мани.", "fx": {"int": 2, "mana": 10}},
	"bohdana": {"n": "Богдана", "file": "Rogue", "female": true, "bio": "Ватажок північних дружин. Її бойовий клич чути за милю.", "ab": "Лють півночі: +1 атаки всім військам, шкода героя +20%.", "fx": {"atk": 1, "hdmg": 0.2}}}

# ---------- бойові навички героїв (без мани, на початку 1, 7 і 11 раундів; сила — від інтелекту) ----------
const HERO_SKILL_ROUNDS := [1, 7, 11]
func hero_skill_rounds() -> Array:
	var r := [1, 7, 11]
	if skr({"ratybor": "bs_r4", "zoryana": "bs_z4", "bohdana": "bs_b4", "vseslav": "bs_v4"}.get(hero_id, "")) > 0: r.append(4)
	return r
const HERO_SKILL := {
	"ratybor": {"n": "Бойовий тупіт", "ic": "snail", "ds": "уповільнює всі ворожі загони на 3 раунди (−1 швидкості, ще −1 за кожні 10 інтелекту, до −3)"},
	"zoryana": {"n": "Залп стріл", "ic": "arrow-cluster", "ds": "стріли летять у всі ворожі загони: кожному 50 шкоди + 20 за кожне очко інтелекту"},
	"bohdana": {"n": "Клич ватажка", "ic": "heavy-lightning", "ds": "ініціатива своїх військ +1 (ще +1 за кожні 8 інтелекту) на 3 раунди і блискавка в найсильніший ворожий загін: 40 + 8 за очко інтелекту"},
	"vseslav": {"n": "Рунний оберіг", "ic": "stone-block", "ds": "захист своїх військ +2 (ще +1 за кожні 6 інтелекту) на 3 раунди"}}

func hero_skill_text(hid: String) -> String:
	var s: Dictionary = HERO_SKILL.get(hid, {})
	return "" if s.is_empty() else "%s: %s. Діє на початку 1, 7 і 11 раундів, мани не потребує; покращується у вкладці «Бойова навичка»." % [s.n, s.ds]

# ---------- класи героя ----------
const CLASSES := {
	"warrior": {"n": "Воїн", "ds": "Герой міцніший у бою: здоров'я, атака й захист +30%. Старт із мечниками.", "hp": 0.3, "army": {"sword": 10}},
	"mage": {"n": "Маг", "ds": "Інтелект +5, сила заклинань +20%, +10 мани. Знає «Крижану стрілу» від початку.", "int": 5, "spell": 0.2, "mana": 10, "book": ["frost"]},
	"commander": {"n": "Полководець", "ds": "Лідерство +100, золото +20%, ще один загін в армії. Старт із лучниками.", "lead": 100, "gold": 0.2, "stack": 1, "army": {"archer": 15}}}

func apply_class() -> void:
	var cl: Dictionary = CLASSES.get(hclass, CLASSES.warrior)
	for t in cl.get("army", {}):
		var done_ := false
		for a in army:
			if a[0] == t: a[1] = int(a[1]) + int(cl.army[t]); done_ = true
		if not done_: army.append([t, int(cl.army[t])])
	for sp_ in cl.get("book", []): book[sp_] = true

# ---------- складність: сила ворогів залежить від рівня героя ----------
const DIFF_N := ["Легка", "Звичайна", "Важка", "Дитяча"]

# ---------- реліквії: збирайте 3 уламки в таємних місцях ----------
const RELICS := {
	"sviatoslav": {"n": "Меч Святослава", "ds": "+3 атаки всім військам, шкода героя +25%.", "fx": {"atk": 3, "hdmg": 0.25}},
	"olha": {"n": "Корона Ольги", "ds": "+150 лідерства, +15% золота.", "fx": {"lead": 150, "gold": 0.15}},
	"volkh": {"n": "Посох Волхва", "ds": "+4 інтелекту, сила заклинань +25%.", "fx": {"int": 4, "spell": 0.25}}}
func relic_frag(id: String) -> String:
	var k := "frag:" + id
	relics[k] = int(relics.get(k, 0)) + 1
	if int(relics[k]) >= 3 and not relics.has(id):
		relics.erase(k); relics[id] = true
		return "Ви зібрали всі уламки — реліквію «%s» відновлено! %s" % [RELICS[id].n, RELICS[id].ds]
	return "Уламок реліквії «%s» (%d/3)." % [RELICS[id].n, int(relics.get(k, 0))]
func relic_next() -> String:
	for id in RELICS:
		if not relics.has(id): return id
	return ""

# ---------- престижні класи (з 20 рівня) ----------
const PRESTIGE := {
	"paladin": {"n": "Паладин", "from": "warrior", "ds": "+3 захисту військам, +500 здоров'я героя, герой лікується щоходу на 10%.", "fx": {"def": 3, "hhp": 500}},
	"archmage": {"n": "Архімаг", "from": "mage", "ds": "Сила заклинань +30%, +30 мани, +3 інтелекту.", "fx": {"spell": 0.3, "mana": 30, "int": 3}},
	"warlord": {"n": "Воєвода", "from": "commander", "ds": "+300 лідерства, +2 атаки військам, ще один загін.", "fx": {"lead": 300, "atk": 2}}}
func prestige_ready() -> String:
	if prestige != "" or lvl < 20: return ""
	for k in PRESTIGE: if PRESTIGE[k].from == hclass: return k
	return ""

# ---------- книга легенд ----------
const LORE := [
	["Про заснування", "Перший князь Звитяги заклав замок там, де впала зоря. Кажуть, її уламок досі під троном."],
	["Пісня про Святослава", "Меч Святослава кували три ночі в кузні гномів. На третю ніч у сталь вплели блискавку."],
	["Ольжина корона", "Княгиня Ольга не вела військ, але її слово зупиняло орди. Корона берегла її мудрість."],
	["Волхв і зима", "Старий волхв колись приспав Крижаного короля. Посох волхва — ключ до його сну."],
	["Безодня", "Під Мертвими землями лежить безодня без дна. Звідти раз на сто літ виходить її Повелитель."],
	["Ельфи лісу", "Ельфи не рахують років. Для них людське королівство — як весняна квітка: гарне й недовге."],
	["Гноми гір", "Гноми не забувають боргів. Ні добрих, ні лихих."],
	["Орчі степи", "Орки шанують лише силу. Переможи їхнього ватажка — і половина орди піде за тобою."],
	["Мандрівні боси", "Деякі чудовиська не мають дому. Вони блукають землями, поки їх не зупинить звитяжець."],
	["Шкатулка ярості", "У шкатулці замкнений дух давнього воїна. Він прокидається від люті битви."],
	["Морські змії", "Рибалки кажуть: у глибоких озерах живуть змії, старші за саме королівство."],
	["Турнір у столиці", "Раз на сезон у столиці збираються найкращі воїни. Переможець отримує титул і королівський дар."]]
func lore_find(rng: RandomNumberGenerator) -> String:
	var left := []
	for i in LORE.size(): if not lore.has(str(i)): left.append(i)
	if left.is_empty(): return ""
	var i: int = left[rng.randi() % left.size()]
	lore[str(i)] = true
	return LORE[i][0]

# ---------- втома армії ----------
func fatigue_add(v: float) -> void:
	fatigue = clampf(fatigue + v, 0.0, 100.0)
func fatigue_name() -> String:
	return "бадьорі" if fatigue < 30 else ("стомлені" if fatigue < 60 else ("виснажені" if fatigue < 85 else "ледь тримаються"))

# ---------- сезонні події за реальною датою ----------
const SEASONS := {"winter": ["Зимові свята", "На всіх землях сніг, ріки замерзли — по кризі можна ходити. Золото з боїв +20%, щодня — святковий подарунок."],
	"kupala": ["Купальська ніч", "Світляки над полями, досвід героя +20%."], "spring": ["Великодня весна", "Лідерство +50, вороги приносять писанки-скарби."],
	"tourney": ["Весняний турнір", "Турнір у столиці відкритий щодня, а переможець отримує подвійну нагороду."],
	"fair": ["Осінній ярмарок", "У всіх замках найм військ дешевший на 20%, а купці на дорогах трапляються частіше."],
	"dzyady": ["Осінні Дзяди", "Ночі довгі й страшні: нічних мар більше, але золото з них подвоєне."]}
## святковий режим: з 20 грудня до 7 січня — ялинка біля замку й сніг
func holiday() -> bool:
	if "--xmas" in OS.get_cmdline_user_args(): return true
	var d := Time.get_date_dict_from_system()
	return (int(d.month) == 12 and int(d.day) >= 20) or (int(d.month) == 1 and int(d.day) <= 7)

func season() -> String:
	var d := Time.get_date_dict_from_system()
	var m: int = d.month; var dd: int = d.day
	if (m == 12 and dd >= 15) or (m == 1 and dd <= 15): return "winter"
	if (m == 6 and dd >= 20) or (m == 7 and dd <= 10): return "kupala"
	if (m == 4 and dd >= 10) or (m == 5 and dd <= 10): return "spring"
	if m == 5 and dd > 10: return "tourney"
	if (m == 9 and dd >= 15) or (m == 10 and dd <= 25): return "fair"
	if (m == 10 and dd > 25) or (m == 11 and dd <= 5): return "dzyady"
	return ""
func foe_mult() -> float:
	return [1.0, 1.0, 1.5, 2.0][clampi(camp, 0, 3)] * (0.45 if diff == 3 else 1.0) * ([0.75, 0.88][int(reg().get("t", 0))] if int(reg().get("t", 0)) < 2 else 1.0 + 0.04 * maxf(0.0, float(int(reg().get("t", 0)) - 2))) * (1.0 + 0.6 * ngp) * (1.15 if event_on("eclipse") else 1.0) * [0.7, 1.0, 1.35, 1.0][clampi(diff, 0, 3)] * (1.0 + 0.06 * maxf(0.0, float(lvl - 1 - int(reg().get("t", 0)) * 2)))

func scale_st(st: Array) -> Array:
	var m := foe_mult()
	var out := []
	for a in st: out.append([a[0], maxi(1, roundi(int(a[1]) * m))])
	return out

# ---------- сюжет ----------
const STORY := [
	[0, "Король Ратибор кличе вас: з півночі сунуть орди, а в Мертвих землях прокинувся Повелитель безодні. Зберіть військо і пройдіть королівство від порталу до порталу."],
	[6, "Гонець приніс вісті: темні лицарі-суперники шукають вас на кожній землі. Остерігайтеся їхніх стягів — вони захоплюють поселення."],
	[12, "Старий друїд шепоче: «Брама безодні відкривається там, де земля горить». Шлях лежить на південний схід."],
	[18, "Ви здобули славу по всьому королівству. Але темрява густішає — вороги сильнішають з кожною землею."],
	[24, "Розвідники бачили Повелителя безодні: він збирає легіон біля останньої землі королівства."],
	[35, "Перед вами — фортеця Повелителя безодні. Переможіть його, і королівство буде врятоване!"]]
const BOSS_LAND := 35

const STORY2 := [
	[0, "Минуло пів року. З півночі прийшли вісті: Крижаний король пробудився і веде зиму на південь. Королівство знову кличе свого героя."],
	[12, "Ріки замерзають навіть улітку. Крижаний король шукає давні реліквії — не дайте йому їх знайти."],
	[24, "Північні клани присягнули Крижаному королю. Вороги сильніші, ніж будь-коли."],
	[35, "Перед вами крижана фортеця. Переможіть Крижаного короля і поверніть весну в королівство!"]]
const STORY3 := [
	[0, "З півдня прийшов караван без живих людей: лише мумії ведуть верблюдів. Султан-чорнокнижник пробудив мертвих пісків і йде на королівство."],
	[12, "Пісок засипає ріки й поля. Оази висихають, а скорпіони виповзають навіть у лісах."],
	[24, "Джерела магії слабнуть: Султан збирає силу всіх гробниць пустелі."],
	[35, "Перед вами палац Султана посеред мертвих пісків. Переможіть чорнокнижника — і поверніть королівству воду й життя!"]]
func land_name(i: int) -> String:
	return ({2: "Північ: ", 3: "Пустеля: "}.get(camp, "")) + str(Db.REGS[i].name)

func story_text(land_i: int) -> String:
	if camp >= 3:
		for s4 in STORY3:
			if int(s4[0]) == land_i: return str(s4[1])
		return ""
	if camp >= 2:
		for s3 in STORY2:
			if int(s3[0]) == land_i: return str(s3[1])
		return ""
	for s2 in STORY:
		if int(s2[0]) == land_i: return str(s2[1])
	return ""

func lead_total() -> int:
	return lead + int(bonus().lead) + 30 * skr("lead") + int(CLASSES.get(hclass, {}).get("lead", 0))

func price_of(id: String) -> int:
	return int(Db.ITEMS.rar[int(item(id).tier)].p) * lv_of(id)

func give_item(id: String) -> void:
	id = migrate_id(id)
	if id == "": return
	bag.append(id); found[id] = true

# випадковий предмет для землі рівня t (0..10): чим далі, тим рідкісніший
func roll_item(t: int, rng: RandomNumberGenerator) -> String:
	var r := rng.randf()
	var p3 := minf(0.6, 0.05 + 0.1 * t); var p1 := maxf(0.0, 0.8 - 0.15 * t)
	var tier := 3 if r < p3 else (1 if r < p3 + p1 else 2)
	if ngp > 0 and tier < 3 and rng.randf() < 0.25 * ngp: tier += 1
	# рідкісна удача: легендарна річ (2% + 0,6% за рівень землі), лише ще не знайдена й не трофей боса
	if rng.randf() < 0.02 + 0.006 * t:
		var legs := []
		for k in Db.ITEMS.items:
			var it: Dictionary = Db.ITEMS.items[k]
			if int(it.tier) == 4 and not it.get("boss", false) and not found.has(k): legs.append(k)
		if legs.size() > 0: return legs[rng.randi() % legs.size()]
	var pool: Array = Db.GEN[tier].filter(func(x): return not found.has(x))
	if pool.is_empty(): pool = Db.GEN[tier]
	return pool[rng.randi() % pool.size()]

# особисті характеристики героя як бойового юніта (рівень ×3 + спорядження)
func hero_unit_stats() -> Dictionary:
	var b := bonus()
	var m := 1.0 + float(b.hdmg) + 0.12 * skr("hblade")
	var cm := 1.0 + float(CLASSES.get(hclass, CLASSES.warrior).get("hp", 0.0))
	var hp := roundi((3 * (150 + 40 * lvl) + int(b.hhp)) * (1.0 + 0.15 * skr("hvit")) * cm)
	return {"hp": hp, "a": roundi((3 * (8 + lvl) + int(b.hatk) + 4 * skr("hstr")) * cm), "d": roundi((3 * (8 + lvl) + int(b.hdef) + 4 * skr("harm")) * cm),
		"dmg": [roundi(3 * (12 + 3 * lvl) * m), roundi(3 * (18 + 4 * lvl) * m)], "sp": 4 + int(b.hspd) + skr("hswift")}

# ---------- навички героя (дерево) ----------
var sk := {}        # id -> ранг
var sp := 3         # очки навичок (3 гілки армії), +3 за рівень
var hsp := 1        # окремі очки гілки «Герой», +1 за рівень
const SPL := 3
const BR := [["Сила", "#c2283a", "Військова справа: атака, захист і бій"], ["Дух", "#2f8f4a", "Командування: лідерство, золото й бойовий дух"],
	["Магія", "#2f5fd0", "Чарівництво: мана, сила й нові заклинання"], ["Герой", "#d8a030", "Особисто герой: здоров’я, сила й бойові прийоми. Має власні очки."],
	["Бойова навичка", "#b070ff", "Покращення навички героя, що спрацьовує на 1, 7 і 11 раунді. Очки: 1 за кожен рівень героя"], ["Зорі", "#6fb4ff", "Мапа зірок: пасивні бонуси. З 20 рівня — 2 зорі за кожен новий рівень"]]
# b — гілка, p — [рядок, стовпець], ic — іконка game-icons, req — що треба вивчити раніше
const SK := [
	# --- бойова навичка (b 4): лише для свого героя ---
	{"id": "bs_r1", "b": 4, "hero": "ratybor", "p": [0, 0], "ic": "snail", "n": "Важкий крок", "max": 3},
	{"id": "bs_r2", "b": 4, "hero": "ratybor", "p": [0, 1], "ic": "hourglass", "n": "Довгий гул", "max": 3},
	{"id": "bs_r3", "b": 4, "hero": "ratybor", "p": [0, 2], "ic": "boot-stomp", "n": "Струс землі", "max": 3},
	{"id": "bs_z1", "b": 4, "hero": "zoryana", "p": [0, 0], "ic": "bullseye", "n": "Гострі наконечники", "max": 3},
	{"id": "bs_z2", "b": 4, "hero": "zoryana", "p": [0, 1], "ic": "arrow-cluster", "n": "Другий залп", "max": 3},
	{"id": "bs_z3", "b": 4, "hero": "zoryana", "p": [0, 2], "ic": "fire", "n": "Вогняні стріли", "max": 3},
	{"id": "bs_b1", "b": 4, "hero": "bohdana", "p": [0, 0], "ic": "sprint", "n": "Бойовий запал", "max": 3},
	{"id": "bs_b2", "b": 4, "hero": "bohdana", "p": [0, 1], "ic": "heavy-lightning", "n": "Гнів неба", "max": 3},
	{"id": "bs_b3", "b": 4, "hero": "bohdana", "p": [0, 2], "ic": "broadsword", "n": "Натхнення", "max": 3},
	{"id": "bs_v1", "b": 4, "hero": "vseslav", "p": [0, 0], "ic": "stone-block", "n": "Міцніші руни", "max": 3},
	{"id": "bs_v2", "b": 4, "hero": "vseslav", "p": [0, 1], "ic": "hourglass", "n": "Довгий оберіг", "max": 3},
	{"id": "bs_v3", "b": 4, "hero": "vseslav", "p": [0, 2], "ic": "health-increase", "n": "Цілюща руна", "max": 3},
	{"id": "bs_r4", "b": 4, "hero": "ratybor", "p": [2, 1], "ic": "rally-the-troops", "n": "Четвертий заклик", "max": 1, "req": [["bs_r1", 2], ["bs_r2", 2], ["bs_r3", 2]]},
	{"id": "bs_z4", "b": 4, "hero": "zoryana", "p": [2, 1], "ic": "rally-the-troops", "n": "Четвертий заклик", "max": 1, "req": [["bs_z1", 2], ["bs_z2", 2], ["bs_z3", 2]]},
	{"id": "bs_b4", "b": 4, "hero": "bohdana", "p": [2, 1], "ic": "rally-the-troops", "n": "Четвертий заклик", "max": 1, "req": [["bs_b1", 2], ["bs_b2", 2], ["bs_b3", 2]]},
	{"id": "bs_v4", "b": 4, "hero": "vseslav", "p": [2, 1], "ic": "rally-the-troops", "n": "Четвертий заклик", "max": 1, "req": [["bs_v1", 2], ["bs_v2", 2], ["bs_v3", 2]]},
	# --- мапа зірок (b 5): пасивні бонуси ---
	{"id": "st_perun", "b": 5, "p": [0, 0], "ic": "broadsword", "n": "Зоря Перуна", "max": 3, "fx": {"atk": 1}},
	{"id": "st_veles", "b": 5, "p": [0, 1], "ic": "edged-shield", "n": "Зоря Велеса", "max": 3, "fx": {"def": 1}},
	{"id": "st_mokosh", "b": 5, "p": [0, 2], "ic": "crown", "n": "Зоря Мокоші", "max": 3, "fx": {"lead": 80}},
	{"id": "st_stryboh", "b": 5, "p": [1, 0], "ic": "sprint", "n": "Зоря Стрибога", "max": 3, "fx": {"hspd": 1}, "req": [["st_perun", 1]]},
	{"id": "st_khors", "b": 5, "p": [1, 1], "ic": "sunbeams", "n": "Зоря Хорса", "max": 3, "fx": {"int": 2}, "req": [["st_veles", 1]]},
	{"id": "st_dazhboh", "b": 5, "p": [1, 2], "ic": "two-coins", "n": "Зоря Дажбога", "max": 3, "fx": {"gold": 0.1}, "req": [["st_mokosh", 1]]},
	{"id": "st_svaroh", "b": 5, "p": [2, 0], "ic": "health-increase", "n": "Зоря Сварога", "max": 3, "fx": {"hhp": 250}, "req": [["st_stryboh", 1]]},
	{"id": "st_lado", "b": 5, "p": [2, 1], "ic": "magic-swirl", "n": "Зоря Ладо", "max": 3, "fx": {"spell": 0.06, "mana": 10}, "req": [["st_khors", 1]]},
	{"id": "st_yarylo", "b": 5, "p": [2, 2], "ic": "upgrade", "n": "Зоря Ярила", "max": 3, "fx": {"xp": 0.1}, "req": [["st_dazhboh", 1]]},
	{"id": "st_way", "b": 5, "p": [3, 1], "ic": "stars-stack", "n": "Чумацький шлях", "max": 1, "fx": {"atk": 2, "def": 2, "spd": 1}, "req": [["st_svaroh", 2], ["st_lado", 2], ["st_yarylo", 2]]},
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
	{"id": "hpalis", "b": 3, "p": [3, 1], "ic": "wooden-fence", "n": "Фортифікатор", "max": 1, "req": [["harm", 2]]},
]

func skr(id: String) -> int:
	return int(sk.get(id, 0))

func sk_def(id: String) -> Dictionary:
	for x in SK:
		if x.id == id: return x
	return {}

func sk_ds(id: String, r: int) -> String:
	var xd := sk_def(id)
	if int(xd.get("b", -1)) == 5:
		var parts := []
		var fx: Dictionary = xd.fx
		var nm := {"atk": "атака військ +%s", "def": "захист військ +%s", "lead": "лідерство +%s", "hspd": "швидкість героя +%s", "int": "інтелект +%s", "gold": "золото +%s%%", "hhp": "здоров'я героя +%s", "spell": "сила заклинань +%s%%", "mana": "мана +%s", "xp": "досвід +%s%%", "spd": "швидкість військ +%s"}
		for kk in fx:
			var v: float = float(fx[kk]) * r
			parts.append(nm.get(kk, kk + " +%s") % (str(roundi(v * 100)) if kk in ["gold", "spell", "xp"] else str(roundi(v))))
		return ", ".join(parts)
	match id:
		"bs_r1": return "уповільнення сильніше на %d (межа −%d)" % [r, 3 + r]
		"bs_r2", "bs_v2": return "діє на %d раунд%s довше" % [r, "и" if r > 1 else ""]
		"bs_r3": return "тупіт ще й ранить кожен ворожий загін: %d + %d за очко інтелекту" % [30 * r, 5 * r]
		"bs_z1": return "шкода залпу +%d%%" % (15 * r)
		"bs_z2": return "другий залп у найсильніший ворожий загін: %d%% шкоди" % [[0, 30, 60, 100][r]]
		"bs_z3": return "уражені загони втрачають %d захисту на 3 раунди" % r
		"bs_b1": return "ініціатива військ ще +%d" % r
		"bs_b2": return "блискавка сильніша на %d%%" % (25 * r)
		"bs_b3": return "атака ваших військ +%d на 3 раунди" % r
		"bs_v1": return "захист ще +%d" % r
		"bs_v3": return "лікує кожен ваш загін: %d + %d за очко інтелекту (повертає полеглих)" % [20 * r, 4 * r]
		"bs_r4", "bs_z4", "bs_b4", "bs_v4": return "навичка спрацьовує ще й на 4 раунді"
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
		"hpalis": return "на початку кожного бою перед стрільцями сам з'являється частокіл"
		"hblade": return "шкода героя +%d%%" % (12 * r)
		"hswift": return "швидкість героя +%d" % r
		"hlife": return "раз за бій герой не гине від смертельного удару, а лишається з 30% здоров’я"
		"hcrit": return "%d%% шанс, що удар героя буде критичним (×2)" % (10 * r)
		"hduel": return "вороги не відповідають на удари героя"
	return ""

# очки бойової навички: 1 за кожен рівень героя після першого; зорі: 2 за кожен рівень з 20-го
func _spent(br: int) -> int:
	var n := 0
	for x in SK: if int(x.b) == br: n += skr(x.id)
	return n
func bs_pts() -> int: return maxi(0, lvl - 1 - _spent(4))
func stars_total() -> int: return maxi(0, lvl - 19) * 2
func star_pts() -> int: return maxi(0, stars_total() - _spent(5))

func sk_req_ok(x: Dictionary) -> bool:
	for rq in x.get("req", []):
		if skr(rq[0]) < int(rq[1]): return false
	return true

func sk_learn(id: String) -> bool:
	var x := sk_def(id)
	if x.is_empty() or skr(id) >= int(x.max) or not sk_req_ok(x): return false
	if int(x.b) == 4:
		if bs_pts() < 1 or str(x.get("hero", "")) != hero_id: return false
		sk[id] = skr(id) + 1; return true
	if int(x.b) == 5:
		if star_pts() < 1: return false
		sk[id] = skr(id) + 1; return true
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
	return mini(5 + skr("legion") + int(CLASSES.get(hclass, {}).get("stack", 0)) + (1 if prestige == "warlord" else 0), Db.SLOT.size())

func hero_int() -> int:
	return 2 + lvl + int(CLASSES.get(hclass, {}).get("int", 0)) + int(bonus().int) + skr("wis") + 2 * skr("mind") + 5 * skr("genius")

func mana_max() -> int:
	return 20 + 4 * (lvl - 1) + 2 * hero_int() + int(bonus().mana) + 5 * skr("wis") + 5 * skr("med") + int(CLASSES.get(hclass, {}).get("mana", 0))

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
		if skr(pair[1]) == 0 and not book.has(pair[0]): locked.append(pair[0])
	for xs in ["mshield", "frost", "rally", "holy", "resur", "curse", "drainlife", "roots", "bark"]:
		if not book.has(xs): locked.append(xs)
	b.locked = locked
	if blessing > 0: b.atk += 2; b.def += 2
	b.start_mana = float(b.get("start_mana", 0)) + well_mana
	var cl: Dictionary = CLASSES.get(hclass, CLASSES.warrior)
	b.spell += float(cl.get("spell", 0)); b.rng += float(cl.get("rng", 0))
	b.palis = skr("hpalis")
	b.hregen = 0.1 * skr("hregen") + (0.1 if "marta" in comps else 0.0) + (0.1 if prestige == "paladin" else 0.0); b.hlife = skr("hlife") > 0; b.hcrit = 0.1 * skr("hcrit"); b.hduel = skr("hduel") > 0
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
		if q.state != "active" or int(q.get("tland", q.land) if q.type == "cross" else q.land) != land_i: continue
		if q.type == "rg_floor":   # рогалик: дійти до поверху (рахується найкращий забіг)
			if type == "rg_floor" and int(key) > int(q.prog):
				q.prog = mini(int(key), int(q.need))
				if int(q.prog) >= int(q.need): q.state = "ready"; done_now.append(q)
			continue
		var hit := false
		match q.type:
			"kills": hit = type == "kill"
			"chests": hit = type == "chest"
			"flags": hit = type == "flag"
			"guard": hit = type == "guard"
			"rg_win", "rg_elite", "rg_boss": hit = type == q.type
			"hunt", "treasure", "escort", "defend", "cross": hit = key != "" and key == str(q.get("target", ""))
		if hit:
			q.prog = int(q.prog) + 1
			if int(q.prog) >= int(q.need):
				q.state = "ready"; done_now.append(q)
	return done_now
