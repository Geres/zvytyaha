extends Node
## Кампанія «Рогалик»: окрема гра з однією картою-хабом (замок, Стела Іскор, Брама забігу, Ринок військ,
## Золота шахта, промисли). Через Браму — забіг на 12 поверхів-розвилок зі справжньою армією й героєм:
## досвід, ранги загонів і рівні героя — як у звичайній кампанії. Поразка завершує забіг (армія повертається
## до замку малим загоном). За поверхи даються Іскри — на Стелі за них вивчаються постійні бонуси.

const FLOORS := 12

const HEROES := {
	"ratybor": {"n": "Ратибор"}, "zoryana": {"n": "Зоряна"}, "bohdana": {"n": "Богдана"}, "vseslav": {"n": "Всеслав"}}

const KINDS := {
	"fight": ["Бій", "#e0d6c0"], "elite": ["Елітний бій", "#ff9a6a"], "camp": ["Табір", "#8fe08a"],
	"shop": ["Торговець", "#ffd36b"], "chest": ["Скарб", "#9fd0ff"], "event": ["Подія", "#d9a8ff"], "boss": ["Бос", "#ff5a5a"]}

## реліквії: бонуси до кінця забігу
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

## комбінації: дві реліквії разом дають ще й третій ефект
const COMBOS := [
	{"a": "r_atk", "b": "r_def", "n": "Броня героя", "ds": "ще атака і захист військ +2", "fx": {"atk": 2, "def": 2}},
	{"a": "r_init", "b": "r_spd", "n": "Вихор", "ds": "ще ініціатива +1 і швидкість +1", "fx": {"init": 1, "spd": 1}},
	{"a": "r_spell", "b": "r_mana", "n": "Архімаг", "ds": "ще сила заклинань +20% і +10 мани на початку бою", "fx": {"spell": 0.2, "start_mana": 10}},
	{"a": "r_crit", "b": "r_atk", "n": "Смертельний удар", "ds": "ще шанс подвійного удару +10%", "fx": {"crit": 0.1}},
	{"a": "r_drain", "b": "r_def", "n": "Безсмертний полк", "ds": "ще 10% шкоди лікує загін і захист +1", "fx": {"drain": 0.1, "def": 1}},
	{"a": "r_int", "b": "r_spell", "n": "Зоряний мудрець", "ds": "ще інтелект героя +3", "fx": {"int": 3}},
	{"a": "r_gold", "b": "r_mana", "n": "Скарбниця чарів", "ds": "ще золото за бої +40%", "fx": {"goldk": 0.4}},
	{"a": "r_init", "b": "r_crit", "n": "Мисливець", "ds": "ще атака +2 і ініціатива +1", "fx": {"atk": 2, "init": 1}}]

## боси забігу (data/bosses.json): 6 володінь по 5 босів; трофей падає один раз, 5 трофеїв володіння — комплект
const TAUNTS := {"necro": "Живі йдуть, а мертві лишаються. Лишайся й ти!", "drake": "Мій вогонь старший за ваші королівства.", "swamp": "Болото пам'ятає кожного, хто в нього ступив…",
	"abyss": "Безодня вже знає твоє ім'я, герою!", "giant": "Дрібнота під ногами! Розтопчу!", "wood": "Праліс не пускає тих, хто прийшов із залізом."}
func boss_clan() -> String: return str(Db.BOSSES.get(pending_boss, {}).get("clan", "necro"))
func boss_mode() -> String: return str(Db.CLANS[boss_clan()].mode)
func boss_taunt() -> String: return str(TAUNTS[boss_clan()])
func clan_bosses(c: String) -> Array: return Db.BOSSES.keys().filter(func(b): return c == "" or str(Db.BOSSES[b].clan) == c)
func clan_got(c: String) -> int: return clan_bosses(c).filter(func(b): return G.found.has(Db.BOSSES[b].item)).size()

## постійні бонуси Стели (за Іскри)
const UNLOCKS := [
	{"id": "u_gold", "n": "Скарбничка", "ds": "кожен забіг починається з +300 золота", "cost": 8},
	{"id": "u_lead", "n": "Слава полководця", "ds": "лідерство +100 назавжди", "cost": 10},
	{"id": "u_temper", "n": "Загартування", "ds": "у забігах атака й захист військ +1", "cost": 12},
	{"id": "u_four", "n": "Четвертий вибір", "ds": "після бою — 4 нагороди на вибір замість 3", "cost": 16},
	{"id": "u_xp", "n": "Наука ветеранів", "ds": "досвід героя й загонів у забігах +25%", "cost": 18},
	{"id": "u_rare", "n": "Рідкісна здобич", "ds": "нові загони в нагородах сильніші", "cost": 22},
	{"id": "u_mine", "n": "Жила золота", "ds": "Золота шахта дає +30% золота", "cost": 24},
	{"id": "u_revive", "n": "Друге дихання", "ds": "раз за забіг після поразки армія відроджується наполовину", "cost": 30}]

var main: Node
var pending := {}       # нагорода за поточний бій забігу
var pending_boss := ""

func map() -> Node: return main.map
func rg() -> Dictionary:
	for k in ["sparks", "best", "wins", "runs"]: if not G.rg.has(k): G.rg[k] = 0
	if not G.rg.has("unl"): G.rg.unl = []
	return G.rg
func has_unl(id: String) -> bool: return (rg().unl as Array).has(id)
func run() -> Dictionary: return G.rg.get("run", {})
func in_run() -> bool: return G.mode == "rogue" and not run().is_empty()

func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new(); r.seed = int(run().seed) + int(run().step) * 7919; return r

static func power(st: Array) -> float:
	var p := 0.0
	for a in st: if Db.U.has(a[0]): p += float(Db.U[a[0]].hp) * int(a[1])
	return p

func _dlg() -> Control: return main._dialog()

# ---------- вхід із головного меню ----------
func has_campaign() -> bool: return FileAccess.file_exists(G.SLOTS[G.ROGUE_SLOT])

