extends Node
## Режим «Рогалик»: короткий забіг на 12 поверхів-розвилок із випадковою картою.
## Після кожного бою — вибір однієї з трьох нагород; поразка завершує забіг.
## За пройдені поверхи даються Іскри, за які відкриваються постійні бонуси.
## Має власне збереження (user://rogue_run.json) і не чіпає слоти пригоди.

const RUN_FILE := "user://rogue_run.json"
const FLOORS := 12
const GOLD := Color("#e8c66a")

const HEROES := {
	"ratybor": {"n": "Ратибор", "army": [["sword", 30], ["pike", 24], ["archer", 26]]},
	"zoryana": {"n": "Зоряна", "army": [["archer", 34], ["ranger", 10], ["pike", 22]]},
	"bohdana": {"n": "Богдана", "army": [["sword", 26], ["cav", 6], ["archer", 24]]},
	"vseslav": {"n": "Всеслав", "army": [["sword", 24], ["priest", 8], ["archer", 22]]}}

const KINDS := {
	"fight": ["Бій", "#e0d6c0"], "elite": ["Елітний бій", "#ff9a6a"], "camp": ["Табір", "#8fe08a"],
	"shop": ["Торговець", "#ffd36b"], "chest": ["Скарб", "#9fd0ff"], "event": ["Подія", "#d9a8ff"], "boss": ["Бос", "#ff5a5a"]}

## реліквії: бонуси на весь забіг (ключі — як у бонусах героя в бою)
const RELICS := [
	{"id": "r_atk", "n": "Меч предків", "ds": "атака військ +2", "fx": {"atk": 2}},
	{"id": "r_def", "n": "Щит пращурів", "ds": "захист військ +2", "fx": {"def": 2}},
	{"id": "r_init", "n": "Ріг світанку", "ds": "ініціатива військ +1", "fx": {"init": 1}},
	{"id": "r_spd", "n": "Чоботи вітру", "ds": "швидкість військ +1", "fx": {"spd": 1}},
	{"id": "r_spell", "n": "Посох мудреця", "ds": "сила заклинань +20%", "fx": {"spell": 0.2}},
	{"id": "r_crit", "n": "Око сокола", "ds": "шанс подвійного удару +10%", "fx": {"crit": 0.1}},
	{"id": "r_mana", "n": "Чаша мани", "ds": "+12 мани на початку бою", "fx": {"start_mana": 12}},
	{"id": "r_drain", "n": "Кривавий оберіг", "ds": "10% завданої шкоди лікує загін", "fx": {"drain": 0.1}},
	{"id": "r_int", "n": "Книга зірок", "ds": "інтелект героя +3 (сильніша бойова навичка)", "fx": {"int": 3}},
	{"id": "r_gold", "n": "Гаманець скнари", "ds": "золото за бої +40%", "fx": {"goldk": 0.4}}]

## постійні бонуси за Іскри
const UNLOCKS := [
	{"id": "u_gold", "n": "Скарбничка", "ds": "починати зі 150 золота", "cost": 8},
	{"id": "u_temper", "n": "Загартування", "ds": "атака й захист військ +1 з першого бою", "cost": 12},
	{"id": "u_extra", "n": "Запасний загін", "ds": "на старті ще один загін", "cost": 15},
	{"id": "u_four", "n": "Четвертий вибір", "ds": "після бою — 4 нагороди на вибір замість 3", "cost": 18},
	{"id": "u_rare", "n": "Рідкісна здобич", "ds": "нові загони в нагородах сильніші", "cost": 22},
	{"id": "u_revive", "n": "Друге дихання", "ds": "раз за забіг після поразки армія відроджується наполовину", "cost": 28}]

var main: Node
var run := {}            # поточний забіг
var in_battle := false
var _bk := {}            # збережений стан пригоди на час бою рогалика

# ---------- мета-прогрес ----------
func meta() -> Dictionary:
	var m: Dictionary = Snd.cfg.get("rogue", {})
	for k in ["sparks", "best", "wins", "runs"]: if not m.has(k): m[k] = 0
	if not m.has("unl"): m.unl = []
	return m