func open_menu() -> void:
	var d := _dlg()
	d._title("Рогалик")
	d._text("Окрема кампанія: одна карта з вашим замком. Там будуєте замок, наймаєте будь-які війська і звіра-компаньйона на Ринку, качаєте героя й загони, ставите Золоту шахту. Через [color=#c890ff]Браму забігу[/color] вирушаєте в забіг на %d поверхів, а за пройдені поверхи отримуєте [color=#ffd36b]Іскри[/color] — на Стелі за них вивчаються постійні бонуси." % FLOORS, 16)
	if has_campaign():
		d._btn("Продовжити кампанію", func(): d.queue_free(); _continue())
	d._btn("Нова кампанія-рогалик" if not has_campaign() else "Почати кампанію заново", func():
		d.queue_free()
		if has_campaign(): _confirm_new()
		else: _hero_pick())
	d._btn("Назад", func(): d.queue_free())
	d._focus_first()

func _confirm_new() -> void:
	var d := _dlg()
	d._title("Почати заново?")
	d._text("Поточну кампанію-рогалик (замок, героя, армію, Іскри) буде стерто.", 17)
	d._btn("Так, почати заново", func(): d.queue_free(); _hero_pick())
	d._btn("Ні", func(): d.queue_free(); open_menu())
	d._focus_first()

func _continue() -> void:
	if G.load_game(G.ROGUE_SLOT) and G.mode == "rogue":
		main._make_map()
	else:
		_hero_pick()

func _hero_pick() -> void:
	var d := _dlg()
	d._title("Оберіть героя")
	for hid in HEROES:
		var b: Button = d._btn("%s — %s" % [HEROES[hid].n, G.HERO_SKILL.get(hid, {}).get("n", "")], func(): d.queue_free(); _new_campaign(hid))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.add_theme_font_size_override("font_size", 17)
	d._btn("Назад", func(): d.queue_free(); open_menu())
	d._focus_first()

func _new_campaign(hid: String) -> void:
	G.new_game()
	G.mode = "rogue"; G.slot = G.ROGUE_SLOT; G.hero_id = hid; G.land = 0; G.gold = 1500
	G.rg = {"sparks": 0, "best": 0, "wins": 0, "runs": 0, "unl": []}
	G.save()
	main._make_map()

# ---------- події з карти ----------
func on_ui(what: String) -> void:
	match what:
		"stele": _stele()
		"market": _market()
		"runeforge": map().open_forge()
		"artshop": _artshop()
		"gate": _gate()
		"win", "lose": _after_battle(what)

# ---------- Стела Іскор ----------
func _stele() -> void:
	var d := _dlg()
	var m := rg()
	d._title("Стела Іскор")
	d._text("Іскри: [b][color=#ffd36b]%d[/color][/b] · рекорд: поверх %d · перемог над босом: %d · забігів: %d\nВивчені бонуси діють завжди." % [int(m.sparks), int(m.best), int(m.wins), int(m.runs)], 16)
	for u in UNLOCKS:
		var got := (m.unl as Array).has(u.id)
		var b: Button = d._btn(("✓ " if got else "") + "%s — %s%s" % [u.n, u.ds, "" if got else " (%d Іскор)" % int(u.cost)], func():
			if got or int(m.sparks) < int(u.cost): return
			m.sparks = int(m.sparks) - int(u.cost); (m.unl as Array).append(u.id); G.save(); map().refresh()
			Snd.jingle("victory"); d.queue_free(); _stele())
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.add_theme_font_size_override("font_size", 16)
		b.disabled = got or int(m.sparks) < int(u.cost)
	d._btn("Закрити", func(): d.queue_free())
	d._focus_first()

# ---------- Ринок військ: усі війська гри за расами ----------
const RACES := [["human", "Люди"], ["dwarf", "Гноми"], ["elf", "Ельфи"], ["orc", "Орки"], ["undead", "Нежить"], ["north", "Північ"],
	["lizard", "Ящери"], ["demon", "Демони"], ["dragon", "Дракони"], ["beast", "Звірі"], ["none", "Підземелля"], ["pets", "Компаньйони"]]
var _mrace := "human"
var _mfill: Callable
var _minfo: RichTextLabel
var _mtabs: HFlowContainer
var _mlist: VBoxContainer
func _market() -> void:
	var d := _dlg()
	d._title("Ринок військ")
	_minfo = d._text("", 16)
	_mtabs = HFlowContainer.new(); _mtabs.add_theme_constant_override("h_separation", 6); _mtabs.add_theme_constant_override("v_separation", 6); _mtabs.add_to_group("zv_tabs"); d.box.add_child(_mtabs)
	_mlist = d._scroll(380)
	for r in RACES:
		var rk: String = r[0]
		var b := Button.new(); b.text = r[1]; b.toggle_mode = true; b.custom_minimum_size = Vector2(0, 40); b.set_meta("r", rk); _mtabs.add_child(b)
		b.pressed.connect(func(): _mrace = rk; _market_fill())
	_market_fill()
	d._btn("Закрити", func(): d.queue_free())
	await d.get_tree().process_frame
	for c in _mtabs.get_children(): if c.button_pressed: c.grab_focus()

func _market_fill() -> void:
	_minfo.text = "Золото: [color=#ffd36b]%d[/color] · лідерство %d · загонів %d з %d" % [G.gold, G.lead_total(), G.army.size(), G.max_stacks()]
	for c in _mtabs.get_children(): c.button_pressed = str(c.get_meta("r")) == _mrace
	for c in _mlist.get_children(): c.queue_free()
	if _mrace == "pets": _pets_fill(); return
	var units := []
	for t in Db.U:
		var u: Dictionary = Db.U[t]
		if str(u.race) != _mrace or Db.player_only(t) or int(u.get("price", 0)) <= 0 or bool(u.get("boss", false)): continue
		units.append(t)
	units.sort_custom(func(a, b): return int(Db.U[a].price) < int(Db.U[b].price))
	# еволюції, до яких ви дійшли, — окремою групою зверху
	var evo: Array = G.evo_unlocked().filter(func(t): return str(Db.U[t].race) == _mrace)
	evo.sort_custom(func(a, b): return int(Db.U[a].price) * 10 + int(Db.U[a].stage) < int(Db.U[b].price) * 10 + int(Db.U[b].stage))
	# групи: спершу ближній бій, потім дальній
	var melee: Array = units.filter(func(t): return int(Db.U[t].get("shots", 0)) <= 0)
	var ranged: Array = units.filter(func(t): return int(Db.U[t].get("shots", 0)) > 0)
	for grp in [["Ваші еволюції", evo, "#ffd24a"], ["Ближній бій", melee, "#e8a070"], ["Дальній бій", ranged, "#8fc8ff"]]:
		if (grp[1] as Array).is_empty(): continue
		var hl := Label.new(); hl.text = "%s · %d" % [grp[0], (grp[1] as Array).size()]
		hl.add_theme_font_size_override("font_size", 19); hl.add_theme_color_override("font_color", Color(grp[2])); _mlist.add_child(hl)
		for t in grp[1]: _market_row(t)