func _save_meta(m: Dictionary) -> void: Snd.cfg.rogue = m; Snd.save_cfg()
func has_unl(id: String) -> bool: return (meta().unl as Array).has(id)

func has_run() -> bool: return FileAccess.file_exists(RUN_FILE)
func _save_run() -> void:
	var f := FileAccess.open(RUN_FILE, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(run)); f.close()
func _load_run() -> bool:
	if not has_run(): return false
	var j = JSON.parse_string(FileAccess.get_file_as_string(RUN_FILE))
	if typeof(j) != TYPE_DICTIONARY or not j.has("map"): return false
	run = j
	for a in run.army: a[1] = int(a[1])
	return true
func _end_run() -> void:
	run = {}
	if has_run(): DirAccess.remove_absolute(ProjectSettings.globalize_path(RUN_FILE))

func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new(); r.seed = int(run.seed) + int(run.step) * 7919; return r

static func power(st: Array) -> float:
	var p := 0.0
	for a in st: if Db.U.has(a[0]): p += float(Db.U[a[0]].hp) * int(a[1])
	return p

# ---------- головне вікно режиму ----------
func open() -> void:
	var d: Control = main._dialog()
	var m := meta()
	d._title("Рогалик")
	d._text("Короткий забіг на %d поверхів: на кожному обираєте шлях — бій, табір, торговця, скарб чи подію. Після бою — одна з трьох нагород. Втрати лишаються, поразка завершує забіг. За пройдені поверхи даються [color=#ffd36b]Іскри[/color] для постійних бонусів.\nРекорд: поверх %d · перемог: %d · забігів: %d · Іскри: [b]%d[/b]" % [FLOORS, int(m.best), int(m.wins), int(m.runs), int(m.sparks)], 16)
	if has_run() and _load_run():
		d._btn("Продовжити забіг (поверх %d, %s)" % [int(run.floor) + 1, HEROES[run.hero].n], func(): d.queue_free(); show_map())
	d._btn("Новий забіг", func(): d.queue_free(); _hero_pick())
	d._btn("Постійні бонуси (Іскри: %d)" % int(m.sparks), func(): d.queue_free(); _unlocks())
	d._btn("Назад", func(): d.queue_free())
	d._focus_first()

func _unlocks() -> void:
	var d: Control = main._dialog()
	var m := meta()
	d._title("Постійні бонуси")
	d._text("Іскри: [b][color=#ffd36b]%d[/color][/b]. Бонуси діють у кожному наступному забігу." % int(m.sparks), 16)
	for u in UNLOCKS:
		var got := (m.unl as Array).has(u.id)
		var b: Button = d._btn(("✓ " if got else "") + "%s — %s%s" % [u.n, u.ds, "" if got else " (%d Іскор)" % int(u.cost)], func():
			if got or int(m.sparks) < int(u.cost): return
			m.sparks = int(m.sparks) - int(u.cost); (m.unl as Array).append(u.id); _save_meta(m)
			d.queue_free(); _unlocks())
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.add_theme_font_size_override("font_size", 16)
		b.disabled = got or int(m.sparks) < int(u.cost)
	d._btn("Назад", func(): d.queue_free(); open())
	d._focus_first()

func _hero_pick() -> void:
	var d: Control = main._dialog()
	d._title("Оберіть героя")
	for hid in HEROES:
		var st: Array = HEROES[hid].army
		var b: Button = d._btn("%s — %s\n%s" % [HEROES[hid].n, G.HERO_SKILL.get(hid, {}).get("n", ""), ", ".join(st.map(func(a): return "%s ×%d" % [Db.U[a[0]].n, a[1]]))], func(): d.queue_free(); _new_run(hid))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.add_theme_font_size_override("font_size", 16); b.custom_minimum_size = Vector2(0, 64)
	d._btn("Назад", func(): d.queue_free(); open())
	d._focus_first()