## вкладка «Компаньйони»: звір б'ється поруч, не займає лідерства й місця в армії, після бою завжди повертається
func _pets_fill() -> void:
	var hl := Label.new(); hl.text = "З героєм іде один звір. Лідерства не займає, росте з перемогами, на 10 рівні еволюціонує. Куплені лишаються у звіринці."
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; hl.add_theme_font_size_override("font_size", 15); hl.modulate = Color(1, 1, 1, 0.75); _mlist.add_child(hl)
	for k in G.PETS:
		var pd: Dictionary = G.PETS[k]
		var act: bool = not G.pet.is_empty() and G.pet.t == k
		var own: bool = G.pet_owned(k)
		var p: Dictionary = G.pet if act else ((G.rg.get("pets", {}) as Dictionary).get(k, {}) if own else {})
		var lv := int(p.get("lvl", 1))
		var evo: bool = lv >= 10 and G.PET_EVO.has(k)
		var ut: String = str(G.PET_EVO[k][1]) if evo else str(k)
		var u: Dictionary = Db.U[ut]
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 10); row.set_meta("t", "pet_" + str(k)); _mlist.add_child(row)
		var ic := TextureRect.new(); ic.texture = Db.skill_icon(pd.ic, Color("#4a3a28"), Color("#ffe9b0")); ic.custom_minimum_size = Vector2(54, 54)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; row.add_child(ic)
		var l := RichTextLabel.new(); l.bbcode_enabled = true; l.fit_content = true; l.scroll_active = false; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_font_size_override("normal_font_size", 15); l.add_theme_font_size_override("bold_font_size", 18)
		l.text = "[b][color=#e8c77a]%s[/color][/b]%s\n%s\nУ бою %d · здоров'я %d, атака %d, захист %d%s" % [G.PET_EVO[k][0] if evo else pd.n,
			"  [color=#8fe08a]рівень %d%s[/color]" % [lv, "" if lv >= 10 else " · досвід %d/%d" % [int(p.get("xp", 0)), 4 * lv]] if own else "", pd.ds,
			int(pd.base) + int(pd.per) * (lv - 1), int(u.hp), int(u.a), int(u.d), " · пострілів %d" % int(u.shots) if int(u.get("shots", 0)) > 0 else ""]
		row.add_child(l)
		var b := Button.new(); b.custom_minimum_size = Vector2(150, 48)
		b.text = "З вами" if act else ("Взяти з собою" if own else "Купити · %d" % int(pd.price))
		b.disabled = act or (not own and G.gold < int(pd.price)); row.add_child(b)
		b.pressed.connect(func():
			if not G.pet_owned(k):
				if G.gold < int(pd.price): return
				G.gold -= int(pd.price)
			G.pet_take(k); Snd.sfx("roar"); map()._hint("%s тепер з вами!" % G.pet_name())
			G.save(); map().refresh(); _market_fill()
			for c in _mtabs.get_children(): if c.button_pressed: c.grab_focus())

## купівля на Ринку; фокус лишається на тій самій кнопці — зручно з джойстика
func _market_buy(t: String, n: int, bi: int) -> void:
	map().hire(t, n); G.save(); map().refresh(); _market_fill()
	await get_tree().process_frame
	if not is_instance_valid(_mlist): return
	for row in _mlist.get_children():
		if row.is_queued_for_deletion() or str(row.get_meta("t", "")) != t: continue
		var b: Button = row.get_child(bi)
		if not b.disabled: b.grab_focus(); return
	for c in _mtabs.get_children(): if c.button_pressed: c.grab_focus()

func _market_row(t: String) -> void:
	if true:
		var u: Dictionary = Db.U[t]
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8); row.set_meta("t", t); _mlist.add_child(row)
		var l := Label.new(); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l.add_theme_font_size_override("font_size", 15)
		l.text = "%s · %d зол. · здоров'я %d, атака %d, захист %d%s · у вас %d (макс. %d)" % [u.n, map().unit_price(t), int(u.hp), int(u.a), int(u.d), (" · пострілів %d" % int(u.shots)) if int(u.get("shots", 0)) > 0 else "", map().have_of(t), map().max_of(t)]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; row.add_child(l)
		var can: int = map().can_hire(t)
		for n in [1, 10]:
			var b := Button.new(); b.text = "+%d" % n; b.custom_minimum_size = Vector2(60, 40); b.disabled = can < 1; row.add_child(b)
			var nn: int = n
			b.pressed.connect(func(): _market_buy(t, nn, 1 if nn == 1 else 2))
		var bm := Button.new(); bm.text = "Макс (%d)" % can; bm.custom_minimum_size = Vector2(110, 40); bm.disabled = can < 1; row.add_child(bm)
		bm.pressed.connect(func(): _market_buy(t, map().can_hire(t), 3))

# ---------- Лавка артефактів: усі речі гри, вкладки за рідкістю ----------
const ART_TABS := ["", "Звичайні", "Рідкісні", "Епічні", "Легендарні"]
var _atier := 1
var _asel := ""
var _atabs: HFlowContainer
var _alist: VBoxContainer
var _ainfo: RichTextLabel
var _aic: TextureRect
var _atxt: RichTextLabel
var _abuy: Button

## ціна в лавці: у півтора раза більша за ціну продажу; трофеї босів удвічі дорожчі за легендарні речі
func art_price(id: String) -> int:
	return roundi(G.price_of(id) * 1.5 * (2.0 if bool(G.item(id).get("boss", false)) else 1.0) * (1.0 - 0.1 * G.skr("trade")))
func art_owned(id: String) -> bool: return G.bag.has(id) or G.eq.values().has(id)

func _artshop() -> void:
	var d := _dlg()
	d._title("Лавка артефактів")
	_ainfo = d._text("", 16)
	_atabs = HFlowContainer.new(); _atabs.add_theme_constant_override("h_separation", 6); _atabs.add_to_group("zv_tabs"); d.box.add_child(_atabs)
	for t in [1, 2, 3, 4]:
		var tt: int = t
		var b := Button.new(); b.toggle_mode = true; b.custom_minimum_size = Vector2(0, 44); b.set_meta("tier", t)
		b.text = "%s · %d" % [ART_TABS[t], Db.ITEMS.items.keys().filter(func(id): return int(G.item(id).tier) == tt).size()]
		for c in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color"]: b.add_theme_color_override(c, Color(Db.ITEMS.rar[t].c).lightened(0.25))
		b.pressed.connect(func(): _atier = tt; _asel = ""; _art_fill()); _atabs.add_child(b)
	_alist = d._scroll(300)
	# картка вибраної речі
	var card := HBoxContainer.new(); card.add_theme_constant_override("separation", 12); card.custom_minimum_size = Vector2(0, 128); d.box.add_child(card)
	_aic = TextureRect.new(); _aic.custom_minimum_size = Vector2(84, 84); _aic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; _aic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; card.add_child(_aic)
	_atxt = RichTextLabel.new(); _atxt.bbcode_enabled = true; _atxt.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _atxt.add_theme_font_size_override("normal_font_size", 15); _atxt.add_theme_font_size_override("bold_font_size", 18); card.add_child(_atxt)
	_abuy = Button.new(); _abuy.custom_minimum_size = Vector2(150, 56); _abuy.size_flags_vertical = Control.SIZE_SHRINK_CENTER; card.add_child(_abuy)
	_abuy.pressed.connect(_art_buy)
	_art_fill()
	d._btn("Закрити", func(): d.queue_free())
	await d.get_tree().process_frame
	if is_instance_valid(_atabs): _atabs.get_child(_atier - 1).grab_focus()

func _art_fill() -> void:
	for c in _atabs.get_children(): c.button_pressed = int(c.get_meta("tier")) == _atier
	for c in _alist.get_children(): _alist.remove_child(c); c.queue_free()
	for s in Db.ITEMS.slots:
		var ids: Array = Db.ITEMS.items.keys().filter(func(id): return int(G.item(id).tier) == _atier and str(G.item(id).slot) == str(s[0]))
		if ids.is_empty(): continue
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8); _alist.add_child(row)
		var l := Label.new(); l.text = str(s[1]); l.custom_minimum_size = Vector2(116, 0); l.add_theme_font_size_override("font_size", 16); l.add_theme_color_override("font_color", Color("#e8c77a")); row.add_child(l)
		var fl := HFlowContainer.new(); fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; fl.add_theme_constant_override("h_separation", 6); fl.add_theme_constant_override("v_separation", 6); row.add_child(fl)
		for id in ids:
			var iid: String = id
			if _asel == "": _asel = iid
			var b := Button.new(); b.custom_minimum_size = Vector2(66, 66); b.icon = Db.item_icon(iid); b.expand_icon = true; b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER; b.set_meta("id", iid)
			fl.add_child(b)
			b.focus_entered.connect(func(): _asel = iid; _art_card())
			b.pressed.connect(func(): _asel = iid; _art_card(); if not _abuy.disabled: _abuy.grab_focus())   # вибір, а далі «Купити»
			if art_owned(iid):
				b.self_modulate = Color(1, 1, 1, 0.45)
				var ok := Label.new(); ok.text = "✓"; ok.add_theme_font_size_override("font_size", 22); ok.add_theme_color_override("font_color", Color("#7fff6a")); ok.add_theme_color_override("font_outline_color", Color.BLACK)
				ok.add_theme_constant_override("outline_size", 5); ok.position = Vector2(44, 0); ok.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(ok)
	_art_card()

func _art_card() -> void:
	_ainfo.text = "Золото: [color=#ffd36b]%d[/color] · куплене потрапляє в сумку героя" % G.gold
	if _asel == "": return
	var it: Dictionary = G.item(_asel); var pr := art_price(_asel); var own := art_owned(_asel)
	var cur: String = str(G.eq.get(it.slot, ""))
	_aic.texture = Db.item_icon(_asel)
	_atxt.text = "[b][color=%s]%s[/color][/b]%s\n%s%s" % [Db.ITEMS.rar[int(it.tier)].c, it.n, "  [color=#ff9a6a]трофей боса[/color]" if bool(it.get("boss", false)) else "", G.ds_of(_asel),
		"" if cur == "" or cur == _asel else "\n[color=#bfb39a]Замість «%s»:[/color] %s" % [G.item(cur).n, G.cmp_txt(_asel)]]
	var su := str(G.set_of(_asel))
	if su != "": _atxt.text += "\n" + G.set_ds(su)
	_abuy.text = "Уже є" if own else "Купити\n%d зол." % pr
	_abuy.disabled = own or G.gold < pr

func _art_buy() -> void:
	var id := _asel
	if id == "" or art_owned(id) or G.gold < art_price(id): return
	G.gold -= art_price(id); G.give_item(id); Snd.sfx("coin"); G.save(); map().refresh(); map()._hint("Куплено: %s. Річ у сумці героя." % G.item(id).n)
	_art_fill()
	for b in _alist.find_children("*", "Button", true, false): if str(b.get_meta("id", "")) == id: b.grab_focus(); break