# ---------- новий забіг і карта ----------
func _new_run(hid: String) -> void:
	var m := meta(); m.runs = int(m.runs) + 1; _save_meta(m)
	run = {"hero": hid, "seed": randi(), "step": 0, "floor": 0, "lane": -1, "gold": 150 if has_unl("u_gold") else 40,
		"army": (HEROES[hid].army as Array).duplicate(true), "relics": [], "fx": {}, "revive": has_unl("u_revive"), "elites": 0, "kills": 0}
	if has_unl("u_temper"): run.fx = {"atk": 1, "def": 1}
	if has_unl("u_extra"): run.army.append(["monk" if Db.U.has("monk") else "pike", 14])
	run.map = _gen_map()
	_save_run(); show_map()

func _gen_map() -> Array:
	var r := RandomNumberGenerator.new(); r.seed = int(run.seed)
	var fl := []
	for f in FLOORS - 1:
		var lanes := [0, 1, 2]
		if r.randf() < 0.35: lanes.remove_at(r.randi() % 3)
		var row := []
		for l in lanes:
			var k := "fight"
			var x := r.randf()
			if f == 0: k = "fight"
			elif f == 5: k = "camp" if l == lanes[0] else ("shop" if x < 0.5 else "fight")
			elif f == FLOORS - 2: k = "camp" if x < 0.5 else "shop"
			elif f >= 3 and x < 0.2: k = "elite"
			elif x < 0.32: k = "event"
			elif x < 0.42: k = "chest"
			elif x < 0.5: k = "shop"
			elif x < 0.56 and f >= 2: k = "camp"
			row.append({"l": l, "k": k})
		fl.append(row)
	fl.append([{"l": 1, "k": "boss"}])
	return fl

func _reachable() -> Array:
	var f := int(run.floor)
	if f >= run.map.size(): return []
	var row: Array = run.map[f]
	if int(run.lane) < 0 or f == run.map.size() - 1: return row
	var out := row.filter(func(n): return absi(int(n.l) - int(run.lane)) <= 1)
	return out if out.size() else row

func show_map() -> void:
	var d: Control = main._dialog()
	d._title("Рогалик — поверх %d з %d" % [int(run.floor) + 1, FLOORS])
	var rl := ", ".join((run.relics as Array).map(func(id): return _relic(id).n))
	d._text("%s · золото [color=#ffd36b]%d[/color] · армія: %s%s" % [HEROES[run.hero].n, int(run.gold), _army_txt(run.army), ("\nРеліквії: " + rl) if rl != "" else ""], 15)
	var reach := _reachable()
	var sc: VBoxContainer = d._scroll(360)
	for fi in range(run.map.size() - 1, -1, -1):
		var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 8); hb.alignment = BoxContainer.ALIGNMENT_CENTER; sc.add_child(hb)
		var lb := Label.new(); lb.text = "%2d" % (fi + 1); lb.custom_minimum_size = Vector2(30, 0); lb.modulate = Color(1, 1, 1, 0.5); hb.add_child(lb)
		for l in 3:
			var nd = null
			for n in run.map[fi]: if int(n.l) == l: nd = n
			if nd == null or (fi == run.map.size() - 1 and l != 1):
				var sp := Control.new(); sp.custom_minimum_size = Vector2(170, 40); hb.add_child(sp); continue
			var b := Button.new(); b.custom_minimum_size = Vector2(170, 40); b.add_theme_font_size_override("font_size", 16)
			b.text = KINDS[nd.k][0]; b.add_theme_color_override("font_color", Color(KINDS[nd.k][1]))
			var can := fi == int(run.floor) and reach.has(nd)
			b.disabled = not can
			if fi < int(run.floor): b.modulate = Color(1, 1, 1, 0.35 if not (fi == int(run.floor) - 1 and l == int(run.lane)) else 0.8)
			var node: Dictionary = nd
			b.pressed.connect(func(): d.queue_free(); _enter(node))
			hb.add_child(b)
	var hb2 := HBoxContainer.new(); hb2.add_theme_constant_override("separation", 8); d.box.add_child(hb2)
	d._btn("Здатися", func():
		d.queue_free(); _game_over(false), hb2)
	d._btn("До меню (забіг збережено)", func(): d.queue_free(), hb2)
	await d.get_tree().process_frame
	for c in sc.get_children():
		for b2 in c.get_children():
			if b2 is Button and not b2.disabled: b2.grab_focus(); return

func _army_txt(st: Array) -> String:
	return ", ".join(st.map(func(a): return "%s ×%d" % [Db.U[a[0]].n, int(a[1])]))

func _relic(id: String) -> Dictionary:
	for r in RELICS: if r.id == id: return r
	return {"n": id, "ds": "", "fx": {}}

func _add_fx(fx: Dictionary) -> void:
	for k in fx: run.fx[k] = float(run.fx.get(k, 0.0)) + float(fx[k])

func _add_unit(t: String, n: int) -> void:
	for a in run.army:
		if a[0] == t: a[1] = int(a[1]) + n; return
	if run.army.size() >= 7:
		# місця немає — підкріплюємо найслабший загін
		var w: Array = run.army[0]
		for a in run.army: if power([a]) < power([w]): w = a
		w[1] = int(w[1]) + maxi(1, roundi(power([[t, n]]) / float(Db.U[w[0]].hp))); return
	run.army.append([t, n])

# ---------- поверхи ----------
func _enter(nd: Dictionary) -> void:
	run.lane = int(nd.l); run.step = int(run.step) + 1
	match str(nd.k):
		"fight", "elite", "boss": _fight(str(nd.k))
		"camp": _camp()
		"shop": _shop()
		"chest": _chest()
		"event": _event()

func _next_floor() -> void:
	run.floor = int(run.floor) + 1
	_save_run()
	if int(run.floor) >= FLOORS: _game_over(true); return
	show_map()

## пул військ за рівнем поверху (з земель відповідного рівня)
func _pool(tier: int) -> Array:
	var out := []
	for R in Db.REGS:
		if absi(int(R.get("t", 0)) - tier) > 1: continue
		for gk in R.groups:
			for s2 in R.groups[gk].st:
				if Db.U.has(s2[0]) and not Db.player_only(s2[0]) and not out.has(s2[0]): out.append(s2[0])
	return out

func _tier() -> int: return clampi(int(round(int(run.floor) * 0.8)), 0, 9)

func _fight(kind: String) -> void:
	var r := _rng()
	var f := int(run.floor)
	var pool := _pool(_tier())
	var base := 700.0 * pow(1.27, f)
	var budget: float = maxf(base, power(run.army) * (0.55 + 0.03 * f)) * {"fight": 1.0, "elite": 1.35, "boss": 1.5}[kind]
	var n := 3 + r.randi() % 4
	var picks := []
	while picks.size() < n and pool.size() > 0:
		var i := r.randi() % pool.size(); picks.append(pool[i]); pool.remove_at(i)
	var foe := []
	if kind == "boss":
		var bt: String = ["bonedragon", "reddragon", "hydra", "lich"].filter(func(t): return Db.U.has(t))[r.randi() % 2]
		var bn := maxi(1, roundi(budget * 0.35 / float(Db.U[bt].hp)))
		foe.append([bt, bn]); budget *= 0.65
		if picks.size() > 4: picks.resize(4)
	for t in picks:
		foe.append([t, maxi(1, roundi(budget / picks.size() / float(Db.U[t].hp)))])
	var lands := range(Db.REGS.size()).filter(func(i): return absi(int(Db.REGS[i].get("t", 0)) - _tier()) <= 1)
	var biome: String = str(Db.REGS[lands[r.randi() % lands.size()]].get("bn", "meadow")) if lands.size() else "meadow"
	run.cur = kind; _save_run()
	_start_battle(foe, "%s · поверх %d" % [KINDS[kind][0], f + 1], biome, ["", "", "", "rain", "fog", "night"][r.randi() % 6] if kind != "boss" else "night")