# ---------- Брама забігу ----------
func _gate() -> void:
	if in_run(): show_map(); return
	var d := _dlg()
	d._title("Брама забігу")
	d._text("Забіг на %d поверхів зі справжньою армією. Втрати лишаються, герой і загони отримують досвід. Поразка завершує забіг: армія повертається до замку малим загоном, а здобуті Іскри зберігаються.\nВаша армія: %s" % [FLOORS, _army_txt(G.army)], 16)
	# володіння: чий бос чекає нагорі й чий трофей можна здобути
	var fl := HFlowContainer.new(); fl.add_theme_constant_override("h_separation", 6); fl.add_theme_constant_override("v_separation", 6); fl.add_to_group("zv_tabs"); d.box.add_child(fl)
	var ct: RichTextLabel = d._text("", 15)
	var pick := func(c: String):
		G.rg["clan"] = c
		for b in fl.get_children(): b.button_pressed = str(b.get_meta("c")) == c
		if c == "": ct.text = "Нагорі чекатиме бос з будь-якого володіння. Спершу трапляються ті, чийого трофея ще немає. Здобуто трофеїв: %d з %d." % [clan_got(""), Db.BOSSES.size()]; return
		var ls := clan_bosses(c).map(func(b): return "[color=%s]%s %s[/color]" % ["#8fe08a" if G.found.has(Db.BOSSES[b].item) else "#d8ccb0", "✓" if G.found.has(Db.BOSSES[b].item) else "·", Db.BOSSES[b].n])
		ct.text = "Боси: %s\n%s" % [", ".join(ls), G.set_ds("rg_" + c)]
	for c in [""] + Db.CLANS.keys():
		var cc: String = c
		var b := Button.new(); b.toggle_mode = true; b.custom_minimum_size = Vector2(0, 44); b.set_meta("c", cc)
		b.text = "Будь-яке" if cc == "" else "%s %d/5" % [Db.CLANS[cc].n, clan_got(cc)]
		b.pressed.connect(func(): pick.call(cc)); fl.add_child(b)
	pick.call(str(G.rg.get("clan", "")))
	d._btn("Вирушити", func(): d.queue_free(); _new_run())
	d._btn("Не зараз", func(): d.queue_free())
	d._focus_first()

func _new_run() -> void:
	var m := rg(); m.runs = int(m.runs) + 1
	var r := {"seed": randi(), "step": 0, "floor": 0, "lane": -1, "relics": [], "fx": {}, "revive": has_unl("u_revive"), "elites": 0, "clan": str(G.rg.get("clan", ""))}
	if has_unl("u_temper"): r.fx = {"atk": 1, "def": 1}
	if has_unl("u_gold"): G.gold += 300
	G.rg.run = r
	r.map = _gen_map()
	G.save(); show_map()

func _gen_map() -> Array:
	var r := RandomNumberGenerator.new(); r.seed = int(run().seed)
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
	var f := int(run().floor)
	if f >= run().map.size(): return []
	var row: Array = run().map[f]
	if int(run().lane) < 0 or f == run().map.size() - 1: return row
	var out := row.filter(func(n): return absi(int(n.l) - int(run().lane)) <= 1)
	return out if out.size() else row

func show_map() -> void:
	var d := _dlg()
	var R := run()
	d._title("Забіг — поверх %d з %d" % [int(R.floor) + 1, FLOORS])
	var rl := ", ".join((R.relics as Array).map(func(id): return _relic(id).n))
	var cmb: Array = R.get("combos", [])
	if cmb.size(): rl += " · [color=#ffd36b]комбінації: %s[/color]" % ", ".join(cmb)
	d._text("Золото [color=#ffd36b]%d[/color] · армія: %s%s" % [G.gold, _army_txt(G.army), ("\nРеліквії: " + rl) if rl != "" else ""], 15)
	var reach := _reachable()
	var sc: VBoxContainer = d._scroll(340)
	for fi in range(R.map.size() - 1, -1, -1):
		var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 8); hb.alignment = BoxContainer.ALIGNMENT_CENTER; sc.add_child(hb)
		var lb := Label.new(); lb.text = "%2d" % (fi + 1); lb.custom_minimum_size = Vector2(30, 0); lb.modulate = Color(1, 1, 1, 0.5); hb.add_child(lb)
		for l in 3:
			var nd = null
			for n in R.map[fi]: if int(n.l) == l: nd = n
			if nd == null or (fi == R.map.size() - 1 and l != 1):
				var sp := Control.new(); sp.custom_minimum_size = Vector2(170, 40); hb.add_child(sp); continue
			var b := Button.new(); b.custom_minimum_size = Vector2(170, 40); b.add_theme_font_size_override("font_size", 16)
			b.text = KINDS[nd.k][0]; b.add_theme_color_override("font_color", Color(KINDS[nd.k][1]))
			b.disabled = not (fi == int(R.floor) and reach.has(nd))
			if fi < int(R.floor): b.modulate = Color(1, 1, 1, 0.8 if (fi == int(R.floor) - 1 and l == int(R.lane)) else 0.35)
			var node: Dictionary = nd
			b.pressed.connect(func(): d.queue_free(); _enter(node))
			hb.add_child(b)
	var hb2 := HBoxContainer.new(); hb2.add_theme_constant_override("separation", 8); d.box.add_child(hb2)
	d._btn("До замку (забіг збережено)", func(): d.queue_free(), hb2)
	d._btn("Покинути забіг", func(): d.queue_free(); _end_run(false), hb2)
	await d.get_tree().process_frame
	if not is_instance_valid(sc): return
	for c in sc.get_children():
		for b2 in c.get_children():
			if b2 is Button and not b2.disabled: b2.grab_focus(); return

func _army_txt(st: Array) -> String:
	return ", ".join(st.map(func(a): return "%s ×%d" % [Db.U[a[0]].n, int(a[1])])) if st.size() else "немає"

func _relic(id: String) -> Dictionary:
	for r in RELICS: if r.id == id: return r
	return {"n": id, "ds": "", "fx": {}}

## отримати реліквію: її бонус + комбінації, що з нею склалися. Повертає назви нових комбінацій.
func _gain_relic(id: String) -> String:
	var R := run()
	(R.relics as Array).append(id); _add_fx(_relic(id).fx)
	if not R.has("combos"): R.combos = []
	var got := []
	for c in COMBOS:
		if (R.combos as Array).has(c.n): continue
		if (R.relics as Array).has(c.a) and (R.relics as Array).has(c.b):
			(R.combos as Array).append(c.n); _add_fx(c.fx); got.append("«%s» (%s)" % [c.n, c.ds])
	if got.size():
		Snd.jingle("victory")
		return "Комбінація реліквій: " + ", ".join(got) + "!"
	return ""

func _combo_hint(id: String) -> String:
	var R := run()
	for c in COMBOS:
		if (R.get("combos", []) as Array).has(c.n): continue
		var other := ""
		if c.a == id: other = c.b
		elif c.b == id: other = c.a
		if other != "" and (R.relics as Array).has(other): return " [color=#ffd36b](складе комбінацію «%s»!)[/color]" % c.n
	return ""

func _add_fx(fx: Dictionary) -> void:
	var R := run()
	for k in fx: R.fx[k] = float(R.fx.get(k, 0.0)) + float(fx[k])

## бонуси забігу для бою (Main додає їх до бонусів героя)
func battle_fx() -> Dictionary: return run().get("fx", {}) if in_run() else {}

## додати військо з урахуванням лідерства; надлишок — золотом
func _add_unit(t: String, n: int) -> String:
	var have: int = map().have_of(t)
	var room: int = map().max_of(t) - have
	if have == 0 and G.army.size() >= G.max_stacks(): room = 0
	var put := mini(n, maxi(0, room))
	if put > 0:
		var found := false
		for a in G.army:
			if a[0] == t: a[1] = int(a[1]) + put; found = true
		if not found: G.army.append([t, put])
	var extra := n - put
	if extra > 0 and str(Db.U[t].get("root", t)) == "dragon":   # зайві чорні дракони чекають у гарнізоні
		var gr: Array = map().garrison()
		var at := -1
		for i in gr.size(): if gr[i][0] == t: at = i
		if at >= 0: gr[at][1] = int(gr[at][1]) + extra
		elif gr.size() < map().GAR_SLOTS: gr.append([t, extra])
		else: return " Не вистачило лідерства на %d, а гарнізон повний." % extra
		return " Не вистачило лідерства на %d — вони чекають у гарнізоні замку." % extra
	if extra > 0:
		var g := extra * int(Db.U[t].price) / 2; G.gold += g
		return " Не вистачило лідерства на %d — за них %d золота." % [extra, g]
	return ""

# ---------- поверхи ----------
func _enter(nd: Dictionary) -> void:
	var R := run()
	R.lane = int(nd.l); R.step = int(R.step) + 1
	match str(nd.k):
		"fight", "elite", "boss": _fight(str(nd.k))
		"camp": _camp()
		"shop": _shop()
		"chest": _chest()
		"event": _event()

func _next_floor() -> void:
	var R := run()
	R.floor = int(R.floor) + 1
	map()._quest_note(G.quest_progress("rg_floor", G.land, str(int(R.floor))))
	G.save(); map().refresh()
	if int(R.floor) >= FLOORS: _end_run(true); return
	show_map()

func _pool(tier: int) -> Array:
	var out := []
	for Rg in Db.REGS:
		if absi(int(Rg.get("t", 0)) - tier) > 1: continue
		for gk in Rg.groups:
			for s2 in Rg.groups[gk].st:
				if Db.U.has(s2[0]) and not Db.player_only(s2[0]) and not out.has(s2[0]): out.append(s2[0])
	return out

func _tier() -> int: return clampi(int(round(int(run().floor) * 0.8)), 0, 9)

func _fight(kind: String) -> void:
	var r := _rng()
	var f := int(run().floor)
	var pool := _pool(_tier())
	var base := 700.0 * pow(1.27, f)
	var budget: float = maxf(base, power(G.army) * (0.55 + 0.03 * f)) * {"fight": 1.0, "elite": 1.35, "boss": 1.5}[kind]
	var n := 3 + r.randi() % 4
	var picks := []
	while picks.size() < n and pool.size() > 0:
		var i := r.randi() % pool.size(); picks.append(pool[i]); pool.remove_at(i)
	var foe := []
	if kind == "boss":
		var bts: Array = clan_bosses(str(run().get("clan", "")))
		# спершу — боси, чий трофей ще не здобуто
		var fresh: Array = bts.filter(func(t): return not G.found.has(Db.BOSSES[t].item))
		if fresh.size(): bts = fresh
		var bt: String = bts[r.randi() % bts.size()]
		pending_boss = bt
		# один великий бос замість загону: здоров'я — третина сил бою; шкода не спадає з ранами, тому трохи менша за шкоду такого ж загону
		var bu: Dictionary = Db.U["rgb_" + bt]; var bb: Dictionary = Db.U[bt]
		bu.hp = maxi(int(bb.hp) * 3, roundi(budget * 0.35)); var eq := float(bu.hp) / float(bb.hp)
		bu.dmg = [maxi(1, roundi(int(bb.dmg[0]) * eq * 0.5)), maxi(2, roundi(int(bb.dmg[1]) * eq * 0.5))]
		foe.append(["rgb_" + bt, 1]); budget *= 0.65
		# почет — війська володіння
		var kin: Array = (Db.CLANS[boss_clan()].kin as Array).duplicate(); picks = []
		while picks.size() < 4 and kin.size() > 0:
			var ki := r.randi() % kin.size(); picks.append(kin[ki]); kin.remove_at(ki)
	for t in picks:
		foe.append([t, maxi(1, roundi(budget / picks.size() / float(Db.U[t].hp)))])
	var xpk := 1.25 if has_unl("u_xp") else 1.0
	var gk := 1.0 + float(run().fx.get("goldk", 0.0))
	pending = {"kind": kind, "gold": roundi((80 + 40 * f) * gk * (1.8 if kind == "elite" else (3.0 if kind == "boss" else 1.0))),
		"exp": roundi((90 + 70 * f) * xpk * (1.6 if kind == "elite" else (2.5 if kind == "boss" else 1.0)))}
	run().army_before = G.army.duplicate(true)
	if kind == "boss": run().boss_t = pending_boss
	map().rogue_pending = pending
	G.save()
	map().start_battle.emit("rg:%d:%s" % [int(run().step), kind], foe, ("Забіг · поверх %d — %s" % [f + 1, Db.BOSSES[pending_boss].n]) if kind == "boss" else "Забіг: %s · поверх %d" % [KINDS[kind][0], f + 1])