func _start_battle(foe: Array, title: String, biome: String, weather: String) -> void:
	_bk = {"hero_id": G.hero_id, "sk": G.sk}
	G.hero_id = str(run.hero); G.sk = {}
	main.setup_box.get_parent().get_parent().visible = false; main.menu_bg.visible = false
	main._hero_stats(3 + int(run.floor))
	var bt: Node = main.battle
	# інтелект героя росте з поверхами (бойова навичка не має з першого бою змітати все поле)
	bt.hero_int = 1 + int(run.floor) / 2 + int(run.fx.get("int", 0))
	var hb := {}
	for k in run.fx:
		if k in ["int", "goldk"]: continue
		hb[k] = run.fx[k]
	bt.hb = hb; bt.ranks = {}; bt.weather = weather; bt.foe_hero = 0; bt.siege = false; bt.siege_def = false; bt.pet_t = ""; bt.map_mode = false
	bt.view.set_banner(Color("#7a3fb0"), "")
	bt.visible = true; bt.set_world(true)
	Db.apply_biome(bt.view, biome)
	Snd.music("battle2"); Engine.time_scale = float(Snd.cfg.get("speed", 1.0))
	in_battle = true
	bt.start(run.army, foe, "Рогалик: " + title)

## викликає Main після завершення бою рогалика
func battle_done(res: String, surv: Array) -> void:
	in_battle = false
	if _bk.has("hero_id"): G.hero_id = _bk.hero_id; G.sk = _bk.sk; _bk = {}
	if res != "win":
		if bool(run.get("revive", false)):
			run.revive = false
			for a in run.army: a[1] = maxi(1, int(a[1]) / 2)
			_save_run()
			var d: Control = main._dialog()
			d._title("Друге дихання")
			d._text("Поразка… але армія відроджується наполовину. Спробуйте інший шлях або цей самий бій ще раз.", 17)
			d._btn("До карти", func(): d.queue_free(); show_map())
			return
		_game_over(false); return
	run.army = surv
	var kind := str(run.get("cur", "fight"))
	if kind == "elite": run.elites = int(run.elites) + 1
	var gold := roundi((30 + 12 * int(run.floor)) * (1.0 + float(run.fx.get("goldk", 0.0))) * (1.8 if kind == "elite" else 1.0))
	run.gold = int(run.gold) + gold
	if kind == "boss":
		run.floor = FLOORS; _save_run(); _game_over(true); return
	_save_run()
	_rewards(gold, kind == "elite")

func _unit_offer(r: RandomNumberGenerator, strong: bool) -> Array:
	var pool := _pool(_tier() + (2 if strong or has_unl("u_rare") else 1))
	var t: String = pool[r.randi() % pool.size()] if pool.size() else "sword"
	var budget := maxf(250.0 * pow(1.25, int(run.floor)), power(run.army) * 0.22) * (1.4 if strong else 1.0)
	return [t, maxi(1, roundi(budget / float(Db.U[t].hp)))]

func _rewards(gold: int, elite: bool) -> void:
	var r := _rng()
	var opts := []
	var nopt := 4 if has_unl("u_four") else 3
	var free_relics := RELICS.filter(func(x): return not (run.relics as Array).has(x.id))
	var kinds := ["unit", "reinf", "relic", "unit", "gold"]
	if elite: kinds = ["relic", "unit", "relic", "reinf"]
	for i in nopt:
		var k: String = kinds[(i + r.randi() % 2) % kinds.size()] if i > 0 else kinds[0]
		if k == "relic" and free_relics.is_empty(): k = "unit"
		match k:
			"unit":
				var u := _unit_offer(r, elite)
				opts.append({"k": "unit", "t": u[0], "n": u[1], "txt": "Новий загін: %s ×%d" % [Db.U[u[0]].n, u[1]]})
			"reinf":
				var a: Array = run.army[r.randi() % run.army.size()] if run.army.size() else ["sword", 10]
				var add := maxi(2, roundi(int(a[1]) * 0.4))
				opts.append({"k": "reinf", "t": a[0], "n": add, "txt": "Підкріплення: %s +%d" % [Db.U[a[0]].n, add]})
			"relic":
				var rl: Dictionary = free_relics[r.randi() % free_relics.size()]; free_relics.erase(rl)
				opts.append({"k": "relic", "id": rl.id, "txt": "Реліквія «%s»: %s" % [rl.n, rl.ds]})
			"gold":
				var g := 60 + 20 * int(run.floor)
				opts.append({"k": "gold", "n": g, "txt": "Скарбничка: +%d золота" % g})
	var d: Control = main._dialog()
	d._title("Перемога!" if not elite else "Перемога над елітою!")
	d._text("Здобуто [color=#ffd36b]%d золота[/color]. Армія: %s\nОберіть нагороду:" % [gold, _army_txt(run.army)], 16)
	for o in opts:
		var op: Dictionary = o
		var b: Button = d._btn(op.txt, func():
			d.queue_free(); _take(op); _next_floor())
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.add_theme_font_size_override("font_size", 17)
	d._focus_first()