## результат бою забігу (Map3D уже повернув карту, видав золото й досвід)
func _after_battle(res: String) -> void:
	if not in_run(): return
	var R := run()
	if res != "win":
		if bool(R.get("revive", false)):
			R.revive = false
			var back: Array = R.get("army_before", [])
			if back.size(): G.army = back.map(func(a): return [a[0], maxi(1, int(a[1]) / 2)])
			G.save(); map().refresh()
			var d0 := _dlg()
			d0._title("Друге дихання")
			d0._text("Поразка… але дух Стели повертає половину армії, з якою ви йшли в бій. Спробуйте інший шлях або той самий бій ще раз.", 17)
			d0._btn("До карти забігу", func(): d0.queue_free(); show_map())
			d0._focus_first()
			return
		_end_run(false); return
	var kind := str(pending.get("kind", "fight"))
	if kind == "elite": R.elites = int(R.elites) + 1
	map()._quest_note(G.quest_progress("rg_win", G.land))
	if kind == "elite": map()._quest_note(G.quest_progress("rg_elite", G.land))
	if kind == "boss": map()._quest_note(G.quest_progress("rg_boss", G.land)); map()._quest_note(G.quest_progress("rg_floor", G.land, str(FLOORS)))
	if kind == "boss":
		R.floor = FLOORS
		var bt: String = str(R.get("boss_t", pending_boss))
		if Db.BOSSES.has(bt) and Db.ITEMS.items.has(Db.BOSSES[bt].item):
			var tid: String = Db.BOSSES[bt].item
			if not G.found.has(tid):
				G.give_item(tid); map().item_popup.call_deferred(tid, "Трофей боса «%s»! Володіння «%s»: %d з 5." % [Db.BOSSES[bt].n, Db.CLANS[Db.BOSSES[bt].clan].n, clan_got(str(Db.BOSSES[bt].clan))])
				G.diary_add("Здобув трофей забігу — %s." % G.item(tid).n.to_lower())
				R.trophy = tid
		_end_run(true); return
	_rewards(kind == "elite")

func _unit_offer(r: RandomNumberGenerator, strong: bool) -> Array:
	var pool := _pool(_tier() + (2 if strong or has_unl("u_rare") else 1))
	var t: String = pool[r.randi() % pool.size()] if pool.size() else "sword"
	var budget := maxf(250.0 * pow(1.25, int(run().floor)), power(G.army) * 0.22) * (1.4 if strong else 1.0)
	return [t, maxi(1, roundi(budget / float(Db.U[t].hp)))]

func _rewards(elite: bool) -> void:
	var r := _rng()
	var R := run()
	var opts := []
	var nopt := 4 if has_unl("u_four") else 3
	var free_relics := RELICS.filter(func(x): return not (R.relics as Array).has(x.id))
	var kinds := ["unit", "reinf", "relic", "unit", "gold"]
	if elite: kinds = ["relic", "unit", "relic", "reinf"]
	for i in nopt:
		var k: String = kinds[(i + r.randi() % 2) % kinds.size()] if i > 0 else kinds[0]
		if k == "relic" and free_relics.is_empty(): k = "unit"
		if k == "reinf" and G.army.is_empty(): k = "unit"
		match k:
			"unit":
				var u := _unit_offer(r, elite)
				opts.append({"k": "unit", "t": u[0], "n": u[1], "txt": "Новий загін: %s ×%d" % [Db.U[u[0]].n, u[1]]})
			"reinf":
				var a: Array = G.army[r.randi() % G.army.size()]
				var add := maxi(2, roundi(int(a[1]) * 0.4))
				opts.append({"k": "unit", "t": a[0], "n": add, "txt": "Підкріплення: %s +%d" % [Db.U[a[0]].n, add]})
			"relic":
				var rl: Dictionary = free_relics[r.randi() % free_relics.size()]; free_relics.erase(rl)
				opts.append({"k": "relic", "id": rl.id, "txt": "Реліквія «%s»: %s%s" % [rl.n, rl.ds, "  ★ складе комбінацію" if _combo_hint(rl.id) != "" else ""]})
			"gold":
				var g := 150 + 60 * int(R.floor)
				opts.append({"k": "gold", "n": g, "txt": "Скарбничка: +%d золота" % g})
	var d := _dlg()
	d._title("Перемога!" if not elite else "Перемога над елітою!")
	d._text("Армія: %s\nОберіть нагороду:" % _army_txt(G.army), 16)
	for o in opts:
		var op: Dictionary = o
		var b: Button = d._btn(op.txt, func():
			d.queue_free()
			var note := _take(op)
			if note != "": map()._hint(note)
			_next_floor())
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.add_theme_font_size_override("font_size", 17)
	d._focus_first()

func _take(o: Dictionary) -> String:
	match str(o.k):
		"unit": return _add_unit(str(o.t), int(o.n))
		"relic": return _gain_relic(str(o.id))
		"gold": G.gold += int(o.n)
	return ""

func _camp() -> void:
	var d := _dlg()
	d._title("Табір")
	d._text("Багаття, відпочинок і тиша. Армія: %s" % _army_txt(G.army), 16)
	d._btn("Відпочити: усі загони +25% (у межах лідерства)", func():
		for a in G.army.duplicate(true): _add_unit(a[0], maxi(1, roundi(int(a[1]) * 0.25)))
		d.queue_free(); _next_floor())
	d._btn("Тренування: атака військ +1 до кінця забігу", func(): _add_fx({"atk": 1}); d.queue_free(); _next_floor())
	d._focus_first()

## ціна в торговця зі знижкою
func _shop_price(t: String, n: int) -> int:
	return roundi(int(Db.U[t].price) * n * 0.6)