func _take(o: Dictionary) -> void:
	match str(o.k):
		"unit", "reinf": _add_unit(str(o.t), int(o.n))
		"relic": (run.relics as Array).append(o.id); _add_fx(_relic(str(o.id)).fx)
		"gold": run.gold = int(run.gold) + int(o.n)

func _camp() -> void:
	var d: Control = main._dialog()
	d._title("Табір")
	d._text("Багаття, відпочинок і тиша. Армія: %s" % _army_txt(run.army), 16)
	d._btn("Відпочити: усі загони +25%", func():
		for a in run.army: a[1] = int(a[1]) + maxi(1, roundi(int(a[1]) * 0.25))
		d.queue_free(); _next_floor())
	d._btn("Тренування: атака військ +1 до кінця забігу", func(): _add_fx({"atk": 1}); d.queue_free(); _next_floor())
	d._focus_first()

func _shop() -> void:
	var r := _rng()
	var d: Control = main._dialog()
	d._title("Торговець")
	var info: RichTextLabel = d._text("Золото: [color=#ffd36b]%d[/color]" % int(run.gold), 16)
	var goods := []
	for i in 3:
		var u := _unit_offer(r, i == 2)
		goods.append({"t": u[0], "n": u[1], "p": 60 + 18 * int(run.floor) + (50 if i == 2 else 0)})
	var free_relics := RELICS.filter(func(x): return not (run.relics as Array).has(x.id))
	var rl: Dictionary = free_relics[r.randi() % free_relics.size()] if free_relics.size() else {}
	for g in goods:
		var gg: Dictionary = g
		var b: Button = d._btn("%s ×%d — %d золота" % [Db.U[gg.t].n, gg.n, gg.p], func(): pass)
		b.pressed.connect(func():
			if int(run.gold) < int(gg.p) or b.disabled: return
			run.gold = int(run.gold) - int(gg.p); _add_unit(gg.t, int(gg.n)); b.disabled = true; b.text += " ✓"
			info.text = "Золото: [color=#ffd36b]%d[/color]" % int(run.gold))
	if not rl.is_empty():
		var rp := 140 + 15 * int(run.floor)
		var rb: Button = d._btn("Реліквія «%s» (%s) — %d золота" % [rl.n, rl.ds, rp], func(): pass)
		rb.pressed.connect(func():
			if int(run.gold) < rp or rb.disabled: return
			run.gold = int(run.gold) - rp; (run.relics as Array).append(rl.id); _add_fx(rl.fx); rb.disabled = true; rb.text += " ✓"
			info.text = "Золото: [color=#ffd36b]%d[/color]" % int(run.gold))
	d._btn("Далі в дорогу", func(): d.queue_free(); _next_floor())
	d._focus_first()

func _chest() -> void:
	var r := _rng()
	var free_relics := RELICS.filter(func(x): return not (run.relics as Array).has(x.id))
	var d: Control = main._dialog()
	d._title("Скарб")
	if free_relics.is_empty():
		var g := 80 + 25 * int(run.floor); run.gold = int(run.gold) + g
		d._text("У скрині — %d золота." % g, 17)
		d._btn("Далі", func(): d.queue_free(); _next_floor()); return
	d._text("У старій скрині кілька речей. Можна взяти одну:", 16)
	for i in mini(2, free_relics.size()):
		var rl: Dictionary = free_relics[r.randi() % free_relics.size()]; free_relics.erase(rl)
		d._btn("«%s»: %s" % [rl.n, rl.ds], func(): (run.relics as Array).append(rl.id); _add_fx(rl.fx); d.queue_free(); _next_floor())
	d._focus_first()

const EVENTS := [
	["Покинутий вівтар", "На вівтарі тліє давній вогонь. Можна вклонитися або забрати пожертви.", [["Вклонитися: атака військ +1", "atk"], ["Забрати пожертви: +120 золота", "gold120"]]],
	["Поранені найманці", "Біля дороги відпочивають поранені вояки. Вони готові піти за вами — за плату.", [["Найняти за 80 золота", "merc"], ["Пройти повз", "none"]]],
	["Чаклунська криниця", "Вода світиться блакитним.", [["Напитися: сила заклинань +15%", "spell"], ["Напоїти військо: усі загони +15%", "heal"]]],
	["Азартний мандрівник", "«Кинемо кістки? Подвою твоє золото — або заберу половину».", [["Грати", "dice"], ["Відмовитися", "none"]]],
	["Тренувальний табір", "Старий воєвода пропонує урок.", [["Урок спритності: ініціатива +1", "init"], ["Урок оборони: захист +1", "def"]]]]

func _event() -> void:
	var r := _rng()
	var ev: Array = EVENTS[r.randi() % EVENTS.size()]
	var d: Control = main._dialog()
	d._title(ev[0])
	var info: RichTextLabel = d._text(ev[1], 17)
	for c in ev[2]:
		var ch: Array = c
		d._btn(ch[0], func():
			var msg := ""
			match ch[1]:
				"atk": _add_fx({"atk": 1})
				"def": _add_fx({"def": 1})
				"init": _add_fx({"init": 1})
				"spell": _add_fx({"spell": 0.15})
				"gold120": run.gold = int(run.gold) + 120
				"heal":
					for a in run.army: a[1] = int(a[1]) + maxi(1, roundi(int(a[1]) * 0.15))
				"merc":
					if int(run.gold) >= 80:
						run.gold = int(run.gold) - 80; var u := _unit_offer(r, false); _add_unit(u[0], int(u[1]))
						msg = "До вас приєдналися: %s ×%d." % [Db.U[u[0]].n, u[1]]
					else: msg = "Бракує золота."
				"dice":
					if r.randf() < 0.5: run.gold = int(run.gold) * 2; msg = "Пощастило! Золото подвоєно."
					else: run.gold = int(run.gold) / 2; msg = "Не пощастило… половина золота пропала."
			if msg != "":
				for b in d.box.get_children(): if b is Button: b.queue_free()
				info.text = msg
				d._btn("Далі", func(): d.queue_free(); _next_floor())
				d._focus_first()
			else:
				d.queue_free(); _next_floor())
	d._focus_first()

# ---------- кінець забігу ----------
func _game_over(win: bool) -> void:
	var m := meta()
	var fl := int(run.get("floor", 0))
	var sparks := fl + 2 * int(run.get("elites", 0)) + (10 if win else 0)
	m.sparks = int(m.sparks) + sparks
	m.best = maxi(int(m.best), fl)
	if win: m.wins = int(m.wins) + 1
	_save_meta(m)
	var hero: String = HEROES.get(str(run.get("hero", "")), {}).get("n", "")
	var army: Array = run.get("army", [])
	_end_run()
	var d: Control = main._dialog()
	d._title("Перемога у забігу!" if win else "Забіг завершено")
	d._text(("[color=#8fe08a][b]Бос переможений![/b][/color] " if win else "") + "%s пройшов поверхів: [b]%d[/b] з %d.\nОтримано Іскор: [color=#ffd36b][b]+%d[/b][/color] (усього %d).%s" % [hero, fl, FLOORS, sparks, int(m.sparks), ("\nАрмія наприкінці: " + _army_txt(army)) if army.size() else ""], 17)
	d._btn("Новий забіг", func(): d.queue_free(); _hero_pick())
	d._btn("Постійні бонуси", func(): d.queue_free(); _unlocks())
	d._btn("До меню", func(): d.queue_free())
	d._focus_first()