func _shop() -> void:
	var r := _rng()
	var d := _dlg()
	d._title("Торговець")
	var info: RichTextLabel = d._text("Золото: [color=#ffd36b]%d[/color]" % G.gold, 16)
	var goods := []
	for i in 3:
		var u := _unit_offer(r, i == 2)
		goods.append({"t": u[0], "n": u[1], "p": _shop_price(str(u[0]), int(u[1]))})
	var free_relics := RELICS.filter(func(x): return not (run().relics as Array).has(x.id))
	var rl: Dictionary = free_relics[r.randi() % free_relics.size()] if free_relics.size() else {}
	for g in goods:
		var gg: Dictionary = g
		var b: Button = d._btn("%s ×%d — %d золота (знижка 40%%)" % [Db.U[gg.t].n, gg.n, gg.p], func(): pass)
		b.pressed.connect(func():
			if G.gold < int(gg.p) or b.disabled: return
			G.gold -= int(gg.p); var note := _add_unit(gg.t, int(gg.n)); b.disabled = true; b.text += " ✓"
			info.text = "Золото: [color=#ffd36b]%d[/color]%s" % [G.gold, note])
	if not rl.is_empty():
		var rp := 300 + 60 * int(run().floor)
		var rb: Button = d._btn("Реліквія «%s» (%s) — %d золота" % [rl.n, rl.ds, rp], func(): pass)
		rb.pressed.connect(func():
			if G.gold < rp or rb.disabled: return
			G.gold -= rp; var cm := _gain_relic(rl.id); rb.disabled = true; rb.text += " ✓"
			info.text = "Золото: [color=#ffd36b]%d[/color] %s" % [G.gold, cm])
	d._btn("Далі в дорогу", func(): d.queue_free(); _next_floor())
	d._focus_first()

func _chest() -> void:
	var r := _rng()
	var free_relics := RELICS.filter(func(x): return not (run().relics as Array).has(x.id))
	var d := _dlg()
	d._title("Скарб")
	var g := 200 + 80 * int(run().floor)
	if free_relics.is_empty() or r.randf() < 0.3:
		var iid := G.roll_item(_tier() + 1, r); G.give_item(iid); G.gold += g
		d._text("У скрині — %d золота і річ: [b]%s[/b]." % [g, G.item(iid).n], 17)
		d._btn("Далі", func(): d.queue_free(); _next_floor()); d._focus_first(); return
	d._text("У старій скрині кілька речей. Можна взяти одну:", 16)
	for i in mini(2, free_relics.size()):
		var rl: Dictionary = free_relics[r.randi() % free_relics.size()]; free_relics.erase(rl)
		var cb: Button = d._btn("«%s»: %s" % [rl.n, rl.ds], func():
			var cm := _gain_relic(rl.id); d.queue_free()
			if cm != "": map()._hint(cm)
			_next_floor())
		if _combo_hint(rl.id) != "": cb.text += "  ★ комбінація"
	d._btn("Лише золото: +%d" % g, func(): G.gold += g; d.queue_free(); _next_floor())
	d._focus_first()

const EVENTS := [
	["Покинутий вівтар", "На вівтарі тліє давній вогонь. Можна вклонитися або забрати пожертви.", [["Вклонитися: атака військ +1 до кінця забігу", "atk"], ["Забрати пожертви: +400 золота", "gold"]]],
	["Поранені найманці", "Біля дороги відпочивають поранені вояки. Вони готові піти за вами — за плату.", [["Найняти за 250 золота", "merc"], ["Пройти повз", "none"]]],
	["Чаклунська криниця", "Вода світиться блакитним.", [["Напитися: сила заклинань +15%", "spell"], ["Напоїти військо: усі загони +15%", "heal"]]],
	["Азартний мандрівник", "«Кинемо кістки? Подвою твоє золото — або заберу половину».", [["Грати", "dice"], ["Відмовитися", "none"]]],
	["Тренувальний табір", "Старий воєвода пропонує урок.", [["Урок спритності: ініціатива +1", "init"], ["Урок оборони: захист +1", "def"]]],
	["Мандрівний учений", "Мудрець ділиться знаннями про війну.", [["Слухати: досвід герою", "xp"], ["Подякувати й іти далі", "none"]]]]

func _event() -> void:
	var r := _rng()
	var ev: Array = EVENTS[r.randi() % EVENTS.size()]
	var d := _dlg()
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
				"gold": G.gold += 400
				"xp": msg = "Герой отримав досвід." + G.add_exp(200 + 80 * int(run().floor))
				"heal":
					for a in G.army.duplicate(true): _add_unit(a[0], maxi(1, roundi(int(a[1]) * 0.15)))
				"merc":
					if G.gold >= 250:
						G.gold -= 250; var u := _unit_offer(r, false)
						msg = "До вас приєдналися: %s ×%d.%s" % [Db.U[u[0]].n, u[1], _add_unit(u[0], int(u[1]))]
					else: msg = "Бракує золота."
				"dice":
					if r.randf() < 0.5: G.gold *= 2; msg = "Пощастило! Золото подвоєно."
					else: G.gold /= 2; msg = "Не пощастило… половина золота пропала."
			if msg != "":
				for b in d.box.get_children(): if b is Button: b.queue_free()
				info.text = msg
				d._btn("Далі", func(): d.queue_free(); _next_floor())
				d._focus_first()
			else:
				d.queue_free(); _next_floor())
	d._focus_first()

# ---------- кінець забігу ----------
func _end_run(win: bool) -> void:
	var m := rg()
	var R := run()
	var fl := int(R.get("floor", 0))
	var trophy := str(R.get("trophy", ""))
	var sparks := fl + 2 * int(R.get("elites", 0)) + (10 if win else 0)
	m.sparks = int(m.sparks) + sparks
	m.best = maxi(int(m.best), fl)
	if win: m.wins = int(m.wins) + 1
	G.rg.erase("run")
	if win: G.diary_add("Пройшов забіг до кінця й переміг боса.")
	G.save(); map().refresh()
	var d := _dlg()
	d._title("Перемога у забігу!" if win else "Забіг завершено")
	d._text(("[color=#8fe08a][b]Бос переможений![/b][/color] " if win else "") + ("Трофей боса: [b]%s[/b] — уже у ваших речах.\n" % G.item(trophy).n if trophy != "" else "") + "Пройдено поверхів: [b]%d[/b] з %d.\nОтримано Іскор: [color=#ffd36b][b]+%d[/b][/color] (усього %d). Вивчайте бонуси на Стелі біля замку.\nАрмія: %s" % [fl, FLOORS, sparks, int(m.sparks), _army_txt(G.army)], 17)
	d._btn("До замку", func(): d.queue_free())
	d._focus_first()
